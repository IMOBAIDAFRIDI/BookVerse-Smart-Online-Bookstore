// Secure PDF delivery, reading progress, statistics.
import { onCall, onRequest } from "firebase-functions/v2/https";
import { db, fail, FieldValue, notify, nowIso, randomToken, REGION, storage, uid } from "./lib/core";

const opts = { region: REGION };
const TTL_MS = 5 * 60 * 1000;
const fnUrl = (name: string) => `https://${REGION}-${process.env.GCLOUD_PROJECT}.cloudfunctions.net/${name}`;

/** Verifies ownership server-side and returns a 5-minute link to the PDF stream.
 *  Paid PDFs live in a private Storage folder; clients can never read it directly. */
export const pdfAccess = onCall(opts, async (req) => {
  const userId = uid(req);
  const { book_id, kind = "read", file = "pdf" } = req.data ?? {};
  const dp = (await db.doc(`digitalPurchases/${userId}_${book_id}`).get()).data();
  if (!dp || dp.revoked_at) throw fail("PDF_ACCESS_DENIED", "This PDF is only available to the account that purchased it.", "permission-denied");
  const book = (await db.doc(`books/${book_id}`).get()).data();
  // The digital edition can be a PDF and/or an EPUB – same purchase, same checks.
  const epub = file === "epub";
  const path = epub ? book?.epub_path : book?.pdf_path;
  if (!path || book?.pdf_rights === "none") throw fail("PDF_UNAVAILABLE", epub ? "The EPUB edition is not available for this book" : "The PDF file has not been uploaded yet", "not-found");
  const token = randomToken();
  const filename = `${String(book!.title ?? "book").replace(/[^\w\s.,'()-]+/g, "").replace(/\s+/g, " ").trim().slice(0, 120) || "book"}.${epub ? "epub" : "pdf"}`;
  await db.doc(`pdfTokens/${token}`).set({ user_id: userId, book_id, path, kind, filename, mime: epub ? "application/epub+zip" : "application/pdf", expires_at: Date.now() + TTL_MS });
  await db.collection("downloadHistory").add({ user_id: userId, book_id, kind, created_at: nowIso() });
  return { url: `${fnUrl("pdfFile")}?t=${token}`, expires_in: TTL_MS / 1000, watermark: `Licensed to ${req.auth?.token.email ?? "you"} · BookVerse` };
});

/** Streams a private PDF for a valid token, or a public free sample (?sample=<bookId>). */
export const pdfFile = onRequest({ ...opts, cors: true, memory: "512MiB" }, async (req, res) => {
  let path: string | null = null, download = false, filename = "book.pdf", mime = "application/pdf";
  if (req.query.sample) {
    const b = (await db.doc(`books/${String(req.query.sample)}`).get()).data();
    path = b?.sample_path ?? null;
  } else {
    const t = String(req.query.t ?? "");
    const d = t ? (await db.doc(`pdfTokens/${t}`).get()).data() : null;
    if (!d || d.expires_at < Date.now()) { res.status(403).send("Link expired – open the book again from My Library."); return; }
    path = d.path; download = d.kind === "download"; filename = d.filename ?? filename; mime = d.mime ?? mime;
  }
  if (!path) { res.status(404).send("Not found"); return; }
  res.setHeader("Content-Type", mime);
  res.setHeader("Cache-Control", "private, no-store");
  if (download) res.setHeader("Content-Disposition", `attachment; filename="${filename.replace(/"/g, "")}"; filename*=UTF-8''${encodeURIComponent(filename)}`);
  else res.setHeader("Content-Disposition", `inline; filename="${filename.replace(/"/g, "")}"`);
  storage.bucket().file(path).createReadStream().on("error", () => { if (!res.headersSent) res.status(404); res.end(); }).pipe(res);
});

export const ACHIEVEMENTS = [
  { id: "first_purchase", title: "First Chapter", description: "Completed your first BookVerse order", icon: "shopping_bag", points: 50, type: "orders", gte: 1 },
  { id: "reviewer", title: "Critic", description: "Wrote your first review", icon: "rate_review", points: 30, type: "reviews", gte: 1 },
  { id: "first_book", title: "Finisher", description: "Finished reading your first book", icon: "auto_stories", points: 100, type: "books_completed", gte: 1 },
  { id: "streak_7", title: "On Fire", description: "Read 7 days in a row", icon: "local_fire_department", points: 150, type: "streak", gte: 7 },
  { id: "hour_10", title: "Deep Reader", description: "Read for 10 hours in total", icon: "schedule", points: 200, type: "minutes", gte: 600 },
  { id: "five_books", title: "Bookworm", description: "Finished five books", icon: "menu_book", points: 250, type: "books_completed", gte: 5 },
  { id: "streak_30", title: "Unstoppable", description: "Read 30 days in a row", icon: "whatshot", points: 500, type: "streak", gte: 30 },
];

const day = (d = new Date()) => d.toISOString().slice(0, 10);
export function streak(days: Set<string>): number {
  let n = 0; const d = new Date();
  if (!days.has(day(d))) d.setDate(d.getDate() - 1);
  while (days.has(day(d))) { n++; d.setDate(d.getDate() - 1); }
  return n;
}

export const recordReading = onCall(opts, async (req) => {
  const userId = uid(req);
  const { book_id, seconds = 0, page = 1, total_pages, mode = "day" } = req.data ?? {};
  const dp = (await db.doc(`digitalPurchases/${userId}_${book_id}`).get()).data();
  if (!dp || dp.revoked_at) throw fail("PDF_ACCESS_DENIED", "You need to purchase this PDF to read it.", "permission-denied");
  const secs = Math.max(0, Math.min(86400, Number(seconds) || 0));
  const done = !!total_pages && page >= total_pages;
  const pref = db.doc(`users/${userId}/progress/${book_id}`);
  const prev = (await pref.get()).data();
  await pref.set({ book_id, current_page: Math.max(1, page), total_pages: total_pages ?? prev?.total_pages ?? null, reading_mode: mode,
    percent: total_pages ? Math.min(100, Math.round((page / total_pages) * 10000) / 100) : 0, total_seconds: (prev?.total_seconds ?? 0) + secs,
    completed_at: prev?.completed_at ?? (done ? nowIso() : null), updated_at: nowIso() }, { merge: true });
  if (secs > 0) await db.doc(`users/${userId}/readingDays/${day()}`).set({ seconds: FieldValue.increment(secs), day: day() }, { merge: true });
  await db.doc(`users/${userId}/library/${book_id}`).set({ last_opened_at: nowIso() }, { merge: true });
  const [prog, days] = await Promise.all([db.collection(`users/${userId}/progress`).get(), db.collection(`users/${userId}/readingDays`).get()]);
  const vals: Record<string, number> = {
    books_completed: prog.docs.filter((d) => d.data().completed_at).length,
    minutes: Math.floor(days.docs.reduce((s, d) => s + (d.data().seconds ?? 0), 0) / 60),
    streak: streak(new Set(days.docs.map((d) => d.id))),
  };
  for (const a of ACHIEVEMENTS.filter((x) => vals[x.type] != null && vals[x.type] >= x.gte)) {
    const created = await db.doc(`users/${userId}/achievements/${a.id}`).create({ unlocked_at: nowIso() }).then(() => true, () => false);
    if (created) {
      await db.doc(`users/${userId}/points/ach_${a.id}`).set({ points: a.points, reason: `Achievement: ${a.title}`, created_at: nowIso() });
      await notify(userId, "system", `Achievement unlocked: ${a.title}`, a.description, "/profile/achievements");
    }
  }
  return { completed: done, ...vals };
});

export const myStats = onCall(opts, async (req) => {
  const userId = uid(req);
  const [prog, days, lib, orders, points, ach] = await Promise.all([
    db.collection(`users/${userId}/progress`).get(), db.collection(`users/${userId}/readingDays`).get(), db.collection(`users/${userId}/library`).get(),
    db.collection("orders").where("user_id", "==", userId).get(), db.collection(`users/${userId}/points`).get(), db.collection(`users/${userId}/achievements`).get(),
  ]);
  const secByDay = new Map(days.docs.map((d) => [d.id, d.data().seconds ?? 0]));
  const start = Date.now() - 6 * 864e5;
  const last7 = Array.from({ length: 7 }, (_, i) => { const d = day(new Date(start + i * 864e5)); return { day: d, minutes: Math.floor((secByDay.get(d) ?? 0) / 60) }; });
  const unlocked = new Map(ach.docs.map((d) => [d.id, d.data().unlocked_at]));
  return {
    streak: streak(new Set(secByDay.keys())),
    total_minutes: Math.floor([...secByDay.values()].reduce((a, b) => a + b, 0) / 60),
    books_completed: prog.docs.filter((d) => d.data().completed_at).length,
    library_count: lib.size, orders_count: orders.size,
    money_saved: Math.round(orders.docs.filter((o) => !o.data().cancelled_at && o.data().payment_status !== "failed").reduce((s, o) => s + (o.data().product_savings ?? 0) + (o.data().coupon_discount ?? 0), 0) * 100) / 100,
    points: points.docs.reduce((s, d) => s + (d.data().points ?? 0), 0),
    minutes_today: Math.floor((secByDay.get(day()) ?? 0) / 60),
    minutes_week: last7.reduce((s, d) => s + d.minutes, 0),
    last_7_days: last7,
    achievements: ACHIEVEMENTS.map((a) => ({ id: a.id, title: a.title, description: a.description, icon: a.icon, points: a.points, unlocked_at: unlocked.get(a.id) ?? null })),
  };
});
