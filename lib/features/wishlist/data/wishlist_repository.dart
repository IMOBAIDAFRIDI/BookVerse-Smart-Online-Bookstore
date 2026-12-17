import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';

/// users/{uid}/wishlist/{bookId}. Price-drop and back-in-stock alerts are sent
/// by the onBookUpdated Cloud Function.
class WishlistRepository {
  WishlistRepository(this._db, this._ref);
  final FirebaseFirestore _db;
  final Ref _ref;

  Future<List<Book>> load() async {
    try {
      final uid = _ref.read(currentUserProvider)?.uid;
      if (uid == null) return [];
      final s = await _db
          .collection('users/$uid/wishlist')
          .orderBy('added_at', descending: true)
          .get();
      return await _ref
          .read(catalogRepositoryProvider)
          .booksByIds(s.docs.map((d) => d.id).toList());
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<bool> toggle(Book b) async {
    try {
      final uid = _ref.read(currentUserProvider)?.uid;
      if (uid == null) {
        throw const AppException('Please sign in.', code: 'AUTH_REQUIRED');
      }
      final ref = _db.doc('users/$uid/wishlist/${b.id}');
      if ((await ref.get()).exists) {
        await ref.delete();
        return false;
      }
      await ref.set({
        'book_id': b.id,
        'price_at_add': b.hard.selling.toDouble(),
        'notify_price_drop': true,
        'notify_back_in_stock': true,
        'added_at': nowIso(),
      });
      return true;
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

final wishlistRepositoryProvider = Provider(
  (ref) => WishlistRepository(ref.watch(firestoreProvider), ref),
);

class WishlistController extends AsyncNotifier<List<Book>> {
  @override
  Future<List<Book>> build() {
    ref.watch(currentUserProvider);
    return ref.read(wishlistRepositoryProvider).load();
  }

  Future<bool> toggle(Book b) async {
    final current = state.value ?? [];
    final had = current.any((x) => x.id == b.id);
    state = AsyncData(
      had ? current.where((x) => x.id != b.id).toList() : [b, ...current],
    ); // optimistic
    try {
      return await ref.read(wishlistRepositoryProvider).toggle(b);
    } catch (e) {
      state = AsyncData(current);
      rethrow;
    }
  }
}

final wishlistProvider = AsyncNotifierProvider<WishlistController, List<Book>>(
  WishlistController.new,
);
final isWishlistedProvider = Provider.family<bool, String>(
  (ref, id) =>
      ref.watch(wishlistProvider).value?.any((b) => b.id == id) ?? false,
);
