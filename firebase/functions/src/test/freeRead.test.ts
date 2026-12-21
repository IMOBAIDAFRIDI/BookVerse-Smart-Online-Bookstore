import { strict as assert } from "node:assert";
import { describe, it } from "node:test";
import { PDFDocument } from "pdf-lib";
import { freeRights, validPage } from "../freeRead";

describe("free reading rights", () => {
  const book = { pdf_path: "pdfs/x.pdf", rights: { free_full_read: true } };
  it("default is off – catalogue metadata alone grants nothing", () => {
    assert.deepEqual(freeRights({ pdf_path: "pdfs/x.pdf" }), { read: false, guests: false });
    assert.deepEqual(freeRights({ pdf_path: "pdfs/x.pdf", rights: { free_full_read: "yes" } }), { read: false, guests: false });
  });
  it("explicit grant enables signed-in reading; guests need their own grant", () => {
    assert.deepEqual(freeRights(book), { read: true, guests: false });
    assert.deepEqual(freeRights({ ...book, rights: { free_full_read: true, free_guests: true } }), { read: true, guests: true });
  });
  it("archived, file-less or rights-revoked editions are never free", () => {
    assert.equal(freeRights({ ...book, is_archived: true }).read, false);
    assert.equal(freeRights({ ...book, pdf_path: null }).read, false);
    assert.equal(freeRights({ ...book, pdf_rights: "none" }).read, false);
  });
  it("only real pages are served", () => {
    assert.ok(validPage(1, 10) && validPage(10, 10));
    for (const p of [0, 11, 1.5, NaN, -1]) assert.equal(validPage(p, 10), false);
  });
  it("a single page can be cut out of a document (the delivery mechanism)", async () => {
    const src = await PDFDocument.create();
    for (let i = 0; i < 5; i++) src.addPage([200 + i, 300]);
    const from = await PDFDocument.load(await src.save());
    const out = await PDFDocument.create();
    const [p] = await out.copyPages(from, [3]);
    out.addPage(p);
    const back = await PDFDocument.load(await out.save());
    assert.equal(back.getPageCount(), 1);
    assert.equal(Math.round(back.getPage(0).getWidth()), 203);
  });
});
