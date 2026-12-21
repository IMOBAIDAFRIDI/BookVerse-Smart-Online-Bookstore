import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/services/local_query_cache.dart';
import '../domain/book.dart';
import 'search_engine.dart';

class SearchFilters {
  const SearchFilters({
    this.query,
    this.category,
    this.author,
    this.language,
    this.minPrice,
    this.maxPrice,
    this.minDiscount,
    this.minRating,
    this.hardOnly = false,
    this.pdfOnly = false,
    this.sort = 'relevance',
  });

  final String? query;
  final String? category;
  final String? author;
  final String? language;
  final double? minPrice;
  final double? maxPrice;
  final double? minDiscount;
  final double? minRating;
  final bool hardOnly;
  final bool pdfOnly;
  final String sort;

  int get activeCount =>
      [category, author, language, minPrice, maxPrice, minDiscount, minRating].where((e) => e != null).length + (hardOnly ? 1 : 0) + (pdfOnly ? 1 : 0);

  SearchFilters copyWith({
    String? query,
    String? Function()? category,
    String? Function()? author,
    String? Function()? language,
    double? Function()? minPrice,
    double? Function()? maxPrice,
    double? Function()? minDiscount,
    double? Function()? minRating,
    bool? hardOnly,
    bool? pdfOnly,
    String? sort,
  }) =>
      SearchFilters(
        query: query ?? this.query,
        category: category != null ? category() : this.category,
        author: author != null ? author() : this.author,
        language: language != null ? language() : this.language,
        minPrice: minPrice != null ? minPrice() : this.minPrice,
        maxPrice: maxPrice != null ? maxPrice() : this.maxPrice,
        minDiscount: minDiscount != null ? minDiscount() : this.minDiscount,
        minRating: minRating != null ? minRating() : this.minRating,
        hardOnly: hardOnly ?? this.hardOnly,
        pdfOnly: pdfOnly ?? this.pdfOnly,
        sort: sort ?? this.sort,
      );

  @override
  bool operator ==(Object other) =>
      other is SearchFilters &&
      other.query == query &&
      other.category == category &&
      other.author == author &&
      other.language == language &&
      other.minPrice == minPrice &&
      other.maxPrice == maxPrice &&
      other.minDiscount == minDiscount &&
      other.minRating == minRating &&
      other.hardOnly == hardOnly &&
      other.pdfOnly == pdfOnly &&
      other.sort == sort;

  @override
  int get hashCode => Object.hash(query, category, author, language, minPrice, maxPrice, minDiscount, minRating, hardOnly, pdfOnly, sort);
}

class Suggestion {
  const Suggestion(this.label, this.kind, this.bookId);
  final String label;
  final String kind;
  final String? bookId;
}

/// Repository pattern over Cloud Firestore. The whole active catalogue is
/// small (a few hundred books) so it is loaded once, cached by Firestore's
/// offline persistence, and searched/filtered on the device. For very large
/// catalogues swap [SearchEngine] for Algolia/Typesense.
class CatalogRepository {
  CatalogRepository(this._db, this._ref);
  final FirebaseFirestore _db;
  final Ref _ref;

  String? get _uid => _ref.read(currentUserProvider)?.uid;

  Future<T> _guard<T>(Future<T> Function() run) async {
    try {
      return await run();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<List<Book>> all() => _guard(() async {
        final snap = await _db.collection('books').where('is_archived', isEqualTo: false).get();
        return snap.docs.map((d) => Book.fromJson(docData(d))).toList();
      });

  Future<List<Book>> _books() => _ref.read(allBooksProvider.future);

  Future<List<Category>> categories() => _guard(() async {
        final s = await cacheFirst(_db.collection('categories').where('is_active', isEqualTo: true).orderBy('sort_order'));
        return s.docs.map((d) => Category.fromJson(docData(d))).toList();
      });

  Future<List<Banner>> banners() => _guard(() async {
        final now = DateTime.now().toUtc().toIso8601String();
        final s = await _db.collection('banners').where('is_active', isEqualTo: true).orderBy('sort_order').get();
        return s.docs.map((d) => docData(d)).where((b) => b['ends_at'] == null || (b['ends_at'] as String).compareTo(now) > 0).map(Banner.fromJson).toList();
      });

  Future<List<Book>> shelf(String kind, {int limit = 12}) async {
    final books = await _books();
    final list = [...books];
    int byNum(num? a, num? b) => (b ?? 0).compareTo(a ?? 0);
    switch (kind) {
      case 'featured':
        list.retainWhere((b) => b.isFeatured);
        list.sort((a, b) => byNum(a.popularity, b.popularity));
      case 'new':
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case 'bestselling':
        list.sort((a, b) => byNum(a.popularity, b.popularity));
      case 'top_rated':
        list.sort((a, b) => a.rating == b.rating ? byNum(a.reviewCount, b.reviewCount) : byNum(a.rating, b.rating));
      case 'discounted':
        list.retainWhere((b) => b.hard.hasDiscount);
        list.sort((a, b) => byNum(a.hard.discountPercent.toDouble(), b.hard.discountPercent.toDouble()));
      case 'trending':
        list.retainWhere((b) => b.popularity >= 200);
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case 'pdf':
        list.retainWhere((b) => b.pdfAvailable && b.pdfRights == 'public_domain');
    }
    return list.take(limit).toList();
  }

  Future<Book> book(String id) => _guard(() async {
        final d = await _db.doc('books/$id').get();
        if (!d.exists) throw const AppException('This book is no longer available.', code: 'NOT_FOUND');
        return Book.fromJson(docData(d));
      });

  Future<List<Book>> booksByIds(List<String> ids) async {
    if (ids.isEmpty) return [];
    final map = {for (final b in await _books()) b.id: b};
    // books removed from the catalogue (archived) are still shown to people who own them
    for (final id in ids.where((i) => !map.containsKey(i))) {
      try {
        final d = await _db.doc('books/$id').get();
        if (d.exists) map[id] = Book.fromJson(docData(d));
      } catch (_) {/* not owned – hidden */}
    }
    return [for (final id in ids) if (map[id] != null) map[id]!];
  }

  Future<List<Book>> search(SearchFilters f, {int limit = 40, int offset = 0}) async =>
      SearchEngine.run(await _books(), f).skip(offset).take(limit).toList();

  Future<List<Suggestion>> suggestions(String q) async {
    if (q.trim().length < 2) return [];
    final books = await _books();
    return SearchEngine.suggest(books, q.trim());
  }

  Future<List<Book>> similar(Book b, {int limit = 10}) async {
    if (b.categorySlugs.isEmpty) return [];
    final books = await _books();
    final list = books.where((x) => x.id != b.id && x.categorySlugs.contains(b.categorySlugs.first)).toList()
      ..sort((x, y) => y.rating.compareTo(x.rating));
    return list.take(limit).toList();
  }

  /// "Frequently bought together": other books from orders containing this one.
  Future<List<Book>> boughtTogether(Book b) async {
    try {
      final s = await _db.collection('orders').where('book_ids', arrayContains: b.id).limit(30).get();
      final ids = <String>{for (final o in s.docs) ...((o.data()['book_ids'] as List?) ?? const []).cast<String>()}..remove(b.id);
      if (ids.isNotEmpty) return (await booksByIds(ids.take(3).toList())).where((x) => x.id != b.id).toList();
    } catch (_) {/* guests cannot read orders – fall back */}
    return (await similar(b, limit: 4)).where((x) => x.id != b.id).take(3).toList();
  }

  /// Personalised: categories of viewed / wishlisted / owned books.
  Future<List<Book>> recommended({int limit = 10}) async {
    final books = await _books();
    final uid = _uid;
    final weights = <String, int>{};
    if (uid != null) {
      final ids = <String>{};
      for (final c in ['recentlyViewed', 'wishlist', 'library']) {
        try {
          final s = await _db.collection('users/$uid/$c').limit(30).get();
          ids.addAll(s.docs.map((d) => d.id));
        } catch (_) {}
      }
      for (final b in books.where((b) => ids.contains(b.id))) {
        for (final c in b.categorySlugs) {
          weights[c] = (weights[c] ?? 0) + 1;
        }
      }
    }
    int score(Book b) => b.categorySlugs.fold(0, (s, c) => s + (weights[c] ?? 0));
    final list = [...books]..sort((a, b) => score(a) != score(b) ? score(b).compareTo(score(a)) : b.rating.compareTo(a.rating));
    return list.take(limit).toList();
  }

  Future<({DateTime endsAt, List<Book> books})?> flashSale() => _guard(() async {
        final now = DateTime.now().toUtc().toIso8601String();
        final s = await _db.collection('flashSales').where('is_active', isEqualTo: true).get();
        final live = s.docs.map(docData).where((f) => (f['starts_at'] as String).compareTo(now) <= 0 && (f['ends_at'] as String).compareTo(now) > 0).toList()
          ..sort((a, b) => (a['ends_at'] as String).compareTo(b['ends_at'] as String));
        if (live.isEmpty) return null;
        final ids = ((live.first['book_ids'] as List?) ?? const []).cast<String>();
        return (endsAt: DateTime.parse(live.first['ends_at'] as String).toLocal(), books: await booksByIds(ids));
      });

  Future<List<({String name, int count})>> popularAuthors() async {
    final books = [...await _books()]..sort((a, b) => b.popularity.compareTo(a.popularity));
    final counts = <String, int>{};
    for (final b in books.take(60)) {
      for (final a in b.authors) {
        counts[a] = (counts[a] ?? 0) + 1;
      }
    }
    final sorted = counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(10).map((e) => (name: e.key, count: e.value)).toList();
  }

  Future<void> trackView(String bookId) async {
    final uid = _uid;
    if (uid == null) return;
    try {
      await _db.doc('users/$uid/recentlyViewed/$bookId').set({'book_id': bookId, 'viewed_at': nowIso()});
    } catch (_) {}
  }

  Future<List<Book>> recentlyViewed() async {
    final uid = _uid;
    if (uid == null) return [];
    final s = await _db.collection('users/$uid/recentlyViewed').orderBy('viewed_at', descending: true).limit(12).get();
    return booksByIds(s.docs.map((d) => d.id).toList());
  }

  Future<void> saveSearch(String q) async {
    final uid = _uid;
    if (uid == null || q.trim().isEmpty) return;
    try {
      await _db.collection('users/$uid/searchHistory').add({'query': q.trim(), 'created_at': nowIso()});
    } catch (_) {}
  }

  Future<List<String>> searchHistory() async {
    final uid = _uid;
    if (uid == null) return [];
    final s = await _db.collection('users/$uid/searchHistory').orderBy('created_at', descending: true).limit(30).get();
    return s.docs.map((d) => d.data()['query'] as String).toSet().take(8).toList();
  }

  Future<void> clearSearchHistory() async {
    final uid = _uid;
    if (uid == null) return;
    final s = await _db.collection('users/$uid/searchHistory').get();
    final b = _db.batch();
    for (final d in s.docs) {
      b.delete(d.reference);
    }
    await b.commit();
  }

  // Reviews ---------------------------------------------------------------
  Future<List<Review>> reviews(String bookId, {String sort = 'recent', int? stars}) => _guard(() async {
        final s = await _db.collection('reviews').where('book_id', isEqualTo: bookId).where('status', isEqualTo: 'published').get();
        var rows = s.docs.map(docData).toList();
        if (stars != null) rows = rows.where((r) => r['rating'] == stars).toList();
        int cmp(Map a, Map b, String k) => (b[k] as num? ?? 0).compareTo(a[k] as num? ?? 0);
        rows.sort(switch (sort) {
          'helpful' => (a, b) => cmp(a, b, 'likes_count'),
          'highest' => (a, b) => cmp(a, b, 'rating'),
          'lowest' => (a, b) => -cmp(a, b, 'rating'),
          _ => (a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String),
        });
        final me = _uid;
        final liked = <String>{};
        if (me != null) {
          for (final r in rows.take(50)) {
            final l = await _db.doc('reviews/${r['id']}/likes/$me').get();
            if (l.exists) liked.add(r['id'] as String);
          }
        }
        return rows.take(50).map((r) => Review.fromJson({...r, 'review_likes': liked.contains(r['id']) ? [{'user_id': me}] : []}, me: me)).toList();
      });

  Future<Map<int, int>> ratingDistribution(String bookId) => _guard(() async {
        final s = await _db.collection('reviews').where('book_id', isEqualTo: bookId).where('status', isEqualTo: 'published').get();
        final m = {for (var i = 1; i <= 5; i++) i: 0};
        for (final r in s.docs) {
          final v = (r.data()['rating'] as num).toInt();
          m[v] = m[v]! + 1;
        }
        return m;
      });

  /// Rating summary, verified-purchase badge and reviewer achievement are
  /// maintained by the onReviewCreated/Updated/Deleted Cloud Functions.
  Future<void> upsertReview({required String bookId, required int rating, String? title, String? body}) => _guard(() async {
        final u = _ref.read(currentUserProvider);
        if (u == null) throw const AppException('Please sign in to write a review.', code: 'AUTH_REQUIRED');
        final ref = _db.doc('reviews/${bookId}_${u.uid}');
        final existing = await ref.get();
        if (existing.exists) {
          await ref.update({'rating': rating, 'title': title, 'body': body, 'updated_at': nowIso()});
        } else {
          await ref.set({
            'book_id': bookId,
            'user_id': u.uid,
            'rating': rating,
            'title': title,
            'body': body,
            'status': 'published',
            'is_verified_purchase': false,
            'is_demo': false,
            'author_name': 'BookVerse reader',
            'likes_count': 0,
            'created_at': nowIso(),
            'updated_at': nowIso(),
          });
        }
        Future<void>.delayed(const Duration(seconds: 3), () => _ref.invalidate(allBooksProvider));
      });

  Future<void> deleteReview(String id) => _guard(() async {
        final d = await _db.doc('reviews/$id').get();
        await d.reference.delete();
      });

  Future<void> toggleLike(Review r) => _guard(() async {
        final uid = _uid;
        if (uid == null) throw const AppException('Please sign in to like reviews.', code: 'AUTH_REQUIRED');
        final like = _db.doc('reviews/${r.id}/likes/$uid');
        final review = _db.doc('reviews/${r.id}');
        final b = _db.batch();
        if (r.likedByMe) {
          b.delete(like);
          b.update(review, {'likes_count': FieldValue.increment(-1)});
        } else {
          b.set(like, {'user_id': uid, 'created_at': nowIso()});
          b.update(review, {'likes_count': FieldValue.increment(1)});
        }
        await b.commit();
      });

  Future<void> reportReview(String id, String reason) => _guard(() async {
        final uid = _uid;
        if (uid == null) throw const AppException('Please sign in.', code: 'AUTH_REQUIRED');
        await _db.doc('reviewReports/${id}_$uid').set({'review_id': id, 'reporter_id': uid, 'reason': reason, 'resolved': false, 'created_at': nowIso()});
      });

  /// Public URL of the free sample (first pages), or null if none uploaded.
  Future<String?> sampleUrl(String bookId) async {
    final b = await book(bookId);
    return b.hasSample ? '$functionsBaseUrl/pdfFile?sample=${Uri.encodeQueryComponent(bookId)}' : null;
  }

  /// Free sample PDF (public, first pages only) streamed by the pdfFile Cloud Function.
  Future<Uint8List?> sampleBytes(String bookId) => _guard(() async {
        final r = await http.get(Uri.parse('$functionsBaseUrl/pdfFile?sample=${Uri.encodeQueryComponent(bookId)}'));
        if (r.statusCode != 200) return null;
        return r.bodyBytes;
      });
}

/// Books of one section, fetched directly (fast first paint); falls back to
/// the cached full catalogue when offline.
/// Shows the copy saved on this device at once (repeat visits open in well
/// under a second) and refreshes it from the server in the background, so
/// the next visit has the latest data. First visit / empty cache → server.
/// Prices are always re-checked on the server at checkout.
Future<QuerySnapshot<Map<String, dynamic>>> cacheFirst(Query<Map<String, dynamic>> q) async {
  try {
    final cached = await q.get(const GetOptions(source: Source.cache));
    if (cached.docs.isNotEmpty) {
      q.get(const GetOptions(source: Source.server)).ignore();
      return cached;
    }
  } catch (_) {
    // nothing cached yet
  }
  return q.get();
}

final sectionBooksProvider = FutureProvider.family<List<Book>, String>((ref, slug) async {
  final cached = ref.read(allBooksProvider).value;
  if (cached != null) return cached.where((b) => b.categorySlugs.contains(slug)).toList();
  try {
    final rows = await cachedQuery(
      ref,
      'section_$slug',
      ref.read(firestoreProvider).collection('books').where('category_slugs', arrayContains: slug).where('is_archived', isEqualTo: false),
    );
    return rows.map(Book.fromJson).toList();
  } catch (_) {
    final all = await ref.read(allBooksProvider.future);
    return all.where((b) => b.categorySlugs.contains(slug)).toList();
  }
});

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) => CatalogRepository(ref.watch(firestoreProvider), ref));

/// Whole catalogue (cached). Invalidate after admin edits.
final allBooksProvider = FutureProvider<List<Book>>((ref) => CatalogRepository(ref.watch(firestoreProvider), ref).all());

final categoriesProvider = FutureProvider<List<Category>>((ref) async {
  try {
    final rows = await cachedQuery(
      ref,
      'categories',
      ref.read(firestoreProvider).collection('categories').where('is_active', isEqualTo: true).orderBy('sort_order'),
    );
    return rows.map(Category.fromJson).toList();
  } catch (e) {
    throw AppException.from(e);
  }
});
final bannersProvider = FutureProvider<List<Banner>>((ref) => ref.watch(catalogRepositoryProvider).banners());
final shelfProvider = FutureProvider.family<List<Book>, String>((ref, kind) {
  ref.watch(allBooksProvider);
  return ref.watch(catalogRepositoryProvider).shelf(kind);
});
final bookProvider = FutureProvider.family<Book, String>((ref, id) async {
  final fresh = _freshBooks.remove(id);
  if (fresh != null) return fresh;
  // Opened from a section list? That list is already on the device, so the
  // details page appears at once; the server copy then replaces it.
  final local = savedRow(ref, 'section_', id);
  if (local != null) {
    ref.read(catalogRepositoryProvider).book(id).then((b) {
      _freshBooks[id] = b;
      try {
        ref.invalidateSelf();
      } catch (_) {
        _freshBooks.remove(id);
      }
    }).catchError((_) {}).ignore();
    return Book.fromJson(local);
  }
  return ref.watch(catalogRepositoryProvider).book(id);
});
final _freshBooks = <String, Book>{};
final similarBooksProvider = FutureProvider.family<List<Book>, Book>((ref, b) => ref.watch(catalogRepositoryProvider).similar(b));
final boughtTogetherProvider = FutureProvider.family<List<Book>, Book>((ref, b) => ref.watch(catalogRepositoryProvider).boughtTogether(b));
final recommendedProvider = FutureProvider<List<Book>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(catalogRepositoryProvider).recommended();
});
final recentlyViewedProvider = FutureProvider<List<Book>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(catalogRepositoryProvider).recentlyViewed();
});
final flashSaleProvider = FutureProvider((ref) => ref.watch(catalogRepositoryProvider).flashSale());
final popularAuthorsProvider = FutureProvider((ref) => ref.watch(catalogRepositoryProvider).popularAuthors());
final reviewsProvider = FutureProvider.family<List<Review>, (String, String, int?)>((ref, a) => ref.watch(catalogRepositoryProvider).reviews(a.$1, sort: a.$2, stars: a.$3));
final ratingDistributionProvider = FutureProvider.family<Map<int, int>, String>((ref, id) => ref.watch(catalogRepositoryProvider).ratingDistribution(id));
final searchResultsProvider = FutureProvider.family<List<Book>, SearchFilters>((ref, f) {
  ref.watch(allBooksProvider);
  // every match – the results list/grid builds lazily, so no cut-off at 60
  return ref.watch(catalogRepositoryProvider).search(f, limit: 1 << 30);
});
