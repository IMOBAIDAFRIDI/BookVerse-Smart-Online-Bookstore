// Universe World game backend: points, quests, hidden treasures, reward
// coupons and the leaderboard. Everything that is worth money is decided here:
// the client can only *report* an event; the server checks it (real orders,
// real wishlist, one claim per treasure per day, daily caps) and only the
// server can turn points into a single-use coupon bound to that user.
import { onCall } from "firebase-functions/v2/https";
import { FieldValue } from "firebase-admin/firestore";
import { audit, db, fail, nowIso, REGION, requireAdmin, uid } from "./lib/core";

const opts = { region: REGION, timeoutSeconds: 30 };

export interface UniverseCfg {
  quests: boolean; leaderboard: boolean; multiplayer: boolean;
  points_section: number; points_treasure: number; points_first_book: number; points_wishlist: number; points_daily: number;
  daily_cap: number; reward_cost: number; reward_percent: number; reward_max_discount: number;
}
export const UNIVERSE_DEFAULTS: UniverseCfg = {
  quests: true, leaderboard: true, multiplayer: true,
  points_section: 5, points_treasure: 25, points_first_book: 100, points_wishlist: 40, points_daily: 10,
  daily_cap: 150, reward_cost: 300, reward_percent: 10, reward_max_discount: 300,
};

/** Admin values (siteConfig/live.design.universe) clamped to safe ranges. Exported for tests. */
export function universeCfg(raw: any): UniverseCfg {
  const r = { ...UNIVERSE_DEFAULTS, ...(raw ?? {}) };
  const n = (v: any, lo: number, hi: number, d: number) => {
    const x = Number(v);
    return Number.isFinite(x) ? Math.min(hi, Math.max(lo, Math.round(x))) : d;
  };
  return {
    quests: r.quests !== false, leaderboard: r.leaderboard !== false, multiplayer: r.multiplayer !== false,
    points_section: n(r.points_section, 0, 50, 5), points_treasure: n(r.points_treasure, 0, 200, 25),
    points_first_book: n(r.points_first_book, 0, 1000, 100), points_wishlist: n(r.points_wishlist, 0, 500, 40),
    points_daily: n(r.points_daily, 0, 100, 10), daily_cap: n(r.daily_cap, 10, 1000, 150),
    reward_cost: n(r.reward_cost, 50, 100000, 300), reward_percent: n(r.reward_percent, 1, 30, 10),
    reward_max_discount: n(r.reward_max_discount, 50, 2000, 300),
  };
}

/** Today's hidden treasure positions – same for everyone, changes daily. Exported for tests and the client formula. */
export function treasuresFor(day: string): { id: string; x: number; z: number }[] {
  let h = 2166136261;
  for (const ch of day) h = Math.imul(h ^ ch.charCodeAt(0), 16777619);
  const rnd = () => ((h = Math.imul(h ^ (h >>> 15), 2246822507) >>> 0) % 10000) / 10000;
  return [0, 1, 2].map((i) => ({ id: `${day}-${i}`, x: Math.round((rnd() * 60 - 30) * 10) / 10, z: Math.round((rnd() * 40 - 32) * 10) / 10 }));
}

const today = () => new Date(Date.now() + 5 * 3600_000).toISOString().slice(0, 10); // Pakistan date

async function cfg() {
  const live = (await db.doc("siteConfig/live").get()).data() ?? {};
  return universeCfg(live.design?.universe);
}

const QUESTS = [
  { id: "daily", title: "Visit the universe today", repeat: "daily" },
  { id: "sections3", title: "Explore 3 sections today", repeat: "daily" },
  { id: "treasure", title: "Find a hidden star", repeat: "daily" },
  { id: "first_book", title: "Buy your first book", repeat: "once" },
  { id: "wishlist5", title: "Save 5 books to your wishlist", repeat: "once" },
];

function view(p: any, c: UniverseCfg) {
  const d = today();
  const day = p.days?.[d] ?? {};
  return {
    points: p.points ?? 0, lifetime: p.lifetime ?? 0, badges: p.badges ?? [], on_leaderboard: p.on_leaderboard !== false,
    reward_cost: c.reward_cost, reward_percent: c.reward_percent, quests_enabled: c.quests, leaderboard_enabled: c.leaderboard, multiplayer_enabled: c.multiplayer,
    treasures: treasuresFor(d).map((t) => ({ ...t, found: (day.treasures ?? []).includes(t.id) })),
    quests: QUESTS.map((q) => ({
      id: q.id, title: q.title,
      done: q.repeat === "daily" ? (q.id === "daily" ? !!day.daily : q.id === "sections3" ? (day.sections ?? []).length >= 3 : (day.treasures ?? []).length > 0) : (p.badges ?? []).includes(q.id),
      progress: q.id === "sections3" ? Math.min(3, (day.sections ?? []).length) : undefined,
    })),
    coupons: p.coupons ?? [],
  };
}

/** Adds points inside a transaction respecting the daily cap. */
function grant(p: any, d: string, pts: number, c: UniverseCfg) {
  const day = p.days?.[d] ?? {};
  const earned = day.earned ?? 0;
  const add = Math.max(0, Math.min(pts, c.daily_cap - earned));
  return { add, day: { ...day, earned: earned + add } };
}

async function displayName(u: string) {
  const user = (await db.doc(`users/${u}`).get()).data() ?? {};
  const first = String(user.full_name ?? "Reader").trim().split(/\s+/)[0].slice(0, 14) || "Reader";
  return first;
}

async function syncLeaderboard(u: string, points: number, lifetime: number, show: boolean, c: UniverseCfg) {
  const ref = db.doc(`leaderboard/${u}`);
  if (!c.leaderboard || !show) { await ref.delete().catch(() => undefined); return; }
  await ref.set({ name: await displayName(u), lifetime, updated_at: nowIso() });
}

export const worldProfile = onCall(opts, async (req) => {
  const u = uid(req);
  const c = await cfg();
  const p = (await db.doc(`players/${u}`).get()).data() ?? {};
  return view(p, c);
});

/** The client reports something that happened; the server decides if it earns points. */
export const worldEvent = onCall(opts, async (req) => {
  const u = uid(req);
  const c = await cfg();
  if (!c.quests) throw fail("DISABLED", "Quests are turned off", "failed-precondition");
  const type = String(req.data?.type ?? "");
  const d = today();
  const ref = db.doc(`players/${u}`);

  // facts that need checking outside the transaction
  let paidOrders = 0, wish = 0;
  if (type === "check") {
    paidOrders = (await db.collection("orders").where("user_id", "==", u).where("payment_status", "in", ["paid", "verified"]).limit(1).count().get()).data().count;
    wish = (await db.collection(`users/${u}/wishlist`).count().get()).data().count;
  }
  const result = await db.runTransaction(async (tx) => {
    const p = (await tx.get(ref)).data() ?? {};
    const days = { ...(p.days ?? {}) };
    const badges: string[] = [...(p.badges ?? [])];
    let gained = 0;
    const award = (pts: number) => {
      const g = grant({ ...p, days }, d, pts, c);
      days[d] = g.day;
      gained += g.add;
    };
    const day = days[d] ?? {};
    if (type === "daily") {
      if (!day.daily) { days[d] = { ...day, daily: true }; award(c.points_daily); }
    } else if (type === "section") {
      const id = String(req.data?.id ?? "").slice(0, 60);
      const secs: string[] = day.sections ?? [];
      if (id && !secs.includes(id) && secs.length < 20) { days[d] = { ...day, sections: [...secs, id] }; award(c.points_section); }
    } else if (type === "treasure") {
      const id = String(req.data?.id ?? "");
      const valid = treasuresFor(d).some((t) => t.id === id);
      const got: string[] = day.treasures ?? [];
      if (!valid) throw fail("BAD_TREASURE", "That star is not hidden today", "invalid-argument");
      if (!got.includes(id)) { days[d] = { ...day, treasures: [...got, id] }; award(c.points_treasure); }
    } else if (type === "check") {
      if (paidOrders > 0 && !badges.includes("first_book")) { badges.push("first_book"); award(c.points_first_book); }
      if (wish >= 5 && !badges.includes("wishlist5")) { badges.push("wishlist5"); award(c.points_wishlist); }
    } else {
      throw fail("BAD_EVENT", "Unknown event", "invalid-argument");
    }
    // keep only the last 7 days of day logs
    for (const k of Object.keys(days).sort().slice(0, -7)) delete days[k];
    const points = (p.points ?? 0) + gained, lifetime = (p.lifetime ?? 0) + gained;
    tx.set(ref, { points, lifetime, badges, days, updated_at: nowIso() }, { merge: true });
    return { gained, points, lifetime, show: p.on_leaderboard !== false, p: { ...p, points, lifetime, badges, days } };
  });
  if (result.gained > 0) await syncLeaderboard(u, result.points, result.lifetime, result.show, c);
  return { gained: result.gained, ...view(result.p, c) };
});

/** Spends points on a single-use coupon that only this user can apply. */
export const redeemPoints = onCall(opts, async (req) => {
  const u = uid(req);
  const c = await cfg();
  if (!c.quests) throw fail("DISABLED", "Rewards are turned off", "failed-precondition");
  const ref = db.doc(`players/${u}`);
  const code = `STAR${Math.random().toString(36).slice(2, 8).toUpperCase()}`;
  const out = await db.runTransaction(async (tx) => {
    const p = (await tx.get(ref)).data() ?? {};
    if ((p.points ?? 0) < c.reward_cost) throw fail("NOT_ENOUGH", `You need ${c.reward_cost} points`, "failed-precondition");
    const ends = new Date(Date.now() + 30 * 86400_000).toISOString();
    tx.create(db.doc(`coupons/${code}`), {
      code, discount_type: "percent", value: c.reward_percent, min_order: 0, max_discount: c.reward_max_discount, applies_to: "all",
      is_active: true, starts_at: nowIso(), ends_at: ends, usage_limit: 1, per_user_limit: 1, times_used: 0, user_id: u, source: "universe_points", created_at: nowIso(),
    });
    const coupons = [...(p.coupons ?? []), { code, percent: c.reward_percent, ends_at: ends }].slice(-10);
    tx.set(ref, { points: (p.points ?? 0) - c.reward_cost, coupons }, { merge: true });
    return { ...p, points: (p.points ?? 0) - c.reward_cost, coupons };
  });
  await audit(u, "world.redeem", "coupon", code, null, { cost: c.reward_cost, percent: c.reward_percent });
  return { code, ...view(out, c) };
});

export const worldSetLeaderboard = onCall(opts, async (req) => {
  const u = uid(req);
  const c = await cfg();
  const show = req.data?.show === true;
  await db.doc(`players/${u}`).set({ on_leaderboard: show }, { merge: true });
  const p = (await db.doc(`players/${u}`).get()).data() ?? {};
  await syncLeaderboard(u, p.points ?? 0, p.lifetime ?? 0, show, c);
  return { ok: true };
});

/** Admin: reset a player's points (abuse). */
export const adminResetPlayer = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const target = String(req.data?.uid ?? "");
  if (!target) throw fail("BAD_UID", "Missing user", "invalid-argument");
  await db.doc(`players/${target}`).set({ points: 0, lifetime: 0 }, { merge: true });
  await db.doc(`leaderboard/${target}`).delete().catch(() => undefined);
  await audit(actor, "world.reset", "player", target, null, null);
  return { ok: true };
});

/** Presence docs are named <uid>_<device>. Removes multiplayer presence older than 10 minutes (called hourly). */
export async function cleanupPresence() {
  const cutoff = Date.now() - 10 * 60_000;
  const old = await db.collection("worldPresence").where("t", "<", cutoff).limit(400).get();
  const b = db.batch();
  old.docs.forEach((d) => b.delete(d.ref));
  if (!old.empty) await b.commit();
  return old.size;
}

export { FieldValue };
