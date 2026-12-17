import 'package:decimal/decimal.dart';

/// Client mirror of the server pricing rules in
/// `firebase/functions/src/lib/pricing.ts` (derivePrices) and
/// `computeTotals()`. The SERVER is authoritative for every charge; this
/// class exists so the UI and the admin live-preview show identical numbers
/// instantly. Unit tests keep both implementations in lock-step.
enum BookFormat {
  hard('hard', 'Hard Copy'),
  pdf('pdf', 'Soft Copy (PDF)');

  const BookFormat(this.code, this.label);
  final String code;
  final String label;

  static BookFormat parse(String v) => v == 'pdf' ? BookFormat.pdf : BookFormat.hard;
}

enum PriceStatus {
  unverified,
  verified,
  demo;

  static PriceStatus parse(String? v) => PriceStatus.values.firstWhere((e) => e.name == v, orElse: () => PriceStatus.unverified);
}

class PricingException implements Exception {
  PricingException(this.message);
  final String message;
  @override
  String toString() => message;
}

final _half = Decimal.parse('0.5');
final _hundred = Decimal.fromInt(100);

Decimal dec(Object? v) => v == null ? Decimal.zero : Decimal.parse(v.toString());

/// Price of ONE format, ready for display.
class FormatPrice {
  const FormatPrice({required this.format, required this.selling, this.original});

  final BookFormat format;
  final Decimal selling;

  /// Genuine reference price; null means "do not show a discount".
  final Decimal? original;

  bool get hasDiscount => original != null && original! > selling;
  Decimal get savings => hasDiscount ? original! - selling : Decimal.zero;

  /// ((original − selling) / original) × 100, rounded to 2 dp.
  Decimal get discountPercent {
    if (!hasDiscount) return Decimal.zero;
    return ((savings * _hundred) / original!).toDecimal(scaleOnInfinitePrecision: 4).round(scale: 2);
  }

  int get discountPercentRounded => discountPercent.round().toBigInt().toInt();
}

/// Everything an admin enters; PDF prices are always derived.
class BookPricing {
  BookPricing({required this.hardSelling, this.hardOriginal, this.status = PriceStatus.unverified, this.pdfReferenceConfirmed = false});

  final Decimal hardSelling;
  final Decimal? hardOriginal;
  final PriceStatus status;
  final bool pdfReferenceConfirmed;

  /// PDF selling price = hard selling × 0.50 – exact, never rounded.
  Decimal get pdfSelling => hardSelling * _half;

  /// PDF reference price = hard original × 0.50.
  Decimal? get pdfOriginal => hardOriginal == null ? null : hardOriginal! * _half;

  bool get _referenceShown => status != PriceStatus.unverified && hardOriginal != null;

  FormatPrice get hard => FormatPrice(format: BookFormat.hard, selling: hardSelling, original: _referenceShown ? hardOriginal : null);

  /// The derived PDF reference price is only presented as a previous price
  /// when the genuine list price is confirmed to cover the digital edition.
  FormatPrice get pdf => FormatPrice(format: BookFormat.pdf, selling: pdfSelling, original: _referenceShown && pdfReferenceConfirmed ? pdfOriginal : null);

  FormatPrice of(BookFormat f) => f == BookFormat.hard ? hard : pdf;

  /// Same validation as the database CHECK constraints.
  static List<String> validate({required Decimal? hardSelling, required Decimal? hardOriginal, required PriceStatus status, String? source}) {
    final errors = <String>[];
    if (hardSelling == null) {
      errors.add('Selling price is required');
      return errors;
    }
    if (hardSelling <= Decimal.zero) errors.add('Selling price must be greater than zero');
    if (hardOriginal != null && hardOriginal <= Decimal.zero) errors.add('Original price must be greater than zero');
    if (hardOriginal != null && hardSelling > hardOriginal) errors.add('Selling price cannot exceed the original price');
    if (hardSelling.round(scale: 1) != hardSelling || (hardOriginal != null && hardOriginal.round(scale: 1) != hardOriginal)) {
      errors.add('Use at most one decimal place so the PDF price stays exactly 50%');
    }
    if (status != PriceStatus.unverified && hardOriginal == null) {
      errors.add('A discount needs a genuine original price');
    }
    if (status == PriceStatus.verified && (source == null || source.trim().isEmpty)) {
      errors.add('Enter the source used to verify the original price');
    }
    return errors;
  }
}

/// One cart line, priced from the catalogue.
class CartLine {
  const CartLine({required this.price, required this.quantity});
  final FormatPrice price;
  final int quantity;

  int get effectiveQuantity => price.format == BookFormat.pdf ? 1 : quantity;
  Decimal get lineTotal => price.selling * Decimal.fromInt(effectiveQuantity);
  Decimal get lineOriginal => (price.original ?? price.selling) * Decimal.fromInt(effectiveQuantity);
}

class CartTotals {
  const CartTotals({
    required this.subtotalOriginal,
    required this.subtotal,
    required this.productSavings,
    required this.deliveryFee,
    required this.couponDiscount,
    required this.hasPhysical,
    required this.hasDigital,
  });

  final Decimal subtotalOriginal;
  final Decimal subtotal;
  final Decimal productSavings;
  final Decimal deliveryFee;
  final Decimal couponDiscount;
  final bool hasPhysical;
  final bool hasDigital;

  Decimal get grandTotal => subtotal - couponDiscount + deliveryFee;
  Decimal get totalSavings => productSavings + couponDiscount;
  bool get requiresAddress => hasPhysical;
  bool get codAllowed => hasPhysical && !hasDigital;

  /// Mirrors compute_quote(): delivery only for hard copies, waived above
  /// the free-delivery threshold (applied to the hard-copy subtotal).
  static CartTotals compute(List<CartLine> lines, {Decimal? deliveryFee, Decimal? freeDeliveryThreshold, Decimal? couponDiscount}) {
    final fee = deliveryFee ?? Decimal.fromInt(250);
    final threshold = freeDeliveryThreshold ?? Decimal.fromInt(5000);
    var sub = Decimal.zero, orig = Decimal.zero, hardSub = Decimal.zero;
    var hasHard = false, hasPdf = false;
    for (final l in lines) {
      sub += l.lineTotal;
      orig += l.lineOriginal;
      if (l.price.format == BookFormat.hard) {
        hasHard = true;
        hardSub += l.lineTotal;
      } else {
        hasPdf = true;
      }
    }
    final delivery = hasHard && hardSub < threshold ? fee : Decimal.zero;
    var coupon = couponDiscount ?? Decimal.zero;
    if (coupon > sub) coupon = sub;
    return CartTotals(
      subtotalOriginal: orig,
      subtotal: sub,
      productSavings: orig - sub,
      deliveryFee: delivery,
      couponDiscount: coupon,
      hasPhysical: hasHard,
      hasDigital: hasPdf,
    );
  }
}
