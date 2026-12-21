// Search-engine-readable book pages and sitemap for the Flutter web app.
//
//   /book/<id>   and   /books/<slug>   → server-rendered HTML with the book's public catalogue
//   data (title, meta description, canonical, Open Graph, schema.org Book + Product + Breadcrumb),
//   then the browser is sent into the app at /#/book/<id>. Unknown books get a real 404 page.
//   /sitemap.xml → every published book page.
// Only public catalogue fields are used – never PDF paths, customers or admin data.
import { onRequest } from "firebase-functions/v2/https";
import { db, REGION } from "./lib/core";
import { primaryUrl } from "./domains";

const opts = { region: REGION, memory: "256MiB" as const };

export const esc = (s: unknown) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]!);

/** Public, safe view of a book for SEO. Exported for tests. */
export function bookPage(b: any, id: string, base: string): string {
  const url = `${base}/books/${b.slug ?? id}`;
  const authors: string[] = b.authors ?? [];
  const desc = String(b.description ?? `${b.title} by ${authors.join(", ")}`).replace(/\s+/g, " ").trim().slice(0, 155);
  const price = Number(b.hard_selling_price ?? 0);
  const inStock = (b.stock ?? 0) > 0 && b.hard_available !== false;
  const offers = [
    ...(price > 0 ? [{ "@type": "Offer", name: "Hard copy", price: price.toFixed(2), priceCurrency: "PKR", availability: inStock ? "https://schema.org/InStock" : "https://schema.org/OutOfStock", url }] : []),
    ...(b.pdf_available ? [{ "@type": "Offer", name: "PDF", price: Number(b.pdf_selling_price ?? 0).toFixed(2), priceCurrency: "PKR", availability: "https://schema.org/InStock", url }] : []),
  ];
  const ld = [
    {
      "@context": "https://schema.org", "@type": ["Book", "Product"], name: b.title, author: authors.map((a) => ({ "@type": "Person", name: a })),
      ...(b.isbn13 ? { isbn: b.isbn13 } : {}), ...(b.language ? { inLanguage: b.language } : {}), ...(b.pages ? { numberOfPages: b.pages } : {}),
      ...(b.publisher ? { publisher: { "@type": "Organization", name: b.publisher } } : {}), ...(b.cover_url ? { image: b.cover_url } : {}),
      description: desc, url, ...(offers.length ? { offers } : {}),
      ...((b.review_count ?? 0) > 0 ? { aggregateRating: { "@type": "AggregateRating", ratingValue: b.rating, reviewCount: b.review_count } } : {}),
    },
    {
      "@context": "https://schema.org", "@type": "BreadcrumbList", itemListElement: [
        { "@type": "ListItem", position: 1, name: "Home", item: base },
        ...((b.category_slugs ?? [])[0] ? [{ "@type": "ListItem", position: 2, name: (b.categories ?? [])[0] ?? b.category_slugs[0], item: `${base}/#/category/${b.category_slugs[0]}` }] : []),
        { "@type": "ListItem", position: 3, name: b.title, item: url },
      ],
    },
  ];
  const app = `${base}/#/book/${encodeURIComponent(id)}`;
  return `<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>${esc(b.title)} – ${esc(authors.join(", "))} | BookVerse</title>
<meta name="description" content="${esc(desc)}"><link rel="canonical" href="${esc(url)}">
<meta property="og:type" content="book"><meta property="og:title" content="${esc(b.title)}"><meta property="og:description" content="${esc(desc)}">
<meta property="og:url" content="${esc(url)}">${b.cover_url ? `<meta property="og:image" content="${esc(b.cover_url)}">` : ""}<meta name="twitter:card" content="summary_large_image">
<script type="application/ld+json">${JSON.stringify(ld).replace(/</g, "\\u003c")}</script>
<script>location.replace(${JSON.stringify(app)});</script>
<style>body{font-family:system-ui,sans-serif;max-width:720px;margin:40px auto;padding:0 16px;color:#111}img{max-width:180px;border-radius:8px}</style></head>
<body><nav aria-label="Breadcrumb"><a href="${esc(base)}">Home</a> › ${esc((b.categories ?? [])[0] ?? "Books")} › ${esc(b.title)}</nav>
<h1>${esc(b.title)}</h1><p>by ${esc(authors.join(", "))}</p>${b.cover_url ? `<img src="${esc(b.cover_url)}" alt="Cover of ${esc(b.title)}">` : ""}
<p>${esc(b.description ?? "")}</p>${price > 0 ? `<p>Hard copy: Rs. ${esc(price.toLocaleString("en-US"))}${b.pdf_available ? ` · PDF: Rs. ${esc(Number(b.pdf_selling_price).toLocaleString("en-US"))}` : ""}</p>` : ""}
<p><a href="${esc(app)}">Open this book in BookVerse</a></p></body></html>`;
}

const notFound = (base: string) => `<!doctype html><html lang="en"><head><meta charset="utf-8"><title>Book not found | BookVerse</title><meta name="robots" content="noindex"></head>
<body style="font-family:system-ui;max-width:640px;margin:60px auto;padding:0 16px"><h1>We couldn't find that book</h1><p>It may have been removed or the link is incomplete.</p><p><a href="${esc(base)}/#/search">Search the catalogue</a> · <a href="${esc(base)}">Home</a></p></body></html>`;

export const bookSeo = onRequest(opts, async (req, res) => {
  const base = await primaryUrl();
  const m = req.path.match(/^\/books?\/([^/?#]+)/);
  const key = m ? decodeURIComponent(m[1]) : "";
  let id = "", b: any = null;
  if (key) {
    const direct = await db.doc(`books/${key}`).get();
    if (direct.exists) { id = direct.id; b = direct.data(); }
    else {
      const q = await db.collection("books").where("slug", "==", key).limit(1).get();
      if (!q.empty) { id = q.docs[0].id; b = q.docs[0].data(); }
    }
  }
  if (!b || b.is_archived) { res.status(404).set("Cache-Control", "public, max-age=300").send(notFound(base)); return; }
  res.set("Cache-Control", "public, max-age=600, s-maxage=3600").send(bookPage(b, id, base));
});

export const sitemap = onRequest(opts, async (_req, res) => {
  const base = await primaryUrl();
  const books = await db.collection("books").where("is_archived", "==", false).select("slug", "updated_at").get();
  const urls = [`<url><loc>${esc(base)}/</loc></url>`, ...books.docs.map((d) => `<url><loc>${esc(`${base}/books/${d.data().slug ?? d.id}`)}</loc>${d.data().updated_at ? `<lastmod>${esc(String(d.data().updated_at).slice(0, 10))}</lastmod>` : ""}</url>`)];
  res.set("Content-Type", "application/xml").set("Cache-Control", "public, max-age=3600").send(`<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${urls.join("")}</urlset>`);
});
