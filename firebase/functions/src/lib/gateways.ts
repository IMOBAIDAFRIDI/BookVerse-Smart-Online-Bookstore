// Payment gateway adapters.
//
// SANDBOX: a complete simulated gateway. It keeps its own ledger in `sandboxGateway/{reference}` (like a real
// provider's database), sends HMAC-signed server-to-server notifications, and answers status inquiries from that
// ledger. No real money moves and no real credentials are accepted.
//
// PRODUCTION: adapters for JazzCash, Easypaisa and a card gateway. They need genuine merchant credentials
// (Secret Manager) and the endpoint URLs from the merchant portal (settings/paymentGateways). They are NOT tested
// against live merchant accounts – see docs/PAYMENT_GATEWAY_SETUP.md. Until configured they refuse to run.
import { db, fail, nowIso } from "./core";
import { GatewayEvent, hmacHex, jazzCashSecureHash, METHOD_LABELS, randomRef } from "./paymentCore";

export const SANDBOX_MERCHANT_ID = "BOOKVERSE-SANDBOX";

export interface AttemptInfo {
  payment_id: string;
  reference: string;
  method: string;
  amount_paisa: number;
  currency: "PKR";
  mobile?: string | null; // canonical 03XXXXXXXXX – used only for the request, never stored unmasked
  card_token?: string | null;
  card_scenario?: string | null;
  expires_at: string;
}
export interface InitiateResult { status: "awaiting_customer_approval" | "processing" | "failed"; gateway_txn_id: string | null; message: string; redirect_url?: string | null }
export interface InquiryResult { status: "PAID" | "FAILED" | "PENDING" | "EXPIRED" | "NOT_FOUND"; gateway_txn_id: string | null; amount_paisa: number | null; currency: string | null; reason?: string | null }
export interface RefundResult { ok: boolean; refund_id: string | null; message: string }

export interface Gateway {
  name: string;
  environment: "sandbox" | "production";
  initiate(a: AttemptInfo): Promise<InitiateResult>;
  inquire(reference: string): Promise<InquiryResult>;
  refund(reference: string, amountPaisa: number, reason: string): Promise<RefundResult>;
}

// ------------------------------------------------------------------ sandbox
export class SandboxGateway implements Gateway {
  name = "BookVerse Sandbox Gateway";
  environment = "sandbox" as const;

  async initiate(a: AttemptInfo): Promise<InitiateResult> {
    const txn = `SBX-${randomRef(10)}`;
    const base = { reference: a.reference, payment_id: a.payment_id, method: a.method, amount_paisa: a.amount_paisa, currency: a.currency,
      merchant_id: SANDBOX_MERCHANT_ID, gateway_txn_id: txn, created_at: nowIso(), expires_at: a.expires_at, refunded_paisa: 0, is_sandbox: true };
    if (a.card_scenario) {
      // Card: authorise immediately unless the test card asks for 3-D Secure.
      if (a.card_scenario === "three_ds") {
        await db.doc(`sandboxGateway/${a.reference}`).set({ ...base, state: "PENDING", needs_3ds: true });
        return { status: "awaiting_customer_approval", gateway_txn_id: txn, message: "3-D Secure verification required by the card issuer (sandbox)." };
      }
      const ok = a.card_scenario === "success";
      const reason = { declined: "Card declined by issuer", insufficient_funds: "Insufficient funds", expired_card: "Card expired" }[a.card_scenario] ?? null;
      await db.doc(`sandboxGateway/${a.reference}`).set({ ...base, state: ok ? "PAID" : "FAILED", reason, decided_at: nowIso() });
      return { status: "processing", gateway_txn_id: txn, message: ok ? "Authorised (sandbox)" : reason ?? "Declined" };
    }
    await db.doc(`sandboxGateway/${a.reference}`).set({ ...base, state: "PENDING" });
    const who = { jazzcash: "JazzCash app", easypaisa: "Easypaisa app", other_wallet: "wallet app", bank_transfer: "banking app", sandbox: "sandbox simulator" }[a.method] ?? "app";
    return { status: "awaiting_customer_approval", gateway_txn_id: txn, message: `Please approve the payment in your ${who}.` };
  }

  async inquire(reference: string): Promise<InquiryResult> {
    const d = (await db.doc(`sandboxGateway/${reference}`).get()).data();
    if (!d) return { status: "NOT_FOUND", gateway_txn_id: null, amount_paisa: null, currency: null };
    let state = d.state;
    if (state === "PENDING" && Date.parse(d.expires_at) < Date.now()) state = "EXPIRED";
    return { status: state, gateway_txn_id: d.gateway_txn_id, amount_paisa: d.amount_paisa, currency: d.currency, reason: d.reason ?? null };
  }

  async refund(reference: string, amountPaisa: number, reason: string): Promise<RefundResult> {
    const ref = db.doc(`sandboxGateway/${reference}`);
    return db.runTransaction(async (tx) => {
      const d = (await tx.get(ref)).data();
      if (!d || d.state !== "PAID") return { ok: false, refund_id: null, message: "Transaction is not in a refundable state at the gateway" };
      if ((d.refunded_paisa ?? 0) + amountPaisa > d.amount_paisa) return { ok: false, refund_id: null, message: "Refund exceeds captured amount" };
      const id = `SBXR-${randomRef(8)}`;
      tx.update(ref, { refunded_paisa: (d.refunded_paisa ?? 0) + amountPaisa, refunds: [...(d.refunds ?? []), { id, amount_paisa: amountPaisa, reason, at: nowIso() }] });
      return { ok: true, refund_id: id, message: "Refunded (sandbox)" };
    });
  }

  /** Signed notification exactly as the gateway would POST it. */
  static signedEvent(secret: string, e: Omit<GatewayEvent, "merchant_id" | "event_id" | "timestamp"> & { event_id?: string }) {
    const body = JSON.stringify({ event_id: e.event_id ?? `evt_${randomRef(12)}`, merchant_id: SANDBOX_MERCHANT_ID, timestamp: nowIso(), ...e });
    return { body, signature: hmacHex(secret, body) };
  }
}

// ------------------------------------------------------------------ production adapters
export interface ProductionConfig {
  jazzcash?: { merchant_id: string; password: string; integrity_salt: string; wallet_url: string; inquiry_url: string; refund_url?: string; return_url: string };
  easypaisa?: { store_id: string; hash_key: string; initiate_url: string; inquiry_url: string };
  card?: { provider: string; secret_key: string };
}

const notConfigured = (what: string) =>
  fail("GATEWAY_NOT_CONFIGURED", `${what} live payments are not configured yet. Ask the administrator to add merchant credentials (see Payment Gateway Setup guide), or use Sandbox mode.`);

/** JazzCash Mobile Wallet (MWALLET) – request built per JazzCash merchant documentation (pp_* fields + pp_SecureHash).
 *  Endpoint URLs come from the merchant portal and are stored in settings/paymentGateways.production.jazzcash. */
export class JazzCashGateway implements Gateway {
  name = "JazzCash";
  environment = "production" as const;
  constructor(private cfg?: ProductionConfig["jazzcash"]) {}

  private pkTime(d: Date) {
    const t = new Date(d.getTime() + 5 * 3600e3).toISOString(); // Asia/Karachi, yyyyMMddHHmmss
    return t.slice(0, 19).replace(/[-:T]/g, "");
  }

  async initiate(a: AttemptInfo): Promise<InitiateResult> {
    const c = this.cfg;
    if (!c?.merchant_id || !c.wallet_url) throw notConfigured("JazzCash");
    const now = new Date();
    const fields: Record<string, string> = {
      pp_Version: "1.1", pp_TxnType: "MWALLET", pp_Language: "EN", pp_MerchantID: c.merchant_id, pp_Password: c.password,
      pp_TxnRefNo: a.reference.replace(/-/g, ""), pp_Amount: String(a.amount_paisa), pp_TxnCurrency: "PKR",
      pp_TxnDateTime: this.pkTime(now), pp_TxnExpiryDateTime: this.pkTime(new Date(a.expires_at)), pp_BillReference: a.payment_id.slice(0, 20),
      pp_Description: "BookVerse order", pp_MobileNumber: a.mobile ?? "", pp_ReturnURL: c.return_url,
    };
    fields.pp_SecureHash = jazzCashSecureHash(fields, c.integrity_salt);
    const res = await fetch(c.wallet_url, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(fields) });
    const j: any = await res.json().catch(() => ({}));
    // "000" = success, "157" = pending customer approval (per JazzCash response code list)
    if (j.pp_ResponseCode === "000") return { status: "processing", gateway_txn_id: j.pp_RetreivalReferenceNo ?? null, message: j.pp_ResponseMessage ?? "Approved" };
    if (j.pp_ResponseCode === "157") return { status: "awaiting_customer_approval", gateway_txn_id: j.pp_RetreivalReferenceNo ?? null, message: "Please approve the payment in your JazzCash app." };
    return { status: "failed", gateway_txn_id: null, message: j.pp_ResponseMessage ?? "JazzCash declined the request" };
  }

  async inquire(reference: string): Promise<InquiryResult> {
    const c = this.cfg;
    if (!c?.merchant_id || !c.inquiry_url) throw notConfigured("JazzCash");
    const fields: Record<string, string> = { pp_TxnRefNo: reference.replace(/-/g, ""), pp_MerchantID: c.merchant_id, pp_Password: c.password, pp_Version: "1.1" };
    fields.pp_SecureHash = jazzCashSecureHash(fields, c.integrity_salt);
    const res = await fetch(c.inquiry_url, { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(fields) });
    const j: any = await res.json().catch(() => ({}));
    const status = j.pp_PaymentResponseCode === "121" || j.pp_Status === "Completed" ? "PAID" : j.pp_ResponseCode === "000" ? "PENDING" : "FAILED";
    return { status, gateway_txn_id: j.pp_RetreivalReferenceNo ?? null, amount_paisa: j.pp_Amount ? Number(j.pp_Amount) : null, currency: "PKR", reason: j.pp_ResponseMessage ?? null };
  }

  async refund(): Promise<RefundResult> {
    if (!this.cfg?.refund_url) throw notConfigured("JazzCash refunds");
    return { ok: false, refund_id: null, message: "JazzCash refund API must be enabled on the merchant account; process from the JazzCash merchant portal." };
  }
}

/** Easypaisa and card gateways: integration points only. Real requests require the provider's merchant SDK /
 *  hosted fields and credentials, which this academic project does not have. They refuse to run. */
export class EasypaisaGateway implements Gateway {
  name = "Easypaisa"; environment = "production" as const;
  constructor(private cfg?: ProductionConfig["easypaisa"]) {}
  async initiate(): Promise<InitiateResult> { throw notConfigured("Easypaisa"); }
  async inquire(): Promise<InquiryResult> { throw notConfigured("Easypaisa"); }
  async refund(): Promise<RefundResult> { throw notConfigured("Easypaisa"); }
}
export class CardGateway implements Gateway {
  environment = "production" as const;
  constructor(public name = "Card gateway") {}
  async initiate(): Promise<InitiateResult> { throw notConfigured(this.name); }
  async inquire(): Promise<InquiryResult> { throw notConfigured(this.name); }
  async refund(): Promise<RefundResult> { throw notConfigured(this.name); }
}

export async function gatewaySettings(): Promise<{ mode: "sandbox" | "production"; enabled: Record<string, boolean>; production: ProductionConfig }> {
  const s = (await db.doc("settings/paymentGateways").get()).data() ?? {};
  return {
    mode: s.mode === "production" ? "production" : "sandbox",
    enabled: { credit_card: true, debit_card: true, jazzcash: true, easypaisa: true, bank_transfer: true, other_wallet: true, sandbox: true, cod: true, ...(s.enabled ?? {}) },
    production: s.production ?? {},
  };
}

/** Picks the gateway for a method. In production mode the sandbox is never used. */
export function gatewayFor(method: string, mode: "sandbox" | "production", prod: ProductionConfig, secrets: { jazzcashPassword?: string; jazzcashSalt?: string }): Gateway {
  if (mode === "sandbox") return new SandboxGateway();
  if (method === "sandbox") throw fail("SANDBOX_DISABLED", "Sandbox payments are disabled in production mode", "permission-denied");
  if (method === "jazzcash") return new JazzCashGateway(prod.jazzcash ? { ...prod.jazzcash, password: secrets.jazzcashPassword ?? "", integrity_salt: secrets.jazzcashSalt ?? "" } : undefined);
  if (method === "easypaisa") return new EasypaisaGateway(prod.easypaisa);
  return new CardGateway(METHOD_LABELS[method] ?? "Payment gateway");
}
