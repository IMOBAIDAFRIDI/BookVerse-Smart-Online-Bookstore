// Social features: public profiles (with avatar), friends, 1-to-1 chat between friends,
// book clubs with posts, blocking and reports.
// Every write goes through these callables so the server can check friendship, membership,
// blocks, message length and rate limits. Clients only read (see firestore.rules).
// No AI is involved in any of these decisions.
import { onCall } from "firebase-functions/v2/https";
import { FieldValue } from "firebase-admin/firestore";
import { audit, db, fail, notify, nowIso, REGION, requireAdmin, uid } from "./lib/core";
import { queueEmail } from "./lib/email";

const opts = { region: REGION, timeoutSeconds: 30 };

// ---------- pure helpers (exported for tests) ----------
export const pairId = (a: string, b: string) => (a < b ? `${a}_${b}` : `${b}_${a}`);

export const HANDLE_RE = /^[a-z0-9_]{3,20}$/;

const BLOCKED_WORDS = ["fuck", "shit", "bitch", "bastard", "chutiya", "harami", "kutta", "gaand", "madarchod", "behenchod"];
/** Trim, collapse whitespace, reject empty/too long, mask obvious abuse. */
export function cleanText(raw: unknown, max: number): string {
  const t = String(raw ?? "").replace(/[\u0000-\u0008\u000b-\u001f]/g, "").replace(/[ \t]+/g, " ").trim();
  if (!t) throw fail("EMPTY", "Please write something first.", "invalid-argument");
  if (t.length > max) throw fail("TOO_LONG", `Please keep it under ${max} characters.`, "invalid-argument");
  let out = t;
  for (const w of BLOCKED_WORDS) out = out.replace(new RegExp(w, "gi"), (m) => m[0] + "*".repeat(m.length - 1));
  return out;
}

export const AVATAR_OPTIONS = {
  body: ["robot", "human", "cat", "owl", "alien"],
  skin: ["#f2d6c1", "#e0b08f", "#c68642", "#8d5524", "#5c3a21", "#9ad0ec", "#b4e197", "#d7b4f3"],
  hair: ["none", "short", "long", "curly", "bun", "hijab", "cap"],
  outfit: ["hoodie", "suit", "kurta", "astronaut", "wizard", "casual"],
  color: ["#6c4cf5", "#e53935", "#43a047", "#fb8c00", "#00acc1", "#212121", "#f5f5f5", "#d81b60"],
  accessory: ["none", "glasses", "headphones", "scarf", "book"],
} as const;
export type Avatar = { [K in keyof typeof AVATAR_OPTIONS]: string };
export const DEFAULT_AVATAR: Avatar = { body: "robot", skin: "#9ad0ec", hair: "none", outfit: "hoodie", color: "#6c4cf5", accessory: "none" };
/** Only known option values survive; anything else falls back to the default. */
export function cleanAvatar(raw: any): Avatar {
  const out: any = {};
  for (const k of Object.keys(AVATAR_OPTIONS) as (keyof Avatar)[]) {
    const v = raw?.[k];
    out[k] = (AVATAR_OPTIONS[k] as readonly string[]).includes(v) ? v : DEFAULT_AVATAR[k];
  }
  return out;
}

/** Sliding-window rate limit kept in a server-only doc. */
async function rateLimit(u: string, key: string, max: number, windowMs: number) {
  const ref = db.doc(`socialLimits/${u}_${key}`);
  await db.runTransaction(async (tx) => {
    const now = Date.now();
    const hits: number[] = ((await tx.get(ref)).data()?.hits ?? []).filter((t: number) => now - t < windowMs);
    if (hits.length >= max) throw fail("SLOW_DOWN", "You're sending too fast. Please wait a moment.");
    hits.push(now);
    tx.set(ref, { hits });
  });
}

async function socialCfg() {
  const s = (await db.doc("siteConfig/live").get()).data()?.social ?? {};
  return { enabled: s.enabled !== false, chat: s.chat !== false, clubs: s.clubs !== false, club_creation: s.club_creation !== false };
}
async function requireSocial(part?: "chat" | "clubs" | "club_creation") {
  const c = await socialCfg();
  if (!c.enabled || (part && !c[part])) throw fail("SOCIAL_OFF", "This feature is turned off right now.");
}
async function isBlocked(a: string, b: string) {
  const [x, y] = await Promise.all([db.doc(`users/${a}/blocks/${b}`).get(), db.doc(`users/${b}/blocks/${a}`).get()]);
  return x.exists || y.exists;
}
/** Social emails: on by default, readers can turn them off (users/{uid}.email_social = false). One per kind per pair per day. */
async function socialEmail(to: string, key: string, dedupe: string, payload: Record<string, unknown>) {
  const u = (await db.doc(`users/${to}`).get()).data();
  if (u?.email_social === false) return;
  await queueEmail(to, key, `${key}_${dedupe}_${nowIso().slice(0, 10)}`, payload).catch(() => null);
}

async function displayName(u: string) {
  const p = (await db.doc(`publicProfiles/${u}`).get()).data();
  return p?.display_name ?? "A reader";
}

// ---------- profile & avatar ----------
export const socialSaveProfile = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial();
  const d = req.data ?? {};
  const ref = db.doc(`publicProfiles/${u}`);
  const before = (await ref.get()).data();
  const upd: any = { updated_at: nowIso() };
  if (d.display_name !== undefined) upd.display_name = cleanText(d.display_name, 40);
  if (d.bio !== undefined) upd.bio = d.bio === "" ? "" : cleanText(d.bio, 160);
  if (d.avatar !== undefined) upd.avatar = cleanAvatar(d.avatar);
  if (d.visible !== undefined) upd.visible = d.visible === true;
  if (d.handle !== undefined) {
    const h = String(d.handle).toLowerCase();
    if (!HANDLE_RE.test(h)) throw fail("BAD_HANDLE", "Use 3–20 letters, numbers or _.", "invalid-argument");
    if (h !== before?.handle) {
      const taken = await db.collection("publicProfiles").where("handle", "==", h).limit(1).get();
      if (!taken.empty && taken.docs[0].id !== u) throw fail("HANDLE_TAKEN", "That username is taken.");
    }
    upd.handle = h;
  }
  if (!before) {
    upd.created_at = nowIso();
    upd.display_name ??= (await db.doc(`users/${u}`).get()).data()?.full_name?.split(" ")[0] ?? "Reader";
    upd.avatar ??= DEFAULT_AVATAR;
    upd.visible ??= true;
    upd.handle ??= `reader_${u.slice(0, 6).toLowerCase()}`;
  }
  await ref.set(upd, { merge: true });
  return { ok: true };
});

export const socialFindPeople = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial();
  const q = String(req.data?.q ?? "").toLowerCase().trim().replace(/^@/, "");
  if (q.length < 2) return { people: [] };
  const snap = await db.collection("publicProfiles").where("handle", ">=", q).where("handle", "<=", q + "\uf8ff").limit(15).get();
  return {
    people: snap.docs.filter((d) => d.id !== u && d.data().visible !== false)
      .map((d) => ({ uid: d.id, handle: d.data().handle, display_name: d.data().display_name, avatar: d.data().avatar })),
  };
});

// ---------- friends ----------
export const socialFriendRequest = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial();
  const to = String(req.data?.uid ?? "");
  if (!to || to === u) throw fail("BAD_USER", "Choose another reader.", "invalid-argument");
  if (!(await db.doc(`publicProfiles/${to}`).get()).exists) throw fail("NOT_FOUND", "Reader not found.", "not-found");
  if (await isBlocked(u, to)) throw fail("BLOCKED", "You can't add this reader.");
  await rateLimit(u, "friend", 20, 3600_000);
  const ref = db.doc(`friendships/${pairId(u, to)}`);
  const cur = (await ref.get()).data();
  if (cur?.status === "accepted") return { status: "accepted" };
  if (cur?.status === "pending" && cur.requested_by === to) {
    await ref.update({ status: "accepted", accepted_at: nowIso() });
    await notify(to, "social", "Friend request accepted", `${await displayName(u)} is now your friend.`, "/friends");
    return { status: "accepted" };
  }
  await ref.set({ users: [u, to].sort(), requested_by: u, status: "pending", created_at: nowIso() });
  const me = await displayName(u);
  await notify(to, "social", "New friend request", `${me} wants to be friends.`, "/friends");
  await socialEmail(to, "friend_request", `${u}_${to}`, { from_name: me });
  return { status: "pending" };
});

export const socialFriendRespond = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial();
  const other = String(req.data?.uid ?? "");
  const ref = db.doc(`friendships/${pairId(u, other)}`);
  const cur = (await ref.get()).data();
  if (!cur || !cur.users.includes(u)) throw fail("NOT_FOUND", "Request not found.", "not-found");
  const action = req.data?.action;
  if (action === "accept") {
    if (cur.status !== "pending" || cur.requested_by === u) throw fail("BAD_STATE", "Nothing to accept.");
    await ref.update({ status: "accepted", accepted_at: nowIso() });
    const me = await displayName(u);
    await notify(other, "social", "Friend request accepted", `${me} is now your friend.`, "/friends");
    await socialEmail(other, "friend_accepted", `${u}_${other}`, { from_name: me });
  } else if (action === "decline" || action === "remove" || action === "cancel") {
    await ref.delete();
  } else throw fail("BAD_ACTION", "Unknown action.", "invalid-argument");
  return { ok: true };
});

export const socialBlock = onCall(opts, async (req) => {
  const u = uid(req);
  const other = String(req.data?.uid ?? "");
  if (!other || other === u) throw fail("BAD_USER", "Choose another reader.", "invalid-argument");
  if (req.data?.unblock === true) { await db.doc(`users/${u}/blocks/${other}`).delete(); return { ok: true }; }
  await db.doc(`users/${u}/blocks/${other}`).set({ created_at: nowIso() });
  await db.doc(`friendships/${pairId(u, other)}`).delete();
  return { ok: true };
});

// ---------- chat (friends only) ----------
export const socialSendMessage = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial("chat");
  const other = String(req.data?.uid ?? "");
  const id = pairId(u, other);
  const f = (await db.doc(`friendships/${id}`).get()).data();
  if (f?.status !== "accepted") throw fail("NOT_FRIENDS", "You can only message friends.");
  if (await isBlocked(u, other)) throw fail("BLOCKED", "You can't message this reader.");
  const text = cleanText(req.data?.text, 1000);
  const bookId = req.data?.book_id ? String(req.data.book_id).slice(0, 64) : null;
  await rateLimit(u, "chat", 30, 60_000);
  const chat = db.doc(`chats/${id}`);
  const batch = db.batch();
  batch.set(chat, { members: [u, other].sort(), last_text: text.slice(0, 80), last_from: u, updated_at: nowIso(), [`unread.${other}`]: FieldValue.increment(1) }, { merge: true });
  batch.set(chat.collection("messages").doc(), { from: u, text, book_id: bookId, created_at: nowIso() });
  await batch.commit();
  return { ok: true };
});

export const socialMarkRead = onCall(opts, async (req) => {
  const u = uid(req);
  const id = String(req.data?.chat_id ?? "");
  const ref = db.doc(`chats/${id}`);
  const c = (await ref.get()).data();
  if (!c?.members?.includes(u)) throw fail("NOT_FOUND", "Chat not found.", "not-found");
  await ref.update({ [`unread.${u}`]: 0 });
  return { ok: true };
});

// ---------- book clubs ----------
export const socialCreateClub = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial("club_creation");
  const name = cleanText(req.data?.name, 60);
  const description = req.data?.description ? cleanText(req.data.description, 400) : "";
  const bookId = req.data?.book_id ? String(req.data.book_id).slice(0, 64) : null;
  let bookTitle: string | null = null;
  if (bookId) {
    const b = await db.doc(`books/${bookId}`).get();
    if (!b.exists) throw fail("NOT_FOUND", "Book not found.", "not-found");
    bookTitle = b.data()!.title;
  }
  await rateLimit(u, "club", 3, 86400_000);
  const ref = db.collection("clubs").doc();
  const batch = db.batch();
  batch.set(ref, { name, description, book_id: bookId, book_title: bookTitle, owner: u, members_count: 1, is_public: req.data?.is_public !== false, hidden: false, created_at: nowIso(), last_post_at: null });
  batch.set(ref.collection("members").doc(u), { role: "owner", joined_at: nowIso() });
  await batch.commit();
  return { id: ref.id };
});

export const socialJoinClub = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial("clubs");
  const ref = db.doc(`clubs/${String(req.data?.club_id ?? "")}`);
  const leave = req.data?.leave === true;
  let joined: any = null;
  await db.runTransaction(async (tx) => {
    const c = await tx.get(ref);
    if (!c.exists || c.data()!.hidden) throw fail("NOT_FOUND", "Club not found.", "not-found");
    const m = await tx.get(ref.collection("members").doc(u));
    if (leave) {
      if (!m.exists) return;
      if (m.data()!.role === "owner") throw fail("OWNER", "The owner can't leave; delete the club instead.");
      tx.delete(m.ref); tx.update(ref, { members_count: FieldValue.increment(-1) });
    } else {
      if (m.exists) return;
      if (!c.data()!.is_public) throw fail("PRIVATE", "This club is invite-only.");
      tx.set(m.ref, { role: "member", joined_at: nowIso() }); tx.update(ref, { members_count: FieldValue.increment(1) });
      joined = c.data()!;
    }
  });
  if (joined && joined.owner !== u) {
    const me = await displayName(u);
    await notify(joined.owner, "social", "New club member", `${me} joined ${joined.name}.`, `/clubs/${ref.id}`);
    await socialEmail(joined.owner, "club_new_member", `${ref.id}_${u}`, { from_name: me, club_name: joined.name, club_id: ref.id, members: (joined.members_count ?? 1) + 1 });
  }
  return { ok: true };
});

export const socialClubPost = onCall(opts, async (req) => {
  const u = uid(req);
  await requireSocial("clubs");
  const ref = db.doc(`clubs/${String(req.data?.club_id ?? "")}`);
  if (!(await ref.collection("members").doc(u).get()).exists) throw fail("NOT_MEMBER", "Join the club to post.");
  const text = cleanText(req.data?.text, 2000);
  await rateLimit(u, "post", 10, 60_000);
  await ref.collection("posts").add({ from: u, from_name: await displayName(u), text, hidden: false, created_at: nowIso() });
  await ref.update({ last_post_at: nowIso() });
  return { ok: true };
});

// ---------- reports & moderation ----------
export const socialReport = onCall(opts, async (req) => {
  const u = uid(req);
  const kind = String(req.data?.kind ?? "");
  if (!["user", "message", "club", "post"].includes(kind)) throw fail("BAD_KIND", "Unknown report.", "invalid-argument");
  await rateLimit(u, "report", 10, 3600_000);
  await db.collection("socialReports").add({ kind, target: String(req.data?.target ?? "").slice(0, 200), reason: req.data?.reason ? cleanText(req.data.reason, 300) : "", reporter: u, status: "open", created_at: nowIso() });
  return { ok: true };
});

export const adminSocialModerate = onCall(opts, async (req) => {
  const admin = await requireAdmin(req);
  const { action, path, report_id } = req.data ?? {};
  if (typeof path === "string" && /^clubs\/[A-Za-z0-9]+(\/posts\/[A-Za-z0-9]+)?$/.test(path)) {
    if (action === "hide" || action === "unhide") await db.doc(path).update({ hidden: action === "hide" });
    else if (action === "delete") await db.recursiveDelete(db.doc(path));
    else throw fail("BAD_ACTION", "Unknown action.", "invalid-argument");
  }
  if (report_id) await db.doc(`socialReports/${report_id}`).update({ status: "resolved", resolved_by: admin, resolved_at: nowIso(), action: action ?? "none" });
  await audit(admin, `social.${action ?? "resolve"}`, "social", path ?? report_id ?? null, null, null);
  return { ok: true };
});

export const socialDeleteClub = onCall(opts, async (req) => {
  const u = uid(req);
  const ref = db.doc(`clubs/${String(req.data?.club_id ?? "")}`);
  const c = (await ref.get()).data();
  if (!c) throw fail("NOT_FOUND", "Club not found.", "not-found");
  if (c.owner !== u) throw fail("NOT_OWNER", "Only the owner can delete this club.", "permission-denied");
  await db.recursiveDelete(ref);
  return { ok: true };
});
