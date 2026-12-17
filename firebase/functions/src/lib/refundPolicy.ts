// Refund & Return Policy – pure calculation (no Firestore), shared by the request and approval functions.
//
// Digital (PDF): non-refundable except for missing pages / incomplete content / a corrupted file, with
// evidence; approved refunds carry a deduction (default 10 %).
// Hard copy: return/refund requests after delivery; approved refunds carry a deduction (default 25 %),
// paid after the returned book has been received and checked.
// The deduction is waived when BookVerse is at fault (shop cancellation, wrong/damaged item sent) so that
// mandatory consumer rights are never reduced – the administrator decides this per request.

export type RefundPolicyConfig = {
  pdf_deduction_percent: number;
  hard_deduction_percent: number;
  pdf_window_days: number;
  hard_window_days: number;
};

export const DEFAULT_REFUND_POLICY: RefundPolicyConfig = {
  pdf_deduction_percent: 10,
  hard_deduction_percent: 25,
  pdf_window_days: 7,
  hard_window_days: 7,
};

export const PDF_REASONS = ["missing_pages", "incomplete_content", "corrupted_file"] as const;
export const HARD_REASONS = ["damaged_on_arrival", "wrong_book", "missing_pages", "printing_defect", "changed_mind", "late_delivery", "other"] as const;
/** Reasons where the shop is at fault → admin is offered "waive deduction" by default. */
export const SHOP_FAULT_REASONS = ["damaged_on_arrival", "wrong_book", "printing_defect", "corrupted_file"];

export function policyFrom(raw: Partial<RefundPolicyConfig> | null | undefined): RefundPolicyConfig {
  const clampPct = (v: unknown, d: number) => {
    const n = Number(v);
    return Number.isFinite(n) && n >= 0 && n <= 100 ? n : d;
  };
  const clampDays = (v: unknown, d: number) => {
    const n = Math.round(Number(v));
    return Number.isFinite(n) && n >= 1 && n <= 365 ? n : d;
  };
  const r = raw ?? {};
  return {
    pdf_deduction_percent: clampPct(r.pdf_deduction_percent, DEFAULT_REFUND_POLICY.pdf_deduction_percent),
    hard_deduction_percent: clampPct(r.hard_deduction_percent, DEFAULT_REFUND_POLICY.hard_deduction_percent),
    pdf_window_days: clampDays(r.pdf_window_days, DEFAULT_REFUND_POLICY.pdf_window_days),
    hard_window_days: clampDays(r.hard_window_days, DEFAULT_REFUND_POLICY.hard_window_days),
  };
}

export type RefundItemIn = { book_id: string; format: "hard" | "pdf"; title?: string; title_snapshot?: string; quantity: number; line_total: number };
export type RefundLine = {
  key: string; book_id: string; format: "hard" | "pdf"; title: string; quantity: number;
  paid_paisa: number; deduction_percent: number; deduction_paisa: number; refund_paisa: number;
};
export type RefundQuote = { lines: RefundLine[]; paid_paisa: number; deduction_paisa: number; refund_paisa: number };

export const itemKey = (i: { book_id: string; format: string }) => `${i.book_id}_${i.format}`;
const paisa = (rupees: number) => Math.round(Number(rupees) * 100);

/**
 * What the customer actually paid for each selected line: coupon discounts are spread over the goods in
 * proportion to their line totals; the delivery charge is not part of an item refund.
 */
export function quoteRefund(
  order: { subtotal: number; delivery_fee: number; grand_total: number; order_items: RefundItemIn[] },
  keys: string[],
  policy: PolicyInput,
  waiveDeduction = false,
): RefundQuote {
  const cfg = policyFrom(policy as RefundPolicyConfig);
  const goodsPaid = Math.max(0, paisa(order.grand_total) - paisa(order.delivery_fee ?? 0));
  const subtotal = paisa(order.subtotal);
  const ratio = subtotal > 0 ? Math.min(1, goodsPaid / subtotal) : 0;
  const wanted = new Set(keys);
  const lines: RefundLine[] = [];
  for (const i of order.order_items) {
    const key = itemKey(i);
    if (!wanted.has(key)) continue;
    const paid = Math.round(paisa(i.line_total) * ratio);
    const pct = waiveDeduction ? 0 : i.format === "pdf" ? cfg.pdf_deduction_percent : cfg.hard_deduction_percent;
    const deduction = Math.round((paid * pct) / 100);
    lines.push({ key, book_id: i.book_id, format: i.format, title: i.title ?? i.title_snapshot ?? "", quantity: i.quantity, paid_paisa: paid,
      deduction_percent: pct, deduction_paisa: deduction, refund_paisa: paid - deduction });
  }
  const sum = (f: (l: RefundLine) => number) => lines.reduce((a, l) => a + f(l), 0);
  return { lines, paid_paisa: sum((l) => l.paid_paisa), deduction_paisa: sum((l) => l.deduction_paisa), refund_paisa: sum((l) => l.refund_paisa) };
}
type PolicyInput = Partial<RefundPolicyConfig> | null | undefined;

/** Is this line still inside its request window and in an eligible state? Returns an error code or null. */
export function lineEligibility(
  item: { format: "hard" | "pdf"; refund_status?: string | null },
  order: { status?: string | null; delivered_at?: string | null; paid_at?: string | null; created_at: string },
  reason: string,
  evidenceCount: number,
  policy: RefundPolicyConfig,
  now = Date.now(),
): string | null {
  if (item.refund_status && item.refund_status !== "rejected") return "ALREADY_REQUESTED";
  if (item.format === "pdf") {
    if (!(PDF_REASONS as readonly string[]).includes(reason)) return "PDF_NOT_REFUNDABLE";
    if (evidenceCount < 1) return "EVIDENCE_REQUIRED";
    const from = Date.parse(order.paid_at ?? order.created_at);
    if (now - from > policy.pdf_window_days * 86400e3) return "WINDOW_CLOSED";
    return null;
  }
  if (!(HARD_REASONS as readonly string[]).includes(reason)) return "BAD_REASON";
  if (order.status !== "delivered") return "NOT_DELIVERED";
  const from = Date.parse(order.delivered_at ?? order.created_at);
  if (now - from > policy.hard_window_days * 86400e3) return "WINDOW_CLOSED";
  return null;
}
