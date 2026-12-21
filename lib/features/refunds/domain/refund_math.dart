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

/// Splits a coupon discount (paisa) over the lines it covers – same rule as the server's allocateCoupon.
List<int> allocateCoupon(List<({String format, int total})> lines, String? appliesTo, int discount) {
  bool ok(String f) => appliesTo == 'hard' || appliesTo == 'pdf' ? f == appliesTo : true;
  final base = lines.fold<int>(0, (a, l) => a + (ok(l.format) ? l.total : 0));
  if (discount <= 0 || base <= 0) return List.filled(lines.length, 0);
  final exact = [for (final l in lines) ok(l.format) ? discount * l.total / base : 0.0];
  final out = [for (final e in exact) e.floor()];
  var left = discount - out.fold<int>(0, (a, b) => a + b);
  final order = [for (var i = 0; i < lines.length; i++) if (ok(lines[i].format)) i]..sort((a, b) => (exact[b] - exact[b].floor()).compareTo(exact[a] - exact[a].floor()));
  for (var k = 0; left > 0 && order.isNotEmpty; k = (k + 1) % order.length, left--) {
    out[order[k]]++;
  }
  return out;
}

/// [items]: order_items maps (book_id, format, line_total, title_snapshot, coupon_share).
/// Each line is refunded on what was actually paid for it: line total minus the coupon share saved
/// with the order (older orders: the coupon re-allocated only over the format it covered).
RefundCalc calculateRefund({
  required num subtotal,
  required num deliveryFee,
  required num grandTotal,
  required List<Map<String, dynamic>> items,
  required Set<String> keys,
  required double pdfPercent,
  required double hardPercent,
  num? couponDiscount,
  String? couponAppliesTo,
}) {
  final totals = [for (final i in items) _p(i['line_total'] as num)];
  final List<int> shares;
  if (items.isNotEmpty && items.every((i) => i['coupon_share'] is num)) {
    shares = [for (final i in items) _p(i['coupon_share'] as num)];
  } else {
    final discount = couponDiscount != null ? _p(couponDiscount) : math.max(0, _p(subtotal) + _p(deliveryFee) - _p(grandTotal));
    shares = allocateCoupon([for (var n = 0; n < items.length; n++) (format: '${items[n]['format']}', total: totals[n])], couponAppliesTo ?? 'all', discount);
  }
  final lines = <RefundLineCalc>[];
  for (var n = 0; n < items.length; n++) {
    final i = items[n];
    final key = refundItemKey('${i['book_id']}', '${i['format']}');
    if (!keys.contains(key)) continue;
    final paid = math.max(0, totals[n] - shares[n]);
    final pct = i['format'] == 'pdf' ? pdfPercent : hardPercent;
    final ded = (paid * pct / 100).round();
    lines.add(RefundLineCalc(key: key, format: '${i['format']}', title: '${i['title_snapshot'] ?? ''}', paid: paid / 100, percent: pct, deduction: ded / 100, refund: (paid - ded) / 100));
  }
  return RefundCalc(lines);
}
