import { describe, it } from "node:test";
import { allocateCoupon, computeTotals } from "../lib/pricing";
import { test } from "node:test";
import assert from "node:assert/strict";
import { DEFAULT_REFUND_POLICY as P, lineEligibility, policyFrom, quoteRefund } from "../lib/refundPolicy";

const order = (items: any[], extra: any = {}) => {
  const subtotal = items.reduce((a, i) => a + i.line_total, 0);
  return { subtotal, delivery_fee: 0, grand_total: subtotal, order_items: items, ...extra };
};

test("Spec example: PDF Rs 1,500 -> deduction 150, refund 1,350", () => {
  const q = quoteRefund(order([{ book_id: "a", format: "pdf", quantity: 1, line_total: 1500 }]), ["a_pdf"], P);
  assert.equal(q.deduction_paisa, 15000);
  assert.equal(q.refund_paisa, 135000);
});

test("Spec example: hard copy Rs 3,000 -> deduction 750, refund 2,250", () => {
  const q = quoteRefund(order([{ book_id: "b", format: "hard", quantity: 2, line_total: 3000 }]), ["b_hard"], P);
  assert.equal(q.deduction_paisa, 75000);
  assert.equal(q.refund_paisa, 225000);
});

test("Delivery is excluded and coupon spread proportionally; only selected lines", () => {
  const o = order([{ book_id: "a", format: "pdf", quantity: 1, line_total: 1000 }, { book_id: "b", format: "hard", quantity: 1, line_total: 3000 }], { grand_total: 3850, delivery_fee: 250 });
  // goods paid 3600 of 4000 -> ratio 0.9
  const q = quoteRefund(o, ["b_hard"], P);
  assert.equal(q.paid_paisa, 270000);
  assert.equal(q.refund_paisa, 202500);
  assert.equal(q.lines.length, 1);
});

test("Waived deduction refunds everything paid for the item", () => {
  const q = quoteRefund(order([{ book_id: "a", format: "pdf", quantity: 1, line_total: 1500 }]), ["a_pdf"], P, true);
  assert.equal(q.refund_paisa, 150000);
});

test("Configured percentages are clamped and used", () => {
  assert.equal(policyFrom({ pdf_deduction_percent: 150 } as any).pdf_deduction_percent, 10);
  const q = quoteRefund(order([{ book_id: "a", format: "pdf", quantity: 1, line_total: 1000 }]), ["a_pdf"], { pdf_deduction_percent: 20 });
  assert.equal(q.refund_paisa, 80000);
});

test("Eligibility: PDF needs a defect reason + evidence; hard copy needs delivery; window", () => {
  const now = Date.parse("2026-12-10T00:00:00Z");
  const o = { status: "delivered", delivered_at: "2026-12-08T00:00:00Z", paid_at: "2026-12-05T00:00:00Z", created_at: "2026-12-05T00:00:00Z" };
  assert.equal(lineEligibility({ format: "pdf" }, o, "changed_mind", 1, P, now), "PDF_NOT_REFUNDABLE");
  assert.equal(lineEligibility({ format: "pdf" }, o, "corrupted_file", 0, P, now), "EVIDENCE_REQUIRED");
  assert.equal(lineEligibility({ format: "pdf" }, o, "corrupted_file", 1, P, now), null);
  assert.equal(lineEligibility({ format: "hard" }, { ...o, status: "shipped" }, "changed_mind", 0, P, now), "NOT_DELIVERED");
  assert.equal(lineEligibility({ format: "hard" }, o, "changed_mind", 0, P, now), null);
  assert.equal(lineEligibility({ format: "hard" }, o, "changed_mind", 0, P, Date.parse("2026-12-20T00:00:00Z")), "WINDOW_CLOSED");
  assert.equal(lineEligibility({ format: "hard", refund_status: "requested" }, o, "changed_mind", 0, P, now), "ALREADY_REQUESTED");
});

describe("refund with a format-specific coupon (regression)", () => {
  // Othello hard copy Rs 2,040 + HTML5 Notes PDF Rs 1,020, PDF-only coupon 20 % = Rs 204, delivery Rs 250, total Rs 3,106
  const items = [
    { book_id: "othello", format: "hard" as const, quantity: 1, line_total: 2040 },
    { book_id: "html5", format: "pdf" as const, quantity: 1, line_total: 1020 },
  ];
  const base = { subtotal: 3060, delivery_fee: 250, grand_total: 3106, coupon_discount: 204 };
  it("uses the saved per-line coupon share: hard copy return refunds Rs 1,530", () => {
    const o = { ...base, order_items: [{ ...items[0], coupon_share: 0 }, { ...items[1], coupon_share: 204 }] };
    const q = quoteRefund(o, ["othello_hard"], null);
    assert.equal(q.paid_paisa, 204000);
    assert.equal(q.refund_paisa, 153000);
  });
  it("old orders without saved shares: re-allocates only over the coupon's format", () => {
    const q = quoteRefund({ ...base, order_items: items }, ["othello_hard"], null, false, "pdf");
    assert.equal(q.refund_paisa, 153000);
    const pdf = quoteRefund({ ...base, order_items: items }, ["html5_pdf"], null, false, "pdf");
    assert.equal(pdf.paid_paisa, 81600);
  });
  it("allocateCoupon gives exact paisa to eligible lines only", () => {
    assert.deepEqual(allocateCoupon([{ format: "hard", total: 204000 }, { format: "pdf", total: 102000 }], "pdf", 20400), [0, 20400]);
    const a = allocateCoupon([{ format: "hard", total: 100 }, { format: "hard", total: 100 }, { format: "hard", total: 100 }], "all", 100);
    assert.equal(a.reduce((x, y) => x + y, 0), 100);
  });
  it("computeTotals saves the coupon allocation per line", () => {
    const t = computeTotals(
      [{ bookId: "othello", title: "", cover: null, format: "hard", quantity: 1, unit: 204000, original: 204000, discountPercent: 0 },
       { bookId: "html5", title: "", cover: null, format: "pdf", quantity: 1, unit: 102000, original: 102000, discountPercent: 0 }],
      { deliveryFee: 25000, freeThreshold: 1e12, coupon: { code: "PDF20", discount_type: "percent", value: 20, min_order: 0, max_discount: null, applies_to: "pdf", is_active: true } as any });
    assert.equal(t.grand_total, 310600);
    assert.deepEqual(t.coupon_shares, [0, 20400]);
  });
});
