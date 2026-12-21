import { strict as assert } from "node:assert";
import { describe, it } from "node:test";
import { bookPage, esc } from "../seo";

describe("SEO book pages", () => {
  const b = { title: "Othello <Tragedy>", authors: ["William Shakespeare"], description: "A tragedy.", slug: "othello-abc123", hard_selling_price: 2040, stock: 3, pdf_available: true, pdf_selling_price: 1020,
    category_slugs: ["drama"], categories: ["Drama"], rating: 4.5, review_count: 2, pdf_path: "pdfs/secret.pdf", cover_url: "https://x/c.webp" };
  const html = bookPage(b, "abc123", "https://bookverse-books.web.app");
  it("has title, description, canonical, OG and JSON-LD", () => {
    assert.match(html, /<title>Othello &lt;Tragedy&gt; – William Shakespeare \| BookVerse<\/title>/);
    assert.match(html, /<link rel="canonical" href="https:\/\/bookverse-books.web.app\/books\/othello-abc123">/);
    assert.match(html, /property="og:title"/);
    const ld = JSON.parse(html.match(/<script type="application\/ld\+json">(.*?)<\/script>/s)![1].replace(/\\u003c/g, "<"));
    assert.equal(ld[0].offers.length, 2);
    assert.equal(ld[0].offers[1].price, "1020.00");
    assert.equal(ld[1]["@type"], "BreadcrumbList");
  });
  it("sends people into the app at the right book", () => assert.match(html, /location\.replace\("https:\/\/bookverse-books.web.app\/#\/book\/abc123"\)/));
  it("never leaks private fields", () => assert.doesNotMatch(html, /secret\.pdf|pdf_path/));
  it("escapes HTML", () => assert.equal(esc(`<a href="x">'`), "&lt;a href=&quot;x&quot;&gt;&#39;"));
});
