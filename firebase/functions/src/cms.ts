// Site configuration (CMS): admins edit siteConfig/draft directly (rules: admins only); publishing copies the
// draft to siteConfig/live (public read, functions-only write) and keeps a snapshot for rollback.
import { onCall } from "firebase-functions/v2/https";
import { audit, db, fail, nowIso, REGION, requireAdmin } from "./lib/core";

const opts = { region: REGION };
const MAX_BYTES = 600_000;

export const adminPublishConfig = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const note = String(req.data?.note ?? "").slice(0, 200);
  const draft = (await db.doc("siteConfig/draft").get()).data();
  if (!draft) throw fail("NO_DRAFT", "There are no draft changes to publish");
  const { updated_at: _u, updated_by: _b, ...content } = draft as Record<string, unknown>;
  if (Buffer.byteLength(JSON.stringify(content)) > MAX_BYTES) throw fail("TOO_LARGE", "The configuration is too large", "invalid-argument");
  const before = (await db.doc("siteConfig/live").get()).data() ?? null;
  const now = nowIso();
  const version = ((before?.version as number) ?? 0) + 1;
  if (before) await db.collection("siteConfigHistory").add({ ...before, archived_at: now, archived_by: actor, reason: "replaced" });
  await db.doc("siteConfig/live").set({ ...content, version, published_at: now, published_by: actor, publish_note: note || null });
  await audit(actor, "config.publish", "siteConfig", "live", { version: before?.version ?? 0 }, { version, note: note || null });
  return { ok: true, version };
});

export const adminRollbackConfig = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const id = String(req.data?.history_id ?? "");
  const snap = (await db.doc(`siteConfigHistory/${id}`).get()).data();
  if (!snap) throw fail("NOT_FOUND", "Saved version not found", "not-found");
  const { archived_at: _a, archived_by: _b, reason: _r, ...content } = snap as Record<string, unknown>;
  const before = (await db.doc("siteConfig/live").get()).data() ?? null;
  const now = nowIso();
  const version = ((before?.version as number) ?? 0) + 1;
  if (before) await db.collection("siteConfigHistory").add({ ...before, archived_at: now, archived_by: actor, reason: "rolled_back" });
  const restored = { ...content, version, published_at: now, published_by: actor, publish_note: `Restored version ${content.version ?? "?"}` };
  await db.doc("siteConfig/live").set(restored);
  await db.doc("siteConfig/draft").set({ ...content, updated_at: now, updated_by: actor });
  await audit(actor, "config.rollback", "siteConfig", "live", { version: before?.version ?? 0 }, { version, restored: content.version ?? null });
  return { ok: true, version };
});
