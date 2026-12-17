import { initializeApp, getApps } from "firebase-admin/app";
import { FieldValue, getFirestore } from "firebase-admin/firestore";
import { getAuth } from "firebase-admin/auth";
import { getStorage } from "firebase-admin/storage";
import { getMessaging } from "firebase-admin/messaging";
import { CallableRequest, HttpsError } from "firebase-functions/v2/https";
import { randomBytes } from "crypto";

if (!getApps().length) initializeApp();
export const db = getFirestore();
try { db.settings({ ignoreUndefinedProperties: true }); } catch { /* already set */ }
export const auth = getAuth();
export const storage = getStorage();
export const messaging = getMessaging();
export { FieldValue, HttpsError };

export const REGION = "asia-south1"; // Mumbai – closest region to Pakistan
export const nowIso = () => new Date().toISOString();
export const randomToken = (bytes = 24) => randomBytes(bytes).toString("hex");

export function uid(req: CallableRequest): string {
  if (!req.auth) throw new HttpsError("unauthenticated", "AUTH_REQUIRED: Please sign in to continue.");
  return req.auth.uid;
}

export async function isAdminUid(u: string): Promise<boolean> {
  const roles: string[] = (await db.doc(`users/${u}`).get()).data()?.roles ?? [];
  return roles.includes("admin") || roles.includes("super_admin");
}

export async function requireAdmin(req: CallableRequest): Promise<string> {
  const u = uid(req);
  if (!(await isAdminUid(u))) throw new HttpsError("permission-denied", "FORBIDDEN: Administrators only.");
  return u;
}

export async function requireSuperAdmin(req: CallableRequest): Promise<string> {
  const u = uid(req);
  const roles: string[] = (await db.doc(`users/${u}`).get()).data()?.roles ?? [];
  if (!roles.includes("super_admin")) throw new HttpsError("permission-denied", "FORBIDDEN: Only super administrators manage roles.");
  return u;
}

/** Business error "CODE: message" – the app maps it to friendly text. */
export const fail = (code: string, message: string, kind: "failed-precondition" | "invalid-argument" | "not-found" | "permission-denied" = "failed-precondition") =>
  new HttpsError(kind, `${code}: ${message}`);

export async function settings(): Promise<Record<string, any>> {
  const s = await db.doc("settings/app").get();
  return { delivery_fee: 250, free_delivery_threshold: 5000, loyalty_points_per_100: 1, estimated_delivery_days: 4, payment_mode: "sandbox", ...(s.data() ?? {}) };
}

export async function notify(userId: string | null | undefined, type: string, title: string, body: string, route?: string) {
  if (!userId) return;
  await db.collection(`users/${userId}/notifications`).add({ type, title, body, route: route ?? null, is_read: false, created_at: nowIso() });
}

export async function audit(actor: string | null, action: string, entity: string, entityId: string | null, before: unknown, after: unknown) {
  await db.collection("auditLogs").add({ actor_id: actor, action, entity, entity_id: entityId, before_data: before ?? null, after_data: after ?? null, created_at: nowIso() });
}
