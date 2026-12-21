import { buildReceiptPdf } from "./receipt";
// Branded HTML emails + an idempotent queue. Provider: Resend API (preferred)
// or any SMTP server such as Gmail with an App Password. Secrets stay in
// Secret Manager; with no provider configured emails are logged as "skipped".
import { defineSecret, defineString } from "firebase-functions/params";
import nodemailer from "nodemailer";
import { db, nowIso } from "./core";

export const RESEND_API_KEY = defineSecret("RESEND_API_KEY");
export const SMTP_PASSWORD = defineSecret("SMTP_PASSWORD");
export const SMTP_USER = defineString("SMTP_USER", { default: "" });
export const EMAIL_FROM = defineString("EMAIL_FROM", { default: "BookVerse <onboarding@resend.dev>" });
export const APP_URL = defineString("APP_URL", { default: "https://bookverse-1214-13658.web.app" });
export const EMAIL_SECRETS = [RESEND_API_KEY, SMTP_PASSWORD];
const SUPPORT = "support@bookverse.pk";

const esc = (s: unknown) => String(s ?? "").replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
export const pkr = (v: unknown) => {
  const n = Number(v ?? 0);
  return "Rs. " + n.toLocaleString("en-US", { minimumFractionDigits: Number.isInteger(n) ? 0 : 2, maximumFractionDigits: 2 });
};
export const fill = (t: string, d: Record<string, unknown>) =>
  t.replace(/\{\{\s*(\w+)\s*\}\}/g, (_, k) => (d[k] == null ? "" : ["grand_total", "new_price", "old_price", "pdf_price"].includes(k) ? Number(d[k]).toLocaleString("en-US") : String(d[k])));

export interface Template { subject: string; heading: string; intro: string; cta_label?: string; cta_url?: string; is_marketing?: boolean; is_active?: boolean; name?: string }

export const DEFAULT_TEMPLATES: Record<string, Template> = {
  welcome: { name: "Welcome", subject: "Welcome to BookVerse, {{customer_name}}!", heading: "Every book opens a new world", intro: "Your account is ready. Explore thousands of titles in print and PDF – and enjoy 100 welcome loyalty points on us.", cta_label: "Start exploring", cta_url: "{{app_url}}" },
  password_changed: { name: "Password changed", subject: "Your BookVerse password was changed", heading: "Password updated", intro: "The password for your BookVerse account was just changed. If this wasn't you, reset your password immediately and contact support.", cta_label: "Secure my account", cta_url: "{{app_url}}" },
  security_alert: { name: "Security notification", subject: "Security alert for your BookVerse account", heading: "New sign-in detected", intro: "We noticed a new sign-in to your account. If this was you, no action is needed." },
  order_confirmation: { name: "Order confirmation", subject: "Order {{order_number}} confirmed", heading: "Thank you for your order!", intro: "We've received your order. Here's a summary of what you bought and how much you saved.", cta_label: "Track order", cta_url: "{{app_url}}/#/orders/{{order_id}}" },
  payment_confirmation: { name: "Payment confirmation", subject: "Payment received for {{order_number}}", heading: "Payment successful", intro: "Your payment has been verified. Your receipt is below.", cta_label: "View order", cta_url: "{{app_url}}/#/orders/{{order_id}}" },
  pdf_purchase_confirmation: { name: "PDF purchase", subject: "Your PDF books from order {{order_number}}", heading: "Your digital books are ready", intro: "Your PDF purchase is complete. Read instantly in the BookVerse reader – your books are tied securely to your account.", cta_label: "Open My Library", cta_url: "{{app_url}}/#/library" },
  library_access: { name: "Library access", subject: "New books in your BookVerse library", heading: "Added to My Library", intro: "The following titles are now in your digital library and available on all your devices.", cta_label: "Open My Library", cta_url: "{{app_url}}/#/library" },
  order_dispatched: { name: "Order dispatched", subject: "Order {{order_number}} is on its way", heading: "Your books have shipped", intro: "Your package has left our warehouse. Tracking number: {{tracking_number}}.", cta_label: "Track order", cta_url: "{{app_url}}/#/orders/{{order_id}}" },
  out_for_delivery: { name: "Out for delivery", subject: "Order {{order_number}} is out for delivery", heading: "Arriving today", intro: "Our rider is on the way with your books. Please keep your phone nearby.", cta_label: "Track order", cta_url: "{{app_url}}/#/orders/{{order_id}}" },
  order_delivered: { name: "Order delivered", subject: "Order {{order_number}} delivered", heading: "Enjoy your books!", intro: "Your order has been delivered. We'd love to hear what you think – leave a review to help other readers.", cta_label: "Write a review", cta_url: "{{app_url}}/#/orders/{{order_id}}" },
  order_cancelled: { name: "Order cancellation", subject: "Order {{order_number}} cancelled", heading: "Your order was cancelled", intro: "Your order has been cancelled. If you paid online, a refund will be processed to your original payment method.", cta_label: "View order", cta_url: "{{app_url}}/#/orders/{{order_id}}" },
  refund_confirmation: { name: "Refund confirmation", subject: "Refund processed for {{order_number}}", heading: "Refund confirmed", intro: "Your refund has been processed. It may take 5–7 working days to appear on your statement.", cta_label: "View order", cta_url: "{{app_url}}/#/orders/{{order_id}}" },
  wishlist_price_drop: { name: "Price drop alert", subject: "Price drop: {{title}}", heading: "A book on your wishlist just got cheaper", intro: "{{title}} is now Rs. {{new_price}} (was Rs. {{old_price}}). The PDF is just Rs. {{pdf_price}}.", cta_label: "View book", cta_url: "{{app_url}}/#/book/{{book_id}}" },
  back_in_stock: { name: "Back in stock", subject: "{{title}} is back in stock", heading: "Back on our shelves", intro: "Good news – {{title}} is available again in hard copy.", cta_label: "Buy now", cta_url: "{{app_url}}/#/book/{{book_id}}" },
  abandoned_cart: { name: "Abandoned cart", subject: "You left something in your cart", heading: "Your books are waiting", intro: "The books in your cart are still available. Complete your order before stock runs out.", cta_label: "Return to cart", cta_url: "{{app_url}}/#/cart", is_marketing: true },
  promotional_offer: { name: "Promotional offer", subject: "{{headline}}", heading: "{{headline}}", intro: "{{body}}", cta_label: "Shop the offer", cta_url: "{{app_url}}", is_marketing: true },
  birthday_discount: { name: "Birthday discount", subject: "Happy birthday, {{customer_name}}! A gift inside", heading: "Happy birthday from BookVerse", intro: "Celebrate with {{discount}}% off your next order. Use code {{coupon_code}} – valid for 7 days.", cta_label: "Claim my gift", cta_url: "{{app_url}}", is_marketing: true },
  friend_request: { name: "Friend request", subject: "{{from_name}} wants to be your reading friend", heading: "New friend request", intro: "{{from_name}} sent you a friend request on BookVerse. Accept it to chat and share books.", cta_label: "See request", cta_url: "{{app_url}}/#/friends" },
  friend_accepted: { name: "Friend request accepted", subject: "{{from_name}} accepted your friend request", heading: "You're now reading friends", intro: "{{from_name}} accepted your request. Say hello or send them a book you love.", cta_label: "Open chat", cta_url: "{{app_url}}/#/friends" },
  club_new_member: { name: "New club member", subject: "{{from_name}} joined {{club_name}}", heading: "Your book club is growing", intro: "{{from_name}} just joined {{club_name}}. You now have {{members}} members.", cta_label: "Open club", cta_url: "{{app_url}}/#/clubs/{{club_id}}" },
  epub_added: { name: "EPUB edition added", subject: "{{title}} is now also available as EPUB", heading: "A new way to read your book", intro: "You own {{title}}. An EPUB edition was added at no extra cost – open it from My Library for reflowable text on small screens.", cta_label: "Open My Library", cta_url: "{{app_url}}/#/library" },
  admin_new_order: { name: "New order (admin)", subject: "New order {{order_number}} – Rs. {{grand_total}}", heading: "New order received", intro: "A new order has been placed and is awaiting processing.", cta_label: "Open in dashboard", cta_url: "{{app_url}}/#/admin/orders/{{order_id}}" },
};

function itemsTable(items: Array<Record<string, any>> = []): string {
  return items.length === 0 ? "" : `<table width="100%" cellpadding="0" cellspacing="0" style="margin:16px 0">${items.map((i) => {
    const orig = Number(i.unit_original_price ?? 0), price = Number(i.unit_price ?? 0), pct = Math.round(Number(i.discount_percent ?? 0));
    return `<tr><td style="padding:12px 0;border-bottom:1px solid #E4E7EC;width:60px">${i.cover_snapshot ? `<img src="${esc(i.cover_snapshot)}" width="50" style="border-radius:6px" alt="">` : ""}</td>
    <td style="padding:12px;border-bottom:1px solid #E4E7EC;font:14px Arial;color:#101828"><b>${esc(i.title_snapshot)}</b><br><span style="color:#667085;font-size:12px">${i.format === "pdf" ? "Soft Copy (PDF)" : `Hard Copy × ${i.quantity}`}</span></td>
    <td align="right" style="padding:12px 0;border-bottom:1px solid #E4E7EC;font:14px Arial;white-space:nowrap">${orig > price ? `<s style="color:#98A2B3;font-size:12px">${pkr(orig * (i.quantity ?? 1))}</s><br>` : ""}<b>${pkr(i.line_total)}</b>${pct > 0 ? `<br><span style="background:#EF4444;color:#fff;border-radius:4px;padding:1px 6px;font-size:11px">${pct}% OFF</span>` : ""}</td></tr>`;
  }).join("")}</table>`;
}

export function renderEmail(key: string, data: Record<string, any>, appUrl: string, tpl: Template = DEFAULT_TEMPLATES[key]) {
  const d = { ...data, app_url: appUrl };
  const subject = fill(tpl.subject, d), heading = fill(tpl.heading, d), intro = fill(tpl.intro, d), cta = tpl.cta_url ? fill(tpl.cta_url, d) : null;
  const totals = data.grand_total == null ? "" : `<table width="100%" style="font:14px Arial;color:#475467">
    <tr><td>Original price</td><td align="right"><s>${pkr(data.subtotal_original)}</s></td></tr>
    <tr><td>Subtotal</td><td align="right">${pkr(data.subtotal)}</td></tr>
    ${Number(data.coupon_discount) > 0 ? `<tr><td>Coupon ${esc(data.coupon_code ?? "")}</td><td align="right" style="color:#10B981">− ${pkr(data.coupon_discount)}</td></tr>` : ""}
    <tr><td>Delivery</td><td align="right">${data.has_physical ? pkr(data.delivery_fee) : "Not required"}</td></tr>
    <tr><td><b>Total</b></td><td align="right"><b style="font-size:18px;color:#101828">${pkr(data.grand_total)}</b></td></tr>
    <tr><td style="color:#10B981"><b>You saved</b></td><td align="right" style="color:#10B981"><b>${pkr(Number(data.product_savings ?? 0) + Number(data.coupon_discount ?? 0))}</b></td></tr>
    <tr><td>Payment method</td><td align="right">${esc(String(data.payment_method ?? "").toUpperCase())}</td></tr></table>
    ${data.shipping_address ? `<p style="font:13px Arial;color:#475467"><b>Delivery to:</b> ${esc(data.shipping_address.recipient)}, ${esc(data.shipping_address.line1)}, ${esc(data.shipping_address.city)}</p>` : ""}`;
  const unsub = tpl.is_marketing ? `<br>You receive offers because you opted in. Turn them off in Profile → Settings & privacy.` : "";
  const html = `<!DOCTYPE html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"></head><body style="margin:0;background:#F8FAFC"><table width="100%" style="padding:24px 12px"><tr><td align="center">
  <table width="100%" style="max-width:600px;background:#fff;border-radius:18px;overflow:hidden" cellpadding="0" cellspacing="0">
  <tr><td style="background:#101828;padding:26px 28px"><span style="font:800 24px Georgia,serif;color:#fff">Book<span style="color:#FBBF24">Verse</span></span><br><span style="font:12px Arial;color:#D0D5DD">Every Book Opens a New World.</span></td></tr>
  <tr><td style="padding:28px;font-family:Arial"><p style="color:#667085;margin:0 0 6px">Hi ${esc(data.customer_name ?? "Reader")},</p>
  <h1 style="font:700 24px Georgia,serif;color:#101828;margin:0 0 12px">${esc(heading)}</h1>
  <p style="font-size:15px;line-height:1.6;color:#344054">${esc(intro)}</p>
  ${data.order_number ? `<p style="color:#7C3AED;font-weight:700">Order ${esc(data.order_number)}</p>` : ""}${itemsTable(data.items)}${totals}
  ${cta && tpl.cta_label ? `<p style="margin:26px 0"><a href="${esc(cta)}" style="background:#101828;color:#fff;padding:14px 26px;border-radius:12px;text-decoration:none;font-weight:700">${esc(tpl.cta_label)}</a></p>` : ""}
  ${data.order_id ? `<p><a href="${esc(appUrl)}/#/orders/${esc(data.order_id)}" style="color:#7C3AED">Track order</a> · ${data.has_digital ? `<a href="${esc(appUrl)}/#/library" style="color:#7C3AED">Open My Library</a> · ` : ""}<a href="${esc(appUrl)}/#/orders/${esc(data.order_id)}" style="color:#7C3AED">Download invoice</a></p>` : ""}
  ${data.has_digital ? `<p style="font-size:12px;color:#667085">For your security, PDFs are only available inside your signed-in BookVerse account – this email contains no download links.</p>` : ""}
  </td></tr><tr><td style="background:#F2F4F7;padding:20px 28px;font:12px Arial;color:#667085">Need help? ${SUPPORT}<br>© ${new Date().getFullYear()} BookVerse · Pakistan${unsub}</td></tr></table></td></tr></table></body></html>`;
  return { subject, html };
}

/** Queue an email once: the document id is the dedupe key, so duplicates are impossible. */
export async function queueEmail(userId: string | null | undefined, key: string, dedupe: string, payload: Record<string, any>, to?: string) {
  let email = to, name: string | undefined, optIn = false;
  if (userId) {
    const u = (await db.doc(`users/${userId}`).get()).data();
    email = email ?? u?.email; name = u?.full_name; optIn = !!u?.marketing_opt_in;
  }
  if (!email) return;
  const tpl = DEFAULT_TEMPLATES[key];
  await db.doc(`emailLogs/${dedupe.replace(/[\/]/g, "_")}`).create({
    user_id: userId ?? null, to_email: email, template_key: key, subject: tpl ? fill(tpl.subject, payload) : key,
    payload: { ...payload, customer_name: payload.customer_name ?? name ?? "Reader" }, status: tpl?.is_marketing && !optIn ? "skipped" : "queued",
    attempts: 0, last_error: tpl?.is_marketing && !optIn ? "No marketing consent" : null, created_at: nowIso(), next_attempt_ts: Date.now(),
  }).catch(() => null); // already exists -> duplicate prevented
}

const real = (s: string | undefined) => (s && s !== "unset" ? s : undefined);

/** Sends one queued email with retries/backoff (5 attempts). */
const RECEIPT_TEMPLATES = new Set(["order_confirmation", "payment_confirmation"]);

export async function sendQueued(id: string, appUrl: string): Promise<void> {
  const ref = db.doc(`emailLogs/${id}`);
  const claimed = await db.runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data();
    if (!d || d.status !== "queued" || d.attempts >= 5) return null;
    tx.update(ref, { attempts: d.attempts + 1, status: "sending" });
    return d;
  });
  if (!claimed) return;
  const override = (await db.doc(`emailTemplates/${claimed.template_key}`).get()).data() as Template | undefined;
  const base = DEFAULT_TEMPLATES[claimed.template_key];
  if (!base && !override) { await ref.update({ status: "failed", last_error: "Unknown template" }); return; }
  if (override?.is_active === false) { await ref.update({ status: "skipped", last_error: "Template disabled by admin" }); return; }
  const { subject, html } = renderEmail(claimed.template_key, claimed.payload ?? {}, appUrl, { ...base, ...(override ?? {}) });
  const resend = real(RESEND_API_KEY.value()), smtpPass = real(SMTP_PASSWORD.value()), smtpUser = SMTP_USER.value();
  if (!resend && !(smtpUser && smtpPass)) {
    await ref.update({ status: "skipped", subject, last_error: "No email provider configured (set RESEND_API_KEY or SMTP_USER/SMTP_PASSWORD)" });
    return;
  }
  try {
    let providerId: string | null = null;
    // order / payment confirmations carry the payment slip as a PDF attachment
    const slip = RECEIPT_TEMPLATES.has(claimed.template_key) && claimed.payload?.order_id
      ? await buildReceiptPdf(String(claimed.payload.order_id)).catch(() => null) : null;
    if (resend) {
      const res = await fetch("https://api.resend.com/emails", {
        method: "POST",
        headers: { Authorization: `Bearer ${resend}`, "Content-Type": "application/json", "Idempotency-Key": id },
        body: JSON.stringify({ from: EMAIL_FROM.value(), to: [claimed.to_email], subject, html,
          ...(slip ? { attachments: [{ filename: slip.filename, content: slip.content.toString("base64") }] } : {}) }),
      });
      const body: any = await res.json().catch(() => ({}));
      if (!res.ok) throw new Error(`${res.status} ${body?.message ?? res.statusText}`);
      providerId = body.id ?? null;
    } else {
      const t = nodemailer.createTransport({ host: "smtp.gmail.com", port: 465, secure: true, auth: { user: smtpUser, pass: smtpPass } });
      const info = await t.sendMail({ from: `BookVerse <${smtpUser}>`, to: claimed.to_email, subject, html, messageId: `<${id}@bookverse>`,
        attachments: slip ? [{ filename: slip.filename, content: slip.content, contentType: "application/pdf" }] : [] });
      providerId = info.messageId;
    }
    await ref.update({ status: "sent", subject, provider_id: providerId, attachment: slip?.filename ?? null, sent_at: nowIso(), last_error: null });
  } catch (e: any) {
    const attempts = claimed.attempts + 1;
    await ref.update({ status: attempts >= 5 ? "failed" : "queued", last_error: String(e?.message ?? e).slice(0, 500), next_attempt_ts: Date.now() + 60_000 * 2 ** (attempts - 1) });
  }
}
