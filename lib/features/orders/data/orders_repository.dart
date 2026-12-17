import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/services/firebase_providers.dart';

class OrderItem {
  const OrderItem(this.raw);
  final Map<String, dynamic> raw;
  String get bookId => raw['book_id'] as String;
  String get title => raw['title_snapshot'] as String;
  String? get cover => raw['cover_snapshot'] as String?;
  BookFormat get format => BookFormat.parse(raw['format'] as String);
  int get quantity => raw['quantity'] as int;
  Decimal get unitPrice => dec(raw['unit_price']);
  Decimal? get unitOriginal => raw['unit_original_price'] == null
      ? null
      : dec(raw['unit_original_price']);
  Decimal get lineTotal => dec(raw['line_total']);
  Decimal get discountPercent => dec(raw['discount_percent']);
  String? get digitalStatus => raw['digital_status'] as String?;
}

class Order {
  const Order(this.raw);
  final Map<String, dynamic> raw;
  String get id => raw['id'] as String;
  String get number => raw['order_number'] as String;
  String? get status => raw['status'] as String?;
  String get paymentStatus => raw['payment_status'] as String;
  String get paymentMethod => raw['payment_method'] as String;
  bool get hasPhysical => raw['has_physical'] as bool;
  bool get hasDigital => raw['has_digital'] as bool;
  Decimal get subtotalOriginal => dec(raw['subtotal_original']);
  Decimal get subtotal => dec(raw['subtotal']);
  Decimal get productSavings => dec(raw['product_savings']);
  Decimal get couponDiscount => dec(raw['coupon_discount']);
  String? get couponCode => raw['coupon_code'] as String?;
  Decimal get deliveryFee => dec(raw['delivery_fee']);
  Decimal get grandTotal => dec(raw['grand_total']);
  Map<String, dynamic>? get address =>
      raw['shipping_address'] as Map<String, dynamic>?;
  DateTime get createdAt =>
      DateTime.parse(raw['created_at'] as String).toLocal();
  DateTime? get estimatedDelivery => raw['estimated_delivery'] == null
      ? null
      : DateTime.parse(raw['estimated_delivery'] as String);
  List<OrderItem> get items => ((raw['order_items'] as List?) ?? const [])
      .map((e) => OrderItem(e as Map<String, dynamic>))
      .toList();
  List<Map<String, dynamic>> get history =>
      ((raw['order_status_history'] as List?) ?? const [])
          .cast<Map<String, dynamic>>()
        ..sort(
          (a, b) =>
              (a['created_at'] as String).compareTo(b['created_at'] as String),
        );
  Map<String, dynamic>? get shipment {
    final s = raw['shipments'];
    if (s is List) return s.isEmpty ? null : s.first as Map<String, dynamic>;
    return s as Map<String, dynamic>?;
  }

  String? get latestPaymentId {
    final p = (raw['payments'] as List?) ?? const [];
    if (p.isEmpty) return null;
    final sorted = [...p]
      ..sort(
        (a, b) =>
            (b['created_at'] as String).compareTo(a['created_at'] as String),
      );
    return sorted.first['id'] as String;
  }

  bool get isPaid => ['paid', 'verified', 'partially_refunded'].contains(paymentStatus);
  /// Set when the order was cancelled (also for PDF-only orders, which have no shipping status).
  bool get isCancelled => raw['cancelled_at'] != null || status == 'cancelled';
  bool get awaitingOnlinePayment =>
      paymentMethod != 'cod' && !isCancelled && ['pending', 'awaiting_customer_approval', 'processing', 'verifying', 'failed', 'expired', 'cancelled'].contains(paymentStatus);
  bool get cancellable =>
      (hasPhysical &&
          ['pending', 'confirmed', 'processing'].contains(status) &&
          !(hasDigital && isPaid)) ||
      (!hasPhysical && !isPaid && !isCancelled);
  bool get refundable => isPaid;

  String get displayStatus {
    if (isCancelled && !isPaid && paymentStatus != 'refunded') return 'Cancelled';
    if (paymentStatus == 'failed') return 'Payment failed';
    if (paymentStatus == 'refunded') return 'Refunded';
    if (!hasPhysical) {
      return switch (paymentStatus) {
        'verified' || 'paid' => 'In your library',
        'partially_refunded' => 'Partially refunded',
        'cancelled' => 'Payment cancelled',
        'expired' => 'Payment expired',
        'requires_reconciliation' => 'Under review',
        _ => 'Payment pending',
      };
    }
    return _title(status ?? 'pending');
  }

  static String _title(String s) =>
      s.split('_').map((w) => w[0].toUpperCase() + w.substring(1)).join(' ');
}

class OrderPlacement {
  const OrderPlacement(this.raw);
  final Map<String, dynamic> raw;
  String get orderId => raw['order_id'] as String;
  String get orderNumber => raw['order_number'] as String;
  String? get paymentId => raw['payment_id'] as String?;
  bool get requiresOnlinePayment => raw['requires_online_payment'] == true;
  Decimal get grandTotal => dec(raw['grand_total']);
}

class OrdersRepository {
  OrdersRepository(this._db, this._fns, this._ref);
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

  Future<List<Order>> myOrders() => _g(() async {
    final uid = _ref.read(currentUserProvider)?.uid;
    if (uid == null) return <Order>[];
    final s = await _db
        .collection('orders')
        .where('user_id', isEqualTo: uid)
        .orderBy('created_at', descending: true)
        .get();
    return s.docs.map((d) => Order(docData(d))).toList();
  });

  Future<Order> order(String id) =>
      _g(() async => Order(docData(await _db.doc('orders/$id').get())));

  /// Realtime order tracking (status changes made by admins appear instantly).
  Stream<Order> watch(String id) => _db
      .doc('orders/$id')
      .snapshots()
      .where((d) => d.exists)
      .map((d) => Order(docData(d)));

  Future<OrderPlacement> place({
    required String method,
    String? addressId,
    String? coupon,
    required String idempotencyKey,
  }) => _g(
    () async => OrderPlacement(
      Map<String, dynamic>.from(
        await callFn(_fns, 'placeOrder', {
          'payment_method': method,
          'address_id': addressId,
          'coupon': coupon,
          'idempotency_key': idempotencyKey,
        }) as Map,
      ),
    ),
  );

  Future<Map<String, dynamic>> startPayment(String paymentId) => _g(
    () async => Map<String, dynamic>.from(
      await callFn(_fns, 'startPayment', {'payment_id': paymentId}) as Map,
    ),
  );

  /// Sandbox gateway: the Cloud Function signs the event like a real gateway
  /// and verifies it server-side before unlocking PDFs.
  /// Starts (or resumes) a gateway attempt. Cards send only a token, brand and last 4 digits.
  Future<Map<String, dynamic>> initiatePayment(String paymentId, {required String method, String? mobile, Map<String, String>? card}) => _g(
    () async => Map<String, dynamic>.from(
      await callFn(_fns, 'initiatePayment', {'payment_id': paymentId, 'method': method, 'mobile': mobile, 'card': card}) as Map,
    ),
  );

  /// Sandbox only: simulates the customer acting in the wallet / bank app.
  Future<void> sandboxAction(String paymentId, String action, {String? otp}) =>
      _g(() => callFn(_fns, 'sandboxGatewayAction', {'payment_id': paymentId, 'action': action, 'otp': otp}));

  /// Asks the server to query the gateway for the existing transaction (never creates a new charge).
  Future<Map<String, dynamic>> checkPaymentStatus(String paymentId) => _g(
    () async => Map<String, dynamic>.from(await callFn(_fns, 'checkPaymentStatus', {'payment_id': paymentId}) as Map),
  );

  Future<void> cancelPayment(String paymentId) => _g(() => callFn(_fns, 'cancelPayment', {'payment_id': paymentId}));

  /// Real-time payment status (Firestore listener) – the waiting screen updates without refresh.
  Stream<Map<String, dynamic>> paymentStream(String paymentId) =>
      _db.doc('payments/$paymentId').snapshots().where((d) => d.exists).map((d) => {...d.data()!, 'id': d.id});

  Future<void> cancel(String id, String reason) =>
      _g(() => callFn(_fns, 'cancelOrder', {'order_id': id, 'reason': reason}));
  Future<void> requestRefund(String id, String reason) => _g(
    () => callFn(_fns, 'requestRefund', {'order_id': id, 'reason': reason}),
  );
  Future<int> reorder(String id) => _g(
    () async =>
        (await callFn(_fns, 'reorder', {'order_id': id}) as num).toInt(),
  );
}

final ordersRepositoryProvider = Provider(
  (ref) => OrdersRepository(
    ref.watch(firestoreProvider),
    ref.watch(functionsProvider),
    ref,
  ),
);
final myOrdersProvider = FutureProvider<List<Order>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(ordersRepositoryProvider).myOrders();
});
final orderProvider = StreamProvider.family<Order, String>(
  (ref, id) => ref.watch(ordersRepositoryProvider).watch(id),
);
