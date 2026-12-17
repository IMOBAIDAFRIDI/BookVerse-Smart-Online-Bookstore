import 'package:decimal/decimal.dart';
import 'package:intl/intl.dart';

/// Pakistani Rupee formatting: "Rs. 15,000" or "Rs. 2,499.50".
abstract final class Money {
  static final _whole = NumberFormat('#,##0', 'en_US');
  static final _cents = NumberFormat('#,##0.00', 'en_US');

  static String pkr(Object? value) {
    final d = value is Decimal ? value : Decimal.parse((value ?? 0).toString());
    final isWhole = d == d.truncate();
    final n = d.toDouble();
    return 'Rs. ${isWhole ? _whole.format(n) : _cents.format(n)}';
  }

  static String percent(Decimal d) => '${d.round().toBigInt()}% OFF';
}
