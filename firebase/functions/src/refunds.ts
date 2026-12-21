// Refund & Return management. Amounts are always calculated here, never trusted from the app.
import { onCall } from "firebase-functions/v2/https";
import { audit, db, fail, notify, nowIso, REGION, requireAdmin, uid } from "./lib/core";
import { queueEmail } from "./lib/email";
import { itemKey, lineEligibility, policyFrom, quoteRefund, RefundPolicyConfig, SHOP_FAULT_REASONS } from "./lib/refundPolicy";
import { emailPayload, restock } from "./commerce";
import { refundPayment } from "./payments";

const opts = { region: REGION };
const R = (p: number) => Math.round(p) / 100;

export async function refundPolicy(): Promise<RefundPolicyConfig> {
  const live = (await db.doc("siteConfig/live").get()).data();
  return policyFrom(live?.refund ?? null);
}

const MESSAGES: Record<string, string> = {
  ALREADY_REQUESTED: "A refund has already been requested for one of the selected items",
  PDF_NOT_REFUNDABLE: "Digital books can only be refunded for missing pages, incomplete content or a corrupted file",
  EVIDENCE_REQUIRED: "Please attach at least one screenshot or file as evidence",
  WINDOW_CLOSED: "The refund request period for this item has ended",
  BAD_REASON: "Please choose a reason for the return",
  NOT_DELIVERED: "Hard copies can be returned after they have been delivered",
};

/** Customer: preview the refund for the selected items (same numbers the request will store). */
export const quoteRefundRequest = onCall(opts, async (req) => {
  const userId = uid(req);
  const o = (await db.doc(`orders/${req.data?.order_id}`).get()).data();
  if (!o || o.user_id !== userId) throw fail("ORDER_NOT_FOUND", "Order not found", "not-found");
  const policy = await refundPolicy();
  const q = quoteRefund(o as any, (req.data?.items ?? []) as string[], policy, false, await legacyCouponScope(o));
  return { ...q, paid: R(q.paid_paisa), deduction: R(q.deduction_paisa), refund: R(q.refund_paisa), policy };
});

/** Customer: submit a refund / return request for selected items with reason and evidence. */
export const requestRefund = onCall(opts, async (req) => {
  const userId = uid(req);
  const orderId = String(req.data?.order_id ?? "");
  const oref = db.doc(`orders/${orderId}`);
  const o = (await oref.get()).data();
  if (!o || o.user_id !== userId) throw fail("ORDER_NOT_FOUND", "Order not found", "not-found");
  if (!["paid", "verified", "partially_refunded"].includes(o.payment_status)) throw fail("NOT_REFUNDABLE", "Only paid orders can be refunded");
  const reason = String(req.data?.reason ?? "");
  const details = String(req.data?.details ?? "").trim().slice(0, 2000);
  // Evidence files are uploaded by the customer to refundEvidence/{uid}/… (Storage rules enforce the folder).
  const evidence = ((req.data?.evidence ?? []) as string[]).filter((p) => typeof p === "string" && p.startsWith(`refundEvidence/${userId}/`)).slice(0, 6);
  let keys = ((req.data?.items ?? []) as string[]).filter((k) => typeof k === "string");
  // Older app builds send no item list → all items of the order.
  if (!keys.length) keys = (o.order_items as any[]).map(itemKey);
  const items = (o.order_items as any[]).filter((i) => keys.includes(itemKey(i)));
  if (!items.length) throw fail("NO_ITEMS", "Select at least one item", "invalid-argument");
  if (reason === "other" && details.length < 10) throw fail("DETAILS_REQUIRED", "Please describe the problem (at least 10 characters)", "invalid-argument");
  const policy = await refundPolicy();
  // the original payment time – never the last time the order document was touched
  const paidAt = (o.payments as any[])?.map((p) => p.paid_at).filter(Boolean).sort()[0] ?? o.paid_at ?? o.created_at;
  const ctx = { status: o.status, delivered_at: o.shipments?.delivered_at ?? null, paid_at: paidAt, created_at: o.created_at };
  for (const i of items) {
    const code = lineEligibility(i, ctx, reason, evidence.length, policy);
    if (code) throw fail(code, `${i.title_snapshot ?? i.title ?? "Item"}: ${MESSAGES[code] ?? code}`, "failed-precondition");
  }
  const q = quoteRefund(o as any, keys, policy, false, await legacyCouponScope(o));
  const now = nowIso();
  const kind = items.some((i) => i.format === "hard") ? (items.some((i) => i.format === "pdf") ? "mixed" : "return") : "digital";
  const r = await db.collection("refundRequests").add({
    order_id: orderId, user_id: userId, order_number: o.order_number, payment_method: o.payment_method, grand_total: o.grand_total,
    kind, reason, details, evidence, items: q.lines, paid_amount: R(q.paid_paisa), deduction_amount: R(q.deduction_paisa),
    refund_amount: R(q.refund_paisa), policy, shop_fault_suggested: SHOP_FAULT_REASONS.includes(reason), status: "pending",
    history: [{ status: "pending", note: "Request submitted", at: now, by: "customer" }], created_at: now, updated_at: now,
  });
  await oref.update({
    refund_status: "requested", updated_at: now,
    order_items: (o.order_items as any[]).map((i) => (keys.includes(itemKey(i)) ? { ...i, refund_status: "requested", refund_request_id: r.id } : i)),
  });
  await notify(userId, "order", "Refund request received", `We received your request for ${o.order_number}. Estimated refund Rs. ${R(q.refund_paisa).toLocaleString("en-PK")}`, `/refunds`);
  await audit(userId, "refund.request", "orders", orderId, null, { request: r.id, refund: R(q.refund_paisa) });
  return { id: r.id, refund: R(q.refund_paisa), deduction: R(q.deduction_paisa) };
});

async function setItems(orderId: string, keys: string[], patch: Record<string, unknown>, orderPatch: Record<string, unknown> = {}) {
  const oref = db.doc(`orders/${orderId}`);
  const o = (await oref.get()).data()!;
  await oref.update({
    ...orderPatch, updated_at: nowIso(),
    order_items: (o.order_items as any[]).map((i) => (keys.includes(itemKey(i)) ? { ...i, ...patch } : i)),
  });
  return o;
}

/** Pay out an approved request: gateway refund (or manual record for COD), PDF access removal, notifications. */
async function payOut(actor: string, id: string, r: any, note: string | null) {
  const now = nowIso();
  const o = (await db.doc(`orders/${r.order_id}`).get()).data()!;
  const keys: string[] = (r.items as any[]).map((l) => l.key);
  const amount = Number(r.refund_amount);
  const pid = (o.payments as any[])?.[0]?.id;
  const pay = pid ? (await db.doc(`payments/${pid}`).get()).data() : null;
  let gateway: any = null;
  if (amount > 0) {
    if (pay && pay.method !== "cod" && ["paid", "partially_refunded", "requires_reconciliation"].includes(pay.status)) {
      gateway = await refundPayment(actor, pid, amount, `Refund request ${id}${note ? ` – ${note}` : ""}`);
    } else {
      // Cash on Delivery: money goes back by bank transfer / cash – recorded so it appears in the history.
      await db.collection("refunds").add({ payment_id: pid ?? null, order_id: r.order_id, user_id: r.user_id, reference: null, amount_paisa: Math.round(amount * 100),
        amount, reason: `Refund request ${id}`, status: "manual", gateway_refund_id: null, message: "Cash on Delivery – refunded manually by BookVerse", actor_id: actor, created_at: now });
      const totalRefunded = (o.manual_refunded ?? 0) + amount;
      await db.doc(`orders/${r.order_id}`).update({ manual_refunded: totalRefunded, payment_status: totalRefunded >= o.grand_total ? "refunded" : "partially_refunded" });
    }
  }
  // The refunded PDFs leave the customer's library straight away.
  for (const l of (r.items as any[]).filter((x) => x.format === "pdf")) {
    await db.doc(`digitalPurchases/${r.user_id}_${l.book_id}`).set({ revoked_at: now, revoke_reason: "Refunded" }, { merge: true });
    await db.doc(`users/${r.user_id}/library/${l.book_id}`).delete();
  }
  const after = (await db.doc(`orders/${r.order_id}`).get()).data()!;
  const allRefunded = (after.order_items as any[]).every((i) => keys.includes(itemKey(i)) || i.refund_status === "refunded");
  await setItems(r.order_id, keys, { refund_status: "refunded" }, {
    refund_status: allRefunded ? "refunded" : "partially_refunded",
    ...(allRefunded && after.has_physical ? { status: "refunded" } : {}),
    order_status_history: [...after.order_status_history, { status: allRefunded ? "refunded" : "partially_refunded", note: `Refund Rs. ${amount}`, created_at: now }],
  });
  if (allRefunded) await db.doc(`users/${r.user_id}/points/order_${r.order_id}`).delete();
  await db.doc(`refundRequests/${id}`).update({ status: "refunded", refunded_at: now, gateway_refund: gateway, updated_at: now,
    history: [...(r.history ?? []), { status: "refunded", note: note ?? `Rs. ${amount} refunded`, at: now, by: actor }] });
  if (!gateway) await queueEmail(r.user_id, "refund_resolved", `refund_request_${id}`, { ...emailPayload(r.order_id, o), refund_amount: amount, status: "approved", note: note ?? "" });
  await notify(r.user_id, "order", "Refund completed", `Rs. ${amount.toLocaleString("en-PK")} has been refunded for ${o.order_number}`, `/refunds`);
}

/**
 * Admin: approve / reject / confirm the returned book was received.
 * approve: digital-only → refund now; with hard copies → waiting for the book to come back.
 * receive: book received and checked → refund now (stock goes back).
 */
export const adminResolveRefund = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { request_id, note } = req.data ?? {};
  const action: string = req.data?.action ?? (req.data?.approve === true ? "approve" : req.data?.approve === false ? "reject" : "");
  const waive = req.data?.waive_deduction === true;
  const rref = db.doc(`refundRequests/${request_id}`);
  const r = (await rref.get()).data();
  if (!r) throw fail("REQUEST_NOT_FOUND", "Refund request not found", "not-found");
  const now = nowIso();
  const keys: string[] = (r.items ?? []).map((l: any) => l.key);
  const hist = (status: string, n: string) => [...(r.history ?? []), { status, note: n, at: now, by: actor }];

  if (action === "reject") {
    if (!["pending", "awaiting_return"].includes(r.status)) throw fail("NOT_PENDING", "This request is already resolved");
    await rref.update({ status: "rejected", admin_note: note || null, resolved_by: actor, resolved_at: now, updated_at: now, history: hist("rejected", note || "Rejected") });
    if (keys.length) await setItems(r.order_id, keys, { refund_status: "rejected" }, { refund_status: "rejected" });
    await notify(r.user_id, "order", "Refund request declined", note || "Your request does not meet the refund policy. Contact support for details.", `/refunds`);
    await audit(actor, "refund.reject", "refundRequests", request_id, { status: r.status }, { status: "rejected", note: note || null });
    return { ok: true, status: "rejected" };
  }

  if (action === "approve") {
    if (r.status !== "pending") throw fail("NOT_PENDING", "This request is already resolved");
    // Requests created before the item-level system (or auto requests from cancellations) cover the whole order with no deduction.
    let r2 = r;
    const o = (await db.doc(`orders/${r.order_id}`).get()).data()!;
    if (!r.items) {
      const q = quoteRefund(o as any, (o.order_items as any[]).map(itemKey), null, true, await legacyCouponScope(o));
      q.refund_paisa = Math.round(Number(o.grand_total) * 100); // full refund incl. delivery when the shop cancels
      r2 = { ...r, items: q.lines, paid_amount: o.grand_total, deduction_amount: 0, refund_amount: o.grand_total };
    } else if (waive) {
      const q = quoteRefund(o as any, keys, r.policy, true, await legacyCouponScope(o));
      r2 = { ...r, items: q.lines, deduction_amount: 0, refund_amount: R(q.refund_paisa) };
    }
    const hasHard = (r2.items as any[]).some((l) => l.format === "hard") && o.status === "delivered";
    await rref.update({ items: r2.items, deduction_amount: r2.deduction_amount, refund_amount: r2.refund_amount, deduction_waived: waive,
      admin_note: note || null, approved_by: actor, approved_at: now, updated_at: now, status: hasHard ? "awaiting_return" : "approved",
      history: hist(hasHard ? "awaiting_return" : "approved", note || (hasHard ? "Approved – please send the book back" : "Approved")) });
    await audit(actor, "refund.approve", "refundRequests", request_id, { status: r.status }, { refund: r2.refund_amount, waived: waive });
    if (hasHard) {
      if (r.items) await setItems(r.order_id, keys, { refund_status: "awaiting_return" });
      await notify(r.user_id, "order", "Return approved", `Please send the book(s) back. Rs. ${Number(r2.refund_amount).toLocaleString("en-PK")} will be refunded once we receive them.`, `/refunds`);
      return { ok: true, status: "awaiting_return", refund: r2.refund_amount };
    }
    const fresh = (await rref.get()).data()!;
    await payOut(actor, request_id, { ...fresh, items: r2.items }, note || null);
    return { ok: true, status: "refunded", refund: r2.refund_amount };
  }

  if (action === "receive") {
    if (r.status !== "awaiting_return") throw fail("NOT_AWAITING", "This request is not waiting for a returned book");
    const o = (await db.doc(`orders/${r.order_id}`).get()).data()!;
    const hardKeys = (r.items as any[]).filter((l) => l.format === "hard").map((l) => l.key);
    await restock({ ...o, order_items: (o.order_items as any[]).filter((i) => hardKeys.includes(itemKey(i))) });
    await rref.update({ return_received_at: now, history: hist("return_received", note || "Returned book received and checked") });
    const fresh = (await rref.get()).data()!;
    await payOut(actor, request_id, fresh, note || null);
    await audit(actor, "refund.receive", "refundRequests", request_id, null, { refund: r.refund_amount });
    return { ok: true, status: "refunded", refund: r.refund_amount };
  }
  throw fail("BAD_ACTION", "Unknown action", "invalid-argument");
});

/** Orders placed before per-line coupon shares were saved: which format did their coupon cover? */
async function legacyCouponScope(o: any): Promise<string | null> {
  if ((o.order_items ?? []).every((i: any) => typeof i.coupon_share === "number")) return null;
  if (o.coupon_applies_to) return o.coupon_applies_to;
  if (!o.coupon_code) return "all";
  const c = await db.doc(`coupons/${String(o.coupon_code).toUpperCase()}`).get();
  return (c.data()?.applies_to as string) ?? "all";
}
