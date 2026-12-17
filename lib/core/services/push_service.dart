import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

/// Firebase Cloud Messaging. The device token is stored on users/{uid} so the
/// onNotificationCreated / adminSendPush Cloud Functions can push to it.
class PushService {
  static Future<void> registerToken() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    try {
      final m = FirebaseMessaging.instance;
      final perm = await m.requestPermission();
      if (perm.authorizationStatus == AuthorizationStatus.denied) return;
      final ref = FirebaseFirestore.instance.doc('users/${u.uid}');
      // onRegistered emits the token now and whenever it is refreshed.
      m.onRegistered.listen((t) => ref.set({'fcm_token': t}, SetOptions(merge: true)));
      await m.register();
    } catch (e) {
      debugPrint('FCM token unavailable: $e');
    }
  }
}
