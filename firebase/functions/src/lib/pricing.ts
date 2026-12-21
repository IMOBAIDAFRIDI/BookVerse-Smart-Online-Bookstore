// BookVerse pricing rules (server side, authoritative).
// All arithmetic is done in integer PAISA to avoid floating-point errors.
// Mandatory rule: PDF price = exactly 50 % of the hard-copy price.

export type PriceStatus = "unverified" | "verified" | "demo";
export type Format = "hard" | "pdf";

export const toPaisa = (rupees: number): number => Math.round(rupees * 100);
export const toRupees = (paisa: number): number => paisa / 100;

export interface HardPrices {
  hardOriginal: number | null; // genuine reference price (rupees)
  hardSelling: number;         // rupees
  status: PriceStatus;
  source?: string | null;
  pdfReferenceConfirmed?: boolean;
}

/** Same rules as the admin form. */
export function validatePrices(p: HardPrices): string[] {
  const e: string[] = [];
  const oneDecimal = (v: number) => Math.abs(Math.round(v * 10) - v * 10) < 1e-9;
  if (!(p.hardSelling > 0)) e.push("Selling price must be greater than zero");
  if (p.hardOriginal != null && !(p.hardOriginal > 0)) e.push("Original price must be greater than zero");
  if (p.hardOriginal != null && p.hardSelling > p.hardOriginal) e.push("Selling price cannot exceed the original price");
  if (!oneDecimal(p.hardSelling) || (p.hardOriginal != null && !oneDecimal(p.hardOriginal))) e.push("Use at most one decimal place so the PDF price stays exactly 50%");
  if (p.status !== "unverified" && p.hardOriginal == null) e.push("A discount needs a genuine original price");
  if (p.status === "verified" && !(p.source ?? "").trim()) e.push("Enter the source used to verify the original price");
  return e;
}

/** Derived price fields stored on the book document (PDF never entered by hand). */
export function derivePrices(p: HardPrices) {
  const hs = toPaisa(p.hardSelling);
  const ho = p.hardOriginal == null ? null : toPaisa(p.hardOriginal);
  const discount = ho == null || ho === 0 ? 0 : Math.round(((ho - hs) / ho) * 10000) / 100;
  return {
    hard_selling_price: toRupees(hs),
    hard_original_price: ho == null ? null : toRupees(ho),
    pdf_selling_price: toRupees(hs / 2),
    pdf_original_price: ho == null ? null : toRupees(ho / 2),
    discount_percent: discount,
    price_status: p.status,
    pdf_reference_confirmed: !!p.pdfReferenceConfirmed,
  };
}

export interface BookPriceDoc {
  hard_selling_price: number; hard_original_price: number | null; pdf_selling_price: number; pdf_original_price: number | null;
  discount_percent: number; price_status: PriceStatus; pdf_reference_confirmed?: boolean;
}

/** Unit price + genuine reference price for one format (paisa). */
export function formatPrice(b: BookPriceDoc, f: Format): { unit: number; original: number; discountPercent: number } {
  const unit = toPaisa(f === "hard" ? b.hard_selling_price : b.pdf_selling_price);
  let original = unit;
  if (b.price_status !== "unverified" && b.hard_original_price != null) {
    if (f === "hard") original = toPaisa(b.hard_original_price);
    else if (b.pdf_reference_confirmed && b.pdf_original_price != null) original = toPaisa(b.pdf_original_price);
  }
  return { unit, original, discountPercent: original > unit ? b.discount_percent : 0 };
}

export interface Coupon {
  code: string; discount_type: "percent" | "fixed"; value: number; min_order: number; max_discount: number | null;
  applies_to: "all" | "hard" | "pdf"; is_active: boolean; starts_at?: string | null; ends_at?: string | null;
  usage_limit?: number | null; times_used?: number; per_user_limit?: number; user_id?: string | null;
}

export interface QuoteLine { bookId: string; title: string; cover: string | null; format: Format; quantity: number; unit: number; original: number; discountPercent: number }

/** Cart totals in paisa: delivery only for hard copies, coupon rules, savings. */
/**
 * Splits a coupon discount over the lines it actually applies to (largest-remainder, paisa).
 * Lines of a format the coupon does not cover get 0.
 */
export function allocateCoupon(lineTotals: { format: Format | string; total: number }[], appliesTo: string | null | undefined, discount: number): number[] {
  const eligible = lineTotals.map((l) => (appliesTo === "hard" || appliesTo === "pdf" ? l.format === appliesTo : true));
  const base = lineTotals.reduce((a, l, i) => a + (eligible[i] ? l.total : 0), 0);
  if (discount <= 0 || base <= 0) return lineTotals.map(() => 0);
  const exact = lineTotals.map((l, i) => (eligible[i] ? (discount * l.total) / base : 0));
  const out = exact.map(Math.floor);
  let left = discount - out.reduce((a, b) => a + b, 0);
  const order = exact.map((v, i) => [v - Math.floor(v), i] as const).filter(([, i]) => eligible[i]).sort((a, b) => b[0] - a[0]);
  for (let k = 0; left > 0 && order.length; k = (k + 1) % order.length, left--) out[order[k][1]]++;
  return out;
}

export function computeTotals(lines: QuoteLine[], opts: { deliveryFee: number; freeThreshold: number; coupon?: Coupon | null; couponUsesByUser?: number; now?: Date }) {
  let sub = 0, subOrig = 0, hardSub = 0, pdfSub = 0, hasHard = false, hasPdf = false;
  for (const l of lines) {
    const q = l.format === "pdf" ? 1 : l.quantity;
    sub += l.unit * q; subOrig += l.original * q;
    if (l.format === "hard") { hasHard = true; hardSub += l.unit * q; } else { hasPdf = true; pdfSub += l.unit * q; }
  }
  const delivery = hasHard && hardSub < opts.freeThreshold ? opts.deliveryFee : 0;
  let couponDiscount = 0; let couponError: string | null = null;
  const c = opts.coupon;
  if (c) {
    const now = opts.now ?? new Date();
    if (!c.is_active) couponError = "Invalid coupon code";
    else if ((c.starts_at && now < new Date(c.starts_at)) || (c.ends_at && now > new Date(c.ends_at))) couponError = "This coupon has expired";
    else if (c.usage_limit != null && (c.times_used ?? 0) >= c.usage_limit) couponError = "This coupon has reached its usage limit";
    else if ((opts.couponUsesByUser ?? 0) >= (c.per_user_limit ?? 1)) couponError = "You have already used this coupon";
    else if (sub < toPaisa(c.min_order)) couponError = `Minimum order for this coupon is Rs. ${c.min_order.toLocaleString("en-US")}`;
    else {
      const applicable = c.applies_to === "hard" ? hardSub : c.applies_to === "pdf" ? pdfSub : sub;
      if (applicable <= 0) couponError = "This coupon does not apply to the items in your cart";
      else {
        couponDiscount = c.discount_type === "percent" ? Math.round((applicable * c.value) / 100) : Math.min(toPaisa(c.value), applicable);
        if (c.max_discount != null) couponDiscount = Math.min(couponDiscount, toPaisa(c.max_discount));
        couponDiscount = Math.min(couponDiscount, sub);
      }
    }
  }
  if (couponError) couponDiscount = 0;
  return {
    subtotal_original: subOrig, subtotal: sub, product_savings: subOrig - sub, delivery_fee: delivery, coupon_discount: couponDiscount,
    coupon_error: couponError, grand_total: sub - couponDiscount + delivery, total_savings: subOrig - sub + couponDiscount,
    coupon_applies_to: c && !couponError ? c.applies_to : null,
    coupon_shares: allocateCoupon(lines.map((l) => ({ format: l.format, total: l.unit * (l.format === "pdf" ? 1 : l.quantity) })), c && !couponError ? c.applies_to : null, couponDiscount),
    has_physical: hasHard, has_digital: hasPdf, cod_allowed: hasHard && !hasPdf,
  };
}
