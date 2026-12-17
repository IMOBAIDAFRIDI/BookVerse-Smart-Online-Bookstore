import { test } from "node:test";
import assert from "node:assert/strict";
import { parseConstraints } from "../lib/constraints";

test("budget + category", () => { const c = parseConstraints("Recommend a mystery book under Rs. 2,000."); assert.equal(c.maxPrice, 2000); assert.equal(c.category, "mystery-suspense"); });
test("author sections", () => { assert.equal(parseConstraints("Something by Shakespeare").category, "william-shakespeare"); assert.equal(parseConstraints("science fiction under 1500").category, "science-fiction-fantasy"); assert.equal(parseConstraints("I love programming books").category, "programming"); });
test("PDF + history + count", () => { const c = parseConstraints("Suggest five historical books available in PDF format."); assert.equal(c.pdf, true); assert.equal(c.category, "history"); assert.equal(c.count, 5); });
test("Flutter beginner", () => { const c = parseConstraints("I want to learn Flutter as a beginner."); assert.equal(c.category, "programming"); assert.equal(c.beginner, true); });
test("discounted programming", () => { const c = parseConstraints("Find me the best discounted programming books."); assert.equal(c.discounted, true); assert.equal(c.category, "programming"); });
test("three days -> page limit", () => assert.equal(parseConstraints("I want a book that I can finish in three days.").maxPages, 330));
