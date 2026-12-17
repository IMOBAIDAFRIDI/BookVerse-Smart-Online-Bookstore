import { test } from "node:test";
import assert from "node:assert/strict";
import { computeTotals, derivePrices, formatPrice, toPaisa, validatePrices } from "../lib/pricing";

test("MANDATORY acceptance: 15,000/3,000 -> PDF 7,500/1,500, 80% both, saves 12,000/6,000", () => {
  const d = derivePrices({ hardOriginal: 15000, hardSelling: 3000, status: "verified", source: "list", pdfReferenceConfirmed: true });
  assert.equal(d.pdf_original_price, 7500);
  assert.equal(d.pdf_selling_price, 1500);
  assert.equal(d.discount_percent, 80);
  const h = formatPrice(d, "hard"), p = formatPrice(d, "pdf");
  assert.equal(h.original - h.unit, toPaisa(12000));
  assert.equal(p.original - p.unit, toPaisa(6000));
  assert.equal(p.discountPercent, 80);
});
test("spec examples 2 and 3", () => {
  const e2 = derivePrices({ hardOriginal: 6000, hardSelling: 4500, status: "demo" });
  assert.deepEqual([e2.pdf_original_price, e2.pdf_selling_price, e2.discount_percent], [3000, 2250, 25]);
  const e3 = derivePrices({ hardOriginal: 4000, hardSelling: 3000, status: "demo" });
  assert.deepEqual([e3.pdf_original_price, e3.pdf_selling_price, e3.discount_percent], [2000, 1500, 25]);
});
test("PDF is always exactly half", () => {
  for (const v of [1, 99, 1999, 2499.5, 123456.7]) assert.equal(derivePrices({ hardOriginal: null, hardSelling: v, status: "unverified" }).pdf_selling_price * 2, v);
});
test("validation", () => {
  assert.ok(validatePrices({ hardOriginal: 4000, hardSelling: 5000, status: "demo" }).includes("Selling price cannot exceed the original price"));
  assert.ok(validatePrices({ hardOriginal: null, hardSelling: -1, status: "unverified" }).includes("Selling price must be greater than zero"));
  assert.ok(validatePrices({ hardOriginal: 4000, hardSelling: 2999.99, status: "demo" })[0].includes("one decimal"));
  assert.equal(validatePrices({ hardOriginal: 4000, hardSelling: 3000, status: "verified", source: "" }).length, 1);
  assert.equal(validatePrices({ hardOriginal: 15000, hardSelling: 3000, status: "demo" }).length, 0);
});
test("unverified -> no discount shown", () => {
  const d = derivePrices({ hardOriginal: 15000, hardSelling: 3000, status: "unverified" });
  assert.equal(formatPrice(d, "hard").discountPercent, 0);
  assert.equal(formatPrice(d, "pdf").original, formatPrice(d, "pdf").unit);
});
test("mixed cart: delivery only for hard copy, no COD, WELCOME10, expired coupon", () => {
  const d = derivePrices({ hardOriginal: 15000, hardSelling: 3000, status: "demo", pdfReferenceConfirmed: true });
  const line = (f: "hard" | "pdf", q: number) => ({ bookId: "b", title: "t", cover: null, format: f, quantity: q, ...formatPrice(d, f) });
  const t = computeTotals([line("hard", 1), line("pdf", 3)], { deliveryFee: 25000, freeThreshold: 500000 });
  assert.deepEqual([t.subtotal, t.delivery_fee, t.grand_total, t.product_savings, t.cod_allowed], [450000, 25000, 475000, 1800000, false]);
  const c = computeTotals([line("hard", 1), line("pdf", 1)], { deliveryFee: 25000, freeThreshold: 500000,
    coupon: { code: "WELCOME10", discount_type: "percent", value: 10, min_order: 1000, max_discount: 1000, applies_to: "all", is_active: true } });
  assert.deepEqual([c.coupon_discount, c.grand_total], [45000, 430000]);
  const x = computeTotals([line("pdf", 1)], { deliveryFee: 25000, freeThreshold: 500000,
    coupon: { code: "X", discount_type: "percent", value: 5, min_order: 0, max_discount: null, applies_to: "all", is_active: true, ends_at: "2020-01-01" } });
  assert.deepEqual([x.coupon_error, x.coupon_discount], ["This coupon has expired", 0]);
  const free = computeTotals([line("hard", 2)], { deliveryFee: 25000, freeThreshold: 500000 });
  assert.deepEqual([free.delivery_fee, free.cod_allowed], [0, true]);
});
