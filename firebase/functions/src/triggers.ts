// Background triggers & scheduled jobs.
import { onDocumentCreated, onDocumentDeleted, onDocumentUpdated } from "firebase-functions/v2/firestore";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { db, messaging, notify, nowIso, REGION } from "./lib/core";
import { EMAIL_SECRETS, queueEmail, sendQueued } from "./lib/email";
import { primaryUrl } from "./domains";
import { cleanupPresence } from "./world";

const opts = { region: REGION };

/** Send every queued email as soon as it is written. */
export const onEmailQueued = onDocumentCreated({ ...opts, document: "emailLogs/{id}", secrets: EMAIL_SECRETS }, async (e) => {
  if (e.data?.data().status === "queued") await sendQueued(e.params.id, await primaryUrl());
});

/** Hourly: email retries with backoff, abandoned-cart reminders, birthday offers. */
export const hourlyJobs = onSchedule({ ...opts, schedule: "every 60 minutes", secrets: EMAIL_SECRETS }, async () => {
  await cleanupPresence().catch((e) => console.warn("presence cleanup", e));
  const q = await db.collection("emailLogs").where("status", "==", "queued").limit(100).get();
  for (const d of q.docs) if ((d.data().next_attempt_ts ?? 0) <= Date.now()) await sendQueued(d.id, await primaryUrl());

  const cutoff = new Date(Date.now() - 24 * 3600e3).toISOString();
  const users = await db.collection("users").where("abandoned_reminder_sent", "==", false).where("cart_updated_at", "<", cutoff).limit(200).get();
  for (const u of users.docs) {
    const cart = await db.collection(`users/${u.id}/cart`).where("saved_for_later", "==", false).limit(1).get();
    if (!cart.empty) await queueEmail(u.id, "abandoned_cart", `abandoned_cart_${u.id}_${nowIso().slice(0, 10)}`, {});
    await u.ref.update({ abandoned_reminder_sent: true });
  }

  if (new Date().getUTCHours() === 4) {
    const md = nowIso().slice(5, 10);
    const all = await db.collection("users").where("date_of_birth", "!=", null).get();
    for (const u of all.docs.filter((x) => String(x.data().date_of_birth).slice(5, 10) === md)) {
      const code = `BDAY${u.id.slice(0, 6).toUpperCase()}${new Date().getFullYear() % 100}`;
      await db.doc(`coupons/${code}`).set({ code, description: "Birthday gift", discount_type: "percent", value: 15, min_order: 0, max_discount: 1500, applies_to: "all",
        is_active: true, starts_at: nowIso(), ends_at: new Date(Date.now() + 7 * 864e5).toISOString(), usage_limit: 1, per_user_limit: 1, times_used: 0 });
      await queueEmail(u.id, "birthday_discount", `birthday_${u.id}_${new Date().getFullYear()}`, { coupon_code: code, discount: 15 });
    }
  }
});

/** Push each in-app notification to the user's phone (FCM). */
export const onNotificationCreated = onDocumentCreated({ ...opts, document: "users/{uid}/notifications/{id}" }, async (e) => {
  const n = e.data?.data();
  if (!n || n.type === "promo") return; // broadcasts are pushed by adminSendPush
  const token = (await db.doc(`users/${e.params.uid}`).get()).data()?.fcm_token;
  if (!token) return;
  await messaging.send({ token, notification: { title: n.title, body: n.body }, data: { route: n.route ?? "" } })
    .then(() => e.data!.ref.update({ pushed_at: nowIso() }), () => null);
});

/** Price history + wishlist price-drop and back-in-stock alerts. */
export const onBookUpdated = onDocumentUpdated({ ...opts, document: "books/{id}" }, async (e) => {
  const b = e.data!.before.data(), a = e.data!.after.data(), id = e.params.id;
  if (b.hard_selling_price !== a.hard_selling_price || b.hard_original_price !== a.hard_original_price || b.price_status !== a.price_status) {
    await db.collection(`books/${id}/priceHistory`).add({ hard_original_price: a.hard_original_price, hard_selling_price: a.hard_selling_price,
      pdf_original_price: a.pdf_original_price, pdf_selling_price: a.pdf_selling_price, price_status: a.price_status,
      original_price_source: a.original_price_source ?? null, changed_at: nowIso() });
  }
  const dropped = a.hard_selling_price < b.hard_selling_price;
  const restocked = (b.stock ?? 0) <= 0 && (a.stock ?? 0) > 0;
  if (!dropped && !restocked) return;
  const fans = await db.collectionGroup("wishlist").where("book_id", "==", id).get();
  for (const w of fans.docs) {
    const userId = w.ref.parent.parent!.id;
    if (dropped) {
      await notify(userId, "price_drop", `Price drop: ${a.title}`, `Now Rs. ${a.hard_selling_price.toLocaleString("en-US")} (PDF Rs. ${a.pdf_selling_price.toLocaleString("en-US")})`, `/book/${id}`);
      await queueEmail(userId, "wishlist_price_drop", `price_drop_${id}_${userId}_${a.hard_selling_price}`, { book_id: id, title: a.title, old_price: b.hard_selling_price, new_price: a.hard_selling_price, pdf_price: a.pdf_selling_price });
    }
    if (restocked) {
      await notify(userId, "stock", `${a.title} is back in stock`, "Grab a hard copy before it sells out", `/book/${id}`);
      await queueEmail(userId, "back_in_stock", `back_in_stock_${id}_${userId}_${nowIso().slice(0, 10)}`, { book_id: id, title: a.title });
    }
  }
});

/** Server-side verified-purchase badge, display name, rating aggregates. */
export const onReviewCreated = onDocumentCreated({ ...opts, document: "reviews/{id}" }, async (e) => {
  const r = e.data!.data();
  const dp = (await db.doc(`digitalPurchases/${r.user_id}_${r.book_id}`).get()).exists;
  let delivered = false;
  if (!dp) {
    const o = await db.collection("orders").where("user_id", "==", r.user_id).where("status", "==", "delivered").get();
    delivered = o.docs.some((d) => ((d.data().book_ids as string[]) ?? []).includes(r.book_id));
  }
  const name = String((await db.doc(`users/${r.user_id}`).get()).data()?.full_name ?? "").trim().split(/\s+/);
  await e.data!.ref.update({ is_verified_purchase: dp || delivered, author_name: name[0] ? `${name[0]}${name[1] ? ` ${name[1][0]}.` : ""}` : "BookVerse reader" });
  const ach = db.doc(`users/${r.user_id}/achievements/reviewer`);
  if (await ach.create({ unlocked_at: nowIso() }).then(() => true, () => false)) {
    await db.doc(`users/${r.user_id}/points/ach_reviewer`).set({ points: 30, reason: "Achievement: Critic", created_at: nowIso() });
  }
  await refreshRating(r.book_id);
});

export const onReviewUpdated = onDocumentUpdated({ ...opts, document: "reviews/{id}" }, async (e) => {
  const b = e.data!.before.data(), a = e.data!.after.data();
  if (b.rating !== a.rating || b.status !== a.status) await refreshRating(a.book_id);
});

export const onReviewDeleted = onDocumentDeleted({ ...opts, document: "reviews/{id}" }, async (e) => {
  const d = e.data?.data(); if (d?.book_id) await refreshRating(d.book_id);
});

export async function refreshRating(bookId: string) {
  const all = await db.collection("reviews").where("book_id", "==", bookId).where("status", "==", "published").get();
  const n = all.size, avg = n ? all.docs.reduce((s, d) => s + d.data().rating, 0) / n : 0;
  await db.doc(`books/${bookId}`).update({ rating: Math.round(avg * 100) / 100, review_count: n });
}
