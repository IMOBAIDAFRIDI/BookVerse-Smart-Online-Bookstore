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
