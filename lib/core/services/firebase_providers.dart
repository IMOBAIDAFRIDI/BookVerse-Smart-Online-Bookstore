import 'package:cloud_functions/cloud_functions.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>((ref) => FirebaseAuth.instance);
final firestoreProvider = Provider<FirebaseFirestore>((ref) => FirebaseFirestore.instance);

/// Emits on every sign-in / sign-out / token refresh.
final authStateProvider = StreamProvider<User?>((ref) => ref.watch(firebaseAuthProvider).userChanges());

/// The Firebase user, even if the email is not verified yet.
final firebaseUserProvider = Provider<User?>((ref) {
  ref.watch(authStateProvider);
  return ref.watch(firebaseAuthProvider).currentUser;
});

/// A user counts as signed in only after verifying their email
/// (Google accounts are already verified).
bool isVerified(User? u) => u != null && (u.emailVerified || u.providerData.any((p) => p.providerId != 'password'));

final currentUserProvider = Provider<User?>((ref) {
  final u = ref.watch(firebaseUserProvider);
  return isVerified(u) ? u : null;
});

final isSignedInProvider = Provider<bool>((ref) => ref.watch(currentUserProvider) != null);

/// Firestore returns Timestamps / ints; the app models use ISO strings & ids.
Map<String, dynamic> docData(DocumentSnapshot<Map<String, dynamic>> d) => {...?d.data(), 'id': d.id};

String nowIso() => DateTime.now().toUtc().toIso8601String();

/// HTTP Cloud Functions base URL (public endpoints such as free PDF samples).
const functionsBaseUrl = 'https://asia-south1-bookverse-1214-13658.cloudfunctions.net';

/// Callable Cloud Functions (asia-south1 / Mumbai).
final functionsProvider = Provider<FirebaseFunctions>((ref) => FirebaseFunctions.instanceFor(region: 'asia-south1'));

/// Calls a Cloud Function and returns its JSON result as a map/list.
Future<dynamic> callFn(FirebaseFunctions fns, String name, [Map<String, dynamic>? data]) async {
  final r = await fns.httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 60))).call<dynamic>(data ?? {});
  return _deep(r.data);
}

dynamic _deep(dynamic v) => switch (v) {
      Map m => {for (final e in m.entries) e.key.toString(): _deep(e.value)},
      List l => l.map(_deep).toList(),
      _ => v,
    };
