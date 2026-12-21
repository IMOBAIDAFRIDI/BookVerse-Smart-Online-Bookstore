import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/services/firebase_providers.dart';
import '../../auth/data/auth_repository.dart';
import '../../catalog/domain/book.dart';

class CartItem {
  const CartItem({required this.id, required this.book, required this.format, required this.quantity, this.savedForLater = false});
  final String id;
  final Book book;
  final BookFormat format;
  final int quantity;
  final bool savedForLater;

  FormatPrice get price => book.pricing.of(format);
  CartLine get line => CartLine(price: price, quantity: quantity);
}

/// Server quote (authoritative) from the quoteCart Cloud Function.
class Quote {
  const Quote(this.raw);
  final Map<String, dynamic> raw;
  Decimal _d(String k) => dec(raw[k]);
  Decimal get subtotalOriginal => _d('subtotal_original');
  Decimal get subtotal => _d('subtotal');
  Decimal get productSavings => _d('product_savings');
  Decimal get couponDiscount => _d('coupon_discount');
  Decimal get deliveryFee => _d('delivery_fee');
  Decimal get grandTotal => _d('grand_total');
  Decimal get totalSavings => _d('total_savings');
  Decimal get freeDeliveryThreshold => _d('free_delivery_threshold');
  bool get hasPhysical => raw['has_physical'] == true;
  bool get hasDigital => raw['has_digital'] == true;
  bool get codAllowed => raw['cod_allowed'] == true;
  /// Payment methods the admin has switched on (from the server quote). Missing list = all on.
  bool methodEnabled(String code) => (raw['enabled_methods'] as Map?)?[code] != false;
  String? get couponCode => raw['coupon_code'] as String?;
  String? get couponError => raw['coupon_error'] as String?;
  List<Map<String, dynamic>> get errors => ((raw['errors'] as List?) ?? const []).cast<Map<String, dynamic>>();
  bool get isValid => errors.isEmpty;
}

class CartState {
  const CartState({this.items = const [], this.quote, this.coupon});
  final List<CartItem> items;
  final Quote? quote;
  final String? coupon;

  List<CartItem> get active => items.where((i) => !i.savedForLater).toList();
  List<CartItem> get saved => items.where((i) => i.savedForLater).toList();
  int get count => active.fold(0, (n, i) => n + i.quantity);
  bool contains(String bookId, BookFormat f) => items.any((i) => i.book.id == bookId && i.format == f && !i.savedForLater);

  /// Instant client-side totals (same formulas as the server).
  CartTotals get localTotals => CartTotals.compute(active.map((e) => e.line).toList(), couponDiscount: quote?.couponDiscount);
}

/// Cart lives in users/{uid}/cart (synced across devices in real time).
/// Totals are always recalculated by the quoteCart Cloud Function.
class CartRepository {
  CartRepository(this._db, this._fns, this._ref);
  final FirebaseFirestore _db;
  final FirebaseFunctions _fns;
  final Ref _ref;

  String get _uid {
    final id = _ref.read(currentUserProvider)?.uid;
    if (id == null) throw const AppException('Please sign in to use your cart.', code: 'AUTH_REQUIRED');
    return id;
  }

  Future<T> _g<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  CollectionReference<Map<String, dynamic>> get _cart => _db.collection('users/$_uid/cart');

  Future<CartState> load() => _g(() async {
        final rows = await _cart.orderBy('added_at').get();
        final user = await _db.doc('users/$_uid').get();
        final ids = rows.docs.map((r) => r.data()['book_id'] as String).toSet().toList();
        final books = <String, Book>{};
        for (var i = 0; i < ids.length; i += 30) {
          final s = await _db.collection('books').where(FieldPath.documentId, whereIn: ids.sublist(i, (i + 30).clamp(0, ids.length))).get();
          for (final d in s.docs) {
            books[d.id] = Book.fromJson(docData(d));
          }
        }
        final items = [
          for (final r in rows.docs)
            if (books[r.data()['book_id']] != null)
              CartItem(
                id: r.id,
                book: books[r.data()['book_id']]!,
                format: BookFormat.parse(r.data()['format'] as String),
                quantity: (r.data()['quantity'] as num).toInt(),
                savedForLater: r.data()['saved_for_later'] == true,
              ),
        ];
        final coupon = user.data()?['cart_coupon'] as String?;
        Quote? q;
        if (items.any((i) => !i.savedForLater)) {
          try {
            q = await quote(coupon);
          } catch (_) {
            q = null; // server quote unavailable – local totals are shown
          }
        }
        return CartState(items: items, quote: q, coupon: coupon);
      });

  Future<Quote> quote([String? coupon]) => _g(() async => Quote(Map<String, dynamic>.from(await callFn(_fns, 'quoteCart', {'coupon': coupon}) as Map)));

  Future<void> _touch() async {
    await _ref.read(authRepositoryProvider).ensureProfile();
    await _db.doc('users/$_uid').set({'cart_updated_at': nowIso(), 'abandoned_reminder_sent': false}, SetOptions(merge: true));
  }

  Future<void> add(String bookId, BookFormat f, {int qty = 1}) => _g(() async {
        if (f == BookFormat.pdf) {
          final dp = await _db.doc('digitalPurchases/${_uid}_$bookId').get();
          if (dp.exists && dp.data()?['revoked_at'] == null) {
            throw const AppException('You already own this PDF – find it in My Library.', code: 'ALREADY_OWNED');
          }
        }
        final ref = _cart.doc('${bookId}_${f.code}');
        final cur = await ref.get();
        final q = f == BookFormat.pdf ? 1 : (((cur.data()?['quantity'] as num?)?.toInt() ?? 0) + qty).clamp(1, 20);
        await ref.set({'book_id': bookId, 'format': f.code, 'quantity': q, 'saved_for_later': false, 'added_at': cur.data()?['added_at'] ?? nowIso()});
        await _touch();
      });

  Future<void> setQuantity(String itemId, int qty) => _g(() async {
        await _cart.doc(itemId).update({'quantity': qty.clamp(1, 20)});
        await _touch();
      });

  Future<void> remove(String itemId) => _g(() => _cart.doc(itemId).delete());

  Future<void> saveForLater(String itemId, bool saved) => _g(() => _cart.doc(itemId).update({'saved_for_later': saved}));

  Future<void> changeFormat(CartItem item, BookFormat to) => _g(() async {
        await add(item.book.id, to, qty: to == BookFormat.pdf ? 1 : item.quantity);
        await remove(item.id);
      });

  Future<Quote> applyCoupon(String? code) => _g(() async {
        final q = await quote(code);
        final ok = code == null || code.isEmpty || q.couponError == null;
        await _db.doc('users/$_uid').set({'cart_coupon': ok && code != null && code.isNotEmpty ? code.toUpperCase() : null}, SetOptions(merge: true));
        if (!ok) throw AppException(q.couponError!, code: 'COUPON_INVALID');
        return q;
      });

  Stream<void> watch() => _cart.snapshots().skip(1).map((_) {});
}

final cartRepositoryProvider = Provider<CartRepository>((ref) => CartRepository(ref.watch(firestoreProvider), ref.watch(functionsProvider), ref));

class CartController extends AsyncNotifier<CartState> {
  StreamSubscription<void>? _sub;
  Timer? _debounce;

  @override
  Future<CartState> build() async {
    final user = ref.watch(currentUserProvider);
    ref.onDispose(() {
      _sub?.cancel();
      _debounce?.cancel();
    });
    if (user == null) return const CartState();
    final repo = ref.read(cartRepositoryProvider);
    // realtime sync across devices
    _sub = repo.watch().listen((_) {
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 500), refresh);
    });
    return repo.load();
  }

  CartRepository get _repo => ref.read(cartRepositoryProvider);

  Future<void> refresh() async => state = await AsyncValue.guard(_repo.load);

  Future<void> _run(Future<void> Function() op) async {
    try {
      await op();
    } finally {
      await refresh();
    }
  }

  Future<void> add(String bookId, BookFormat f, {int qty = 1}) => _run(() => _repo.add(bookId, f, qty: qty));

  Future<void> setQuantity(CartItem i, int q) {
    final s = state.value;
    if (s != null) {
      state = AsyncData(CartState(
        items: [for (final x in s.items) x.id == i.id ? CartItem(id: x.id, book: x.book, format: x.format, quantity: q, savedForLater: x.savedForLater) : x],
        quote: s.quote,
        coupon: s.coupon,
      ));
    }
    return _run(() => _repo.setQuantity(i.id, q));
  }

  Future<void> remove(CartItem i) {
    final s = state.value;
    if (s != null) state = AsyncData(CartState(items: s.items.where((x) => x.id != i.id).toList(), quote: s.quote, coupon: s.coupon));
    return _run(() => _repo.remove(i.id));
  }

  Future<void> saveForLater(CartItem i, bool saved) => _run(() => _repo.saveForLater(i.id, saved));
  Future<void> changeFormat(CartItem i, BookFormat f) => _run(() => _repo.changeFormat(i, f));
  Future<void> applyCoupon(String? code) => _run(() => _repo.applyCoupon(code).then((_) {}));
}

final cartProvider = AsyncNotifierProvider<CartController, CartState>(CartController.new);
final cartCountProvider = Provider<int>((ref) => ref.watch(cartProvider).value?.count ?? 0);
