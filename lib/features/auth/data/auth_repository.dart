import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/config/env.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';

/// Firebase Authentication: email/password with email-link verification,
/// password reset by email link, and Google sign-in.
/// Verification and reset emails are sent by Firebase Authentication itself;
/// branded transactional emails come from the Cloud Functions email service.
class AuthRepository {
  AuthRepository(this._auth, this._fns);
  final FirebaseAuth _auth;
  final FirebaseFunctions _fns;

  Future<T> _g<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  ActionCodeSettings get _continue => ActionCodeSettings(url: '${Env.liveUrl}/login', handleCodeInApp: false);

  Future<void> signUp({required String name, required String email, required String password}) => _g(() async {
        final c = await _auth.createUserWithEmailAndPassword(email: email.trim(), password: password);
        await c.user!.updateDisplayName(name.trim());
        await c.user!.sendEmailVerification(_continue);
      });

  /// Reloads the user and returns true once the verification link was opened.
  Future<bool> checkVerified() => _g(() async {
        final u = _auth.currentUser;
        if (u == null) return false;
        await u.reload();
        final ok = _auth.currentUser?.emailVerified ?? false;
        if (ok) {
          await _auth.currentUser!.getIdToken(true);
          await ensureProfile();
          await _notify('welcome');
        }
        return ok;
      });

  /// Makes sure users/{uid} exists (normally created by the onUserCreated function).
  Future<void> ensureProfile() async {
    final u = _auth.currentUser;
    if (u == null) return;
    final ref = FirebaseFirestore.instance.doc('users/${u.uid}');
    try {
      if ((await ref.get()).exists) return;
      await ref.set({
        'email': u.email,
        'full_name': u.displayName,
        'avatar_url': u.photoURL,
        'phone': null,
        'date_of_birth': null,
        'marketing_opt_in': false,
        'fcm_token': null,
        'is_active': true,
        'roles': ['customer'],
        'created_at': DateTime.now().toUtc().toIso8601String(),
        'cart_coupon': null,
        'abandoned_reminder_sent': true,
      });
    } catch (_) {
      /* the server trigger may have created it at the same moment */
    }
  }

  Future<void> resendVerification() => _g(() async {
        final u = _auth.currentUser;
        if (u == null) throw const AppException('Please sign in again to resend the link.', code: 'AUTH_REQUIRED');
        await u.sendEmailVerification(_continue);
      });

  Future<void> signIn({required String email, required String password, required bool rememberMe}) => _g(() async {
        if (kIsWeb) await _auth.setPersistence(rememberMe ? Persistence.LOCAL : Persistence.SESSION);
        final c = await _auth.signInWithEmailAndPassword(email: email.trim(), password: password);
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool('remember_me', rememberMe);
        if (rememberMe) {
          await prefs.setString('remember_email', email.trim());
        } else {
          await prefs.remove('remember_email');
        }
        if (c.user!.emailVerified) await ensureProfile();
        if (!c.user!.emailVerified) {
          throw const AppException('Please verify your email first – we sent you a link.', code: 'EMAIL_NOT_VERIFIED');
        }
      });

  Future<String?> rememberedEmail() async => (await SharedPreferences.getInstance()).getString('remember_email');

  /// Mobile: if "remember me" was off, the session is dropped at next cold start.
  Future<void> enforceRememberMe() async {
    final prefs = await SharedPreferences.getInstance();
    if (!kIsWeb && prefs.getBool('remember_me') == false && _auth.currentUser != null) await _auth.signOut();
  }

  Future<void> signInWithGoogle() => _g(() async {
        final p = GoogleAuthProvider()..setCustomParameters({'prompt': 'select_account'});
        if (kIsWeb) {
          await _auth.signInWithPopup(p);
        } else {
          await _auth.signInWithProvider(p);
        }
        await ensureProfile();
      });

  /// Firebase emails a secure reset link (valid for 1 hour).
  Future<void> sendPasswordReset(String email) => _g(() => _auth.sendPasswordResetEmail(email: email.trim(), actionCodeSettings: _continue));

  Future<void> updatePassword(String newPassword) => _g(() async {
        await _auth.currentUser!.updatePassword(newPassword);
        await _notify('password_changed');
      });

  /// Change password while signed in: re-authenticate first.
  Future<void> changePassword({required String current, required String next}) => _g(() async {
        final u = _auth.currentUser;
        if (u?.email == null) throw const AppException('Please sign in again.', code: 'AUTH_REQUIRED');
        await u!.reauthenticateWithCredential(EmailAuthProvider.credential(email: u.email!, password: current));
        await updatePassword(next);
      });

  Future<void> signOut() => _g(() => _auth.signOut());

  /// Revokes every refresh token of this account (all devices), then signs out here.
  Future<void> signOutEverywhere() => _g(() async {
        await callFn(_fns, 'signOutEverywhere');
        await _auth.signOut();
      });

  Future<void> deleteAccount() => _g(() async {
        await callFn(_fns, 'deleteAccount');
        await _auth.signOut();
      });

  Future<void> _notify(String template) async {
    try {
      await callFn(_fns, 'accountEmail', {'template': template});
    } catch (_) {
      /* email failure must not block the account action */
    }
  }
}

final authRepositoryProvider = Provider((ref) => AuthRepository(ref.watch(firebaseAuthProvider), ref.watch(functionsProvider)));

/// Roles are stored on users/{uid}.roles (only Cloud Functions can change them).
final rolesProvider = StreamProvider<Set<String>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(<String>{});
  return ref.watch(firestoreProvider).doc('users/${user.uid}').snapshots().map((d) => ((d.data()?['roles'] as List?) ?? const []).cast<String>().toSet());
});
final isAdminProvider = Provider<bool>((ref) {
  final r = ref.watch(rolesProvider).value ?? {};
  return r.contains('admin') || r.contains('super_admin');
});
final isSuperAdminProvider = Provider<bool>((ref) => ref.watch(rolesProvider).value?.contains('super_admin') ?? false);

/// Password strength 0..4 for the animated indicator.
int passwordStrength(String p) {
  var s = 0;
  if (p.length >= 8) s++;
  if (RegExp(r'[A-Z]').hasMatch(p) && RegExp(r'[a-z]').hasMatch(p)) s++;
  if (RegExp(r'\d').hasMatch(p)) s++;
  if (RegExp(r'[^A-Za-z0-9]').hasMatch(p)) s++;
  if (p.length < 8) s = s.clamp(0, 1);
  return s;
}

String? validateEmail(String? v) {
  if (v == null || v.trim().isEmpty) return 'Email is required';
  if (!RegExp(r'^[\w.+-]+@[\w-]+(\.[\w-]+)+$').hasMatch(v.trim())) return 'Enter a valid email address';
  return null;
}

String? validatePassword(String? v) {
  if (v == null || v.isEmpty) return 'Password is required';
  if (v.length < 8) return 'Use at least 8 characters';
  if (passwordStrength(v) < 2) return 'Add upper & lower case letters, a number or a symbol';
  return null;
}
