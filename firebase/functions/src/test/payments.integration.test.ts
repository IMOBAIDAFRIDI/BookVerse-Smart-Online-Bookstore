// End-to-end payment tests against the Firestore emulator.
// Run: firebase emulators:exec --only firestore --project demo-bookverse "npm run test:integration"
import { before, beforeEach, describe, test } from "node:test";
import assert from "node:assert/strict";

process.env.PAYMENT_WEBHOOK_SECRET = "itest-secret";
process.env.JAZZCASH_PASSWORD = "unset";
process.env.JAZZCASH_INTEGRITY_SALT = "unset";
process.env.GCLOUD_PROJECT = process.env.GCLOUD_PROJECT ?? "demo-bookverse";
const skip = !process.env.FIRESTORE_EMULATOR_HOST;

/* eslint-disable @typescript-eslint/no-explicit-any */
let db: any, P: any, C: any, L: any, hmacHex: any;
const call = (fn: any, uid: string, data: any) => fn.run({ data, auth: { uid, token: { email: `${uid}@test.pk` } }, rawRequest: {} as any, acceptsStreaming: false });
async function reject(p: Promise<unknown>, code: string) {
  await assert.rejects(p, (e: any) => String(e.message).startsWith(code));
}

describe("payments (emulator)", { skip }, () => {
  before(async () => {
    ({ db } = await import("../lib/core"));
    P = await import("../payments");
    C = await import("../commerce");
    L = await import("../library");
    ({ hmacHex } = await import("../lib/paymentCore"));
  });

  beforeEach(async () => {
    for (const col of ["orders", "payments", "paymentAttempts", "paymentWebhooks", "paymentTransactions", "paymentStatusHistory", "paymentEvents",
      "sandboxGateway", "digitalPurchases", "emailLogs", "refunds", "paymentAuditLogs", "counters", "couponUsage"]) {
      const s = await db.collection(col).get(); await Promise.all(s.docs.map((d: any) => d.ref.delete()));
    }
    const book = { title: "Clean Code", hard_selling_price: 3000, hard_original_price: 15000, pdf_selling_price: 1500, pdf_original_price: 7500,
      discount_percent: 80, price_status: "demo", stock: 10, hard_available: true, pdf_available: true, is_archived: false, pdf_path: "book-pdfs/b1.pdf", pdf_rights: "open_license" };
    await db.doc("books/b1").set(book);
    await db.doc("books/b2").set({ ...book, title: "Second Book" });
    for (const u of ["u1", "u2"]) {
      await db.doc(`users/${u}`).set({ email: `${u}@test.pk`, full_name: u.toUpperCase(), roles: ["customer"] });
      for (const c of (await db.collection(`users/${u}/cart`).get()).docs) await c.ref.delete();
      for (const c of (await db.collection(`users/${u}/library`).get()).docs) await c.ref.delete();
    }
    await db.doc("users/admin").set({ email: "admin@test.pk", roles: ["customer", "admin"] });
    await db.doc("users/u1/addresses/a1").set({ recipient: "U1", line1: "Street 1", city: "Karachi", phone: "03001234567", is_default: true });
  });

  async function order(uid: string, method: string, items: [string, "hard" | "pdf"][] = [["b1", "pdf"]]) {
    for (const [b, f] of items) await db.doc(`users/${uid}/cart/${b}_${f}`).set({ book_id: b, format: f, quantity: 1 });
    return call(C.placeOrder, uid, { payment_method: method, address_id: items.some((i) => i[1] === "hard") ? "a1" : null, idempotency_key: `k-${Math.random()}` });
  }
  const pay = async (id: string) => (await db.doc(`payments/${id}`).get()).data();

  test("PDF price is exactly 50 % and COD is refused for PDFs", async () => {
    const o = await order("u1", "sandbox");
    assert.equal(o.grand_total, 1500);
    await reject(order("u2", "cod"), "failed-precondition".length ? "COD_NOT_ALLOWED" : "");
  });

  test("successful sandbox card payment unlocks the PDF and queues the confirmation email", async () => {
    const o = await order("u1", "credit_card");
    const r = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "credit_card", card: { token: "sbx_tok_success_abcd1234ef", brand: "visa", last4: "4242" } });
    assert.equal(r.status, "paid");
    const p = await pay(o.payment_id);
    assert.equal(p.card_last4, "4242"); assert.equal(p.card_brand, "visa");
    assert.ok(!JSON.stringify(p).includes("4242424242424242"), "full card number never stored");
    assert.ok((await db.doc("digitalPurchases/u1_b1").get()).exists, "PDF unlocked automatically");
    assert.ok((await db.doc("users/u1/library/b1").get()).exists, "added to My Library");
    assert.equal((await db.doc(`orders/${o.order_id}`).get()).data().payment_status, "paid");
    assert.ok((await db.doc(`emailLogs/payment_confirmation_${o.payment_id}`).get()).exists, "payment confirmation email queued");
  });

  test("declined card payment fails without unlocking", async () => {
    const o = await order("u1", "debit_card");
    const r = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "debit_card", card: { token: "sbx_tok_declined_abcd1234ef", brand: "mastercard", last4: "0002" } });
    assert.equal(r.status, "failed");
    assert.equal((await db.doc("digitalPurchases/u1_b1").get()).exists, false);
    assert.ok((await db.doc(`emailLogs/payment_failed_${r.reference}`).get()).exists);
  });

  test("raw card numbers are refused", async () => {
    const o = await order("u1", "credit_card");
    await reject(call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "credit_card", card: { token: "4242424242424242", brand: "visa", last4: "4242" } }), "INVALID_CARD_TOKEN");
  });

  for (const method of ["jazzcash", "easypaisa"]) {
    test(`${method}: customer approval in the wallet → webhook → verified → paid`, async () => {
      const o = await order("u1", method);
      await reject(call(P.initiatePayment, "u1", { payment_id: o.payment_id, method, mobile: "12345" }), "INVALID_MOBILE");
      const r = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method, mobile: "+92 300 1234567" });
      assert.equal(r.status, "awaiting_customer_approval");
      assert.equal(r.mobile_masked, "0300 ***4567");
      assert.ok(!JSON.stringify(await pay(o.payment_id)).includes("03001234567"), "full mobile not stored");
      await call(P.sandboxGatewayAction, "u1", { payment_id: o.payment_id, action: "approve" });
      assert.equal((await pay(o.payment_id)).status, "paid");
      assert.ok((await db.doc("digitalPurchases/u1_b1").get()).exists);
    });
  }

  test("pending payment stays pending on status check", async () => {
    const o = await order("u1", "jazzcash");
    await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    const r = await call(P.checkPaymentStatus, "u1", { payment_id: o.payment_id });
    assert.equal(r.status, "awaiting_customer_approval");
  });

  test("Check Payment Status confirms a payment whose webhook was lost (no second charge)", async () => {
    const o = await order("u1", "easypaisa");
    const r1 = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "easypaisa", mobile: "03451234567" });
    const again = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "easypaisa", mobile: "03451234567" });
    assert.equal(again.reference, r1.reference, "open attempt reused – no new charge request");
    await call(P.sandboxGatewayAction, "u1", { payment_id: o.payment_id, action: "approve_without_webhook" });
    assert.equal((await pay(o.payment_id)).status, "awaiting_customer_approval");
    const r = await call(P.checkPaymentStatus, "u1", { payment_id: o.payment_id });
    assert.equal(r.status, "paid");
    assert.equal((await db.collection("paymentAttempts").where("payment_id", "==", o.payment_id).get()).size, 1);
    const r2 = await call(P.checkPaymentStatus, "u1", { payment_id: o.payment_id });
    assert.equal(r2.status, "paid");
  });

  test("status checks are rate-limited", async () => {
    const o = await order("u1", "jazzcash");
    await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    await call(P.checkPaymentStatus, "u1", { payment_id: o.payment_id });
    const r = await call(P.checkPaymentStatus, "u1", { payment_id: o.payment_id });
    assert.ok(r.retry_after_ms > 0, "second immediate check is throttled");
  });

  test("payment timeout → expired, then retry creates a new attempt", async () => {
    const o = await order("u1", "jazzcash");
    await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    await call(P.sandboxGatewayAction, "u1", { payment_id: o.payment_id, action: "expire" });
    await db.doc(`payments/${o.payment_id}`).update({ expires_at: new Date(Date.now() - 1000).toISOString() });
    const r = await call(P.checkPaymentStatus, "u1", { payment_id: o.payment_id });
    assert.equal(r.status, "expired");
    const retry = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    assert.equal(retry.status, "awaiting_customer_approval");
    assert.equal((await pay(o.payment_id)).attempt_count, 2);
  });

  test("duplicate webhooks are processed once and fulfil once", async () => {
    const o = await order("u1", "jazzcash");
    const r = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    await db.doc(`sandboxGateway/${r.reference}`).update({ state: "PAID" });
    const g = (await db.doc(`sandboxGateway/${r.reference}`).get()).data();
    const body = JSON.stringify({ event_id: "evt_dup", merchant_id: "BOOKVERSE-SANDBOX", reference: r.reference, gateway_txn_id: g.gateway_txn_id, amount_paisa: 150000, currency: "PKR", status: "PAID", timestamp: new Date().toISOString() });
    const sig = hmacHex("itest-secret", body);
    const a = await P.processWebhook(body, sig, "test");
    const b = await P.processWebhook(body, sig, "test");
    assert.equal(a.body.status, "paid"); assert.equal(b.body.duplicate, true);
    const body2 = body.replace("evt_dup", "evt_dup2");
    const c = await P.processWebhook(body2, hmacHex("itest-secret", body2), "test");
    assert.equal(c.code, 200);
    assert.equal((await db.collection("paymentTransactions").where("payment_id", "==", o.payment_id).get()).size, 1, "captured once");
    assert.equal((await db.collection("emailLogs").where("template_key", "==", "payment_confirmation").get()).size, 1, "one confirmation email");
  });

  test("invalid webhook signature is rejected and changes nothing", async () => {
    const o = await order("u1", "jazzcash");
    const r = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    const body = JSON.stringify({ event_id: "evt_bad", merchant_id: "BOOKVERSE-SANDBOX", reference: r.reference, gateway_txn_id: "X", amount_paisa: 150000, currency: "PKR", status: "PAID", timestamp: "" });
    const res = await P.processWebhook(body, hmacHex("attacker", body), "test");
    assert.equal(res.code, 401);
    assert.equal((await pay(o.payment_id)).status, "awaiting_customer_approval");
  });

  test("incorrect payment amount → requires reconciliation, never paid", async () => {
    const o = await order("u1", "jazzcash");
    const r = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    const body = JSON.stringify({ event_id: "evt_amt", merchant_id: "BOOKVERSE-SANDBOX", reference: r.reference, gateway_txn_id: "X", amount_paisa: 100, currency: "PKR", status: "PAID", timestamp: "" });
    await P.processWebhook(body, hmacHex("itest-secret", body), "test");
    assert.equal((await pay(o.payment_id)).status, "requires_reconciliation");
    assert.equal((await db.doc("digitalPurchases/u1_b1").get()).exists, false);
  });

  test("a forged PAID webhook is not trusted if the gateway inquiry disagrees", async () => {
    const o = await order("u1", "jazzcash");
    const r = await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    const body = JSON.stringify({ event_id: "evt_forge", merchant_id: "BOOKVERSE-SANDBOX", reference: r.reference, gateway_txn_id: "X", amount_paisa: 150000, currency: "PKR", status: "PAID", timestamp: "" });
    await P.processWebhook(body, hmacHex("itest-secret", body), "test"); // gateway ledger still PENDING
    assert.notEqual((await pay(o.payment_id)).status, "paid");
  });

  test("unauthorized PDF access is denied; buyer gets a time-limited link", async () => {
    const o = await order("u1", "sandbox");
    await reject(call(L.pdfAccess, "u1", { book_id: "b1" }), "PDF_ACCESS_DENIED");
    await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "sandbox" });
    await call(P.sandboxGatewayAction, "u1", { payment_id: o.payment_id, action: "approve" });
    const ok = await call(L.pdfAccess, "u1", { book_id: "b1" });
    assert.equal(ok.expires_in, 300);
    await reject(call(L.pdfAccess, "u2", { book_id: "b1" }), "PDF_ACCESS_DENIED");
  });

  test("refunds: partial then full; full refund revokes the PDF; customers cannot refund", async () => {
    const o = await order("u1", "credit_card", [["b1", "pdf"], ["b2", "hard"]]);
    await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "credit_card", card: { token: "sbx_tok_success_abcd1234ef", brand: "visa", last4: "4242" } });
    await reject(call(P.adminRefundPayment, "u1", { payment_id: o.payment_id, amount: 100, reason: "test" }), "permission-denied".length ? "FORBIDDEN" : "");
    const a = await call(P.adminRefundPayment, "admin", { payment_id: o.payment_id, amount: 500, reason: "Damaged copy" });
    assert.equal(a.status, "partially_refunded");
    await reject(call(P.adminRefundPayment, "admin", { payment_id: o.payment_id, amount: 999999, reason: "too much" }), "INVALID_REFUND_AMOUNT");
    const b = await call(P.adminRefundPayment, "admin", { payment_id: o.payment_id, reason: "Customer request" });
    assert.equal(b.status, "refunded");
    assert.ok((await db.doc("digitalPurchases/u1_b1").get()).data().revoked_at, "PDF access revoked");
    assert.equal((await db.collection("refunds").where("payment_id", "==", o.payment_id).get()).size, 2);
  });

  test("admin cannot mark an unpaid online payment as paid (re-check uses the gateway)", async () => {
    const o = await order("u1", "jazzcash");
    await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    const r = await call(P.adminRecheckPayment, "admin", { payment_id: o.payment_id });
    assert.notEqual(r.status, "paid");
  });

  test("cancel payment; mixed cart charges delivery only for hard copy", async () => {
    const o = await order("u1", "jazzcash", [["b1", "pdf"], ["b2", "hard"]]);
    assert.equal(o.grand_total, 1500 + 3000 + 250);
    await call(P.initiatePayment, "u1", { payment_id: o.payment_id, method: "jazzcash", mobile: "03001234567" });
    const c = await call(P.cancelPayment, "u1", { payment_id: o.payment_id });
    assert.equal(c.status, "cancelled");
  });
});
