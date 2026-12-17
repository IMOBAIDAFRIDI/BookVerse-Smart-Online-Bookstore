import 'package:bookverse/core/pricing/pricing.dart';
import 'package:bookverse/core/utils/money.dart';
import 'package:bookverse/features/catalog/domain/book.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_test/flutter_test.dart';

Decimal d(Object v) => Decimal.parse('$v');

BookPricing priced(num original, num selling, {PriceStatus status = PriceStatus.verified, bool pdfRef = true}) =>
    BookPricing(hardOriginal: d(original), hardSelling: d(selling), status: status, pdfReferenceConfirmed: pdfRef);

void main() {
  group('MANDATORY pricing acceptance test', () {
    final p = priced(15000, 3000);
    test('hard copy: 15,000 -> 3,000, 80% off, saves 12,000', () {
      expect(p.hard.original, d(15000));
      expect(p.hard.selling, d(3000));
      expect(p.hard.discountPercentRounded, 80);
      expect(p.hard.savings, d(12000));
    });
    test('PDF: 7,500 -> 1,500, 80% off, saves 6,000', () {
      expect(p.pdf.original, d(7500));
      expect(p.pdf.selling, d(1500));
      expect(p.pdf.discountPercentRounded, 80);
      expect(p.pdf.savings, d(6000));
    });
    test('display strings', () {
      expect(Money.pkr(p.hard.original), 'Rs. 15,000');
      expect(Money.pkr(p.pdf.selling), 'Rs. 1,500');
      expect('You Save ${Money.pkr(p.pdf.savings)}', 'You Save Rs. 6,000');
    });
  });

  group('specification examples', () {
    test('example 2: 6,000 / 4,500 -> PDF 3,000 / 2,250, 25% both', () {
      final p = priced(6000, 4500);
      expect([p.pdf.original, p.pdf.selling], [d(3000), d(2250)]);
      expect(p.hard.discountPercent, d(25));
      expect(p.pdf.discountPercent, d(25));
    });
    test('example 3: 4,000 / 3,000 -> PDF 2,000 / 1,500, 25% both', () {
      final p = priced(4000, 3000);
      expect([p.pdf.original, p.pdf.selling], [d(2000), d(1500)]);
      expect(p.pdf.discountPercentRounded, 25);
    });
  });

  group('50% rule', () {
    test('PDF is always exactly half – including odd rupee amounts', () {
      for (final s in [1, 99, 1999, 2499.5, 4999, 15000, 123456.7]) {
        final p = BookPricing(hardSelling: d(s));
        expect(p.pdfSelling * d(2), d(s), reason: 'selling $s');
      }
    });
    test('PDF reduction is never applied twice', () {
      final p = priced(15000, 3000);
      expect(p.pdf.selling, d(1500));
      expect(p.pdf.selling, isNot(d(750)));
    });
    test('format price lower than hard copy is NOT shown as a promotional discount', () {
      final p = BookPricing(hardSelling: d(3000)); // no reference price
      expect(p.pdf.hasDiscount, isFalse);
      expect(p.pdf.discountPercent, Decimal.zero);
    });
    test('price updates propagate automatically', () {
      expect(BookPricing(hardSelling: d(5000)).pdfSelling, d(2500));
      expect(BookPricing(hardSelling: d(4200)).pdfSelling, d(2100));
    });
  });

  group('genuine original price rules', () {
    test('unverified reference price -> no discount displayed', () {
      final p = priced(15000, 3000, status: PriceStatus.unverified);
      expect(p.hard.hasDiscount, isFalse);
      expect(p.pdf.hasDiscount, isFalse);
    });
    test('derived PDF reference shown only when it is confirmed genuine', () {
      final p = priced(15000, 3000, pdfRef: false);
      expect(p.hard.hasDiscount, isTrue);
      expect(p.pdf.original, isNull);
      expect(p.pdfOriginal, d(7500)); // still calculated for admins
    });
    test('demo prices behave like verified (and are labelled in UI)', () {
      expect(priced(15000, 3000, status: PriceStatus.demo).pdf.discountPercentRounded, 80);
    });
  });

  group('validation (mirrors DB constraints)', () {
    List<String> v(num? sell, num? orig, [PriceStatus s = PriceStatus.verified, String? src = 'Publisher list']) =>
        BookPricing.validate(hardSelling: sell == null ? null : d(sell), hardOriginal: orig == null ? null : d(orig), status: s, source: src);
    test('valid', () => expect(v(3000, 15000), isEmpty));
    test('negative', () => expect(v(-1, 100), contains('Selling price must be greater than zero')));
    test('selling > original', () => expect(v(5000, 4000), contains('Selling price cannot exceed the original price')));
    test('two decimals rejected', () => expect(v(2999.99, 4000).first, contains('one decimal')));
    test('discount without original', () => expect(v(3000, null, PriceStatus.demo), contains('A discount needs a genuine original price')));
    test('verified needs a source', () => expect(v(3000, 4000, PriceStatus.verified, ''), contains('Enter the source used to verify the original price')));
  });

  group('cart totals (mirrors compute_quote)', () {
    final p = priced(15000, 3000);
    test('mixed cart: delivery only for hard copy, no COD', () {
      final t = CartTotals.compute([CartLine(price: p.hard, quantity: 1), CartLine(price: p.pdf, quantity: 1)]);
      expect(t.subtotal, d(4500));
      expect(t.deliveryFee, d(250));
      expect(t.grandTotal, d(4750));
      expect(t.productSavings, d(18000));
      expect(t.codAllowed, isFalse);
      expect(t.requiresAddress, isTrue);
    });
    test('PDF-only: no delivery, no address', () {
      final t = CartTotals.compute([CartLine(price: p.pdf, quantity: 1)]);
      expect(t.deliveryFee, Decimal.zero);
      expect(t.requiresAddress, isFalse);
    });
    test('PDF quantity is always 1', () {
      expect(CartLine(price: p.pdf, quantity: 5).lineTotal, d(1500));
    });
    test('free delivery at threshold', () {
      final t = CartTotals.compute([CartLine(price: p.hard, quantity: 2)]);
      expect(t.subtotal, d(6000));
      expect(t.deliveryFee, Decimal.zero);
      expect(t.codAllowed, isTrue);
    });
    test('coupon never exceeds subtotal', () {
      final t = CartTotals.compute([CartLine(price: p.pdf, quantity: 1)], couponDiscount: d(99999));
      expect(t.grandTotal, Decimal.zero);
    });
  });

  test('Book.fromJson reads catalogue view row', () {
    final b = Book.fromJson({
      'id': 'x',
      'title': 'Clean Code',
      'authors': ['Robert C. Martin'],
      'hard_selling_price': 3000,
      'hard_original_price': 15000,
      'pdf_selling_price': 1500,
      'pdf_original_price': 7500,
      'price_status': 'demo',
      'stock': 3,
      'pdf_available': true,
      'categories': ['Programming'],
      'category_slugs': ['programming'],
      'rating': 4.5,
      'review_count': 10,
    });
    expect(b.pdf.selling, d(1500));
    expect(b.discountPercent, 80);
    expect(b.lowStock, isTrue);
    expect(b.isDemoPrice, isTrue);
  });
}
