// Pure payment logic (no Firestore) – unit-tested in test/payments.test.ts.
import { createHmac, randomBytes, timingSafeEqual } from "crypto";

export const PAYMENT_STATUSES = [
  "pending", "awaiting_customer_approval", "processing", "verifying", "paid", "failed",
  "cancelled", "expired", "refunded", "partially_refunded", "requires_reconciliation",
] as const;
export type PaymentStatus = (typeof PAYMENT_STATUSES)[number];

export const ONLINE_METHODS = ["credit_card", "debit_card", "jazzcash", "easypaisa", "bank_transfer", "other_wallet", "sandbox"] as const;
export type OnlineMethod = (typeof ONLINE_METHODS)[number];
export const ALL_METHODS = [...ONLINE_METHODS, "cod"] as const;
export const WALLET_METHODS: readonly string[] = ["jazzcash", "easypaisa", "other_wallet"];
export const CARD_METHODS: readonly string[] = ["credit_card", "debit_card"];

/** Old clients used "card"; it maps to credit_card. */
export const normalizeMethod = (m: string) => (m === "card" ? "credit_card" : m);

export const METHOD_LABELS: Record<string, string> = {
  credit_card: "Credit Card", debit_card: "Debit Card", jazzcash: "JazzCash", easypaisa: "Easypaisa",
  bank_transfer: "Bank Transfer", other_wallet: "Other mobile wallet", sandbox: "Sandbox payment", cod: "Cash on Delivery",
};

/** Allowed transitions. "paid" can only be reached from a live attempt state (never from cancelled/expired:
 *  a late success there becomes requires_reconciliation so it is never silently fulfilled). */
const T: Record<PaymentStatus, PaymentStatus[]> = {
  pending: ["awaiting_customer_approval", "processing", "verifying", "paid", "failed", "cancelled", "expired"],
  awaiting_customer_approval: ["processing", "verifying", "paid", "failed", "cancelled", "expired"],
  processing: ["awaiting_customer_approval", "verifying", "paid", "failed", "cancelled", "expired"],
  verifying: ["paid", "failed", "expired", "requires_reconciliation", "processing"],
  paid: ["refunded", "partially_refunded", "requires_reconciliation"],
  failed: ["pending", "awaiting_customer_approval", "processing", "requires_reconciliation"],
  cancelled: ["pending", "awaiting_customer_approval", "processing", "requires_reconciliation"],
  expired: ["pending", "awaiting_customer_approval", "processing", "requires_reconciliation"],
  partially_refunded: ["refunded", "partially_refunded"],
  refunded: [],
  requires_reconciliation: ["paid", "refunded", "failed"],
};
export const canTransition = (from: string, to: string) => (T[from as PaymentStatus] ?? []).includes(to as PaymentStatus);
export const isFinalPaid = (s: string) => ["paid", "partially_refunded", "refunded"].includes(s);
export const isRetryable = (s: string) => ["failed", "cancelled", "expired", "pending"].includes(s);
export const isOpenAttempt = (s: string) => ["pending", "awaiting_customer_approval", "processing", "verifying"].includes(s);

/** Pakistani mobile: 03XXXXXXXXX, +923XXXXXXXXX, 923XXXXXXXXX or 00923XXXXXXXXX. Returns canonical 03XXXXXXXXX or null. */
export function normalizePkMobile(input: string): string | null {
  const d = String(input ?? "").replace(/[\s\-()]/g, "");
  const m = d.match(/^(?:\+92|0092|92|0)(3\d{9})$/);
  return m ? `0${m[1]}` : null;
}
export const maskMobile = (canonical: string) => `${canonical.slice(0, 4)} ***${canonical.slice(-4)}`;

/** Unique, human-friendly payment reference: BVP-YYYYMMDD-XXXXXXXX. */
export function paymentReference(now = new Date()): string {
  const d = now.toISOString().slice(0, 10).replace(/-/g, "");
  return `BVP-${d}-${randomBytes(4).toString("hex").toUpperCase()}`;
}

export const randomRef = (n = 10) => randomBytes(Math.ceil(n / 2)).toString("hex").toUpperCase().slice(0, n);
export const hmacHex = (secret: string, body: string) => createHmac("sha256", secret).update(body).digest("hex");
export function safeEqual(a: string, b: string): boolean {
  const x = Buffer.from(String(a)), y = Buffer.from(String(b));
  return x.length === y.length && timingSafeEqual(x, y);
}

/** Normalised gateway notification (sandbox format; production adapters map their payload to this). */
export interface GatewayEvent {
  event_id: string;
  merchant_id: string;
  reference: string;
  gateway_txn_id: string | null;
  amount_paisa: number;
  currency: string;
  status: "PAID" | "FAILED" | "PENDING" | "EXPIRED";
  reason?: string | null;
  timestamp: string;
}

export type WebhookCheck = { ok: true; event: GatewayEvent } | { ok: false; code: string; message: string };

/** Signature + shape + merchant checks. Amount/currency/order are checked against the stored payment later. */
export function verifyWebhook(raw: string, signature: string, secret: string, expectedMerchant: string): WebhookCheck {
  if (!signature || !safeEqual(hmacHex(secret, raw), signature)) return { ok: false, code: "BAD_SIGNATURE", message: "Invalid webhook signature" };
  let e: GatewayEvent;
  try { e = JSON.parse(raw); } catch { return { ok: false, code: "BAD_PAYLOAD", message: "Payload is not JSON" }; }
  for (const k of ["event_id", "merchant_id", "reference", "amount_paisa", "currency", "status"] as const) {
    if (e[k] === undefined || e[k] === null || e[k] === "") return { ok: false, code: "BAD_PAYLOAD", message: `Missing ${k}` };
  }
  if (e.merchant_id !== expectedMerchant) return { ok: false, code: "BAD_MERCHANT", message: "Unknown merchant" };
  if (!Number.isInteger(e.amount_paisa) || e.amount_paisa <= 0) return { ok: false, code: "BAD_AMOUNT", message: "Invalid amount" };
  if (!["PAID", "FAILED", "PENDING", "EXPIRED"].includes(e.status)) return { ok: false, code: "BAD_STATUS", message: "Unknown status" };
  return { ok: true, event: e };
}

/** Compares what the gateway says with what we expect. */
export function matchesPayment(e: { amount_paisa: number; currency: string; reference: string }, p: { amount_paisa: number; currency: string; reference: string }) {
  if (e.reference !== p.reference) return { ok: false, code: "REFERENCE_MISMATCH" };
  if (e.currency !== "PKR" || p.currency !== "PKR") return { ok: false, code: "CURRENCY_MISMATCH" };
  if (e.amount_paisa !== p.amount_paisa) return { ok: false, code: "AMOUNT_MISMATCH" };
  return { ok: true, code: "OK" };
}

/** Status-check throttling: at most one gateway inquiry every `gapMs`, and `max` per payment. */
export function rateLimit(lastCheckedMs: number | null, count: number, nowMs: number, gapMs = 8000, max = 40) {
  if (count >= max) return { allowed: false, code: "RATE_LIMITED", retry_after_ms: null as number | null };
  if (lastCheckedMs && nowMs - lastCheckedMs < gapMs) return { allowed: false, code: "TOO_SOON", retry_after_ms: gapMs - (nowMs - lastCheckedMs) };
  return { allowed: true, code: "OK", retry_after_ms: 0 };
}

/** Refund maths in paisa. */
export function refundPlan(paidPaisa: number, alreadyRefundedPaisa: number, requestedPaisa?: number | null) {
  const remaining = paidPaisa - alreadyRefundedPaisa;
  const amount = requestedPaisa ?? remaining;
  if (remaining <= 0) return { ok: false, code: "NOTHING_TO_REFUND", amount: 0, status: "refunded" as const };
  if (!Number.isInteger(amount) || amount <= 0 || amount > remaining) return { ok: false, code: "INVALID_REFUND_AMOUNT", amount: 0, status: null };
  return { ok: true, code: "OK", amount, status: (amount === remaining ? "refunded" : "partially_refunded") as "refunded" | "partially_refunded" };
}

/** JazzCash "pp_SecureHash": HMAC-SHA256 (key = integrity salt) over the integrity salt followed by the values of all
 *  non-empty pp_* fields sorted by field name, joined with "&". Output upper-case hex. (Per JazzCash merchant docs.) */
export function jazzCashSecureHash(fields: Record<string, string | number | null | undefined>, integritySalt: string): string {
  const values = Object.keys(fields)
    .filter((k) => k.toLowerCase().startsWith("pp_") && k !== "pp_SecureHash" && fields[k] !== null && fields[k] !== undefined && String(fields[k]) !== "")
    .sort()
    .map((k) => String(fields[k]));
  const message = [integritySalt, ...values].join("&");
  return createHmac("sha256", integritySalt).update(message).digest("hex").toUpperCase();
}

/** Sandbox card tokens are created on the device; the server only ever sees the token, brand and last 4 digits. */
export function parseSandboxCardToken(token: string): { scenario: string } | null {
  const m = String(token ?? "").match(/^sbx_tok_(success|declined|insufficient_funds|expired_card|three_ds)_[a-z0-9]{8,}$/);
  return m ? { scenario: m[1] } : null;
}
