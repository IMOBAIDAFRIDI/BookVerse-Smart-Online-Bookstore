// Administrator operations (role checked on the server for every call).
import { onCall } from "firebase-functions/v2/https";
import { audit, auth, db, fail, FieldValue, messaging, notify, nowIso, REGION, requireAdmin, requireSuperAdmin } from "./lib/core";
import { awardPoints, emailPayload, restock } from "./commerce";
import { EMAIL_SECRETS, queueEmail, sendQueued } from "./lib/email";
import { primaryUrl } from "./domains";
import { derivePrices, validatePrices } from "./lib/pricing";

const opts = { region: REGION };
const slugify = (s: string) => s.toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "").slice(0, 60);

/** Create/update a book. Admins send HARD-COPY prices only; PDF prices are derived here. */
export const adminUpsertBook = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const p = req.data ?? {};
  const hardSelling = Number(p.hard_selling_price);
  const hardOriginal = p.hard_original_price === "" || p.hard_original_price == null ? null : Number(p.hard_original_price);
  const status = (p.price_status ?? "unverified") as "unverified" | "verified" | "demo";
  const errors = validatePrices({ hardOriginal, hardSelling, status, source: p.original_price_source });
  if (errors.length) throw fail("INVALID_PRICE", errors[0], "invalid-argument");
  if (p.pdf_available && (p.pdf_rights ?? "none") === "none") throw fail("NO_RIGHTS", "Select the digital distribution authorization before selling the PDF", "invalid-argument");
  const isbn = String(p.isbn13 ?? "").replace(/\D/g, "");
  if (isbn && !/^97[89]\d{10}$/.test(isbn)) throw fail("INVALID_ISBN", "Invalid ISBN-13", "invalid-argument");
  const ref = p.id ? db.doc(`books/${p.id}`) : db.collection("books").doc();
  const before = p.id ? (await ref.get()).data() : null;
  const cats = (p.category_ids ?? []) as string[];
  const catDocs = cats.length ? await db.getAll(...cats.map((c) => db.doc(`categories/${c}`))) : [];
  const prices = derivePrices({ hardOriginal, hardSelling, status, source: p.original_price_source, pdfReferenceConfirmed: p.pdf_reference_confirmed });
  const title = String(p.title ?? "").trim();
  const authors = (p.authors ?? []).map((a: string) => a.trim()).filter(Boolean);
  if (!title || !authors.length) throw fail("INVALID_BOOK", "Title and at least one author are required", "invalid-argument");
  await ref.set({
    title, title_lower: title.toLowerCase(), subtitle: p.subtitle || null, description: p.description || null, isbn13: isbn || null, authors,
    publisher: p.publisher || null, publication_year: p.publication_year ? Number(p.publication_year) : null, pages: p.pages ? Number(p.pages) : null,
    language: p.language || "English", cover_url: p.cover_url || before?.cover_url || null,
    categories: catDocs.filter((c) => c.exists).map((c) => c.data()!.name), category_slugs: catDocs.filter((c) => c.exists).map((c) => c.id),
    ...prices, original_price_source: p.original_price_source || null,
    original_price_verified_at: status !== "unverified" ? (before?.original_price_verified_at ?? nowIso()) : null,
    hard_available: p.hard_available !== false, pdf_available: !!p.pdf_available, pdf_rights: p.pdf_rights ?? "none",
    stock: Math.max(0, Number(p.stock ?? 0)), low_stock_threshold: Number(p.low_stock_threshold ?? 5),
    is_featured: !!p.is_featured, ai_summary_allowed: !!p.ai_summary_allowed, is_archived: !!p.is_archived,
    // per-edition rights; new grants only when explicitly ticked (booleans only)
    rights: { ...(before?.rights ?? {}), free_full_read: p.rights?.free_full_read === true, free_guests: p.rights?.free_full_read === true && p.rights?.free_guests === true },
    slug: before?.slug ?? `${slugify(title)}-${ref.id.slice(0, 6)}`, updated_at: nowIso(),
    ...(before ? {} : { created_at: nowIso(), popularity: 0, rating: 0, review_count: 0, is_demo: false, has_sample: false }),
  }, { merge: true });
  await audit(actor, before ? "book.update" : "book.create", "books", ref.id,
    before ? { hard_selling_price: before.hard_selling_price, hard_original_price: before.hard_original_price, price_status: before.price_status } : null, prices);
  return ref.id;
});

export const adminSetFiles = onCall(opts, async (req) => {
  await requireAdmin(req);
  const { book_id, pdf_path, sample_path, epub_path } = req.data ?? {};
  const upd: Record<string, unknown> = {};
  if (pdf_path) upd.pdf_path = pdf_path;
  if (epub_path) { if (!/^book-epubs\/[\w.-]+\.epub$/.test(epub_path)) throw fail("BAD_PATH", "EPUB must be uploaded to book-epubs/<file>.epub", "invalid-argument"); upd.epub_path = epub_path; }
  if (sample_path) { upd.sample_path = sample_path; upd.has_sample = true; }
  const before = (await db.doc(`books/${book_id}`).get()).data();
  await db.doc(`books/${book_id}`).update(upd);
  // first EPUB for a book: tell the readers who already own the digital edition (no extra charge)
  if (upd.epub_path && !before?.epub_path) {
    const owners = await db.collection("digitalPurchases").where("book_id", "==", book_id).limit(500).get();
    for (const d of owners.docs) {
      if (d.data().revoked_at) continue;
      await notify(d.data().user_id, "library", "EPUB edition added", `${before?.title ?? "Your book"} can now also be read as EPUB.`, "/library");
      await queueEmail(d.data().user_id, "epub_added", `epub_added_${book_id}_${d.data().user_id}`, { title: before?.title ?? "Your book" }).catch(() => null);
    }
  }
  return { ok: true };
});

const NEXT: Record<string, string[]> = {
  pending: ["confirmed", "cancelled"], confirmed: ["processing", "cancelled"], processing: ["packed", "cancelled"], packed: ["shipped", "cancelled"],
  shipped: ["out_for_delivery", "returned"], out_for_delivery: ["delivered", "returned"], delivered: ["returned"], returned: ["refunded"], cancelled: ["refunded"],
};
const TEMPLATE: Record<string, string> = { shipped: "order_dispatched", out_for_delivery: "out_for_delivery", delivered: "order_delivered", cancelled: "order_cancelled", refunded: "refund_confirmation" };

export const adminUpdateOrderStatus = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { order_id, status, note, tracking, location } = req.data ?? {};
  const ref = db.doc(`orders/${order_id}`);
  const o = (await ref.get()).data();
  if (!o) throw fail("ORDER_NOT_FOUND", "Order not found", "not-found");
  if (!o.has_physical) throw fail("DIGITAL_ONLY", "Digital orders have no shipping status");
  if (!(NEXT[o.status] ?? []).includes(status)) throw fail("INVALID_TRANSITION", `${o.status} -> ${status}`);
  if (["confirmed", "processing", "packed", "shipped"].includes(status) && o.payment_method !== "cod" && !["paid", "verified"].includes(o.payment_status)) throw fail("PAYMENT_NOT_VERIFIED", "Cannot fulfil before payment is verified");
  const online = o.payment_method !== "cod";
  // Online money can only be returned through the gateway (Admin → Payments → Refund), never by a status change.
  if (status === "refunded" && online && !["refunded", "cancelled", "expired", "failed", "pending"].includes(o.payment_status))
    throw fail("USE_PAYMENT_REFUND", "Refund online payments from Admin → Payments so the gateway actually returns the money", "failed-precondition");
  const now = nowIso();
  const upd: Record<string, any> = { status, updated_at: now, order_status_history: [...o.order_status_history, { status, note: note || null, created_at: now }] };
  if (status === "shipped") upd.shipments = { tracking_number: tracking || `BVX${order_id.slice(0, 10).toUpperCase()}`, shipped_at: now, current_location: location || null, courier: "BookVerse Express" };
  if (["out_for_delivery", "delivered"].includes(status)) upd.shipments = { ...(o.shipments ?? {}), current_location: location || o.shipments?.current_location || null, ...(status === "delivered" ? { delivered_at: o.shipments?.delivered_at ?? now } : {}) };
  if (status === "cancelled") {
    upd.cancelled_at = now;
    if (o.reservation_status === "held") upd.reservation_status = "released";
  }
  if (status === "delivered" && o.payment_method === "cod") {
    // Cash on Delivery is confirmed by the courier hand-over, not by an online gateway.
    upd.payment_status = "paid";
    upd.payments = (o.payments as any[]).map((p) => ({ ...p, status: "paid" }));
    for (const p of o.payments as any[]) await db.doc(`payments/${p.id}`).update({ status: "paid", paid_at: now, verified_at: now, provider_ref: `COD-${o.order_number}` });
  }
  if (status === "refunded" && !online && ["paid", "verified"].includes(o.payment_status)) upd.payment_status = "refunded";
  await ref.update(upd);
  if (status === "returned" || (status === "cancelled" && o.reservation_status !== "released")) await restock(o);
  // A paid online order cancelled by the shop → open a refund request so the money goes back through the gateway.
  if (status === "cancelled" && online && ["paid", "verified"].includes(o.payment_status))
    await db.collection("refundRequests").add({ order_id, user_id: o.user_id, reason: `Cancelled by BookVerse${note ? `: ${note}` : ""}`, status: "pending", created_at: now,
      order_number: o.order_number, grand_total: o.grand_total, payment_method: o.payment_method });
  if (status === "delivered") await awardPoints(order_id);
  if (TEMPLATE[status]) await queueEmail(o.user_id, TEMPLATE[status], `${TEMPLATE[status]}_${order_id}`, emailPayload(order_id, { ...o, ...upd }));
  await notify(o.user_id, "order", `Order ${o.order_number}: ${status.replace(/_/g, " ")}`, note || "Your order status was updated", `/orders/${order_id}`);
  await audit(actor, "order.status", "orders", order_id, { status: o.status }, { status, note: note || null });
  return { order_id, status };
});

export const adminRevokePdf = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { purchase_id, reason } = req.data ?? {};
  const ref = db.doc(`digitalPurchases/${purchase_id}`);
  const d = (await ref.get()).data();
  if (!d) throw fail("NOT_FOUND", "Purchase not found", "not-found");
  await ref.update({ revoked_at: nowIso(), revoke_reason: reason || "Revoked by administrator" });
  await db.doc(`users/${d.user_id}/library/${d.book_id}`).delete();
  await audit(actor, "pdf.revoke", "digitalPurchases", purchase_id, null, { reason: reason || null });
  return { ok: true };
});

/** Block / unblock a customer: disables the Firebase Auth account (signs them out everywhere) and flags the profile. */
export const adminSetUserActive = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { user_id, active } = req.data ?? {};
  if (!user_id || typeof active !== "boolean") throw fail("BAD_INPUT", "user_id and active are required", "invalid-argument");
  if (user_id === actor) throw fail("SELF_BLOCK", "You cannot block your own account");
  const roles: string[] = (await db.doc(`users/${user_id}`).get()).data()?.roles ?? [];
  if (roles.includes("super_admin")) throw fail("PROTECTED", "The owner administrator cannot be blocked");
  await auth.updateUser(user_id, { disabled: !active });
  if (!active) await auth.revokeRefreshTokens(user_id);
  await db.doc(`users/${user_id}`).update({ is_active: active, blocked_at: active ? null : nowIso() });
  await audit(actor, active ? "user.unblock" : "user.block", "users", user_id, null, { active });
  return { ok: true };
});

/** Admin reply / status change on a customer complaint (customer gets a notification). */
export const adminRespondComplaint = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { complaint_id, status, reply } = req.data ?? {};
  if (!["open", "in_progress", "resolved", "closed"].includes(status)) throw fail("BAD_STATUS", "Unknown status", "invalid-argument");
  const ref = db.doc(`complaints/${complaint_id}`);
  const c = (await ref.get()).data();
  if (!c) throw fail("NOT_FOUND", "Complaint not found", "not-found");
  const now = nowIso();
  const replies = [...(c.replies ?? []), ...(reply ? [{ by: "BookVerse", text: String(reply).slice(0, 2000), at: now }] : [])];
  await ref.update({ status, replies, updated_at: now });
  await notify(c.user_id, "support", `Complaint ${status.replace("_", " ")}: ${c.subject}`, reply ? String(reply).slice(0, 140) : "Your complaint status was updated", "/support");
  await audit(actor, "complaint.update", "complaints", complaint_id, { status: c.status }, { status });
  return { ok: true };
});

export const adminSetRole = onCall(opts, async (req) => {
  const actor = await requireSuperAdmin(req);
  const { user_id, role, grant } = req.data ?? {};
  if (!["admin", "super_admin"].includes(role)) throw fail("BAD_ROLE", "Unknown role", "invalid-argument");
  const roles = grant ? (role === "super_admin" ? ["admin", "super_admin"] : ["admin"]) : [role];
  await db.doc(`users/${user_id}`).update({ roles: grant ? FieldValue.arrayUnion(...roles) : FieldValue.arrayRemove(...roles) });
  await audit(actor, grant ? "role.grant" : "role.revoke", "users", user_id, null, { role });
  return { ok: true };
});

export const adminDashboard = onCall(opts, async (req) => {
  await requireAdmin(req);
  const days = Math.min(366, Math.max(1, Number(req.data?.days ?? 30)));
  const [orders, users, books, dps, refunds, reports, downloads, allRefunds, views, complaints] = await Promise.all([
    db.collection("orders").get(), db.collection("users").select("created_at", "roles").get(),
    db.collection("books").select("title", "stock", "low_stock_threshold", "is_archived", "price_status").get(),
    db.collection("digitalPurchases").get(), db.collection("refundRequests").where("status", "==", "pending").count().get(),
    db.collection("reviewReports").where("resolved", "==", false).count().get(), db.collection("downloadHistory").count().get(),
    db.collection("refundRequests").get(), db.collectionGroup("recentlyViewed").get(), db.collection("complaints").where("status", "==", "open").count().get(),
  ]);
  const o = orders.docs.map((d) => ({ id: d.id, ...(d.data() as any) }));
  const sum = (a: any[], f: (x: any) => number) => Math.round(a.reduce((s, x) => s + (f(x) || 0), 0) * 100) / 100;
  // Gross = everything that was paid (including orders refunded later); net = gross − money given back.
  const refundedByOrder = new Map<string, number>();
  for (const r of allRefunds.docs.map((d) => d.data() as any)) {
    if (r.status === "refunded" && r.order_id) refundedByOrder.set(r.order_id, (refundedByOrder.get(r.order_id) ?? 0) + Number(r.refund_amount ?? 0));
  }
  const grossOrders = o.filter((x) => ["paid", "verified", "partially_refunded", "refunded"].includes(x.payment_status));
  const refundedOf = (x: any) => Math.min(Number(x.grand_total ?? 0), refundedByOrder.get(x.id) ?? (x.payment_status === "refunded" ? Number(x.grand_total ?? 0) : 0));
  const netOf = (x: any) => Math.round((Number(x.grand_total ?? 0) - refundedOf(x)) * 100) / 100;
  const paid = grossOrders.map((x) => ({ ...x, grand_total: netOf(x), gross_total: x.grand_total }));
  const grossSales = sum(grossOrders, (x) => x.grand_total), refundedTotal = sum(grossOrders, refundedOf);
  const daily = Array.from({ length: days }, (_, i) => {
    const d = new Date(Date.now() - (days - 1 - i) * 864e5).toISOString().slice(0, 10);
    return { day: d, revenue: sum(paid.filter((x) => x.created_at.startsWith(d)), (x) => x.grand_total), orders: o.filter((x) => x.created_at.startsWith(d)).length };
  });
  const months = Array.from({ length: 6 }, (_, i) => { const d = new Date(); d.setUTCDate(1); d.setUTCMonth(d.getUTCMonth() - (5 - i)); return d.toISOString().slice(0, 7); });
  const monthName = (m: string) => new Date(`${m}-01T00:00:00Z`).toLocaleString("en-US", { month: "short", year: "numeric", timeZone: "UTC" });
  const units = new Map<string, { id: string; title: string; cover_url: string | null; units: number; revenue: number }>();
  o.filter((x) => !x.cancelled_at && x.payment_status !== "failed").forEach((x) => (x.order_items as any[]).forEach((i) => {
    const u = units.get(i.book_id) ?? { id: i.book_id, title: i.title_snapshot, cover_url: i.cover_snapshot, units: 0, revenue: 0 };
    u.units += i.quantity; u.revenue = Math.round((u.revenue + i.line_total) * 100) / 100; units.set(i.book_id, u);
  }));
  const count = (k: (x: any) => string) => o.reduce((m: Record<string, number>, x) => ((m[k(x)] = (m[k(x)] ?? 0) + 1), m), {});
  const items = paid.flatMap((x) => x.order_items as any[]);
  const customers = users.docs.filter((u) => (u.data().roles ?? []).includes("customer"));
  return {
    total_revenue: sum(paid, (x) => x.grand_total), // net of refunds
    gross_sales: grossSales, refunded_total: refundedTotal, net_revenue: Math.round((grossSales - refundedTotal) * 100) / 100, total_customers: customers.length, total_orders: o.length,
    physical_sales: sum(items.filter((i) => i.format === "hard"), (i) => i.line_total), pdf_sales: sum(items.filter((i) => i.format === "pdf"), (i) => i.line_total),
    physical_units: o.filter((x) => !x.cancelled_at).flatMap((x) => x.order_items as any[]).filter((i) => i.format === "hard").reduce((s, i) => s + i.quantity, 0),
    pdf_units: dps.docs.filter((d) => !d.data().revoked_at).length,
    pending_deliveries: o.filter((x) => ["confirmed", "processing", "packed", "shipped", "out_for_delivery"].includes(x.status)).length,
    total_discounts: sum(paid, (x) => x.product_savings + x.coupon_discount), digital_downloads: downloads.data().count,
    payment_status: count((x) => x.payment_status), order_status: count((x) => x.status ?? "digital"), daily_sales: daily,
    monthly_sales: months.map((m) => ({ month: monthName(m), revenue: sum(paid.filter((x) => x.created_at.startsWith(m)), (x) => x.grand_total) })),
    customer_growth: months.map((m) => ({ month: monthName(m).split(" ")[0], customers: users.docs.filter((u) => String(u.data().created_at ?? "").startsWith(m)).length })),
    bestsellers: [...units.values()].sort((a, b) => b.units - a.units).slice(0, 8),
    low_stock: books.docs.map((b) => ({ id: b.id, ...(b.data() as any) })).filter((b) => !b.is_archived && (b.stock ?? 0) <= (b.low_stock_threshold ?? 5))
      .sort((a, b) => a.stock - b.stock).slice(0, 10).map((b) => ({ id: b.id, title: b.title, quantity: b.stock, low_stock_threshold: b.low_stock_threshold ?? 5 })),
    unverified_prices: books.docs.filter((b) => b.data().price_status === "unverified").length,
    pending_refunds: refunds.data().count, reported_reviews: reports.data().count, open_complaints: complaints.data().count,
    weekly_sales: Array.from({ length: 12 }, (_, i) => {
      const end = Date.now() - (11 - i) * 7 * 864e5, start = end - 7 * 864e5;
      const inWeek = paid.filter((x) => { const t = Date.parse(x.created_at); return t > start && t <= end; });
      return { week: new Date(start + 864e5).toISOString().slice(5, 10), revenue: sum(inWeek, (x) => x.grand_total), orders: inWeek.length };
    }),
    yearly_sales: Array.from({ length: 3 }, (_, i) => { const y = String(new Date().getUTCFullYear() - (2 - i)); return { year: y, revenue: sum(paid.filter((x) => x.created_at.startsWith(y)), (x) => x.grand_total) }; }),
    payments_summary: {
      successful: o.filter((x) => ["paid", "verified", "partially_refunded"].includes(x.payment_status)).length,
      pending: o.filter((x) => ["pending", "awaiting_customer_approval", "processing", "verifying"].includes(x.payment_status) && !x.cancelled_at).length,
      failed: o.filter((x) => ["failed", "expired"].includes(x.payment_status)).length,
      refunded: o.filter((x) => ["refunded", "partially_refunded"].includes(x.payment_status) || x.refund_status === "refunded").length,
    },
    refund_stats: (() => {
      const r = allRefunds.docs.map((d) => d.data());
      const done = r.filter((x) => x.status === "refunded");
      return { requests: r.length, open: r.filter((x) => ["pending", "awaiting_return", "approved"].includes(x.status)).length, refunded: done.length,
        rejected: r.filter((x) => x.status === "rejected").length, refunded_amount: sum(done, (x) => Number(x.refund_amount ?? 0)), deductions: sum(done, (x) => Number(x.deduction_amount ?? 0)) };
    })(),
    most_viewed: (() => {
      const m = new Map<string, number>();
      views.docs.forEach((d) => { const id = (d.data().book_id as string) ?? d.id; m.set(id, (m.get(id) ?? 0) + 1); });
      const titles = new Map(books.docs.map((b) => [b.id, b.data().title as string]));
      return [...m.entries()].sort((a, b) => b[1] - a[1]).slice(0, 8).map(([id, n]) => ({ id, title: titles.get(id) ?? id, viewers: n }));
    })(),
  };
});

export const adminSendPush = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { title, body, route, audience = "all" } = req.data ?? {};
  if (!title || !body) throw fail("MISSING", "Title and message are required", "invalid-argument");
  let users = (await db.collection("users").where("is_active", "==", true).get()).docs;
  if (audience === "marketing") users = users.filter((u) => u.data().marketing_opt_in);
  if (audience === "buyers") {
    const buyers = new Set((await db.collection("orders").where("payment_status", "in", ["paid", "verified"]).get()).docs.map((d) => d.data().user_id));
    users = users.filter((u) => buyers.has(u.id));
  }
  const batch = db.batch();
  users.forEach((u) => batch.set(db.collection(`users/${u.id}/notifications`).doc(), { type: "promo", title, body, route: route || null, is_read: false, created_at: nowIso() }));
  await batch.commit();
  const tokens = users.map((u) => u.data().fcm_token).filter(Boolean) as string[];
  let pushed = 0;
  for (let i = 0; i < tokens.length; i += 500) {
    pushed += (await messaging.sendEachForMulticast({ tokens: tokens.slice(i, i + 500), notification: { title, body }, data: { route: route ?? "" } })).successCount;
  }
  await audit(actor, "push.broadcast", "notifications", null, null, { title, audience, recipients: users.length });
  return { notified: users.length, pushed };
});

export const adminRetryEmail = onCall({ ...opts, secrets: EMAIL_SECRETS }, async (req) => {
  await requireAdmin(req);
  const ids: string[] = req.data?.id ? [req.data.id] : (await db.collection("emailLogs").where("status", "in", ["queued", "failed", "skipped"]).limit(50).get()).docs.map((d) => d.id);
  for (const id of ids) {
    await db.doc(`emailLogs/${id}`).update({ status: "queued", attempts: 0, next_attempt_ts: Date.now() });
    await sendQueued(id, await primaryUrl());
  }
  return { processed: ids.length };
});


// ------------------------------------------------------------------ single owner administrator
/**
 * BookVerse has exactly one administrator: the store owner's verified Gmail.
 * When that account signs in, the app calls this once. The server checks the
 * caller's *verified* email from the ID token (not anything the app sends),
 * makes it the only admin / super admin, removes admin rights from everyone
 * else and deletes the old demo admin logins. Safe to call again (idempotent).
 */
export const OWNER_ADMIN_EMAIL = "bookverse.co.pk@gmail.com";
const RETIRED_DEMO_ADMINS = ["admin@demo.bookverse.pk", "superadmin@demo.bookverse.pk"];

export const claimOwnerAdmin = onCall({ region: REGION }, async (req) => {
  const uid = req.auth?.uid;
  const email = String(req.auth?.token?.email ?? "").toLowerCase();
  if (!uid || email !== OWNER_ADMIN_EMAIL || req.auth?.token?.email_verified !== true)
    throw fail("NOT_OWNER", "Only the store owner's verified account can become the administrator", "permission-denied");
  const now = nowIso();
  const me = db.doc(`users/${uid}`);
  await me.set({ roles: ["customer", "admin", "super_admin"], updated_at: now }, { merge: true });

  // Nobody else keeps admin rights.
  const others = await db.collection("users").where("roles", "array-contains-any", ["admin", "super_admin"]).get();
  let demoted = 0;
  for (const d of others.docs) {
    if (d.id === uid) continue;
    await d.ref.update({ roles: FieldValue.arrayRemove("admin", "super_admin") });
    demoted++;
  }
  // The old demo admin logins are removed completely.
  const deleted: string[] = [];
  for (const demo of RETIRED_DEMO_ADMINS) {
    try {
      const u = await auth.getUserByEmail(demo);
      await auth.deleteUser(u.uid);
      await db.recursiveDelete(db.doc(`users/${u.uid}`));
      deleted.push(demo);
    } catch (e: any) {
      if (e?.code !== "auth/user-not-found") throw e;
    }
  }
  await audit(uid, "owner_admin_claimed", "users", uid, null, { demoted, deleted });
  return { ok: true, demoted, deleted };
});
