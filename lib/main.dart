import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/services/firebase_providers.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/data/auth_repository.dart';
import 'firebase_options.dart';

/// The Firebase configuration is compiled into the app (firebase_options.dart),
/// so users never enter any URL or key. Firebase web config values are public
/// identifiers; access is controlled by Security Rules and Cloud Functions.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Pages opened with push() (sections, books) also show in the browser address bar,
  // so refresh, back/forward and shared links land on the same page.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  // Firebase and local preferences start in parallel to shorten start-up.
  final prefsFuture = SharedPreferences.getInstance();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // test builds only (flutter build web --dart-define=EMULATORS=true): local Firebase emulators
  if (const bool.fromEnvironment('EMULATORS')) {
    FirebaseFirestore.instance.useFirestoreEmulator('127.0.0.1', 8080);
    await FirebaseAuth.instance.useAuthEmulator('127.0.0.1', 9099);
    FirebaseFunctions.instanceFor(region: 'asia-south1').useFunctionsEmulator('127.0.0.1', 5001);
  }
  // offline cache: catalogue, cart and library stay readable without internet
  // (Android/iOS). On the web the IndexedDB cache took ~3 s to open on every
  // visit, so the web uses memory caching plus the instant local copies in
  // core/services/local_query_cache.dart instead.
  FirebaseFirestore.instance.settings = const Settings(persistenceEnabled: !kIsWeb, cacheSizeBytes: 50 * 1024 * 1024);
  final prefs = await prefsFuture;
  final container = ProviderContainer(overrides: [sharedPrefsProvider.overrideWithValue(prefs)]);
  await AuthRepository(container.read(firebaseAuthProvider), container.read(functionsProvider)).enforceRememberMe();
  runApp(UncontrolledProviderScope(container: container, child: const BookVerseApp()));
}
