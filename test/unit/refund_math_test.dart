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
}
