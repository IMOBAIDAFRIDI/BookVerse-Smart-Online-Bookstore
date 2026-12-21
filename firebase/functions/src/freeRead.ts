// "Read for Free": complete online reading of titles whose edition has the
// free_full_read right – without ever handing the client the original PDF.
//
// * A server-checked, renewable session (30 min, renewed while reading) is
//   opened per reader (guests allowed only if the edition also allows guests).
// * Pages are delivered one at a time: pdf-lib copies the requested page into
//   a new one-page PDF with a small "Free reading" footer. No download header,
//   no public URL, no-store caching. Rights are re-checked on every page.
// * A free session creates no order, no ownership and no refund entitlement.
// * Paid PDF access (pdfAccess / pdfFile) is unchanged and separate.
import { onCall, onRequest } from "firebase-functions/v2/https";
import { PDFDocument, rgb, StandardFonts } from "pdf-lib";
import { db, fail, nowIso, randomToken, REGION, storage } from "./lib/core";

const opts = { region: REGION };
const SESSION_MS = 30 * 60_000;

/** Rights of an edition for free reading. Unknown / missing = no rights (default off). Exported for tests. */
export function freeRights(book: any): { read: boolean; guests: boolean } {
  const r = book?.rights ?? {};
  const read = r.free_full_read === true && !!book?.pdf_path && book?.is_archived !== true && book?.pdf_rights !== "none";
  return { read, guests: read && r.free_guests === true };
}

/** Is page p (1-based) inside the document? Exported for tests. */
export const validPage = (p: number, count: number) => Number.isInteger(p) && p >= 1 && p <= count;

// small per-instance cache of source documents (bounded)
const docs = new Map<string, { at: number; bytes: Uint8Array; count: number }>();
async function source(path: string) {
  const hit = docs.get(path);
  if (hit && Date.now() - hit.at < 10 * 60_000) return hit;
  const [buf] = await storage.bucket().file(path).download();
  const pdf = await PDFDocument.load(buf, { ignoreEncryption: true });
  const entry = { at: Date.now(), bytes: new Uint8Array(buf), count: pdf.getPageCount() };
  docs.set(path, entry);
  if (docs.size > 3) docs.delete(docs.keys().next().value!);
  return entry;
}

export const freeReadStart = onCall(opts, async (req) => {
  const bookId = String(req.data?.book_id ?? "");
  const snap = await db.doc(`books/${bookId}`).get();
  const book = snap.data();
  const rights = freeRights(book);
  if (!rights.read) throw fail("NO_FREE_RIGHTS", "This title is not available to read for free. A sample or the PDF may be available instead.", "permission-denied");
  const userId = req.auth?.uid ?? null;
  if (!userId && !rights.guests) throw fail("SIGN_IN", "Please sign in to read this title for free.", "permission-denied");
  const { count } = await source(book!.pdf_path);
  const id = randomToken();
  await db.doc(`freeSessions/${id}`).set({ book_id: bookId, user_id: userId, page_count: count, created_at: nowIso(), expires_at: Date.now() + SESSION_MS });
  return { session: id, page_count: count, expires_in: SESSION_MS / 1000, title: book!.title };
});

export const freeReadRenew = onCall(opts, async (req) => {
  const id = String(req.data?.session ?? "");
  const ref = db.doc(`freeSessions/${id}`);
  const s = (await ref.get()).data();
  if (!s || s.ended) throw fail("SESSION_ENDED", "Your free reading session has ended – open the book again.", "not-found");
  if (s.user_id && s.user_id !== req.auth?.uid) throw fail("NOT_YOURS", "This reading session belongs to another account.", "permission-denied");
  const book = (await db.doc(`books/${s.book_id}`).get()).data();
  if (!freeRights(book).read) { await ref.update({ ended: true }); throw fail("NO_FREE_RIGHTS", "Free reading is no longer available for this title.", "permission-denied"); }
  await ref.update({ expires_at: Date.now() + SESSION_MS });
  return { expires_in: SESSION_MS / 1000 };
});

export const freeReadEnd = onCall(opts, async (req) => {
  const id = String(req.data?.session ?? "");
  const ref = db.doc(`freeSessions/${id}`);
  const s = (await ref.get()).data();
  if (s && (!s.user_id || s.user_id === req.auth?.uid)) await ref.update({ ended: true, expires_at: 0 });
  return { ok: true };
});

/** One page of a free session as a single-page PDF. */
export const freeReadPage = onRequest({ ...opts, cors: true, memory: "512MiB" }, async (req, res) => {
  const id = String(req.query.s ?? ""), page = Number(req.query.p);
  const s = id ? (await db.doc(`freeSessions/${id}`).get()).data() : null;
  if (!s || s.ended || s.expires_at < Date.now()) { res.status(403).send("Free reading session expired – open the book again."); return; }
  if (!validPage(page, s.page_count)) { res.status(400).send("No such page"); return; }
  const book = (await db.doc(`books/${s.book_id}`).get()).data();
  if (!freeRights(book).read) { res.status(403).send("Free reading is no longer available for this title."); return; }
  const src = await source(book!.pdf_path);
  const from = await PDFDocument.load(src.bytes, { ignoreEncryption: true });
  const out = await PDFDocument.create();
  const [copied] = await out.copyPages(from, [page - 1]);
  out.addPage(copied);
  const font = await out.embedFont(StandardFonts.Helvetica);
  copied.drawText(`Free reading · BookVerse · page ${page}`, { x: 12, y: 8, size: 7, font, color: rgb(0.45, 0.45, 0.5), opacity: 0.6 });
  const bytes = await out.save();
  res.setHeader("Content-Type", "application/pdf");
  res.setHeader("Cache-Control", "private, no-store");
  res.setHeader("Content-Disposition", "inline");
  res.setHeader("X-Robots-Tag", "noindex");
  res.send(Buffer.from(bytes));
});
