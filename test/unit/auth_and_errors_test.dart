import 'package:bookverse/core/errors/app_exception.dart';
import 'package:bookverse/features/auth/data/auth_repository.dart';
import 'package:bookverse/features/orders/data/orders_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

void main() {
  group('validators', () {
    test('email', () {
      expect(validateEmail('ayesha@bookverse.pk'), isNull);
      expect(validateEmail('ayesha@'), isNotNull);
      expect(validateEmail(''), 'Email is required');
    });
    test('password', () {
      expect(validatePassword('short'), 'Use at least 8 characters');
      expect(validatePassword('abcdefgh'), isNotNull);
      expect(validatePassword('Readmore2026!'), isNull);
    });
    test('strength meter', () {
      expect(passwordStrength(''), 0);
      expect(passwordStrength('abc'), lessThanOrEqualTo(1));
      expect(passwordStrength('Readmore2026!'), 4);
    });
  });

  group('server error mapping', () {
    test('coded Cloud Function errors become friendly messages', () {
      final e = AppException.from(
        FirebaseFunctionsException(
          message: 'COD_NOT_ALLOWED: Cash on Delivery is only available for physical books. PDFs need online payment.',
          code: 'failed-precondition',
        ),
      );
      expect(e.code, 'COD_NOT_ALLOWED');
      expect(e.message, startsWith('Cash on Delivery'));
    });
    test('code-only errors use defaults', () {
      expect(AppException.from(FirebaseFunctionsException(message: 'AUTH_REQUIRED', code: 'unauthenticated')).message, 'Please sign in to continue.');
    });
    test('security-rule violations', () {
      expect(AppException.from(FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied')).code, 'FORBIDDEN');
    });
    test('auth errors', () {
      expect(AppException.from(FirebaseAuthException(code: 'invalid-credential')).message, 'Incorrect email or password.');
      expect(AppException.from(FirebaseAuthException(code: 'email-already-in-use')).message, contains('already exists'));
    });
    test('server unreachable is retryable', () {
      final e = AppException.from(FirebaseFunctionsException(message: 'unavailable', code: 'unavailable'));
      expect(e.retryable, isTrue);
    });
  });

  group('order status logic', () {
    Order o(Map<String, dynamic> m) => Order({
      'id': '1',
      'order_number': 'BV-1',
      'payment_method': 'card',
      'payment_status': 'pending',
      'has_physical': true,
      'has_digital': false,
      'subtotal_original': 0,
      'subtotal': 0,
      'product_savings': 0,
      'coupon_discount': 0,
      'delivery_fee': 0,
      'grand_total': 0,
      'created_at': '2026-12-14T10:00:00Z',
      ...m,
    });
    test('digital-only verified order is in library', () {
      expect(o({'has_physical': false, 'has_digital': true, 'payment_status': 'verified', 'status': null}).displayStatus, 'In your library');
    });
    test('shipped order cannot be cancelled', () {
      expect(o({'status': 'shipped'}).cancellable, isFalse);
      expect(o({'status': 'confirmed'}).cancellable, isTrue);
    });
    test('paid PDF order needs a refund instead of cancellation', () {
      expect(o({'has_digital': true, 'payment_status': 'verified', 'status': 'confirmed'}).cancellable, isFalse);
    });
  });
}
