import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';

class LibraryEntry {
  const LibraryEntry({required this.book, this.currentPage = 1, this.totalPages, this.percent = 0, this.lastOpened, this.completed = false});
  final Book book;
  final int currentPage;
  final int? totalPages;
  final double percent;
  final DateTime? lastOpened;
  final bool completed;
}

class Bookmark {
  const Bookmark(this.id, this.page, this.note);
  final String id;
  final int page;
  final String? note;
}

/// Secure PDF access: the app never knows a permanent URL. It calls the
/// pdfAccess Cloud Function, which verifies ownership and returns a link
/// valid for 5 minutes (and logs the access).
class LibraryRepository {
  LibraryRepository(this._db, this._fns, this._ref);
  final FirebaseFirestore _db;
  final FirebaseFunctions _fns;
  final Ref _ref;

  Future<T> _g<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  String? get _uid => _ref.read(currentUserProvider)?.uid;

  Future<List<LibraryEntry>> load() => _g(() async {
        final uid = _uid;
        if (uid == null) return <LibraryEntry>[];
        final lib = (await _db.collection('users/$uid/library').get()).docs.where((d) => d.data()['is_hidden'] != true).toList();
        if (lib.isEmpty) return <LibraryEntry>[];
        final books = await _ref.read(catalogRepositoryProvider).booksByIds(lib.map((d) => d.id).toList());
        final progress = await _db.collection('users/$uid/progress').get();
        final pmap = {for (final p in progress.docs) p.id: p.data()};
        final bmap = {for (final b in books) b.id: b};
        final entries = [
          for (final r in lib)
            if (bmap[r.id] != null)
              LibraryEntry(
                book: bmap[r.id]!,
                currentPage: (pmap[r.id]?['current_page'] as num?)?.toInt() ?? 1,
                totalPages: (pmap[r.id]?['total_pages'] as num?)?.toInt(),
                percent: (pmap[r.id]?['percent'] as num?)?.toDouble() ?? 0,
                completed: pmap[r.id]?['completed_at'] != null,
                lastOpened: DateTime.tryParse((r.data()['last_opened_at'] ?? r.data()['added_at'] ?? '') as String),
              ),
        ];
        entries.sort((a, b) => (b.lastOpened ?? DateTime(2000)).compareTo(a.lastOpened ?? DateTime(2000)));
        return entries;
      });

  Future<({String url, int expiresIn, String watermark})> signedUrl(String bookId, {bool download = false}) => _g(() async {
        final d = Map<String, dynamic>.from(await callFn(_fns, 'pdfAccess', {'book_id': bookId, 'kind': download ? 'download' : 'read'}) as Map);
        return (url: d['url'] as String, expiresIn: (d['expires_in'] as num).toInt(), watermark: (d['watermark'] as String?) ?? '');
      });

  Future<void> recordReading(String bookId, {required int seconds, required int page, required int totalPages, required String mode}) =>
      _g(() => callFn(_fns, 'recordReading', {'book_id': bookId, 'seconds': seconds, 'page': page, 'total_pages': totalPages, 'mode': mode}));

  CollectionReference<Map<String, dynamic>> get _bm => _db.collection('users/$_uid/bookmarks');

  Future<List<Bookmark>> bookmarks(String bookId) => _g(() async {
        if (_uid == null) return <Bookmark>[];
        final rows = await _bm.where('book_id', isEqualTo: bookId).get();
        final list = rows.docs.map((r) => Bookmark(r.id, (r.data()['page'] as num).toInt(), r.data()['note'] as String?)).toList();
        list.sort((a, b) => a.page.compareTo(b.page));
        return list;
      });

  Future<void> addBookmark(String bookId, int page, {String? note}) =>
      _g(() => _bm.doc('${bookId}_$page').set({'book_id': bookId, 'page': page, 'note': note, 'created_at': nowIso()}));

  Future<void> removeBookmark(String id) => _g(() => _bm.doc(id).delete());

  Future<void> addHighlight(String bookId, int page, String text) =>
      _g(() => _db.collection('users/$_uid/highlights').add({'book_id': bookId, 'page': page, 'text': text, 'created_at': nowIso()}));

  Future<int> lastPage(String bookId) async {
    final prefs = await SharedPreferences.getInstance();
    final local = prefs.getInt('last_page_$bookId');
    try {
      final row = await _db.doc('users/$_uid/progress/$bookId').get();
      return (row.data()?['current_page'] as num?)?.toInt() ?? local ?? 1;
    } catch (_) {
      return local ?? 1; // offline
    }
  }

  Future<void> cacheLastPage(String bookId, int page) async => (await SharedPreferences.getInstance()).setInt('last_page_$bookId', page);
}

final libraryRepositoryProvider = Provider((ref) => LibraryRepository(ref.watch(firestoreProvider), ref.watch(functionsProvider), ref));
/// Changes whenever a PDF is added to / hidden in / removed from the user's
/// library on the server, so [libraryProvider] reloads by itself.
final _libraryChangesProvider = StreamProvider<String>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null) return Stream.value('');
  return ref
      .watch(firestoreProvider)
      .collection('users/${u.uid}/library')
      .snapshots()
      .map((s) => (s.docs.map((d) => '${d.id}:${d.data()['is_hidden'] == true}').toList()..sort()).join(','))
      .distinct();
});

final libraryProvider = FutureProvider<List<LibraryEntry>>((ref) {
  ref.watch(currentUserProvider);
  ref.watch(_libraryChangesProvider.select((v) => v.value));
  return ref.watch(libraryRepositoryProvider).load();
});
final ownsPdfProvider = Provider.family<bool, String>((ref, bookId) => ref.watch(libraryProvider).value?.any((e) => e.book.id == bookId) ?? false);
final bookmarksProvider = FutureProvider.family<List<Bookmark>, String>((ref, id) => ref.watch(libraryRepositoryProvider).bookmarks(id));
