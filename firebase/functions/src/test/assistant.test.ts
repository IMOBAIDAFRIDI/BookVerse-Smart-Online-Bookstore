import { strict as assert } from "node:assert";
import { describe, it } from "node:test";
import { matchingFormats } from "../assistant";

describe("assistant budget by format (regression)", () => {
  const book = { hard_available: true, stock: 4, hard_selling_price: 2260, pdf_available: true, pdf_selling_price: 1130 };
  it("a Rs 2,260 hard copy does not fit 'hard copy under Rs 2,000'", () => {
    assert.deepEqual(matchingFormats(book, { hard: true, maxPrice: 2000 }), []);
  });
  it("its PDF fits 'PDF under Rs 2,000'", () => {
    assert.deepEqual(matchingFormats(book, { pdf: true, maxPrice: 2000 }), ["pdf"]);
  });
  it("no format asked: says which format fits the budget", () => {
    assert.deepEqual(matchingFormats(book, { maxPrice: 2000 }), ["pdf"]);
    assert.deepEqual(matchingFormats(book, { maxPrice: 3000 }), ["hard", "pdf"]);
  });
  it("out-of-stock hard copies never match", () => {
    assert.deepEqual(matchingFormats({ ...book, stock: 0 }, { hard: true }), []);
  });
});
