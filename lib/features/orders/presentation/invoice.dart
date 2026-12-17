import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/utils/money.dart';
import '../../../core/utils/save_pdf.dart';
import '../data/orders_repository.dart';

/// Generates a branded PDF invoice with original prices, discounts and
/// savings, then opens the platform share / print sheet.
Future<void> shareInvoice(Order o, {String? customerName}) async {
  final bytes = await buildInvoice(o, customerName: customerName);
  await savePdf(bytes, 'BookVerse-${o.number}.pdf');
}

Future<Uint8List> buildInvoice(Order o, {String? customerName}) async {
  final doc = pw.Document(title: 'Invoice ${o.number}', author: 'BookVerse');
  const purple = PdfColor.fromInt(0xFF7C3AED);
  const navy = PdfColor.fromInt(0xFF101828);
  const red = PdfColor.fromInt(0xFFEF4444);
  const green = PdfColor.fromInt(0xFF10B981);
  final df = DateFormat('d MMM yyyy, h:mm a');
  pw.Widget row(String l, String v, {PdfColor? color, bool bold = false}) =>
      pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 2),
        child: pw.Row(
          children: [
            pw.Expanded(child: pw.Text(l)),
            pw.Text(
              v,
              style: pw.TextStyle(
                color: color,
                fontWeight: bold ? pw.FontWeight.bold : null,
              ),
            ),
          ],
        ),
      );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(36),
      header: (_) => pw.Container(
        padding: const pw.EdgeInsets.all(18),
        decoration: const pw.BoxDecoration(
          color: navy,
          borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
        ),
        child: pw.Row(
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'BookVerse',
                  style: pw.TextStyle(
                    color: PdfColors.white,
                    fontSize: 24,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  'Every Book Opens a New World.',
                  style: const pw.TextStyle(
                    color: PdfColors.grey300,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
            pw.Spacer(),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(
                  'TAX INVOICE',
                  style: pw.TextStyle(
                    color: PdfColors.amber,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  o.number,
                  style: const pw.TextStyle(color: PdfColors.white),
                ),
                pw.Text(
                  df.format(o.createdAt),
                  style: const pw.TextStyle(
                    color: PdfColors.grey300,
                    fontSize: 9,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      build: (_) => [
        pw.SizedBox(height: 16),
        pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'Billed to',
                    style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: purple,
                    ),
                  ),
                  pw.Text(
                    customerName ??
                        (o.address?['recipient'] as String?) ??
                        'BookVerse customer',
                  ),
                  if (o.address != null)
                    pw.Text(
                      [
                        o.address!['line1'],
                        o.address!['city'],
                        o.address!['province'],
                      ].whereType<String>().join(', '),
                    ),
                ],
              ),
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text('Payment: ${o.paymentMethod.toUpperCase()}'),
                pw.Text('Status: ${o.paymentStatus}'),
              ],
            ),
          ],
        ),
        pw.SizedBox(height: 18),
        pw.TableHelper.fromTextArray(
          headerDecoration: const pw.BoxDecoration(color: purple),
          headerStyle: pw.TextStyle(
            color: PdfColors.white,
            fontWeight: pw.FontWeight.bold,
            fontSize: 10,
          ),
          cellStyle: const pw.TextStyle(fontSize: 9.5),
          cellAlignments: {
            2: pw.Alignment.center,
            3: pw.Alignment.centerRight,
            4: pw.Alignment.centerRight,
            5: pw.Alignment.centerRight,
            6: pw.Alignment.centerRight,
          },
          headers: [
            'Book',
            'Format',
            'Qty',
            'Original',
            'Price',
            'Discount',
            'Total',
          ],
          data: [
            for (final i in o.items)
              [
                i.title,
                i.format.label,
                '${i.quantity}',
                i.unitOriginal == null || i.unitOriginal == i.unitPrice
                    ? '-'
                    : Money.pkr(i.unitOriginal),
                Money.pkr(i.unitPrice),
                i.discountPercent.toDouble() > 0
                    ? '${i.discountPercent.toDouble().round()}% OFF'
                    : '-',
                Money.pkr(i.lineTotal),
              ],
          ],
        ),
        pw.SizedBox(height: 16),
        pw.Align(
          alignment: pw.Alignment.centerRight,
          child: pw.SizedBox(
            width: 250,
            child: pw.Column(
              children: [
                row('Original price', Money.pkr(o.subtotalOriginal)),
                row('Subtotal', Money.pkr(o.subtotal)),
                if (o.couponDiscount.toDouble() > 0)
                  row(
                    'Coupon ${o.couponCode ?? ''}',
                    '- ${Money.pkr(o.couponDiscount)}',
                    color: green,
                  ),
                row('Delivery', Money.pkr(o.deliveryFee)),
                pw.Divider(),
                row('Grand total', Money.pkr(o.grandTotal), bold: true),
                row(
                  'Total savings',
                  Money.pkr(o.productSavings + o.couponDiscount),
                  color: red,
                  bold: true,
                ),
              ],
            ),
          ),
        ),
        pw.SizedBox(height: 30),
        pw.Text(
          'PDF editions are licensed to the purchasing account only. Prices marked as demo data are illustrative.',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
        pw.Text(
          'Questions? support@bookverse.pk',
          style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey600),
        ),
      ],
    ),
  );
  return doc.save();
}
