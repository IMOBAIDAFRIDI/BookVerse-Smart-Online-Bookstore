import 'package:bookverse/features/refunds/domain/refund_math.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  RefundCalc calc(List<Map<String, dynamic>> items, Set<String> keys, {num delivery = 0, num? grand}) {
    final sub = items.fold<num>(0, (a, i) => a + (i['line_total'] as num));
    return calculateRefund(subtotal: sub, deliveryFee: delivery, grandTotal: grand ?? sub, items: items, keys: keys, pdfPercent: 10, hardPercent: 25);
  }

  test('PDF 1,500 → 150 deduction, 1,350 refund', () {
    final c = calc([{'book_id': 'a', 'format': 'pdf', 'line_total': 1500}], {'a_pdf'});
    expect(c.deduction, 150);
    expect(c.refund, 1350);
  });

  test('Hard copy 3,000 → 750 deduction, 2,250 refund', () {
    final c = calc([{'book_id': 'b', 'format': 'hard', 'line_total': 3000}], {'b_hard'});
    expect(c.deduction, 750);
    expect(c.refund, 2250);
  });

  test('Delivery excluded, coupon spread', () {
    final c = calc([
      {'book_id': 'a', 'format': 'pdf', 'line_total': 1000},
      {'book_id': 'b', 'format': 'hard', 'line_total': 3000},
    ], {'b_hard'}, delivery: 250, grand: 3850);
    expect(c.paid, 2700);
    expect(c.refund, 2025);
  });

  test('format-specific coupon: the hard copy keeps its full price (regression Rs 1,530)', () {
    final items = [
      {'book_id': 'othello', 'format': 'hard', 'line_total': 2040, 'title_snapshot': 'Othello', 'coupon_share': 0},
      {'book_id': 'html5', 'format': 'pdf', 'line_total': 1020, 'title_snapshot': 'HTML5 Notes', 'coupon_share': 204},
    ];
    final c = calculateRefund(subtotal: 3060, deliveryFee: 250, grandTotal: 3106, items: items, keys: {'othello_hard'}, pdfPercent: 10, hardPercent: 25);
    expect(c.paid, 2040);
    expect(c.refund, 1530);
    // older order without saved shares, PDF-only coupon
    final legacy = [for (final i in items) Map<String, dynamic>.from(i)..remove('coupon_share')];
    final l = calculateRefund(subtotal: 3060, deliveryFee: 250, grandTotal: 3106, items: legacy, keys: {'othello_hard'}, pdfPercent: 10, hardPercent: 25, couponDiscount: 204, couponAppliesTo: 'pdf');
    expect(l.refund, 1530);
  });
}
