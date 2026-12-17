// Accounts: profile bootstrap, account emails, account deletion.
// Email verification & password reset use Firebase Authentication's built-in
// emails (no extra provider needed).
import * as v1 from "firebase-functions/v1";
import { onCall } from "firebase-functions/v2/https";
import { auth, db, fail, nowIso, randomToken, REGION, uid } from "./lib/core";
import { queueEmail } from "./lib/email";

export const onUserCreated = v1.region(REGION).auth.user().onCreate(async (u) => {
  await db.doc(`users/${u.uid}`).set({
    email: u.email ?? null, full_name: u.displayName ?? null, avatar_url: u.photoURL ?? null, phone: null, date_of_birth: null,
    marketing_opt_in: false, unsubscribe_token: randomToken(12), fcm_token: null, is_active: true,
    roles: ["customer"], created_at: nowIso(), cart_coupon: null, abandoned_reminder_sent: true,
  }, { merge: true });
  await db.doc(`users/${u.uid}/points/welcome`).set({ points: 100, reason: "Welcome bonus", created_at: nowIso() });
});

export const accountEmail = onCall({ region: REGION }, async (req) => {
  const userId = uid(req);
  const t = String(req.data?.template ?? "");
  if (!["password_changed", "security_alert", "welcome"].includes(t)) throw fail("NOT_ALLOWED", "Template not allowed", "invalid-argument");
  await queueEmail(userId, t, t === "welcome" ? `welcome_${userId}` : `${t}_${userId}_${Date.now()}`, {});
  return { ok: true };
});

export const deleteAccount = onCall({ region: REGION }, async (req) => {
  const userId = uid(req);
  for (const s of ["cart", "wishlist", "addresses", "library", "progress", "bookmarks", "highlights", "notifications", "points", "achievements", "readingDays", "recentlyViewed", "searchHistory", "goals"]) {
    const docs = await db.collection(`users/${userId}/${s}`).listDocuments();
    await Promise.all(docs.map((d) => d.delete()));
  }
  const dps = await db.collection("digitalPurchases").where("user_id", "==", userId).get();
  await Promise.all(dps.docs.map((d) => d.ref.update({ revoked_at: nowIso(), revoke_reason: "Account deleted" })));
  const orders = await db.collection("orders").where("user_id", "==", userId).get(); // kept anonymously for accounting
  await Promise.all(orders.docs.map((o) => o.ref.update(o.data().shipping_address ? { user_id: null, "shipping_address.recipient": "Deleted user", "shipping_address.phone": null } : { user_id: null })));
  await db.doc(`users/${userId}`).delete();
  await auth.deleteUser(userId);
  return { deleted: true };
});

export const signOutEverywhere = onCall({ region: REGION }, async (req) => {
  await auth.revokeRefreshTokens(uid(req));
  return { ok: true };
});
