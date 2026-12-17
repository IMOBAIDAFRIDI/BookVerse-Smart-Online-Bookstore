import 'dart:async';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Centralised error type shown to users. Cloud Functions raise business
/// errors as "CODE: message", translated here into friendly text.
class AppException implements Exception {
  const AppException(this.message, {this.code, this.retryable = false});

  final String message;
  final String? code;
  final bool retryable;

  static const _friendly = <String, String>{
    'AUTH_REQUIRED': 'Please sign in to continue.',
    'FORBIDDEN': 'You do not have permission to do that.',
    'CART_EMPTY': 'Your cart is empty.',
    'PDF_ACCESS_DENIED': 'You need to purchase this PDF to read it.',
  };

  static AppException _coded(String raw, {String? fallbackCode}) {
    // The web SDK sometimes appends the HTTP status, e.g. "… [400]" – not meant for customers.
    raw = raw.replaceAll(RegExp(r'\s*\[\d{3}\]\s*$'), '');
    final m = RegExp(r'^([A-Z_]+)(?::\s*(.*))?$', dotAll: true).firstMatch(raw.trim());
    if (m != null) {
      final code = m.group(1)!;
      return AppException(m.group(2) ?? _friendly[code] ?? raw, code: code);
    }
    return AppException(raw, code: fallbackCode);
  }

  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is TimeoutException) {
      return const AppException('No internet connection. Check your network and try again.', code: 'OFFLINE', retryable: true);
    }
    if (error is FirebaseFunctionsException) {
      if (error.code == 'unavailable' || error.code == 'deadline-exceeded') {
        return const AppException('The server is not reachable right now. Please try again.', code: 'OFFLINE', retryable: true);
      }
      if (error.code == 'not-found' && (error.message ?? '').toLowerCase() == 'not found') {
        return const AppException('This feature is not available on the server yet.', code: 'FUNCTION_MISSING', retryable: true);
      }
      return _coded(error.message ?? 'Something went wrong', fallbackCode: error.code);
    }
    if (error is FirebaseAuthException) return AppException(_auth(error), code: error.code);
    if (error is FirebaseException) {
      return switch (error.code) {
        'permission-denied' => const AppException('You do not have permission to do that.', code: 'FORBIDDEN'),
        'unavailable' => const AppException('No internet connection. Showing saved data where possible.', code: 'OFFLINE', retryable: true),
        'not-found' => const AppException('Not found.', code: 'NOT_FOUND'),
        _ => AppException('Something went wrong. Please try again.', code: error.code, retryable: true),
      };
    }
    return AppException(error.toString().replaceFirst('Exception: ', ''), retryable: true);
  }

  static String _auth(FirebaseAuthException e) => switch (e.code) {
        'invalid-credential' || 'wrong-password' || 'user-not-found' || 'invalid-login-credentials' => 'Incorrect email or password.',
        'email-already-in-use' => 'An account with this email already exists.',
        'weak-password' => 'Please choose a stronger password.',
        'invalid-email' => 'Enter a valid email address.',
        'too-many-requests' => 'Too many attempts. Please wait a minute and try again.',
        'requires-recent-login' => 'For security, please sign in again and retry.',
        'network-request-failed' => 'No internet connection.',
        'popup-closed-by-user' || 'cancelled-popup-request' => 'Sign-in was cancelled.',
        'user-disabled' => 'This account has been disabled.',
        _ => e.message ?? 'Authentication failed.',
      };

  @override
  String toString() => message;
}
