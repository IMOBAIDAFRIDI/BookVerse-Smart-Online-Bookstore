// Website address (domain) management for administrators.
//
// Two kinds of address are supported, both through Firebase Hosting's official
// REST API (firebasehosting.googleapis.com/v1beta1), called with the Cloud
// Functions service account – never with a key in the app:
//   * "firebase" – a free <name>.web.app address. Hosting site IDs are
//     immutable, so a rename creates a NEW Hosting site, copies the live
//     release into it, and (after activation) turns the old site into a
//     path-preserving 301 redirect.
//   * "custom"   – the administrator's own domain (e.g. kitabghar.example.com)
//     attached to the live site. Hosting returns the exact DNS records to add
//     and provisions the HTTPS certificate once they resolve.
//
// The current address keeps working until the new one is verified AND answers
// over HTTPS; only then may it be activated. Every call re-checks admin rights,
// every change is audit-logged.
import { onCall, HttpsError } from "firebase-functions/v2/https";
import { onSchedule } from "firebase-functions/v2/scheduler";
import { audit, db, fail, isAdminUid, nowIso, REGION, requireAdmin } from "./lib/core";
import { APP_URL } from "./lib/email";

const opts = { region: REGION, timeoutSeconds: 300 };
const HOSTING = "https://firebasehosting.googleapis.com/v1beta1";
const PROJECT = () => process.env.GCLOUD_PROJECT ?? process.env.GCP_PROJECT ?? "bookverse-1214-13658";
const DOC = "domainConfig/current";

type Kind = "firebase" | "custom";

// ------------------------------------------------------------------ validation
const SITE_ID = /^[a-z0-9](?:[a-z0-9-]{4,28})[a-z0-9]$/;
const LABEL = /^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$/;
const RESERVED_SUFFIX = [".web.app", ".firebaseapp.com", ".googleapis.com", ".google.com", ".cloudfunctions.net", ".run.app"];

/** Pure validation, exported for unit tests. Returns the normalised host or throws. */
export function normaliseAddress(kind: unknown, raw: unknown): { kind: Kind; name: string; host: string } {
  if (kind !== "firebase" && kind !== "custom") throw fail("BAD_KIND", "Choose a free .web.app address or your own domain", "invalid-argument");
  let name = String(raw ?? "").trim().toLowerCase();
  name = name.replace(/^https?:\/\//, "").replace(/\/.*$/, "").replace(/\.$/, "");
  if (kind === "firebase") {
    name = name.replace(/\.web\.app$/, "").replace(/\.firebaseapp\.com$/, "");
    if (!SITE_ID.test(name) || name.includes("--")) {
      throw fail("BAD_NAME", "Use 6–30 lowercase letters, numbers or hyphens (not at the start or end)", "invalid-argument");
    }
    return { kind, name, host: `${name}.web.app` };
  }
  if (name.length > 253 || !name.includes(".")) throw fail("BAD_DOMAIN", "Enter a full domain such as kitabghar.example.com", "invalid-argument");
  const labels = name.split(".");
  if (labels.some((l) => !LABEL.test(l))) throw fail("BAD_DOMAIN", "The domain contains invalid characters", "invalid-argument");
  if (/^[0-9]+$/.test(labels[labels.length - 1]) || labels[labels.length - 1].length < 2) throw fail("BAD_DOMAIN", "The domain needs a real top-level domain (.com, .pk …)", "invalid-argument");
  if (RESERVED_SUFFIX.some((s) => name.endsWith(s))) throw fail("BAD_DOMAIN", "That address belongs to Google – use the free .web.app option instead", "invalid-argument");
  return { kind, name, host: name };
}

// ------------------------------------------------------------------ Google APIs
async function token(): Promise<string> {
  const r = await fetch("http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token", { headers: { "Metadata-Flavor": "Google" } });
  if (!r.ok) throw fail("NO_CREDENTIALS", "The server could not obtain Google credentials");
  return ((await r.json()) as any).access_token;
}

async function api(method: string, url: string, body?: unknown): Promise<{ status: number; json: any }> {
  const res = await fetch(url, {
    method,
    headers: { Authorization: `Bearer ${await token()}`, "Content-Type": "application/json" },
    body: body === undefined ? undefined : JSON.stringify(body),
    signal: AbortSignal.timeout(30_000),
  });
  const text = await res.text();
  let json: any = {};
  try { json = text ? JSON.parse(text) : {}; } catch { json = { raw: text.slice(0, 300) }; }
  if (res.status === 403) {
    console.error("hosting api 403", url, text.slice(0, 400));
    throw fail("HOSTING_PERMISSION", "The server's service account needs the “Firebase Hosting Admin” role in Google Cloud IAM to manage addresses");
  }
  return { status: res.status, json };
}

async function waitOperation(op: any): Promise<any> {
  let cur = op;
  for (let i = 0; i < 40 && cur && !cur.done && cur.name; i++) {
    await new Promise((r) => setTimeout(r, 1500));
    cur = (await api("GET", `${HOSTING}/${cur.name}`)).json;
  }
  if (cur?.error) throw fail("HOSTING_ERROR", cur.error.message ?? "Hosting operation failed");
  return cur?.response ?? cur;
}

async function state(): Promise<Record<string, any> & { primary_site: string; primary_url: string; primary_host: string }> {
  const d: Record<string, any> = (await db.doc(DOC).get()).data() ?? {};
  const site = d.primary_site ?? PROJECT();
  const url = d.primary_url ?? APP_URL.value();
  return { ...d, primary_site: site as string, primary_url: url as string, primary_host: new URL(url).host };
}

/** The public URL of the store (used by e-mails and payment return links). */
export async function primaryUrl(): Promise<string> {
  try { return (await state()).primary_url.replace(/\/$/, ""); } catch { return APP_URL.value(); }
}

async function httpsWorks(host: string): Promise<{ ok: boolean; detail: string }> {
  try {
    const r = await fetch(`https://${host}/`, { redirect: "manual", signal: AbortSignal.timeout(15_000) });
    const body = r.status === 200 ? await r.text() : "";
    if (r.status === 200 && body.includes("flutter")) return { ok: true, detail: "HTTPS OK – the store loads" };
    return { ok: false, detail: `HTTPS answered ${r.status}` };
  } catch (e: any) {
    return { ok: false, detail: `HTTPS not reachable yet (${String(e?.cause?.code ?? e?.message ?? e).slice(0, 80)})` };
  }
}

async function availability(kind: Kind, name: string, host: string, site: string): Promise<{ available: boolean; reason: string }> {
  if (kind === "firebase") {
    const r = await api("POST", `${HOSTING}/projects/${PROJECT()}/sites?siteId=${encodeURIComponent(name)}&validateOnly=true`, {});
    if (r.status < 300) return { available: true, reason: `${host} is available` };
    const msg = String(r.json?.error?.message ?? "");
    if (r.status === 409 || /exist|taken|reserved|unavailable/i.test(msg)) return { available: false, reason: `${host} is already taken – try another name` };
    return { available: false, reason: msg || `Not available (${r.status})` };
  }
  const r = await api("POST", `${HOSTING}/projects/${PROJECT()}/sites/${site}/customDomains?customDomainId=${encodeURIComponent(host)}&validateOnly=true`, {});
  if (r.status < 300) return { available: true, reason: `${host} can be connected` };
  const msg = String(r.json?.error?.message ?? "");
  if (r.status === 409 || /exist/i.test(msg)) return { available: false, reason: `${host} is already connected to a Firebase site` };
  return { available: false, reason: msg || `Not available (${r.status})` };
}

async function addAuthorizedDomain(host: string) {
  const base = `https://identitytoolkit.googleapis.com/admin/v2/projects/${PROJECT()}/config`;
  const cur = await api("GET", base);
  const list: string[] = cur.json?.authorizedDomains ?? [];
  if (list.includes(host)) return;
  const r = await api("PATCH", `${base}?updateMask=authorizedDomains`, { authorizedDomains: [...list, host] });
  if (r.status >= 300) console.warn("authorized domain add failed", r.status, JSON.stringify(r.json).slice(0, 300));
}

// ------------------------------------------------------------------ callables
export const adminDomainOverview = onCall(opts, async (req) => {
  await requireAdmin(req);
  const s = await state();
  return { primary_url: s.primary_url, primary_host: s.primary_host, primary_site: s.primary_site, pending: s.pending ?? null, history: (s.history ?? []).slice(-10) };
});

export const adminDomainCheck = onCall(opts, async (req) => {
  await requireAdmin(req);
  const { kind, name, host } = normaliseAddress(req.data?.kind, req.data?.name);
  const s = await state();
  if (host === s.primary_host) return { ok: false, host, reason: "That is already the live address", current_url: s.primary_url, proposed_url: `https://${host}` };
  const a = await availability(kind, name, host, s.primary_site);
  return { ok: a.available, host, reason: a.reason, current_url: s.primary_url, proposed_url: `https://${host}`, kind };
});

async function startChange(actor: string, kind: Kind, name: string, host: string, autoActivate: boolean) {
  const s = await state();
  if (s.pending && !["cancelled", "active"].includes(s.pending.status)) throw fail("PENDING", "Finish or cancel the address change already in progress");
  const a = await availability(kind, name, host, s.primary_site);
  if (!a.available) throw fail("UNAVAILABLE", a.reason);

  let site = s.primary_site;
  if (kind === "firebase") {
    const created = await api("POST", `${HOSTING}/projects/${PROJECT()}/sites?siteId=${encodeURIComponent(name)}`, {});
    if (created.status >= 300) throw fail("HOSTING_ERROR", created.json?.error?.message ?? "Could not create the new address");
    site = name;
    // copy the live release of the current site into the new one
    const rel = await api("GET", `${HOSTING}/sites/${s.primary_site}/releases?pageSize=1`);
    const version = rel.json?.releases?.[0]?.version?.name;
    if (!version) throw fail("HOSTING_ERROR", "Could not find the live release to copy");
    const op = await api("POST", `${HOSTING}/sites/${site}/versions:clone`, { sourceVersion: version, finalize: true });
    const cloned = await waitOperation(op.json);
    const vName = cloned?.name;
    if (!vName) throw fail("HOSTING_ERROR", "Copying the website to the new address failed");
    const r2 = await api("POST", `${HOSTING}/sites/${site}/releases?versionName=${encodeURIComponent(vName)}`, { message: "BookVerse address change" });
    if (r2.status >= 300) throw fail("HOSTING_ERROR", r2.json?.error?.message ?? "Publishing to the new address failed");
  } else {
    const r = await api("POST", `${HOSTING}/projects/${PROJECT()}/sites/${site}/customDomains?customDomainId=${encodeURIComponent(host)}`, {});
    if (r.status >= 300) throw fail("HOSTING_ERROR", r.json?.error?.message ?? "Could not connect the domain");
  }
  await addAuthorizedDomain(host).catch((e) => console.warn("auth domains", e));
  const pending = { kind, name, host, site, url: `https://${host}`, status: "verifying", auto_activate: autoActivate, requested_by: actor, requested_at: nowIso(), from_url: s.primary_url, from_site: s.primary_site };
  await db.doc(DOC).set({ primary_url: s.primary_url, primary_site: s.primary_site, pending }, { merge: true });
  await audit(actor, "domain.start", "domain", host, { url: s.primary_url }, pending);
  return pending;
}

export const adminDomainStart = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const { kind, name, host } = normaliseAddress(req.data?.kind, req.data?.name);
  if (String(req.data?.confirm_host ?? "") !== host) throw fail("CONFIRM", "Type the new address to confirm the change", "invalid-argument");
  const pending = await startChange(actor, kind, name, host, req.data?.auto_activate === true);
  return { ok: true, pending };
});

/** Turns a store name into .web.app name candidates: "Kitab Ghar" → kitabghar, kitab-ghar, kitabghar-store … */
export function slugCandidates(title: string): string[] {
  const words = String(title ?? "").toLowerCase().normalize("NFKD").replace(/[^a-z0-9\s-]/g, " ").split(/[\s-]+/).filter(Boolean);
  if (!words.length) return [];
  const joined = words.join(""), dashed = words.join("-");
  const out: string[] = [];
  const add = (v: string) => {
    const x = v.replace(/-+/g, "-").replace(/^-|-$/g, "").slice(0, 30).replace(/-$/, "");
    if (x.length >= 6 && SITE_ID.test(x) && !x.includes("--") && !out.includes(x)) out.push(x);
  };
  for (const base of [joined, dashed]) {
    add(base);
    for (const suf of ["store", "books", "pk", "online", "shop"]) add(`${base}-${suf}`);
  }
  for (let i = 1; i <= 9; i++) add(`${joined}-${i}`);
  return out;
}

/** Name changed in the admin panel → find a free matching .web.app address and move the store there automatically. */
export const adminDomainFromTitle = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const title = String(req.data?.title ?? "").trim();
  const cands = slugCandidates(title);
  if (!cands.length) throw fail("BAD_NAME", "The name needs some English letters or numbers to build an address from", "invalid-argument");
  const s = await state();
  if (cands.some((c) => `${c}.web.app` === s.primary_host)) return { ok: true, unchanged: true, url: s.primary_url };
  let chosen: string | null = null;
  for (const c of cands) {
    const a = await availability("firebase", c, `${c}.web.app`, s.primary_site);
    if (a.available) { chosen = c; break; }
  }
  if (!chosen) throw fail("UNAVAILABLE", "No matching .web.app address is free – choose one manually below");
  if (req.data?.preview === true) return { ok: true, preview: true, host: `${chosen}.web.app`, current_url: s.primary_url, proposed_url: `https://${chosen}.web.app` };
  const pending = await startChange(actor, "firebase", chosen, `${chosen}.web.app`, true);
  return { ok: true, pending };
});

/** Re-reads Hosting's view of the pending address: DNS records, ownership, certificate, and a live HTTPS probe. */
async function inspect(p: any) {
  const out: any = { checked_at: nowIso(), records: [], host_state: null, ownership_state: null, cert_state: null, issues: [] };
  if (p.kind === "custom") {
    const r = await api("GET", `${HOSTING}/projects/${PROJECT()}/sites/${p.site}/customDomains/${encodeURIComponent(p.host)}`);
    if (r.status >= 300) throw fail("HOSTING_ERROR", r.json?.error?.message ?? "Could not read the domain status");
    const d = r.json;
    out.host_state = d.hostState ?? null;
    out.ownership_state = d.ownershipState ?? null;
    out.cert_state = d.cert?.state ?? null;
    out.issues = (d.issues ?? []).map((i: any) => String(i.message ?? "")).filter(Boolean).slice(0, 5);
    for (const set of d.requiredDnsUpdates?.desired ?? []) {
      for (const rec of set.records ?? []) {
        if (rec.requiredAction && rec.requiredAction !== "NONE") out.records.push({ action: rec.requiredAction, type: rec.type, host: rec.domainName, value: rec.rdata });
      }
    }
    // certificate verification records (ACME) are listed under cert.verification
    const dnsVer = d.cert?.verification?.dns?.desired ?? [];
    for (const set of dnsVer) for (const rec of set.records ?? []) {
      if (rec.requiredAction && rec.requiredAction !== "NONE") out.records.push({ action: rec.requiredAction, type: rec.type, host: rec.domainName, value: rec.rdata });
    }
  } else {
    out.host_state = "HOST_ACTIVE";
    out.ownership_state = "OWNERSHIP_ACTIVE";
    out.cert_state = "CERT_ACTIVE";
  }
  const h = await httpsWorks(p.host);
  out.https_ok = h.ok;
  out.https_detail = h.detail;
  out.verified = h.ok && out.host_state === "HOST_ACTIVE" && out.ownership_state === "OWNERSHIP_ACTIVE" && (out.cert_state === "CERT_ACTIVE" || p.kind === "firebase");
  return out;
}

export const adminDomainStatus = onCall(opts, async (req) => {
  await requireAdmin(req);
  const s = await state();
  const p = s.pending;
  if (!p || ["cancelled", "active"].includes(p.status)) return { pending: p ?? null };
  const st = await inspect(p);
  if (st.verified && p.auto_activate) {
    await activate(await requireAdmin(req), s, p, st);
    return { pending: { ...p, ...st, status: "active" }, activated: true };
  }
  const next = { ...p, ...st, status: st.verified ? "verified" : "verifying" };
  await db.doc(DOC).set({ pending: next }, { merge: true });
  return { pending: next };
});

async function activate(actor: string, s: Awaited<ReturnType<typeof state>>, p: any, st: any) {
  const fromUrl = s.primary_url, fromHost = s.primary_host, fromSite = s.primary_site;
  const newUrl = `https://${p.host}`;

  // 1) old address → 301 to the same path on the new address
  if (p.kind === "firebase" && p.site !== fromSite) {
    const v = await api("POST", `${HOSTING}/sites/${fromSite}/versions`, {
      config: { redirects: [{ regex: "^/(.*)$", statusCode: 301, location: `${newUrl}/:1` }] },
    });
    if (v.status >= 300) throw fail("HOSTING_ERROR", v.json?.error?.message ?? "Could not prepare the redirect");
    const vName = v.json.name;
    const fin = await api("PATCH", `${HOSTING}/${vName}?updateMask=status`, { status: "FINALIZED" });
    if (fin.status >= 300) throw fail("HOSTING_ERROR", fin.json?.error?.message ?? "Could not finalise the redirect");
    const rel = await api("POST", `${HOSTING}/sites/${fromSite}/releases?versionName=${encodeURIComponent(vName)}`, { message: `Moved to ${newUrl}` });
    if (rel.status >= 300) throw fail("HOSTING_ERROR", rel.json?.error?.message ?? "Could not publish the redirect");
  }
  // (custom domain on the same site: the old address keeps serving the store and
  // the web app itself forwards visitors to the primary address – see index.html)

  // 2) record the new primary address for e-mails, payment returns and the apps
  const olds = [fromHost, ...(fromHost.endsWith(".web.app") ? [fromHost.replace(/\.web\.app$/, ".firebaseapp.com")] : [])];
  const previous = [...new Set([...(s.previous_hosts ?? []), ...olds])].filter((h) => h !== p.host);
  const history = [...(s.history ?? []), { from: fromUrl, to: newUrl, by: actor, at: nowIso(), kind: p.kind }];
  await db.doc(DOC).set({ primary_url: newUrl, primary_site: p.site, previous_hosts: previous, history, pending: { ...p, ...st, status: "active", activated_at: nowIso() } }, { merge: true });
  const domain = { url: newUrl, host: p.host, site: p.site, previous_hosts: previous };
  await db.doc("siteConfig/live").set({ domain }, { merge: true });
  const draft = db.doc("siteConfig/draft");
  if ((await draft.get()).exists) await draft.set({ domain }, { merge: true });
  await audit(actor, "domain.activate", "domain", p.host, { url: fromUrl }, { url: newUrl });
  return { ok: true, primary_url: newUrl, redirected_from: fromUrl };
}

export const adminDomainActivate = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const s = await state();
  const p = s.pending;
  if (!p || p.status === "cancelled" || p.status === "active") throw fail("NO_PENDING", "There is no address change to activate");
  // never trust the stored flag – verify again right now
  const st = await inspect(p);
  if (!st.verified) throw fail("NOT_VERIFIED", `The new address is not ready yet: ${st.https_detail}`);
  return activate(actor, s, p, st);
});

/** Auto-activation (name-driven renames): runs every 5 minutes until the new address works over HTTPS. */
export const domainAutoActivate = onSchedule({ region: REGION, schedule: "every 5 minutes", timeoutSeconds: 300 }, async () => {
  const s = await state();
  const p = s.pending;
  if (!p || p.status !== "verifying" && p.status !== "verified" || !p.auto_activate) return;
  // the admin who started it must still be an administrator
  if (!(await isAdminUid(p.requested_by))) {
    await db.doc(DOC).set({ pending: { ...p, auto_activate: false, note: "Requester is no longer an administrator" } }, { merge: true });
    return;
  }
  const st = await inspect(p);
  if (!st.verified) {
    await db.doc(DOC).set({ pending: { ...p, ...st } }, { merge: true });
    return;
  }
  await activate(p.requested_by, s, p, st);
});

export const adminDomainCancel = onCall(opts, async (req) => {
  const actor = await requireAdmin(req);
  const s = await state();
  const p = s.pending;
  if (!p || ["cancelled", "active"].includes(p.status)) throw fail("NO_PENDING", "There is no address change in progress");
  if (p.kind === "custom") {
    const r = await api("DELETE", `${HOSTING}/projects/${PROJECT()}/sites/${p.site}/customDomains/${encodeURIComponent(p.host)}`);
    if (r.status >= 300 && r.status !== 404) console.warn("custom domain delete", r.status, JSON.stringify(r.json).slice(0, 200));
  }
  // a newly created .web.app site is left in place (it holds only a copy of the store) so the name stays reserved
  await db.doc(DOC).set({ pending: { ...p, status: "cancelled", cancelled_at: nowIso(), cancelled_by: actor } }, { merge: true });
  await audit(actor, "domain.cancel", "domain", p.host, p, null);
  return { ok: true };
});

export { HttpsError };
