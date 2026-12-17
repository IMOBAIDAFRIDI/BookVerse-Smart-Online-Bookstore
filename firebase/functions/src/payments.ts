// Payment gateway integration: attempts, wallet approval, card tokens, signed webhooks, status inquiry,
// expiry/reconciliation and refunds. Every payment is confirmed with the gateway's status inquiry before an
// order is fulfilled; nothing is ever marked paid from a client message, screenshot or admin click.
import { defineSecret } from "firebase-functions/params";
import { onCall, onRequest, CallableRequest } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { db, fail, FieldValue, isAdminUid, notify, nowIso, REGION, requireAdmin, uid } from "./lib/core";
import { queueEmail } from "./lib/email";
import {
  CARD_METHODS, isFinalPaid, isOpenAttempt, isRetryable, maskMobile, matchesPayment, METHOD_LABELS, normalizeMethod,
  normalizePkMobile, ONLINE_METHODS, parseSandboxCardToken, paymentReference, rateLimit, refundPlan, verifyWebhook, WALLET_METHODS,
} from "./lib/paymentCore";
import { Gateway, gatewayFor, gatewaySettings, InquiryResult, SANDBOX_MERCHANT_ID, SandboxGateway } from "./lib/gateways";
import { emailPayload, awardPoints, PAYMENT_WEBHOOK_SECRET } from "./commerce";
import { toPaisa } from "./lib/pricing";

export const JAZZCASH_PASSWORD = defineSecret("JAZZCASH_PASSWORD");
export const JAZZCASH_INTEGRITY_SALT = defineSecret("JAZZCASH_INTEGRITY_SALT");
const SECRETS = [PAYMENT_WEBHOOK_SECRET, JAZZCASH_PASSWORD, JAZZCASH_INTEGRITY_SALT];
const opts = { region: REGION, secrets: SECRETS };

const ATTEMPT_TTL_MIN: Record<string, number> = { jazzcash: 10, easypaisa: 10, other_wallet: 10, bank_transfer: 30, sandbox: 10, credit_card: 10, debit_card: 10 };
const MAX_ATTEMPTS = 5;
const RESERVATION_MIN = 30;

async function gatewayForMethod(method: string): Promise<{ gw: Gateway; mode: "sandbox" | "production" }> {
  const s = await gatewaySettings();
  const sec = (x: { value(): string }) => { try { const v = x.value(); return v && v !== "unset" ? v : undefined; } catch { return undefined; } };
  return { gw: gatewayFor(method, s.mode, s.production, { jazzcashPassword: sec(JAZZCASH_PASSWORD), jazzcashSalt: sec(JAZZCASH_INTEGRITY_SALT) }), mode: s.mode };
}

async function loadOwned(req: CallableRequest, paymentId: string, allowAdmin = false) {
  const u = uid(req);
  const ref = db.doc(`payments/${paymentId}`);
  const p = await ref.get();
  if (!p.exists) throw fail("PAYMENT_NOT_FOUND", "Payment not found", "not-found");
  if (p.data()!.user_id !== u && !(allowAdmin && (await isAdminUid(u)))) throw fail("PAYMENT_NOT_FOUND", "Payment not found", "not-found");
  return { u, ref, p: p.data()! };
}

function historyDoc(paymentId: string, userId: string, from: string, to: string, note: string, source: string) {
  return { payment_id: paymentId, user_id: userId, from, to, note, source, at: nowIso() };
}
async function paymentAudit(actor: string | null, action: string, paymentId: string, details: unknown) {
  await db.collection("paymentAuditLogs").add({ actor_id: actor, action, payment_id: paymentId, details: details ?? null, at: nowIso() });
}
async function paymentEvent(paymentId: string, reference: string | null, type: string, source: string, data: unknown) {
  await db.collection("paymentEvents").add({ payment_id: paymentId, reference, type, source, data: data ?? null, at: nowIso() });
}

// ------------------------------------------------------------------ initiate
export const initiatePayment = onCall(opts, async (req) => {
  const { payment_id, mobile, card } = req.data ?? {};
  const { u, ref, p } = await loadOwned(req, payment_id);
  const method = normalizeMethod(String(req.data?.method ?? p.method));
  const cfg = await gatewaySettings();
  if (!(ONLINE_METHODS as readonly string[]).includes(method)) throw fail("INVALID_METHOD", "Choose an online payment method", "invalid-argument");
  if (!cfg.enabled[method]) throw fail("METHOD_DISABLED", `${METHOD_LABELS[method]} is currently unavailable`);
  if (method === "sandbox" && cfg.mode === "production") throw fail("SANDBOX_DISABLED", "Sandbox payments are disabled in production mode", "permission-denied");
  if (isFinalPaid(p.status)) throw fail("ALREADY_PAID", "This order is already paid");
  const order = (await db.doc(`orders/${p.order_id}`).get()).data();
  if (!order || order.status === "cancelled" || order.cancelled_at) throw fail("ORDER_CLOSED", "This order was cancelled. Please place a new order.");

  // Idempotency: an attempt that is still open is returned as-is (no second charge request).
  if (p.current_reference && isOpenAttempt(p.status) && Date.parse(p.expires_at ?? 0) > Date.now()) {
    return { payment_id, reference: p.current_reference, status: p.status, expires_at: p.expires_at, amount: p.amount, mobile_masked: p.mobile_masked ?? null, environment: p.environment, message: p.last_message ?? "", existing: true };
  }
  if (p.current_reference && !isRetryable(p.status)) throw fail("PAYMENT_IN_PROGRESS", `Payment is ${p.status}`);
  if ((p.attempt_count ?? 0) >= MAX_ATTEMPTS) throw fail("TOO_MANY_ATTEMPTS", "Too many payment attempts for this order. Please contact support.");

  let canonicalMobile: string | null = null;
  let cardInfo: { brand: string; last4: string; scenario: string | null } | null = null;
  if (WALLET_METHODS.includes(method)) {
    canonicalMobile = normalizePkMobile(mobile);
    if (!canonicalMobile) throw fail("INVALID_MOBILE", "Enter a valid Pakistani mobile number, e.g. 03XX XXXXXXX", "invalid-argument");
  }
  if (CARD_METHODS.includes(method)) {
    const brand = String(card?.brand ?? ""); const last4 = String(card?.last4 ?? "");
    if (!/^\d{4}$/.test(last4) || !["visa", "mastercard", "unionpay", "amex"].includes(brand)) throw fail("INVALID_CARD", "Card details are incomplete", "invalid-argument");
    const parsed = cfg.mode === "sandbox" ? parseSandboxCardToken(card?.token) : null;
    if (cfg.mode === "sandbox" && !parsed) throw fail("INVALID_CARD_TOKEN", "Use an official sandbox test card in demonstration mode", "invalid-argument");
    cardInfo = { brand, last4, scenario: parsed?.scenario ?? null };
  }

  const amountPaisa = toPaisa(p.amount);
  const reference = paymentReference();
  const expiresAt = new Date(Date.now() + (ATTEMPT_TTL_MIN[method] ?? 10) * 60e3).toISOString();
  const { gw, mode } = await gatewayForMethod(method);
  const result = await gw.initiate({ payment_id, reference, method, amount_paisa: amountPaisa, currency: "PKR", mobile: canonicalMobile,
    card_token: card?.token ?? null, card_scenario: cardInfo?.scenario ?? null, expires_at: expiresAt });

  const now = nowIso();
  const attemptNo = (p.attempt_count ?? 0) + 1;
  const newStatus = result.status;
  const masked = canonicalMobile ? maskMobile(canonicalMobile) : null;
  const batch = db.batch();
  batch.set(db.doc(`paymentAttempts/${reference}`), {
    payment_id, order_id: p.order_id, user_id: u, attempt_no: attemptNo, reference, method, amount_paisa: amountPaisa, currency: "PKR",
    status: newStatus, gateway: gw.name, environment: mode, gateway_txn_id: result.gateway_txn_id, mobile_masked: masked,
    card_brand: cardInfo?.brand ?? null, card_last4: cardInfo?.last4 ?? null, message: result.message, created_at: now, updated_at: now, expires_at: expiresAt,
  });
  batch.update(ref, {
    method, current_reference: reference, status: newStatus, expires_at: expiresAt, attempt_count: attemptNo, environment: mode, currency: "PKR",
    amount_paisa: amountPaisa, customer_id: u, gateway: gw.name, gateway_txn_id: result.gateway_txn_id, mobile_masked: masked,
    card_brand: cardInfo?.brand ?? null, card_last4: cardInfo?.last4 ?? null, last_message: result.message, check_count: 0, last_checked_at: null, updated_at: now,
  });
  batch.create(db.collection("paymentStatusHistory").doc(), historyDoc(payment_id, u, p.status, newStatus, `Attempt ${attemptNo} via ${METHOD_LABELS[method]} (${mode})`, "customer"));
  const reservation = new Date(Math.max(Date.parse(order.reservation_expires_at ?? 0), Date.parse(expiresAt) + 5 * 60e3)).toISOString();
  batch.update(db.doc(`orders/${p.order_id}`), { payment_method: method, payment_status: newStatus, reservation_expires_at: reservation, updated_at: now,
    payments: (order.payments as any[]).map((x) => (x.id === payment_id ? { ...x, status: newStatus, method } : x)) });
  await batch.commit();
  await paymentEvent(payment_id, reference, "payment.initiated", "customer", { method, environment: mode, status: newStatus });

  // Sandbox cards are decided instantly: the simulated gateway now sends its signed notification.
  if (mode === "sandbox" && cardInfo && newStatus === "processing") await sandboxNotify(reference);
  const fresh = (await ref.get()).data()!;
  return { payment_id, reference, status: fresh.status, expires_at: expiresAt, amount: p.amount, mobile_masked: masked, environment: mode, message: fresh.last_message ?? result.message };
});

// ------------------------------------------------------------------ sandbox simulator (clearly test-only)
async function sandboxNotify(reference: string) {
  const g = (await db.doc(`sandboxGateway/${reference}`).get()).data();
  if (!g) return;
  const { body, signature } = SandboxGateway.signedEvent(PAYMENT_WEBHOOK_SECRET.value(), {
    reference, gateway_txn_id: g.gateway_txn_id, amount_paisa: g.amount_paisa, currency: g.currency, status: g.state, reason: g.reason ?? null,
  });
  await processWebhook(body, signature, "sandbox_gateway");
}

export const sandboxGatewayAction = onCall(opts, async (req) => {
  const { payment_id, action, otp } = req.data ?? {};
  const { u, p } = await loadOwned(req, payment_id);
  const cfg = await gatewaySettings();
  if (cfg.mode !== "sandbox") throw fail("SANDBOX_DISABLED", "The payment simulator is only available in sandbox mode", "permission-denied");
  const reference = p.current_reference;
  if (!reference) throw fail("NO_ATTEMPT", "Start the payment first");
  const gref = db.doc(`sandboxGateway/${reference}`);
  const g = (await gref.get()).data();
  if (!g) throw fail("NO_ATTEMPT", "Unknown sandbox transaction");
  if (g.state !== "PENDING") return { state: g.state, note: "Already decided at the gateway" };
  if (!["approve", "approve_without_webhook", "decline", "expire"].includes(action)) throw fail("BAD_ACTION", "Unknown simulator action", "invalid-argument");
  if (g.needs_3ds && action.startsWith("approve") && otp !== "123456") throw fail("OTP_INVALID", "Sandbox 3-D Secure OTP is 123456", "invalid-argument");
  const state = action === "decline" ? "FAILED" : action === "expire" ? "EXPIRED" : "PAID";
  await gref.update({ state, reason: action === "decline" ? "Customer declined in wallet app (sandbox)" : null, decided_at: nowIso(), decided_by: "sandbox_simulator" });
  if (action === "expire") await gref.update({ expires_at: nowIso() });
  await paymentEvent(payment_id, reference, `sandbox.${action}`, "sandbox_simulator", { by: u });
  if (action === "approve" || action === "decline") await sandboxNotify(reference); // webhook delivered
  // approve_without_webhook: the gateway has the money but the notification is "lost" – use Check Payment Status.
  return { state };
});

// ------------------------------------------------------------------ webhook / IPN
export async function processWebhook(raw: string, signature: string, source: string): Promise<{ code: number; body: any }> {
  const check = verifyWebhook(raw, signature, PAYMENT_WEBHOOK_SECRET.value(), SANDBOX_MERCHANT_ID);
  const receivedAt = nowIso();
  if (!check.ok) {
    await db.collection("paymentWebhooks").add({ source, signature_valid: check.code !== "BAD_SIGNATURE", result: check.code, raw: raw.slice(0, 2000), received_at: receivedAt });
    return { code: check.code === "BAD_SIGNATURE" ? 401 : 400, body: { error: check.code } };
  }
  const e = check.event;
  // Duplicate protection: each gateway event id is processed once.
  try {
    await db.doc(`paymentWebhooks/${e.event_id}`).create({ source, signature_valid: true, reference: e.reference, status: e.status, amount_paisa: e.amount_paisa, received_at: receivedAt, result: "processing" });
  } catch {
    return { code: 200, body: { received: true, duplicate: true } };
  }
  const attempt = (await db.doc(`paymentAttempts/${e.reference}`).get()).data();
  if (!attempt) {
    await db.doc(`paymentWebhooks/${e.event_id}`).update({ result: "UNMATCHED" });
    return { code: 200, body: { received: true, result: "unmatched" } };
  }
  const m = matchesPayment(e, { amount_paisa: attempt.amount_paisa, currency: attempt.currency, reference: attempt.reference });
  if (!m.ok) {
    await markReconciliation(attempt.payment_id, e.reference, `${m.code}: gateway reported ${e.amount_paisa / 100} ${e.currency}`, "webhook");
    await db.doc(`paymentWebhooks/${e.event_id}`).update({ result: m.code });
    return { code: 200, body: { received: true, result: m.code } };
  }
  // Never trust the notification alone: confirm with the gateway's status inquiry API.
  const { gw } = await gatewayForMethod(attempt.method);
  const inq = await gw.inquire(e.reference);
  const r = await applyInquiry(attempt.payment_id, e.reference, inq, "webhook");
  await db.doc(`paymentWebhooks/${e.event_id}`).update({ result: r.status });
  return { code: 200, body: { received: true, status: r.status } };
}

export const paymentGatewayWebhook = onRequest({ region: REGION, secrets: SECRETS }, async (req, res) => {
  if (req.method !== "POST") { res.status(405).send("POST only"); return; }
  const raw = (req as any).rawBody?.toString("utf8") ?? JSON.stringify(req.body);
  const r = await processWebhook(raw, String(req.headers["x-bookverse-signature"] ?? ""), "http");
  res.status(r.code).json(r.body);
});

// ------------------------------------------------------------------ verification core
async function markReconciliation(paymentId: string, reference: string, note: string, source: string) {
  const ref = db.doc(`payments/${paymentId}`);
  const p = (await ref.get()).data();
  if (!p) return;
  await ref.update({ status: "requires_reconciliation", reconciliation_note: note, updated_at: nowIso() });
  await db.doc(`paymentAttempts/${reference}`).set({ status: "requires_reconciliation", updated_at: nowIso() }, { merge: true });
  await db.collection("paymentStatusHistory").add(historyDoc(paymentId, p.user_id, p.status, "requires_reconciliation", note, source));
  await paymentAudit(null, "reconciliation_required", paymentId, { reference, note });
  const admins = await db.collection("users").where("roles", "array-contains-any", ["admin", "super_admin"]).get();
  await Promise.all(admins.docs.map((a) => notify(a.id, "admin", "Payment needs reconciliation", `${reference}: ${note}`, "/admin/payments")));
}

/** Applies a gateway inquiry result. Atomic + idempotent: a payment is fulfilled at most once. */
export async function applyInquiry(paymentId: string, reference: string, inq: InquiryResult, source: string): Promise<{ status: string; fulfilled: boolean }> {
  const payRef = db.doc(`payments/${paymentId}`);
  const attRef = db.doc(`paymentAttempts/${reference}`);
  const r = await db.runTransaction(async (tx) => {
    const p = (await tx.get(payRef)).data();
    const a = (await tx.get(attRef)).data();
    if (!p || !a) return { status: "not_found", fulfilled: false } as any;
    const orderRef = db.doc(`orders/${p.order_id}`);
    const o = (await tx.get(orderRef)).data()!;
    const now = nowIso();
    const hist = (to: string, note: string) => tx.create(db.collection("paymentStatusHistory").doc(), historyDoc(paymentId, p.user_id, p.status, to, note, source));
    const setOrderPayments = (status: string) => (o.payments as any[]).map((x) => (x.id === paymentId ? { ...x, status } : x));

    if (inq.status === "PAID") {
      if (inq.amount_paisa !== a.amount_paisa || inq.currency !== "PKR") {
        tx.update(payRef, { status: "requires_reconciliation", reconciliation_note: `Inquiry amount ${inq.amount_paisa} ≠ expected ${a.amount_paisa}`, updated_at: now });
        hist("requires_reconciliation", "Amount mismatch on status inquiry");
        return { status: "requires_reconciliation", fulfilled: false, reconcile: "AMOUNT_MISMATCH" };
      }
      const txnRef = db.doc(`paymentTransactions/${inq.gateway_txn_id ?? reference}`);
      const txn = await tx.get(txnRef);
      if (txn.exists) return { status: p.status, fulfilled: false }; // duplicate notification – already captured
      tx.set(txnRef, { payment_id: paymentId, order_id: p.order_id, user_id: p.user_id, reference, gateway_txn_id: inq.gateway_txn_id, method: a.method,
        amount_paisa: a.amount_paisa, currency: "PKR", environment: a.environment, card_brand: a.card_brand ?? null, card_last4: a.card_last4 ?? null, captured_at: now });
      tx.update(attRef, { status: "paid", gateway_txn_id: inq.gateway_txn_id, updated_at: now });
      // A second attempt paid, or money arrived after the order was closed → never fulfil silently.
      if (isFinalPaid(p.status) || o.status === "cancelled" || o.cancelled_at || p.current_reference !== reference) {
        tx.update(payRef, { status: isFinalPaid(p.status) ? p.status : "requires_reconciliation", reconciliation_note: "Payment received for a closed order or duplicate attempt – refund required", updated_at: now });
        hist("requires_reconciliation", "Late or duplicate payment captured");
        return { status: "requires_reconciliation", fulfilled: false, reconcile: "LATE_OR_DUPLICATE" };
      }
      tx.update(payRef, { status: "paid", gateway_txn_id: inq.gateway_txn_id, paid_at: now, verified_at: now, provider_ref: inq.gateway_txn_id, refunded_paisa: 0, last_message: "Payment received successfully!", updated_at: now });
      hist("paid", `Verified with gateway status inquiry (${source})`);
      const items = (o.order_items as any[]).map((i) => (i.format === "pdf" ? { ...i, digital_status: "in_library" } : i));
      for (const i of items.filter((x) => x.format === "pdf")) {
        tx.set(db.doc(`digitalPurchases/${o.user_id}_${i.book_id}`), { user_id: o.user_id, book_id: i.book_id, order_id: orderRef.id, order_item_id: i.id, granted_at: now, revoked_at: null, title: i.title_snapshot });
        tx.set(db.doc(`users/${o.user_id}/library/${i.book_id}`), { book_id: i.book_id, added_at: now, last_opened_at: null, is_hidden: false });
      }
      const statusHist = [...o.order_status_history, { status: "payment_verified", note: `Payment verified – ${METHOD_LABELS[a.method] ?? a.method} (${reference})`, created_at: now }];
      if (o.has_physical) statusHist.push({ status: "confirmed", note: "Order confirmed – preparing for delivery", created_at: now });
      tx.update(orderRef, { payment_status: "paid", status: o.has_physical ? "confirmed" : o.status, reservation_status: "finalized", order_items: items,
        order_status_history: statusHist, payments: setOrderPayments("paid"), updated_at: now });
      return { status: "paid", fulfilled: true, order: { ...o, order_items: items }, pdfs: items.filter((x) => x.format === "pdf").length, user_id: o.user_id, order_id: orderRef.id };
    }
    if (!isOpenAttempt(p.status) || p.current_reference !== reference) return { status: p.status, fulfilled: false };
    if (inq.status === "FAILED" || inq.status === "NOT_FOUND") {
      const note = inq.reason ?? (inq.status === "NOT_FOUND" ? "Gateway has no record of this transaction" : "Payment failed");
      tx.update(payRef, { status: "failed", failure_reason: note, last_message: note, updated_at: now });
      tx.update(attRef, { status: "failed", message: note, updated_at: now });
      tx.update(orderRef, { payment_status: "failed", payments: setOrderPayments("failed"), updated_at: now });
      hist("failed", note);
      return { status: "failed", fulfilled: false, failed: true, user_id: p.user_id, order_id: p.order_id, reason: note };
    }
    if (inq.status === "EXPIRED" || Date.parse(p.expires_at ?? 0) < Date.now()) {
      tx.update(payRef, { status: "expired", last_message: "Payment time expired", updated_at: now });
      tx.update(attRef, { status: "expired", updated_at: now });
      tx.update(orderRef, { payment_status: "expired", payments: setOrderPayments("expired"), updated_at: now });
      hist("expired", "Payment window expired");
      return { status: "expired", fulfilled: false };
    }
    if (p.status !== "awaiting_customer_approval") {
      tx.update(payRef, { status: "awaiting_customer_approval", updated_at: now });
      hist("awaiting_customer_approval", "Gateway reports payment still pending");
    }
    return { status: "awaiting_customer_approval", fulfilled: false };
  });

  if (r.fulfilled) {
    const payload = { ...emailPayload(r.order_id, r.order), payment_reference: reference };
    await queueEmail(r.user_id, "payment_confirmation", `payment_confirmation_${paymentId}`, payload);
    if (r.pdfs > 0) {
      await queueEmail(r.user_id, "pdf_purchase_confirmation", `pdf_purchase_${r.order_id}`, payload);
      await queueEmail(r.user_id, "library_access", `library_access_${r.order_id}`, payload);
      await notify(r.user_id, "library", "Your PDF is ready", `${r.pdfs} book(s) added to My Library`, "/library");
    }
    await notify(r.user_id, "order", "Payment received", `Payment for ${r.order.order_number} was verified`, `/orders/${r.order_id}`);
    const admins = await db.collection("users").where("roles", "array-contains-any", ["admin", "super_admin"]).get();
    await Promise.all(admins.docs.map((a) => notify(a.id, "admin", "Payment received", `${r.order.order_number} · Rs. ${r.order.grand_total}`, `/admin/payments`)));
    await awardPoints(r.order_id);
    await paymentEvent(paymentId, reference, "payment.paid", source, { gateway_txn_id: inq.gateway_txn_id });
  } else if (r.failed) {
    const o = (await db.doc(`orders/${r.order_id}`).get()).data()!;
    await queueEmail(r.user_id, "payment_failed", `payment_failed_${reference}`, { ...emailPayload(r.order_id, o), reason: r.reason });
    await notify(r.user_id, "order", "Payment failed", `${r.reason}. You can retry the payment.`, `/orders/${r.order_id}`);
    await paymentEvent(paymentId, reference, "payment.failed", source, { reason: r.reason });
  } else if (r.reconcile) {
    await markReconciliation(paymentId, reference, r.reconcile, source);
  }
  return { status: r.status, fulfilled: !!r.fulfilled };
}

// ------------------------------------------------------------------ check status / cancel
export const checkPaymentStatus = onCall(opts, async (req) => {
  const { payment_id } = req.data ?? {};
  const { ref, p } = await loadOwned(req, payment_id, true);
  if (!p.current_reference) return { status: p.status, message: "No payment attempt yet" };
  if (!isOpenAttempt(p.status) && p.status !== "expired" && p.status !== "failed") return { status: p.status, message: p.last_message ?? "" };
  const rl = rateLimit(p.last_checked_at ? Date.parse(p.last_checked_at) : null, p.check_count ?? 0, Date.now());
  if (!rl.allowed) {
    if (rl.code === "RATE_LIMITED") throw fail("RATE_LIMITED", "Too many status checks for this payment. Please contact support if you were charged.");
    return { status: p.status, message: `Please wait ${Math.ceil((rl.retry_after_ms ?? 0) / 1000)} s before checking again.`, retry_after_ms: rl.retry_after_ms };
  }
  await ref.update({ last_checked_at: nowIso(), check_count: FieldValue.increment(1), status: isOpenAttempt(p.status) ? "verifying" : p.status });
  const { gw } = await gatewayForMethod(p.method);
  const inq = await gw.inquire(p.current_reference);
  await paymentEvent(payment_id, p.current_reference, "status.inquiry", "customer", inq);
  const r = await applyInquiry(payment_id, p.current_reference, inq, "status_check");
  const fresh = (await ref.get()).data()!;
  return { status: r.status, message: fresh.last_message ?? "" };
});

export const cancelPayment = onCall(opts, async (req) => {
  const { payment_id } = req.data ?? {};
  const { u, ref, p } = await loadOwned(req, payment_id);
  if (isFinalPaid(p.status)) throw fail("ALREADY_PAID", "This payment is already completed");
  if (!p.current_reference || !isOpenAttempt(p.status)) return { status: p.status };
  // Ask the gateway first – never cancel money that has already been taken.
  const { gw, mode } = await gatewayForMethod(p.method);
  const inq = await gw.inquire(p.current_reference);
  if (inq.status === "PAID") return applyInquiry(payment_id, p.current_reference, inq, "cancel_check");
  if (mode === "sandbox") await db.doc(`sandboxGateway/${p.current_reference}`).set({ state: "CANCELLED", decided_at: nowIso() }, { merge: true });
  const now = nowIso();
  await ref.update({ status: "cancelled", last_message: "Payment cancelled", updated_at: now });
  await db.doc(`paymentAttempts/${p.current_reference}`).set({ status: "cancelled", updated_at: now }, { merge: true });
  await db.collection("paymentStatusHistory").add(historyDoc(payment_id, u, p.status, "cancelled", "Cancelled by customer", "customer"));
  const o = (await db.doc(`orders/${p.order_id}`).get()).data()!;
  await db.doc(`orders/${p.order_id}`).update({ payment_status: "cancelled", payments: (o.payments as any[]).map((x) => (x.id === payment_id ? { ...x, status: "cancelled" } : x)), updated_at: now });
  return { status: "cancelled" };
});

/**
 * Used when a customer cancels an order: an attempt that is still open is first checked with the
 * gateway. Returns true if the money had already been taken (the order is then fulfilled, not cancelled).
 */
export async function settleOpenAttemptBeforeCancel(paymentId: string): Promise<boolean> {
  const ref = db.doc(`payments/${paymentId}`);
  const p = (await ref.get()).data();
  if (!p?.current_reference || !isOpenAttempt(p.status)) return false;
  const { gw, mode } = await gatewayForMethod(p.method);
  const inq = await gw.inquire(p.current_reference);
  if (inq.status === "PAID") { await applyInquiry(paymentId, p.current_reference, inq, "order_cancel_check"); return true; }
  if (mode === "sandbox") await db.doc(`sandboxGateway/${p.current_reference}`).set({ state: "CANCELLED", decided_at: nowIso() }, { merge: true });
  await db.doc(`paymentAttempts/${p.current_reference}`).set({ status: "cancelled", updated_at: nowIso() }, { merge: true });
  return false;
}

// ------------------------------------------------------------------ maintenance: expiry, reservations, late payments
export const paymentMaintenance = onSchedule({ region: REGION, schedule: "every 5 minutes", secrets: SECRETS }, async () => {
  const open = await db.collection("payments").where("status", "in", ["awaiting_customer_approval", "processing", "verifying", "pending"]).get();
  for (const d of open.docs) {
    const p = d.data();
    if (!p.current_reference || Date.parse(p.expires_at ?? 0) > Date.now()) continue;
    try {
      const { gw } = await gatewayForMethod(p.method);
      await applyInquiry(d.id, p.current_reference, await gw.inquire(p.current_reference), "expiry_job");
    } catch (e) { console.error("expiry", d.id, e); }
  }
  // Release stock for unpaid online orders whose reservation ran out.
  const held = await db.collection("orders").where("reservation_status", "==", "held").get();
  for (const d of held.docs) {
    const o = d.data();
    if (Date.parse(o.reservation_expires_at ?? 0) > Date.now() || isFinalPaid(o.payment_status) || o.status === "cancelled") continue;
    const pid = o.payments?.[0]?.id;
    const p = pid ? (await db.doc(`payments/${pid}`).get()).data() : null;
    if (p?.current_reference) {
      const { gw } = await gatewayForMethod(p.method);
      const inq = await gw.inquire(p.current_reference);
      if (inq.status === "PAID") { await applyInquiry(pid, p.current_reference, inq, "reservation_job"); continue; }
    }
    const now = nowIso();
    await db.runTransaction(async (tx) => {
      const cur = (await tx.get(d.ref)).data()!;
      if (cur.reservation_status !== "held") return;
      (cur.order_items as any[]).filter((i) => i.format === "hard").forEach((i) => tx.update(db.doc(`books/${i.book_id}`), { stock: FieldValue.increment(i.quantity) }));
      tx.update(d.ref, { status: "cancelled", cancelled_at: now, reservation_status: "released", payment_status: p && isOpenAttempt(p.status) ? "expired" : cur.payment_status, updated_at: now,
        order_status_history: [...cur.order_status_history, { status: "cancelled", note: "Payment not completed in time – order cancelled and stock released", created_at: now }] });
      if (pid && p && isOpenAttempt(p.status)) tx.update(db.doc(`payments/${pid}`), { status: "expired", updated_at: now });
    });
  }
});

// ------------------------------------------------------------------ refunds (shared with refund requests)
export async function refundPayment(actor: string, paymentId: string, amountRupees: number | null, reason: string) {
  const ref = db.doc(`payments/${paymentId}`);
  const p = (await ref.get()).data();
  if (!p) throw fail("PAYMENT_NOT_FOUND", "Payment not found", "not-found");
  if (p.method === "cod") throw fail("COD_REFUND", "Cash on Delivery refunds are handled manually by the courier/cashier");
  if (!["paid", "partially_refunded", "requires_reconciliation"].includes(p.status)) throw fail("NOT_REFUNDABLE", `A ${p.status} payment cannot be refunded`);
  const reference = p.current_reference;
  const att = (await db.doc(`paymentAttempts/${reference}`).get()).data();
  const paidPaisa = att?.amount_paisa ?? toPaisa(p.amount);
  const plan = refundPlan(paidPaisa, p.refunded_paisa ?? 0, amountRupees == null ? null : toPaisa(amountRupees));
  if (!plan.ok) throw fail(plan.code, plan.code === "NOTHING_TO_REFUND" ? "Already fully refunded" : "Invalid refund amount", "invalid-argument");
  const { gw } = await gatewayForMethod(p.method);
  const res = await gw.refund(reference, plan.amount, reason);
  const now = nowIso();
  const refundDoc = await db.collection("refunds").add({ payment_id: paymentId, order_id: p.order_id, user_id: p.user_id, reference, amount_paisa: plan.amount,
    amount: plan.amount / 100, reason, status: res.ok ? "completed" : "failed", gateway_refund_id: res.refund_id, message: res.message, actor_id: actor, created_at: now });
  await paymentAudit(actor, "refund", paymentId, { amount_paisa: plan.amount, ok: res.ok, refund_id: res.refund_id });
  if (!res.ok) throw fail("REFUND_FAILED", res.message);
  await ref.update({ status: plan.status, refunded_paisa: (p.refunded_paisa ?? 0) + plan.amount, refunded_at: now, updated_at: now });
  await db.collection("paymentStatusHistory").add(historyDoc(paymentId, p.user_id, p.status, plan.status as string, `Refund Rs. ${plan.amount / 100} – ${reason}`, "admin"));
  const oRef = db.doc(`orders/${p.order_id}`);
  const o = (await oRef.get()).data()!;
  const full = plan.status === "refunded";
  await oRef.update({ payment_status: plan.status, ...(full ? { status: "refunded" } : {}), updated_at: now,
    payments: (o.payments as any[]).map((x) => (x.id === paymentId ? { ...x, status: plan.status } : x)),
    order_status_history: [...o.order_status_history, { status: plan.status, note: `Refunded Rs. ${plan.amount / 100}`, created_at: now }] });
  if (full) {
    const dps = await db.collection("digitalPurchases").where("order_id", "==", p.order_id).get();
    await Promise.all(dps.docs.map((d) => d.ref.update({ revoked_at: now, revoke_reason: "Refunded" })));
    await Promise.all(dps.docs.map((d) => db.doc(`users/${p.user_id}/library/${d.data().book_id}`).delete()));
  }
  await queueEmail(p.user_id, "refund_resolved", `refund_${refundDoc.id}`, { ...emailPayload(p.order_id, o), refund_amount: plan.amount / 100, status: "approved", note: reason });
  await notify(p.user_id, "order", "Refund processed", `Rs. ${plan.amount / 100} refunded for ${o.order_number}`, `/orders/${p.order_id}`);
  return { status: plan.status, refund_id: res.refund_id, amount: plan.amount / 100 };
}

export const adminRefundPayment = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { payment_id, amount, reason } = req.data ?? {};
  if (!reason || String(reason).trim().length < 3) throw fail("REASON_REQUIRED", "Enter a refund reason", "invalid-argument");
  return refundPayment(actor, payment_id, amount == null || amount === "" ? null : Number(amount), String(reason).trim());
});

/** Admin re-check uses the same gateway inquiry – there is no way to mark an online payment paid by hand. */
export const adminRecheckPayment = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { payment_id } = req.data ?? {};
  const p = (await db.doc(`payments/${payment_id}`).get()).data();
  if (!p) throw fail("PAYMENT_NOT_FOUND", "Payment not found", "not-found");
  if (!p.current_reference) return { status: p.status, message: "No gateway attempt to check" };
  const { gw } = await gatewayForMethod(p.method);
  const inq = await gw.inquire(p.current_reference);
  await paymentAudit(actor, "recheck", payment_id, inq);
  const r = await applyInquiry(payment_id, p.current_reference, inq, "admin_recheck");
  return { status: r.status, gateway: inq };
});

export const adminPaymentStats = onCall(opts, async (req) => {
  await requireAdmin(req);
  const days = Math.min(Math.max(Number(req.data?.days ?? 30), 1), 365);
  const all = (await db.collection("payments").get()).docs.map((d) => ({ id: d.id, ...d.data() } as any));
  const now = new Date();
  const today = now.toISOString().slice(0, 10);
  const month = now.toISOString().slice(0, 7);
  const paidish = (x: any) => ["paid", "partially_refunded"].includes(x.status) || (x.method === "cod" && ["verified", "paid"].includes(x.status));
  const net = (x: any) => (x.amount ?? 0) - (x.refunded_paisa ?? 0) / 100;
  const sum = (xs: any[]) => Math.round(xs.reduce((s, x) => s + net(x), 0) * 100) / 100;
  const paid = all.filter(paidish);
  const when = (x: any) => String(x.paid_at ?? x.verified_at ?? x.created_at ?? "");
  const byMethod: Record<string, { count: number; paid: number; revenue: number }> = {};
  for (const x of all) {
    const m = normalizeMethod(x.method ?? "sandbox");
    byMethod[m] ??= { count: 0, paid: 0, revenue: 0 };
    byMethod[m].count++;
    if (paidish(x)) { byMethod[m].paid++; byMethod[m].revenue = Math.round((byMethod[m].revenue + net(x)) * 100) / 100; }
  }
  const series: { date: string; revenue: number; count: number }[] = [];
  for (let i = days - 1; i >= 0; i--) {
    const d = new Date(now.getTime() - i * 864e5).toISOString().slice(0, 10);
    const xs = paid.filter((x) => when(x).startsWith(d));
    series.push({ date: d, revenue: sum(xs), count: xs.length });
  }
  const count = (s: string[]) => all.filter((x) => s.includes(x.status)).length;
  return {
    total_revenue: sum(paid), today_revenue: sum(paid.filter((x) => when(x).startsWith(today))), month_revenue: sum(paid.filter((x) => when(x).startsWith(month))),
    successful: paid.length, pending: count(["pending", "awaiting_customer_approval", "processing", "verifying"]), failed: count(["failed", "expired", "cancelled"]),
    refunded: count(["refunded", "partially_refunded"]), reconciliation: count(["requires_reconciliation"]),
    jazzcash: byMethod.jazzcash?.count ?? 0, easypaisa: byMethod.easypaisa?.count ?? 0, credit_card: byMethod.credit_card?.count ?? 0,
    debit_card: byMethod.debit_card?.count ?? 0, cod: byMethod.cod?.count ?? 0, by_method: byMethod, series,
  };
});
