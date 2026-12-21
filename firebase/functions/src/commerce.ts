// Cart quote, checkout, payments, cancellation, refunds – all money on the server.
import { defineSecret } from "firebase-functions/params";
import { onCall } from "firebase-functions/v2/https";
import { ALL_METHODS, normalizeMethod } from "./lib/paymentCore";
import { gatewaySettings } from "./lib/gateways";
import { audit, db, fail, FieldValue, notify, nowIso, REGION, settings, uid } from "./lib/core";
import { queueEmail } from "./lib/email";
import { BookPriceDoc, computeTotals, Coupon, Format, formatPrice, QuoteLine, toPaisa, toRupees as R } from "./lib/pricing";

export const PAYMENT_WEBHOOK_SECRET = defineSecret("PAYMENT_WEBHOOK_SECRET");
const opts = { region: REGION };

type CartRow = { id: string; book_id: string; format: Format; quantity: number; saved_for_later?: boolean };

export async function buildQuote(userId: string, couponCode?: string | null) {
  const cfg = await settings();
  const cartSnap = await db.collection(`users/${userId}/cart`).get();
  const rows = cartSnap.docs.map((d) => ({ id: d.id, ...(d.data() as any) }) as CartRow).filter((r) => !r.saved_for_later);
  const bookDocs = rows.length ? await db.getAll(...rows.map((r) => db.doc(`books/${r.book_id}`))) : [];
  const books = new Map(bookDocs.filter((d) => d.exists).map((d) => [d.id, d.data() as any]));
  const pdfIds = rows.filter((r) => r.format === "pdf").map((r) => r.book_id);
  const owned = new Set<string>(), pending = new Set<string>();
  if (pdfIds.length) {
    (await db.getAll(...pdfIds.map((b) => db.doc(`digitalPurchases/${userId}_${b}`)))).forEach((d) => { if (d.exists && !d.data()?.revoked_at) owned.add(d.data()!.book_id); });
    const po = await db.collection("orders").where("user_id", "==", userId).where("reservation_status", "==", "held").get();
    po.docs.forEach((o) => (o.data().order_items as any[]).forEach((i) => { if (i.format === "pdf") pending.add(i.book_id); }));
  }
  const errors: any[] = [], lines: QuoteLine[] = [];
  for (const r of rows) {
    const b = books.get(r.book_id);
    const available = b && !b.is_archived && (r.format === "hard" ? b.hard_available : b.pdf_available);
    if (!available) { errors.push({ book_id: r.book_id, format: r.format, code: "unavailable", message: `${b?.title ?? "A book"} is no longer available in this format` }); continue; }
    if (r.format === "hard" && r.quantity > (b.stock ?? 0)) errors.push({ book_id: r.book_id, format: "hard", code: "out_of_stock", message: `${b.title}: only ${b.stock ?? 0} in stock`, stock: b.stock ?? 0 });
    if (r.format === "pdf" && owned.has(r.book_id)) errors.push({ book_id: r.book_id, format: "pdf", code: "already_owned", message: `You already own the PDF of ${b.title}` });
    else if (r.format === "pdf" && pending.has(r.book_id)) errors.push({ book_id: r.book_id, format: "pdf", code: "payment_pending", message: `A payment for the PDF of ${b.title} is already pending` });
    lines.push({ bookId: r.book_id, title: b.title, cover: b.cover_url ?? null, format: r.format, quantity: r.format === "pdf" ? 1 : Math.max(1, Math.min(20, r.quantity)), ...formatPrice(b as BookPriceDoc, r.format) });
  }
  let coupon: (Coupon & { id: string }) | null = null, uses = 0;
  const code = (couponCode ?? "").trim().toUpperCase();
  if (code) {
    const c = await db.doc(`coupons/${code}`).get();
    // personal coupons (e.g. Universe World rewards) work only for their owner
    if (c.exists && (!c.data()!.user_id || c.data()!.user_id === userId)) {
      coupon = { id: c.id, ...(c.data() as Coupon) };
      uses = (await db.collection("couponUsage").where("coupon_id", "==", c.id).where("user_id", "==", userId).count().get()).data().count;
    }
  }
  const gw = await gatewaySettings();
  const t = computeTotals(lines, { deliveryFee: toPaisa(cfg.delivery_fee), freeThreshold: toPaisa(cfg.free_delivery_threshold), coupon, couponUsesByUser: uses });
  const couponError = code ? (coupon ? t.coupon_error : "Invalid coupon code") : null;
  return {
    lines, coupon: couponError ? null : coupon, cfg,
    quote: {
      items: lines.map((l, n) => ({ book_id: l.bookId, title: l.title, cover_url: l.cover, format: l.format, quantity: l.quantity,
        unit_price: R(l.unit), unit_original_price: R(l.original), discount_percent: l.discountPercent, line_total: R(l.unit * l.quantity),
        coupon_share: R(t.coupon_shares[n] ?? 0) })),
      coupon_applies_to: t.coupon_applies_to,
      errors, has_physical: t.has_physical, has_digital: t.has_digital,
      subtotal_original: R(t.subtotal_original), subtotal: R(t.subtotal), product_savings: R(t.product_savings),
      coupon_code: code && !couponError && t.coupon_discount > 0 ? code : null, coupon_error: couponError,
      coupon_discount: R(t.coupon_discount), delivery_fee: R(t.delivery_fee), free_delivery_threshold: cfg.free_delivery_threshold,
      grand_total: R(t.grand_total), total_savings: R(t.total_savings), requires_address: t.has_physical, cod_allowed: t.cod_allowed && gw.enabled.cod !== false,
      // one authoritative list for every screen: admin switches + sandbox only outside production
      enabled_methods: Object.fromEntries(Object.entries(gw.enabled).map(([k, v]) => [k, v === true && !(k === "sandbox" && gw.mode === "production")])),
    },
  };
}

export const quoteCart = onCall(opts, async (req) => (await buildQuote(uid(req), req.data?.coupon)).quote);

export function emailPayload(orderId: string, o: any) {
  return {
    order_id: orderId, order_number: o.order_number, payment_method: o.payment_method, subtotal_original: o.subtotal_original, subtotal: o.subtotal,
    product_savings: o.product_savings, coupon_code: o.coupon_code, coupon_discount: o.coupon_discount, delivery_fee: o.delivery_fee,
    grand_total: o.grand_total, has_digital: o.has_digital, has_physical: o.has_physical, items: o.order_items,
    tracking_number: o.shipments?.tracking_number ?? null, shipping_address: o.shipping_address ?? null,
  };
}

export const placeOrder = onCall(opts, async (req) => {
  const userId = uid(req);
  const { payment_method: rawMethod, address_id: addressId, coupon, idempotency_key: idem } = req.data ?? {};
  const method = normalizeMethod(String(rawMethod ?? ""));
  if (!(ALL_METHODS as readonly string[]).includes(method)) throw fail("INVALID_METHOD", "Choose a payment method", "invalid-argument");
  const gw = await gatewaySettings();
  if (!gw.enabled[method]) throw fail("METHOD_DISABLED", "This payment method is currently unavailable");
  if (method === "sandbox" && gw.mode === "production") throw fail("SANDBOX_DISABLED", "Sandbox payments are disabled in production mode", "permission-denied");
  if (idem) {
    const prev = await db.collection("orders").where("user_id", "==", userId).where("idempotency_key", "==", idem).limit(1).get();
    if (!prev.empty) {
      const o = prev.docs[0].data();
      return { order_id: prev.docs[0].id, order_number: o.order_number, grand_total: o.grand_total, payment_id: o.payments?.[0]?.id, requires_online_payment: o.payment_method !== "cod", duplicate: true };
    }
  }
  const { quote, lines, coupon: cpn, cfg } = await buildQuote(userId, coupon);
  if (!lines.length) throw fail("CART_EMPTY", "Your cart is empty");
  if (quote.errors.length) throw fail("CART_INVALID", quote.errors[0].message);
  if (coupon && quote.coupon_error) throw fail("COUPON_INVALID", quote.coupon_error);
  if (quote.enabled_methods && quote.enabled_methods[method] === false) throw fail("METHOD_DISABLED", "This payment method is currently unavailable");
  if (method === "cod" && quote.has_digital) throw fail("COD_NOT_ALLOWED", "Cash on Delivery is only available for physical books. PDFs need online payment.");
  let address: any = null;
  if (quote.has_physical) {
    const a = addressId ? await db.doc(`users/${userId}/addresses/${addressId}`).get() : null;
    if (!a?.exists) throw fail("ADDRESS_REQUIRED", "A delivery address is required for hard copies");
    address = a.data();
  }
  const orderRef = db.collection("orders").doc();
  const paymentRef = db.collection("payments").doc();
  const now = nowIso();
  const items = quote.items.map((i: any, n: number) => ({ id: `${orderRef.id}_${n}`, book_id: i.book_id, format: i.format, quantity: i.quantity,
    unit_price: i.unit_price, unit_original_price: i.unit_original_price, line_total: i.line_total, discount_percent: i.discount_percent,
    coupon_share: i.coupon_share ?? 0,
    title_snapshot: i.title, cover_snapshot: i.cover_url, digital_status: i.format === "pdf" ? "payment_pending" : null }));
  const status = quote.has_physical ? (method === "cod" ? "confirmed" : "pending") : null;
  const est = quote.has_physical ? new Date(Date.now() + cfg.estimated_delivery_days * 864e5).toISOString().slice(0, 10) : null;

  const order = await db.runTransaction(async (tx) => {
    const hard = items.filter((i: any) => i.format === "hard");
    const snaps = hard.length ? await tx.getAll(...hard.map((i: any) => db.doc(`books/${i.book_id}`))) : [];
    snaps.forEach((s, k) => { if ((s.data()?.stock ?? 0) < hard[k].quantity) throw fail("CART_INVALID", `${s.data()?.title}: only ${s.data()?.stock ?? 0} in stock`); });
    const counterRef = db.doc("counters/orders");
    const counter = (await tx.get(counterRef)).data()?.value ?? 1000;
    const number = `BV-${new Date().getFullYear()}-${String(counter + 1).padStart(6, "0")}`;
    tx.set(counterRef, { value: counter + 1 }, { merge: true });
    if (cpn) {
      tx.update(db.doc(`coupons/${cpn.id}`), { times_used: FieldValue.increment(1) });
      tx.create(db.doc(`couponUsage/${orderRef.id}`), { coupon_id: cpn.id, user_id: userId, order_id: orderRef.id, discount: quote.coupon_discount, used_at: now });
    }
    hard.forEach((i: any) => tx.update(db.doc(`books/${i.book_id}`), { stock: FieldValue.increment(-i.quantity), popularity: FieldValue.increment(i.quantity) }));
    const doc = {
      order_number: number, user_id: userId, has_physical: quote.has_physical, has_digital: quote.has_digital, status,
      payment_status: "pending", payment_method: method, subtotal_original: quote.subtotal_original, subtotal: quote.subtotal,
      product_savings: quote.product_savings, coupon_code: quote.coupon_code, coupon_discount: quote.coupon_discount, coupon_applies_to: quote.coupon_applies_to ?? null,
      delivery_fee: quote.delivery_fee, grand_total: quote.grand_total, shipping_address: address, estimated_delivery: est,
      reservation_status: method === "cod" ? "finalized" : "held",
      reservation_expires_at: method === "cod" ? null : new Date(Date.now() + 30 * 60e3).toISOString(),
      idempotency_key: idem ?? null, order_items: items, book_ids: items.map((i: any) => i.book_id), shipments: null, cancelled_at: null,
      order_status_history: [{ status: status ?? "payment_pending", note: method === "cod" ? "Order confirmed – pay cash on delivery" : "Awaiting online payment", created_at: now }],
      payments: [{ id: paymentRef.id, status: "pending", method, created_at: now }], created_at: now, updated_at: now,
    };
    tx.create(orderRef, doc);
    tx.create(paymentRef, { order_id: orderRef.id, order_number: number, user_id: userId, customer_id: userId, method, amount: quote.grand_total,
      amount_paisa: toPaisa(quote.grand_total), currency: "PKR", status: "pending", environment: method === "cod" ? "cash" : gw.mode,
      provider: method === "cod" ? "cash" : null, current_reference: null, attempt_count: 0, refunded_paisa: 0, created_at: now, updated_at: now });
    return doc;
  });

  const cart = await db.collection(`users/${userId}/cart`).get();
  const batch = db.batch();
  cart.docs.filter((d) => !d.data().saved_for_later).forEach((d) => batch.delete(d.ref));
  batch.set(db.doc(`users/${userId}`), { cart_coupon: null, cart_updated_at: now, abandoned_reminder_sent: true }, { merge: true });
  await batch.commit();

  const payload = emailPayload(orderRef.id, order);
  await queueEmail(userId, "order_confirmation", `order_confirmation_${orderRef.id}`, payload);
  const admins = await db.collection("users").where("roles", "array-contains-any", ["admin", "super_admin"]).get();
  await Promise.all(admins.docs.map((a) => queueEmail(a.id, "admin_new_order", `admin_new_order_${orderRef.id}_${a.id}`, payload)));
  await notify(userId, "order", `Order ${order.order_number} placed`, method === "cod" ? "We'll deliver it soon. Pay on delivery." : "Complete your payment to confirm the order.", `/orders/${orderRef.id}`);
  return { order_id: orderRef.id, order_number: order.order_number, grand_total: order.grand_total, payment_id: paymentRef.id, requires_online_payment: method !== "cod", duplicate: false };
});



export const startPayment = onCall(opts, async (req) => {
  const userId = uid(req);
  const p = await db.doc(`payments/${req.data?.payment_id}`).get();
  if (!p.exists || p.data()!.user_id !== userId) throw fail("PAYMENT_NOT_FOUND", "Payment not found", "not-found");
  const o = (await db.doc(`orders/${p.data()!.order_id}`).get()).data()!;
  const gw = await gatewaySettings();
  return { payment_id: p.id, amount: p.data()!.amount, method: p.data()!.method, status: p.data()!.status, order_id: p.data()!.order_id, order_number: o.order_number,
    environment: gw.mode, enabled: gw.enabled, has_digital: !!o.has_digital, has_physical: !!o.has_physical, order_status: o.status };
});

export async function awardPoints(orderId: string) {
  const o = (await db.doc(`orders/${orderId}`).get()).data();
  if (!o?.user_id) return;
  const cfg = await settings();
  const pts = Math.floor((o.grand_total / 100) * cfg.loyalty_points_per_100);
  if (pts > 0) await db.doc(`users/${o.user_id}/points/order_${orderId}`).create({ points: pts, reason: `Order ${o.order_number}`, order_id: orderId, created_at: nowIso() }).catch(() => null);
  const ach = db.doc(`users/${o.user_id}/achievements/first_purchase`);
  if (!(await ach.get()).exists) {
    await ach.set({ unlocked_at: nowIso() });
    await db.doc(`users/${o.user_id}/points/ach_first_purchase`).set({ points: 50, reason: "Achievement: First Chapter", created_at: nowIso() });
  }
}

export async function restock(o: any) {
  const b = db.batch();
  (o.order_items as any[]).filter((i) => i.format === "hard").forEach((i) => b.update(db.doc(`books/${i.book_id}`), { stock: FieldValue.increment(i.quantity) }));
  await b.commit();
}

export const cancelOrder = onCall(opts, async (req) => {
  const userId = uid(req);
  const ref = db.doc(`orders/${req.data?.order_id}`);
  const o = (await ref.get()).data();
  if (!o || o.user_id !== userId) throw fail("ORDER_NOT_FOUND", "Order not found", "not-found");
  if (o.has_digital && ["paid", "verified"].includes(o.payment_status)) throw fail("NOT_CANCELLABLE", "Orders with delivered PDFs need a refund request");
  if (o.has_physical && !["pending", "confirmed", "processing"].includes(o.status)) throw fail("NOT_CANCELLABLE", "The order has already been packed or shipped");
  if (o.cancelled_at) throw fail("NOT_CANCELLABLE", "This order is already cancelled");
  // Unpaid digital orders can be cancelled whatever happened to the payment attempt (cancelled, failed, expired…).
  const UNPAID = ["pending", "awaiting_customer_approval", "processing", "verifying", "failed", "expired", "cancelled"];
  if (!o.has_physical && !UNPAID.includes(o.payment_status)) throw fail("NOT_CANCELLABLE", "This order can no longer be cancelled");
  // Never cancel money that has already been taken: ask the gateway about any open attempt first.
  const { settleOpenAttemptBeforeCancel } = await import("./payments");
  for (const p of o.payments as any[]) {
    if (await settleOpenAttemptBeforeCancel(p.id)) throw fail("ALREADY_PAID", "Your payment has just been received – the order is confirmed. Request a refund instead if needed.");
  }
  const now = nowIso(), reason = String(req.data?.reason ?? "Cancelled by customer").slice(0, 300);
  // Releasing the reservation also lets the customer buy the same PDF again straight away.
  const unpaid = !["paid", "verified", "partially_refunded", "refunded", "requires_reconciliation"].includes(o.payment_status);
  await ref.update({ status: o.has_physical ? "cancelled" : null, payment_status: unpaid ? "cancelled" : o.payment_status, cancelled_at: now, cancel_reason: reason, updated_at: now,
    ...(o.reservation_status === "held" ? { reservation_status: "released" } : {}),
    order_status_history: [...o.order_status_history, { status: "cancelled", note: reason, created_at: now }],
    payments: (o.payments as any[]).map((p) => (unpaid ? { ...p, status: "cancelled" } : p)) });
  if (unpaid) for (const p of o.payments as any[]) await db.doc(`payments/${p.id}`).update({ status: "cancelled", updated_at: now });
  if (o.reservation_status !== "released") await restock(o);
  if (["paid", "verified"].includes(o.payment_status)) await db.collection("refundRequests").add({ order_id: ref.id, user_id: userId, reason: `Auto: ${reason}`, status: "pending", created_at: now, order_number: o.order_number, grand_total: o.grand_total, payment_method: o.payment_method });
  await queueEmail(userId, "order_cancelled", `order_cancelled_${ref.id}`, emailPayload(ref.id, o));
  return { ok: true };
});

export const reorder = onCall(opts, async (req) => {
  const userId = uid(req);
  const o = (await db.doc(`orders/${req.data?.order_id}`).get()).data();
  if (!o || o.user_id !== userId) throw fail("ORDER_NOT_FOUND", "Order not found", "not-found");
  let n = 0;
  for (const i of o.order_items as any[]) {
    if (i.format === "pdf") {
      const dp = (await db.doc(`digitalPurchases/${userId}_${i.book_id}`).get()).data();
      if (dp && !dp.revoked_at) continue; // already owned
    }
    await db.doc(`users/${userId}/cart/${i.book_id}_${i.format}`).set({ book_id: i.book_id, format: i.format, quantity: i.quantity, saved_for_later: false, added_at: nowIso() });
    n++;
  }
  await db.doc(`users/${userId}`).set({ cart_updated_at: nowIso(), abandoned_reminder_sent: false }, { merge: true });
  return n;
});
