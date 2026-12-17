// Payment slip / receipt PDF attached to order & payment confirmation emails.
import PDFDocument from "pdfkit";
import { db } from "./core";

const pkr = (n: unknown) => `Rs. ${Number(n ?? 0).toLocaleString("en-PK", { minimumFractionDigits: 0, maximumFractionDigits: 2 })}`;
const METHOD: Record<string, string> = { cod: "Cash on Delivery", jazzcash: "JazzCash", easypaisa: "Easypaisa", card: "Debit / Credit Card", credit_card: "Credit Card", debit_card: "Debit Card", bank_transfer: "Bank Transfer", other_wallet: "Mobile wallet", sandbox: "Sandbox (test) payment" };

/** Builds a branded A4 payment slip for an order. Amounts come from the stored order (server-calculated). */
export async function buildReceiptPdf(orderId: string): Promise<{ filename: string; content: Buffer } | null> {
  const snap = await db.doc(`orders/${orderId}`).get();
  const o: any = snap.data();
  if (!o) return null;
  const user: any = o.user_id ? (await db.doc(`users/${o.user_id}`).get()).data() ?? {} : {};
  const pay = (o.payments ?? [])[0] ?? {};
  const paySnap: any = pay.id ? (await db.doc(`payments/${pay.id}`).get()).data() ?? pay : pay;

  const doc = new PDFDocument({ size: "A4", margin: 48, info: { Title: `BookVerse payment slip ${o.order_number}`, Author: "BookVerse" } });
  const chunks: Buffer[] = [];
  doc.on("data", (c: Buffer) => chunks.push(c));
  const done = new Promise<Buffer>((r) => doc.on("end", () => r(Buffer.concat(chunks))));

  const W = doc.page.width - 96, L = 48;
  // header band
  doc.rect(0, 0, doc.page.width, 110).fill("#101828");
  doc.fillColor("#FFFFFF").font("Helvetica-Bold").fontSize(26).text("Book", L, 38, { continued: true }).fillColor("#FBBF24").text("Verse");
  doc.fillColor("#CBD5E1").font("Helvetica").fontSize(10).text("Smart Online Bookstore · Every Book Opens a New World.", L, 72);
  doc.fillColor("#FFFFFF").font("Helvetica-Bold").fontSize(16).text("PAYMENT SLIP", L, 40, { width: W, align: "right" });
  doc.font("Helvetica").fontSize(10).fillColor("#CBD5E1").text(o.order_number, L, 62, { width: W, align: "right" });

  // status
  const paid = ["paid", "verified", "partially_refunded"].includes(o.payment_status);
  const cod = o.payment_method === "cod";
  const status = paid ? "PAID" : cod ? "PAY ON DELIVERY" : (o.payment_status ?? "PENDING").toUpperCase();
  const color = paid ? "#10B981" : cod ? "#F59E0B" : "#EF4444";
  doc.roundedRect(L, 128, 150, 26, 13).fill(color);
  doc.fillColor("#FFFFFF").font("Helvetica-Bold").fontSize(11).text(status, L, 136, { width: 150, align: "center" });

  // info columns
  let y = 172;
  const info = (label: string, value: string, x: number, yy: number) => {
    doc.fillColor("#667085").font("Helvetica").fontSize(9).text(label.toUpperCase(), x, yy);
    doc.fillColor("#101828").font("Helvetica-Bold").fontSize(11).text(value || "—", x, yy + 12, { width: W / 2 - 10 });
  };
  info("Billed to", user.full_name || o.shipping_address?.recipient || "BookVerse customer", L, y);
  info("Email", user.email || "", L + W / 2, y);
  y += 40;
  info("Order date", new Date(o.created_at).toLocaleString("en-PK", { timeZone: "Asia/Karachi", dateStyle: "medium", timeStyle: "short" }), L, y);
  info("Payment method", METHOD[o.payment_method] ?? o.payment_method, L + W / 2, y);
  y += 40;
  info("Transaction reference", paySnap.current_reference ? `${paySnap.current_reference}${paySnap.gateway_txn_id ? " · " + paySnap.gateway_txn_id : ""}` : (paySnap.provider_ref ?? (cod ? "Collected on delivery" : "Awaiting confirmation")), L, y);
  if (paySnap.card_last4) { info("Card", `${String(paySnap.card_brand ?? "card").toUpperCase()} •••• ${paySnap.card_last4}`, L + W / 2, y + 40); }
  info("Paid on", paySnap.verified_at ? new Date(paySnap.verified_at).toLocaleString("en-PK", { timeZone: "Asia/Karachi", dateStyle: "medium", timeStyle: "short" }) : "—", L + W / 2, y);
  y += 40;
  if (o.shipping_address) {
    const a = o.shipping_address;
    info("Delivery address", [a.line1, a.line2, a.city, a.province, a.postal_code].filter(Boolean).join(", "), L, y);
    y += 44;
  }

  // items table
  y += 6;
  doc.rect(L, y, W, 24).fill("#F1F5F9");
  doc.fillColor("#475467").font("Helvetica-Bold").fontSize(9);
  const cols = [L + 8, L + W * 0.52, L + W * 0.64, L + W * 0.72, L + W * 0.86];
  ["BOOK", "FORMAT", "QTY", "UNIT PRICE", "AMOUNT"].forEach((h, i) => doc.text(h, cols[i], y + 8, i >= 2 ? { width: i === 2 ? 30 : 70, align: i === 2 ? "left" : "right" } : {}));
  y += 30;
  for (const i of o.order_items ?? []) {
    const title = String(i.title_snapshot ?? "Book");
    doc.fillColor("#101828").font("Helvetica").fontSize(10).text(title, cols[0], y, { width: W * 0.48 });
    const h = doc.heightOfString(title, { width: W * 0.48 });
    doc.text(i.format === "pdf" ? "PDF" : "Hard copy", cols[1], y);
    doc.text(String(i.quantity), cols[2], y, { width: 30 });
    doc.text(pkr(i.unit_price), cols[3], y, { width: 70, align: "right" });
    doc.font("Helvetica-Bold").text(pkr(i.line_total), cols[4], y, { width: 70, align: "right" });
    if (i.unit_original_price && Number(i.unit_original_price) > Number(i.unit_price)) {
      doc.font("Helvetica").fontSize(8).fillColor("#EF4444").text(`was ${pkr(i.unit_original_price)} · ${Math.round(i.discount_percent ?? 0)}% off`, cols[0], y + h + 2);
      y += 10;
    }
    y += Math.max(h, 12) + 12;
    doc.moveTo(L, y - 6).lineTo(L + W, y - 6).strokeColor("#E4E7EC").lineWidth(0.5).stroke();
  }

  // totals
  y += 6;
  const line = (label: string, value: string, bold = false, col = "#101828") => {
    doc.fillColor("#475467").font("Helvetica").fontSize(10).text(label, L + W * 0.5, y, { width: W * 0.3 });
    doc.fillColor(col).font(bold ? "Helvetica-Bold" : "Helvetica").fontSize(bold ? 13 : 10).text(value, L + W * 0.8, y, { width: W * 0.2, align: "right" });
    y += bold ? 22 : 16;
  };
  if (Number(o.product_savings) > 0) line("Original price", pkr(o.subtotal_original));
  if (Number(o.product_savings) > 0) line("Book discounts", `- ${pkr(o.product_savings)}`, false, "#10B981");
  line("Subtotal", pkr(o.subtotal));
  if (Number(o.coupon_discount) > 0) line(`Coupon ${o.coupon_code ?? ""}`, `- ${pkr(o.coupon_discount)}`, false, "#10B981");
  if (o.has_physical) line("Delivery", Number(o.delivery_fee) > 0 ? pkr(o.delivery_fee) : "FREE");
  doc.moveTo(L + W * 0.5, y).lineTo(L + W, y).strokeColor("#101828").lineWidth(1).stroke();
  y += 8;
  line(paid ? "Total paid" : "Total payable", pkr(o.grand_total), true);
  const saved = Number(o.product_savings ?? 0) + Number(o.coupon_discount ?? 0);
  if (saved > 0) {
    doc.roundedRect(L, y + 4, W, 28, 6).fill("#ECFDF3");
    doc.fillColor("#027A48").font("Helvetica-Bold").fontSize(11).text(`You saved ${pkr(saved)} on this order`, L, y + 13, { width: W, align: "center" });
    y += 40;
  }

  // footer
  doc.fillColor("#667085").font("Helvetica").fontSize(8.5).text(
    (o.has_digital ? "PDF books are available in My Library in the BookVerse app as soon as payment is verified. " : "") +
      "This is a computer-generated payment slip and does not require a signature. Prices are demo data for an academic project. " +
      "Questions? support@bookverse.pk",
    L, doc.page.height - 100, { width: W, align: "center" });
  doc.end();
  return { filename: `BookVerse-Payment-Slip-${o.order_number}.pdf`, content: await done };
}
