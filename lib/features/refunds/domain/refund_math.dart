import 'dart:math' as math;

/// Mirror of firebase/functions/src/lib/refundPolicy.ts – used to show the
/// refund instantly while the customer picks items. The server recalculates
/// and stores the authoritative numbers when the request is submitted.
class RefundLineCalc {
  const RefundLineCalc({required this.key, required this.format, required this.title, required this.paid, required this.percent, required this.deduction, required this.refund});
  final String key, format, title;
  final double paid, percent, deduction, refund;
}

class RefundCalc {
  const RefundCalc(this.lines);
  final List<RefundLineCalc> lines;
  double get paid => _r(lines.fold(0.0, (a, l) => a + l.paid));
  double get deduction => _r(lines.fold(0.0, (a, l) => a + l.deduction));
  double get refund => _r(lines.fold(0.0, (a, l) => a + l.refund));
}

double _r(double v) => (v * 100).round() / 100;
int _p(num rupees) => (rupees * 100).round();

const pdfReasons = {
  'missing_pages': 'Missing pages',
  'incomplete_content': 'Incomplete content',
  'corrupted_file': 'Corrupted / unreadable file',
};
const hardReasons = {
  'damaged_on_arrival': 'Book arrived damaged',
  'wrong_book': 'Wrong book delivered',
  'missing_pages': 'Missing pages',
  'printing_defect': 'Printing defect',
  'changed_mind': 'Changed my mind',
  'late_delivery': 'Delivered too late',
  'other': 'Other',
};

String refundItemKey(String bookId, String format) => '${bookId}_$format';

/// [items]: order_items maps (book_id, format, line_total, title_snapshot).
RefundCalc calculateRefund({
  required num subtotal,
  required num deliveryFee,
  required num grandTotal,
  required List<Map<String, dynamic>> items,
  required Set<String> keys,
  required double pdfPercent,
  required double hardPercent,
}) {
  final goodsPaid = math.max(0, _p(grandTotal) - _p(deliveryFee));
  final sub = _p(subtotal);
  final ratio = sub > 0 ? (goodsPaid / sub).clamp(0.0, 1.0) : 0.0;
  final lines = <RefundLineCalc>[];
  for (final i in items) {
    final key = refundItemKey('${i['book_id']}', '${i['format']}');
    if (!keys.contains(key)) continue;
    final paid = (_p(i['line_total'] as num) * ratio).round();
    final pct = i['format'] == 'pdf' ? pdfPercent : hardPercent;
    final ded = (paid * pct / 100).round();
    lines.add(RefundLineCalc(key: key, format: '${i['format']}', title: '${i['title_snapshot'] ?? ''}', paid: paid / 100, percent: pct, deduction: ded / 100, refund: (paid - ded) / 100));
  }
  return RefundCalc(lines);
}
