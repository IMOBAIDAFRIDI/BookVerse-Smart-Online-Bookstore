import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';

class Profile {
  const Profile(this.raw);
  final Map<String, dynamic> raw;
  String get id => raw['id'] as String;
  String? get fullName => raw['full_name'] as String?;
  String? get email => raw['email'] as String?;
  String? get phone => raw['phone'] as String?;
  String? get avatarUrl => raw['avatar_url'] as String?;
  String? get dateOfBirth => raw['date_of_birth'] as String?;
  bool get marketingOptIn => (raw['marketing_opt_in'] as bool?) ?? false;
  bool get socialEmails => (raw['email_social'] as bool?) ?? true;
  String get firstName => (fullName?.trim().isNotEmpty ?? false) ? fullName!.trim().split(' ').first : 'Reader';
}

class Address {
  const Address(this.raw);
  final Map<String, dynamic> raw;
  String get id => raw['id'] as String;
  String get label => raw['label'] as String;
  String get recipient => raw['recipient'] as String;
  String get phone => raw['phone'] as String;
  String get line1 => raw['line1'] as String;
  String? get line2 => raw['line2'] as String?;
  String get city => raw['city'] as String;
  String get province => raw['province'] as String;
  String? get postalCode => raw['postal_code'] as String?;
  bool get isDefault => raw['is_default'] == true;
  String get oneLine => [line1, line2, city, province, postalCode].where((e) => e != null && e.isNotEmpty).join(', ');
}

class AppNotification {
  const AppNotification(this.raw);
  final Map<String, dynamic> raw;
  String get id => raw['id'] as String;
  String get type => raw['type'] as String;
  String get title => raw['title'] as String;
  String get body => raw['body'] as String;
  String? get route => raw['route'] as String?;
  bool get isRead => raw['is_read'] == true;
  DateTime get createdAt => DateTime.parse(raw['created_at'] as String).toLocal();
}

class ProfileRepository {
  ProfileRepository(this._db, this._fns, this._ref);
  final FirebaseFirestore _db;
  final FirebaseFunctions _fns;
  final Ref _ref;
  String get _uid => _ref.read(currentUserProvider)!.uid;
  DocumentReference<Map<String, dynamic>> get _me => _db.doc('users/$_uid');

  Future<T> _g<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<Profile?> profile() => _g(() async {
        final u = _ref.read(currentUserProvider);
        if (u == null) return null;
        final d = await _me.get();
        return Profile({'email': u.email, 'full_name': u.displayName, 'avatar_url': u.photoURL, ...?d.data(), 'id': u.uid});
      });

  Future<void> update(Map<String, dynamic> fields) => _g(() async {
        await _me.set(fields, SetOptions(merge: true));
        if (fields['full_name'] is String) await _ref.read(firebaseAuthProvider).currentUser?.updateDisplayName(fields['full_name'] as String);
      });

  Future<String> uploadAvatar(Uint8List bytes, String ext) => _g(() async {
        final ref = FirebaseStorage.instance.ref('avatars/$_uid/avatar_${DateTime.now().millisecondsSinceEpoch}.$ext');
        await ref.putData(bytes, SettableMetadata(contentType: 'image/${ext == 'jpg' ? 'jpeg' : ext}'));
        final url = await ref.getDownloadURL();
        await update({'avatar_url': url});
        await _ref.read(firebaseAuthProvider).currentUser?.updatePhotoURL(url);
        return url;
      });

  CollectionReference<Map<String, dynamic>> get _addr => _me.collection('addresses');

  Future<List<Address>> addresses() => _g(() async {
        final rows = (await _addr.get()).docs.map(docData).toList();
        rows.sort((a, b) => (a['is_default'] == true ? 0 : 1).compareTo(b['is_default'] == true ? 0 : 1) != 0
            ? (a['is_default'] == true ? 0 : 1).compareTo(b['is_default'] == true ? 0 : 1)
            : ((a['created_at'] ?? '') as String).compareTo((b['created_at'] ?? '') as String));
        return rows.map(Address.new).toList();
      });

  Future<Address> saveAddress(Map<String, dynamic> a) => _g(() async {
        final existing = await _addr.get();
        final batch = _db.batch();
        final makeDefault = a['is_default'] == true || existing.docs.isEmpty;
        if (makeDefault) {
          for (final d in existing.docs) {
            if (d.data()['is_default'] == true) batch.update(d.reference, {'is_default': false});
          }
        }
        final id = a['id'] as String?;
        final ref = id == null ? _addr.doc() : _addr.doc(id);
        final data = {...a, 'is_default': makeDefault, 'created_at': a['created_at'] ?? nowIso()}..remove('id');
        batch.set(ref, data);
        await batch.commit();
        return Address({...data, 'id': ref.id});
      });

  Future<void> deleteAddress(String id) => _g(() => _addr.doc(id).delete());

  CollectionReference<Map<String, dynamic>> get _notes => _me.collection('notifications');

  Future<List<AppNotification>> notifications() => _g(() async {
        final rows = await _notes.orderBy('created_at', descending: true).limit(100).get();
        return rows.docs.map((d) => AppNotification(docData(d))).toList();
      });

  Future<void> markRead(String? id) => _g(() async {
        if (id != null) return _notes.doc(id).update({'is_read': true});
        final unread = await _notes.where('is_read', isEqualTo: false).get();
        final b = _db.batch();
        for (final d in unread.docs) {
          b.update(d.reference, {'is_read': true});
        }
        await b.commit();
      });

  Future<Map<String, dynamic>> stats() => _g(() async => Map<String, dynamic>.from(await callFn(_fns, 'myStats') as Map));

  Future<List<Map<String, dynamic>>> goals() => _g(() async {
        final s = await _me.collection('goals').where('is_active', isEqualTo: true).get();
        return s.docs.map(docData).toList();
      });

  Future<void> setGoal(String period, String type, int target) => _g(() => _me
      .collection('goals')
      .doc(period)
      .set({'period': period, 'target_type': type, 'target': target, 'is_active': true, 'created_at': nowIso()}));

  Future<List<Map<String, dynamic>>> loyalty() => _g(() async {
        final s = await _me.collection('points').orderBy('created_at', descending: true).get();
        return s.docs.map(docData).toList();
      });

  Stream<List<Map<String, dynamic>>> notificationStream() =>
      _notes.orderBy('created_at', descending: true).limit(50).snapshots().map((s) => s.docs.map(docData).toList());
}

final profileRepositoryProvider = Provider((ref) => ProfileRepository(ref.watch(firestoreProvider), ref.watch(functionsProvider), ref));
final profileProvider = FutureProvider<Profile?>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(profileRepositoryProvider).profile();
});
final addressesProvider = FutureProvider<List<Address>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(profileRepositoryProvider).addresses();
});
final statsProvider = FutureProvider<Map<String, dynamic>>((ref) async {
  // Guests have no reading stats – don't call the server (it would answer 401).
  if (ref.watch(currentUserProvider) == null) return <String, dynamic>{};
  return ref.watch(profileRepositoryProvider).stats();
});
final goalsProvider = FutureProvider((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(profileRepositoryProvider).goals();
});
final notificationsProvider = StreamProvider<List<AppNotification>>((ref) {
  final user = ref.watch(currentUserProvider);
  if (user == null) return Stream.value(const []);
  return ref.watch(profileRepositoryProvider).notificationStream().map((rows) => rows.map(AppNotification.new).toList());
});
final unreadCountProvider = Provider<int>((ref) => ref.watch(notificationsProvider).value?.where((n) => !n.isRead).length ?? 0);
