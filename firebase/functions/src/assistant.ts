// BookVerse Assistant – Gemini on Vertex AI (no API key: uses the functions'
// service account), grounded ONLY in real catalogue books.
import { onCall } from "firebase-functions/v2/https";
import { db, fail, REGION } from "./lib/core";
import { parseConstraints } from "./lib/constraints";

const fmt = (n: number) => `Rs. ${Number(n).toLocaleString("en-US", { maximumFractionDigits: 2 })}`;

// Models are retired over time (gemini-2.5-flash was retired on 16 Oct 2026), so try the
// configured model first and fall back to current stable ones if it answers 404.
const MODEL_FALLBACKS = ["gemini-3.5-flash", "gemini-3.1-flash-lite"];

async function gemini(prompt: string, system: string): Promise<string | null> {
  const cfg = (await db.doc("settings/app").get()).data()?.ai_assistant ?? {};
  if (cfg.enabled === false) return null;
  const models = [...new Set([cfg.model, ...MODEL_FALLBACKS].filter(Boolean))] as string[];
  try {
    const tok = await fetch("http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token", { headers: { "Metadata-Flavor": "Google" } }).then((r) => r.json());
    for (const model of models) {
      const res = await fetch(`https://aiplatform.googleapis.com/v1/projects/${process.env.GCLOUD_PROJECT}/locations/global/publishers/google/models/${model}:generateContent`, {
        method: "POST",
        headers: { Authorization: `Bearer ${tok.access_token}`, "Content-Type": "application/json" },
        body: JSON.stringify({ systemInstruction: { parts: [{ text: system }] }, contents: [{ role: "user", parts: [{ text: prompt }] }],
          generationConfig: { temperature: 0.4, responseMimeType: "application/json", maxOutputTokens: 4096 } }),
        signal: AbortSignal.timeout(25_000),
      });
      if (res.status === 404) { console.warn("gemini model unavailable", model); continue; }
      if (!res.ok) { console.warn("gemini", model, res.status, (await res.text()).slice(0, 500)); return null; }
      const body: any = await res.json();
      const finish = body?.candidates?.[0]?.finishReason;
      if (finish && finish !== "STOP") console.warn("gemini finish", model, finish);
      return body?.candidates?.[0]?.content?.parts?.filter((p: any) => !p.thought).map((p: any) => p.text ?? "").join("") ?? null;
    }
    return null;
  } catch (e) {
    console.warn("gemini error", e);
    return null;
  }
}

// The catalogue changes rarely: keep one copy per function instance for 5 minutes instead of reading
// every book on every question. Prices/stock of the books actually returned are re-read fresh below.
let catalogueCache: { at: number; books: any[] } | null = null;
async function loadCatalogue(): Promise<any[]> {
  if (catalogueCache && Date.now() - catalogueCache.at < 5 * 60_000) return catalogueCache.books;
  const books = (await db.collection("books").where("is_archived", "==", false).get()).docs.map((d) => ({ id: d.id, ...(d.data() as any) }));
  catalogueCache = { at: Date.now(), books };
  return books;
}

/**
 * Which formats of a book satisfy the customer's format + budget request. A hard-copy request is
 * checked against the hard-copy price only (a Rs 2,260 hard copy never fits "under Rs 2,000" just
 * because its PDF costs Rs 1,130). Exported for tests.
 */
export function matchingFormats(b: any, c: { hard?: boolean; pdf?: boolean; maxPrice?: number | null; minPrice?: number | null }): ("hard" | "pdf")[] {
  const wantHard = c.hard || !c.pdf, wantPdf = c.pdf || !c.hard;
  const ok = (price: number) => (!c.maxPrice || price <= c.maxPrice) && (!c.minPrice || price >= c.minPrice);
  const out: ("hard" | "pdf")[] = [];
  if (wantHard && b.hard_available !== false && (b.stock ?? 0) > 0 && ok(b.hard_selling_price)) out.push("hard");
  if (wantPdf && b.pdf_available && ok(b.pdf_selling_price)) out.push("pdf");
  return out;
}

export const assistant = onCall({ region: REGION, timeoutSeconds: 60 }, async (req) => {
  const body = req.data ?? {};

  if (body.mode === "passage") {
    // explain / summarise the page the reader is looking at (text comes from their own reader)
    if (!req.auth) throw fail("SIGN_IN", "Please sign in to use the reading assistant", "permission-denied");
    const snap = await db.doc(`books/${String(body.book_id ?? "")}`).get();
    const b: any = snap.exists ? snap.data() : null;
    if (!b || b.is_archived) throw fail("NOT_FOUND", "Book not found", "not-found");
    if (b.ai_summary_allowed === false) throw fail("NOT_ALLOWED", "AI help is not authorised for this title", "permission-denied");
    const text = String(body.text ?? "").replace(/\s+/g, " ").trim().slice(0, 6000);
    if (text.length < 40) throw fail("EMPTY", "This page has too little text to explain", "invalid-argument");
    const urdu = body.action === "explain_urdu";
    const t = await gemini(`Book: "${b.title}" by ${(b.authors ?? []).join(", ")}.\nPage text:\n"""${text}"""\nReturn JSON {"reply": string}.`,
      urdu
        ? "You are a friendly librarian. Explain the given page in simple Urdu (Urdu script) in 6-10 short sentences for a student. Explain meaning and difficult words; do not copy long passages; never invent facts that are not in the text."
        : "You are a friendly librarian. Summarise the given page/chapter in 5-8 plain English bullet-style sentences. Do not copy long passages; never invent facts that are not in the text.");
    let reply: string | null = null;
    try { reply = t ? JSON.parse(t.slice(t.indexOf("{"), t.lastIndexOf("}") + 1)).reply : null; } catch { reply = null; }
    if (!reply) throw fail("AI_UNAVAILABLE", "The reading assistant is busy – please try again", "failed-precondition");
    return { reply };
  }

  if (body.mode === "summary") {
    const snap = await db.doc(`books/${String(body.book_id ?? "")}`).get();
    const b: any = snap.exists ? { id: snap.id, ...snap.data() } : null;
    if (!b || b.is_archived) throw fail("NOT_FOUND", "Book not found", "not-found");
    if (!b.ai_summary_allowed) throw fail("NOT_ALLOWED", "AI summaries are not authorised for this title", "permission-denied");
    const t = await gemini(`Book: "${b.title}" by ${b.authors.join(", ")} (${b.publication_year ?? "n.d."}), categories: ${b.categories.join(", ")}.\nReturn JSON {"summary": string}.`,
      "You write short (80-110 words), spoiler-free, factual overviews of well-known books for an online bookstore. If unsure about the content, describe only what the metadata says and say so. Never invent quotes or awards.");
    let summary: string | null = null;
    try { summary = t ? JSON.parse(t.slice(t.indexOf("{"), t.lastIndexOf("}") + 1)).summary : null; } catch (e) { console.warn("summary parse", String(e), (t ?? "").slice(0, 200)); summary = null; }
    if (!summary && t) console.warn("summary empty", t.slice(0, 200));
    return { reply: summary ?? `${b.title} by ${b.authors.join(", ")}. ${b.description ?? ""}`, fallback: !summary };
  }

  const message = String(body.message ?? "").slice(0, 500);
  if (!message.trim()) throw fail("EMPTY", "Ask me something about books", "invalid-argument");
  const c = parseConstraints(message);
  const all: any[] = await loadCatalogue();
  const lower = message.toLowerCase();
  const words = lower.replace(/[^\p{L}\p{N} ]/gu, " ").split(/\s+/).filter((w) => w.length > 3);
  let pool = all.filter((b) => {
    if (c.category && !b.category_slugs.includes(c.category)) return false;
    if (c.language && b.language !== c.language) return false;
    if (!matchingFormats(b, c).length) return false;
    if (c.maxPages && b.pages && b.pages > c.maxPages) return false;
    return true;
  });
  if (!c.category && words.length) {
    const hit = pool.filter((b) => words.some((w) => `${b.title} ${b.authors.join(" ")} ${b.categories.join(" ")} ${b.description ?? ""}`.toLowerCase().includes(w)));
    if (hit.length) pool = hit;
  }
  pool.sort((a, b) => (c.discounted ? b.discount_percent - a.discount_percent : 0) || b.rating - a.rating || b.popularity - a.popularity);
  pool = pool.slice(0, 30);
  const want = Math.min(c.count ?? 5, 6);
  if (!pool.length) return { reply: "I couldn't find books in our catalogue matching all of that. Try a higher budget, another category or fewer conditions.", book_ids: [], fallback: true };

  const catalogue = pool.map((b) => ({ id: b.id, title: b.title, authors: b.authors, categories: b.categories, language: b.language, pages: b.pages, year: b.publication_year,
    // only the formats that actually fit the request are offered to the model
    hard_copy: matchingFormats(b, c).includes("hard") ? { price: fmt(b.hard_selling_price), in_stock: true } : null,
    pdf: matchingFormats(b, c).includes("pdf") ? { price: fmt(b.pdf_selling_price) } : null,
    discount_percent: b.price_status === "unverified" ? 0 : Math.round(b.discount_percent), rating: b.rating }));
  const history = Array.isArray(body.history) ? body.history.slice(-6).map((h: any) => `${h.role}: ${h.text}`).join("\n") : "";
  const text = await gemini(
    `Conversation so far:\n${history}\n\nCustomer: ${message}\n\nCATALOGUE (the ONLY books you may recommend):\n${JSON.stringify(catalogue)}\n\nPick up to ${want} books that best fit. Return JSON {"reply": string (friendly, 2-5 sentences, prices exactly as given in PKR, mention the PDF option when relevant), "book_ids": string[]}.`,
    "You are the BookVerse Assistant for a Pakistani online bookstore. Recommend ONLY books from the provided CATALOGUE using their exact ids, titles and prices. Never invent books, prices, discounts, stock or awards. PDFs always cost exactly half of the hard copy. If nothing fits, say so honestly. Be concise.");
  if (text) {
    try {
      const json = text.slice(text.indexOf("{"), text.lastIndexOf("}") + 1); // tolerate ```json fences
      const parsed = JSON.parse(json) as { reply: string; book_ids: string[] };
      const byTitle = new Map(pool.map((b) => [String(b.title).toLowerCase(), b.id]));
      const valid = new Set(pool.map((b) => b.id));
      const ids = [...new Set((parsed.book_ids ?? []).map((x) => (valid.has(x) ? x : byTitle.get(String(x).toLowerCase()))).filter((x): x is string => !!x))].slice(0, want);
      const fresh = await revalidate(ids, c);
      if (fresh.length && parsed.reply) return { reply: parsed.reply, book_ids: fresh, fallback: false };
      console.warn("assistant: model reply had no usable book ids", text.slice(0, 300));
    } catch (e) {
      console.warn("assistant: could not parse model reply", String(e), text.slice(0, 300));
    }
  }
  const topIds = await revalidate(pool.slice(0, want + 3).map((b) => b.id), c);
  const top = topIds.slice(0, want).map((id) => pool.find((b) => b.id === id)!);
  if (!top.length) return { reply: "I couldn't find books in our catalogue matching all of that right now.", book_ids: [], fallback: true };
  return {
    reply: `Here ${top.length === 1 ? "is a book" : `are ${top.length} books`} from our catalogue` +
      `${c.category ? ` in ${c.category.replace(/-/g, " ")}` : ""}${c.maxPrice ? ` under ${fmt(c.maxPrice)}` : ""}${c.pdf ? " available as PDF" : ""}${c.maxPages ? ` you can finish in time (≤ ${c.maxPages} pages)` : ""}:`,
    book_ids: top.map((b) => b.id), fallback: true,
  };
});

/** Re-reads the chosen books (fresh price, stock, archive state) and keeps only those that still fit. */
async function revalidate(ids: string[], c: any): Promise<string[]> {
  if (!ids.length) return [];
  const snaps = await db.getAll(...ids.map((id) => db.doc(`books/${id}`)));
  return snaps.filter((d) => d.exists && !d.data()!.is_archived && matchingFormats(d.data(), c).length > 0).map((d) => d.id);
}
