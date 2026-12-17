// Firebase configuration for project bookverse-1214-13658 (public values –
// access is protected by Firestore Security Rules, see firestore.rules).
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) return web;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      _ => web, // iOS/desktop: register an app with `flutterfire configure` for native builds
    };
  }

  static const web = FirebaseOptions(
    apiKey: 'AIzaSyCEvsIlARwuEfsRrD6ROn2wPg5eF2zavYs',
    appId: '1:516342678523:web:5777c679219b92ead4815e',
    messagingSenderId: '516342678523',
    projectId: 'bookverse-1214-13658',
    authDomain: 'bookverse-1214-13658.firebaseapp.com',
    storageBucket: 'bookverse-1214-13658.firebasestorage.app',
  );

  static const android = FirebaseOptions(
    apiKey: 'AIzaSyAV1PbyLtFoUFxx9Ghrypt7YFmGMJ8rL8U',
    appId: '1:516342678523:android:9e52d924de7282c1d4815e',
    messagingSenderId: '516342678523',
    projectId: 'bookverse-1214-13658',
    storageBucket: 'bookverse-1214-13658.firebasestorage.app',
  );
}
