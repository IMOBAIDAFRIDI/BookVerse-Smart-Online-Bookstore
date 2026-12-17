import 'package:bookverse/features/checkout/domain/card_validation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Luhn algorithm', () {
    test('valid test card numbers pass', () {
      for (final n in ['4242 4242 4242 4242', '5555555555554444', '378282246310005', '4000000000003220', '6200000000000005']) {
        expect(CardValidation.luhnValid(n), isTrue, reason: n);
      }
    });
    test('invalid numbers fail', () {
      expect(CardValidation.luhnValid('4242 4242 4242 4241'), isFalse);
      expect(CardValidation.luhnValid('1234 5678 9012 3456'), isFalse);
      expect(CardValidation.luhnValid('4242'), isFalse);
      expect(CardValidation.numberError('4242 4242 4242 4241'), 'Card number is not valid');
    });
  });

  group('network detection & length', () {
    test('detects networks', () {
      expect(CardValidation.detect('4111'), CardNetwork.visa);
      expect(CardValidation.detect('5105'), CardNetwork.mastercard);
      expect(CardValidation.detect('2221 00'), CardNetwork.mastercard);
      expect(CardValidation.detect('3714'), CardNetwork.amex);
      expect(CardValidation.detect('6200'), CardNetwork.unionpay);
      expect(CardValidation.detect('9999'), CardNetwork.unknown);
    });
    test('length per network', () {
      expect(CardValidation.numberError('4242 4242 4242'), contains('digits'));
      expect(CardValidation.numberError('3782 822463 10005'), isNull);
      expect(CardValidation.numberError('9999 9999 9999 9995'), 'Unsupported card type');
    });
    test('formatting', () {
      expect(CardValidation.format('4242424242424242'), '4242 4242 4242 4242');
      expect(CardValidation.format('378282246310005'), '3782 822463 10005');
      expect(CardValidation.masked('4242424242424242'), '•••• •••• •••• 4242');
    });
  });

  group('expiry', () {
    final now = DateTime(2026, 12, 15);
    test('format MM/YY', () {
      expect(CardValidation.formatExpiry('1228'), '12/28');
      expect(CardValidation.formatExpiry('3'), '03/');
    });
    test('invalid month', () {
      expect(CardValidation.expiryError('13/28', now: now), 'Month must be 01–12');
      expect(CardValidation.expiryError('00/28', now: now), 'Month must be 01–12');
    });
    test('expired card', () {
      expect(CardValidation.expiryError('11/26', now: now), 'This card has expired');
      expect(CardValidation.expiryError('12/26', now: now), isNull);
      expect(CardValidation.expiryError('01/30', now: now), isNull);
    });
  });

  group('CVV', () {
    test('3 digits for Visa/Mastercard, 4 for Amex', () {
      expect(CardValidation.cvvError('123', CardNetwork.visa), isNull);
      expect(CardValidation.cvvError('12', CardNetwork.visa), isNotNull);
      expect(CardValidation.cvvError('1234', CardNetwork.mastercard), isNotNull);
      expect(CardValidation.cvvError('1234', CardNetwork.amex), isNull);
      expect(CardValidation.cvvError('123', CardNetwork.amex), isNotNull);
    });
  });

  group('Pakistani mobile', () {
    test('accepts common formats', () {
      expect(PkMobile.normalize('0300 1234567'), '03001234567');
      expect(PkMobile.normalize('+923451234567'), '03451234567');
      expect(PkMobile.normalize('923211234567'), '03211234567');
    });
    test('rejects invalid', () {
      expect(PkMobile.normalize('0421234567'), isNull);
      expect(PkMobile.normalize('0300123'), isNull);
    });
    test('masks', () => expect(PkMobile.mask('03001234567'), '0300 ***4567'));
  });

  group('sandbox tokenisation', () {
    test('test cards become opaque tokens; real numbers are refused', () {
      final t = SandboxCards.tokenize('4242 4242 4242 4242')!;
      expect(t.token, startsWith('sbx_tok_success_'));
      expect(t.token.contains('4242424242424242'), isFalse);
      expect(t.last4, '4242');
      expect(t.brand, 'visa');
      expect(SandboxCards.tokenize('4000 0000 0000 0002')!.scenario, 'declined');
      expect(SandboxCards.tokenize('4111 1111 1111 1111'), isNull); // Luhn-valid but not a sandbox card
    });
  });
}
