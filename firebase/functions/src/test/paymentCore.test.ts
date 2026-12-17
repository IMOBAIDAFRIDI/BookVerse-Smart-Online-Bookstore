import { test } from "node:test";
import assert from "node:assert/strict";
import {
  canTransition, hmacHex, jazzCashSecureHash, maskMobile, matchesPayment, normalizePkMobile, parseSandboxCardToken, paymentReference, rateLimit, refundPlan, verifyWebhook,
} from "../lib/paymentCore";

const SECRET = "test-secret";
const ev = (o: Record<string, unknown> = {}) => JSON.stringify({ event_id: "evt_1", merchant_id: "BOOKVERSE-SANDBOX", reference: "BVP-20261215-ABCD1234", gateway_txn_id: "SBX-1", amount_paisa: 300000, currency: "PKR", status: "PAID", timestamp: "2026-12-15T00:00:00Z", ...o });

test("webhook: valid signature accepted", () => {
  const raw = ev();
  const r = verifyWebhook(raw, hmacHex(SECRET, raw), SECRET, "BOOKVERSE-SANDBOX");
  assert.equal(r.ok, true);
});
test("webhook: invalid signature rejected", () => {
  const raw = ev();
  const r = verifyWebhook(raw, hmacHex("wrong", raw), SECRET, "BOOKVERSE-SANDBOX");
  assert.equal(r.ok, false); assert.equal((r as any).code, "BAD_SIGNATURE");
  assert.equal((verifyWebhook(raw, "", SECRET, "BOOKVERSE-SANDBOX") as any).code, "BAD_SIGNATURE");
});
test("webhook: tampered body fails signature", () => {
  const raw = ev(); const sig = hmacHex(SECRET, raw);
  assert.equal((verifyWebhook(raw.replace("300000", "100"), sig, SECRET, "BOOKVERSE-SANDBOX") as any).code, "BAD_SIGNATURE");
});
test("webhook: unknown merchant / bad amount rejected", () => {
  const a = ev({ merchant_id: "EVIL" }); assert.equal((verifyWebhook(a, hmacHex(SECRET, a), SECRET, "BOOKVERSE-SANDBOX") as any).code, "BAD_MERCHANT");
  const b = ev({ amount_paisa: -5 }); assert.equal((verifyWebhook(b, hmacHex(SECRET, b), SECRET, "BOOKVERSE-SANDBOX") as any).code, "BAD_AMOUNT");
});
test("incorrect payment amount / currency detected", () => {
  const p = { amount_paisa: 300000, currency: "PKR", reference: "R1" };
  assert.equal(matchesPayment({ amount_paisa: 299900, currency: "PKR", reference: "R1" }, p).code, "AMOUNT_MISMATCH");
  assert.equal(matchesPayment({ amount_paisa: 300000, currency: "USD", reference: "R1" }, p).code, "CURRENCY_MISMATCH");
  assert.equal(matchesPayment({ amount_paisa: 300000, currency: "PKR", reference: "R2" }, p).code, "REFERENCE_MISMATCH");
  assert.equal(matchesPayment({ amount_paisa: 300000, currency: "PKR", reference: "R1" }, p).ok, true);
});
test("Pakistani mobile numbers", () => {
  assert.equal(normalizePkMobile("03001234567"), "03001234567");
  assert.equal(normalizePkMobile("+92 300 1234567"), "03001234567");
  assert.equal(normalizePkMobile("923001234567"), "03001234567");
  assert.equal(normalizePkMobile("0300-123456"), null);
  assert.equal(normalizePkMobile("04235761234"), null);
  assert.equal(maskMobile("03001234567"), "0300 ***4567");
});
test("payment status machine", () => {
  assert.ok(canTransition("awaiting_customer_approval", "paid"));
  assert.ok(!canTransition("refunded", "paid"));
  assert.ok(!canTransition("paid", "pending"));
  assert.ok(canTransition("expired", "requires_reconciliation"));
  assert.ok(canTransition("paid", "partially_refunded"));
});
test("status check rate limiting", () => {
  assert.equal(rateLimit(null, 0, 1000).allowed, true);
  assert.equal(rateLimit(10_000, 1, 12_000).code, "TOO_SOON");
  assert.equal(rateLimit(10_000, 1, 19_000).allowed, true);
  assert.equal(rateLimit(null, 40, 1000).code, "RATE_LIMITED");
});
test("refund plan", () => {
  assert.deepEqual(refundPlan(300000, 0, 100000), { ok: true, code: "OK", amount: 100000, status: "partially_refunded" });
  assert.equal(refundPlan(300000, 100000, null).status, "refunded");
  assert.equal(refundPlan(300000, 100000, 250000).code, "INVALID_REFUND_AMOUNT");
  assert.equal(refundPlan(300000, 300000, null).code, "NOTHING_TO_REFUND");
});
test("unique payment references", () => {
  const a = paymentReference(), b = paymentReference();
  assert.match(a, /^BVP-\d{8}-[0-9A-F]{8}$/); assert.notEqual(a, b);
});
test("JazzCash secure hash: sorted pp_ fields, salt prefix, HMAC-SHA256 upper-case", () => {
  const f = { pp_Amount: "300000", pp_TxnRefNo: "T1", pp_MerchantID: "MC1", pp_Empty: "", pp_SecureHash: "x", other: "ignored" };
  const h = jazzCashSecureHash(f, "salt");
  assert.equal(h, hmacHex("salt", "salt&300000&MC1&T1").toUpperCase());
  assert.equal(h, jazzCashSecureHash({ ...f, pp_SecureHash: "different" }, "salt"));
});
test("sandbox card tokens only", () => {
  assert.equal(parseSandboxCardToken("sbx_tok_success_ab12cd34ef")?.scenario, "success");
  assert.equal(parseSandboxCardToken("4242424242424242"), null);
  assert.equal(parseSandboxCardToken("sbx_tok_hacked_ab12cd34ef"), null);
});
