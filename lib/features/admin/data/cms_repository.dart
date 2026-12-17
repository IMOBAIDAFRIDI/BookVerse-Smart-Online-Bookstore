import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/site_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';

/// Admin side of the database-driven configuration.
/// Edits go to `siteConfig/draft` (seeded from the live copy the first time);
/// "Publish" copies the draft to `siteConfig/live` on the server, keeping a
/// snapshot in `siteConfigHistory` so any earlier version can be restored.
class CmsRepository {
  CmsRepository(this._ref);
  final Ref _ref;
  FirebaseFirestore get _db => _ref.read(firestoreProvider);

  Stream<Map<String, dynamic>> draft() => _db.doc('siteConfig/draft').snapshots().asyncMap((d) async {
    if (d.exists) return d.data()!;
    final live = (await _db.doc('siteConfig/live').get()).data() ?? <String, dynamic>{};
    return {...live}..removeWhere((k, _) => ['version', 'published_at', 'published_by', 'publish_note'].contains(k));
  });

  /// Sets one top-level section (e.g. 'branding', 'refund', 'theme') of the draft.
  Future<void> saveSection(String key, Object? value) async {
    try {
      final ref = _db.doc('siteConfig/draft');
      final snap = await ref.get();
      if (!snap.exists) {
        final live = (await _db.doc('siteConfig/live').get()).data() ?? <String, dynamic>{};
        live.removeWhere((k, _) => ['version', 'published_at', 'published_by', 'publish_note'].contains(k));
        await ref.set(live);
      }
      // update() replaces the whole section (no deep merge), so removed keys really disappear
      await ref.update({key: value, 'updated_at': DateTime.now().toUtc().toIso8601String(), 'updated_by': _ref.read(currentUserProvider)?.uid});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<int> publish({String? note}) async {
    try {
      final r = await callFn(_ref.read(functionsProvider), 'adminPublishConfig', {'note': note ?? ''});
      return ((r as Map)['version'] as num).toInt();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> rollback(String historyId) async {
    try {
      await callFn(_ref.read(functionsProvider), 'adminRollbackConfig', {'history_id': historyId});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Discard unpublished edits: the draft becomes a copy of the live config again.
  Future<void> discardDraft() async {
    try {
      final live = (await _db.doc('siteConfig/live').get()).data() ?? <String, dynamic>{};
      live.removeWhere((k, _) => ['version', 'published_at', 'published_by', 'publish_note'].contains(k));
      await _db.doc('siteConfig/draft').set(live);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Stream<List<Map<String, dynamic>>> history() => _db
      .collection('siteConfigHistory')
      .orderBy('archived_at', descending: true)
      .limit(30)
      .snapshots()
      .map((s) => s.docs.map(docData).toList());

  Future<String> uploadAsset(Uint8List bytes, String name, String contentType) async {
    try {
      final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final ref = FirebaseStorage.instance.ref('cms/${DateTime.now().millisecondsSinceEpoch}_$safe');
      await ref.putData(bytes, SettableMetadata(contentType: contentType, cacheControl: 'public, max-age=31536000'));
      return await ref.getDownloadURL();
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

final cmsRepositoryProvider = Provider((ref) => CmsRepository(ref));
final cmsDraftProvider = StreamProvider<Map<String, dynamic>>((ref) => ref.watch(cmsRepositoryProvider).draft());
final cmsDraftConfigProvider = Provider<SiteConfig>((ref) => SiteConfig(ref.watch(cmsDraftProvider).value ?? const {}));
final cmsHistoryProvider = StreamProvider<List<Map<String, dynamic>>>((ref) => ref.watch(cmsRepositoryProvider).history());
