import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';

/// All admin operations. Reads are protected by Firestore Security Rules
/// (admin role on users/{uid}); every sensitive write goes through an admin
/// Cloud Function that re-checks the role, so a tampered client cannot
/// escalate privileges or bypass the 50 % PDF pricing rule.
class AdminRepository {
  AdminRepository(this.db, this.fns);
  final FirebaseFirestore db;
  final FirebaseFunctions fns;

  Future<T> g<T>(Future<T> Function() f) async {
    try {
      return await f();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<dynamic> _call(String name, [Map<String, dynamic>? data]) => callFn(fns, name, data);

  static const _collections = {
    'orders': 'orders',
    'payments': 'payments',
    'refund_requests': 'refundRequests',
    'admin_digital_purchases': 'digitalPurchases',
    'admin_customers': 'users',
    'profiles': 'users',
    'coupons': 'coupons',
    'promotional_banners': 'banners',
    'flash_sales': 'flashSales',
    'reviews': 'reviews',
    'email_logs': 'emailLogs',
    'email_templates': 'emailTemplates',
    'admin_audit_logs': 'auditLogs',
    'categories': 'categories',
  };

  String _col(String table) => _collections[table] ?? table;

  Future<Map<String, dynamic>> stats({int days = 30}) => g(() async => Map<String, dynamic>.from(await _call('adminDashboard', {'days': days}) as Map));

  Future<Map<String, Map<String, dynamic>>> _byIds(String col, Iterable<String> ids) async {
    final out = <String, Map<String, dynamic>>{};
    final list = ids.toSet().toList();
    for (var i = 0; i < list.length; i += 30) {
      final s = await db.collection(col).where(FieldPath.documentId, whereIn: list.sublist(i, (i + 30).clamp(0, list.length))).get();
      for (final d in s.docs) {
        out[d.id] = docData(d);
      }
    }
    return out;
  }

  /// Generic admin list. Table names are the logical names used by the admin
  /// UI; related data (order number, book title, customer email…) is joined here.
  Future<List<Map<String, dynamic>>> rows(
    String table, {
    String select = '*',
    String? order,
    bool asc = false,
    int limit = 200,
    Map<String, Object>? eq,
    String? search,
    String? searchCol,
  }) =>
      g(() async {
        if (table == 'app_settings') return _settingsRows();
        Query<Map<String, dynamic>> q = db.collection(_col(table));
        eq?.forEach((k, v) => q = q.where(k, isEqualTo: v));
        var rows = (await q.limit(limit).get()).docs.map(docData).toList();
        if (order != null) {
          int c(Map a, Map b) {
            final x = a[order], y = b[order];
            if (x == null && y == null) return 0;
            if (x == null) return 1;
            if (y == null) return -1;
            return (x as Comparable).compareTo(y);
          }

          rows.sort((a, b) => asc ? c(a, b) : -c(a, b));
        }
        rows = await _join(table, rows);
        if (search != null && search.isNotEmpty && searchCol != null) {
          final s = search.toLowerCase();
          rows = rows.where((r) => '${r[searchCol] ?? ''} ${r['full_name'] ?? ''}'.toLowerCase().contains(s)).toList();
        }
        return rows;
      });

  Future<List<Map<String, dynamic>>> _join(String table, List<Map<String, dynamic>> rows) async {
    switch (table) {
      case 'payments':
        final users = await _byIds('users', rows.map((r) => (r['user_id'] as String?) ?? '-'));
        return [
          for (final p in rows)
            {
              ...p,
              'orders': {'order_number': p['order_number']},
              'customer_name': users[p['user_id']]?['full_name'] ?? users[p['user_id']]?['email'] ?? '—',
              'customer_email': users[p['user_id']]?['email'],
            },
        ];
      case 'refund_requests':
        final orders = await _byIds('orders', rows.map((r) => r['order_id'] as String));
        return [for (final r in rows) {...r, 'orders': orders[r['order_id']] ?? {'order_number': r['order_number'], 'grand_total': r['grand_total']}}];
      case 'admin_digital_purchases':
        final users = await _byIds('users', rows.map((r) => r['user_id'] as String? ?? '-'));
        return [
          for (final r in rows) {...r, 'email': users[r['user_id']]?['email'], 'full_name': users[r['user_id']]?['full_name']},
        ];
      case 'admin_customers':
        final orders = (await db.collection('orders').get()).docs.map((d) => d.data());
        final count = <String, int>{};
        final value = <String, double>{};
        for (final o in orders) {
          final u = o['user_id'] as String?;
          if (u == null || o['cancelled_at'] != null || o['payment_status'] == 'failed') continue;
          count[u] = (count[u] ?? 0) + 1;
          value[u] = (value[u] ?? 0) + ((o['grand_total'] as num?)?.toDouble() ?? 0);
        }
        return [for (final c in rows) {...c, 'orders_count': count[c['id']] ?? 0, 'lifetime_value': value[c['id']] ?? 0}];
      case 'flash_sales':
        return [
          for (final f in rows) {...f, 'flash_sale_items': [for (final id in (f['book_ids'] as List? ?? const [])) {'book_id': id}]},
        ];
      case 'reviews':
        final books = await _byIds('books', rows.map((r) => r['book_id'] as String));
        final reports = (await db.collection('reviewReports').get()).docs.map(docData).toList();
        return [
          for (final r in rows)
            {
              ...r,
              'books': {'title': books[r['book_id']]?['title'] ?? 'Deleted book'},
              'review_reports': reports.where((x) => x['review_id'] == r['id']).toList(),
            },
        ];
      default:
        return rows;
    }
  }

  Future<List<Map<String, dynamic>>> _settingsRows() async {
    final d = await db.doc('settings/app').get();
    final m = d.data() ?? {};
    return [
      for (final k in (m.keys.toList()..sort()))
        if (k != 'updated_at') {'id': k, 'key': k, 'value': m[k], 'updated_at': m['updated_at']},
    ];
  }

  /// Converts a Firestore book into the shape the admin editor uses.
  Map<String, dynamic> _editorShape(Map<String, dynamic> b) => {
        ...b,
        'book_prices': {
          'hard_original_price': b['hard_original_price'],
          'hard_selling_price': b['hard_selling_price'],
          'pdf_original_price': b['pdf_original_price'],
          'pdf_selling_price': b['pdf_selling_price'],
          'discount_percent': b['discount_percent'],
          'price_status': b['price_status'],
          'original_price_source': b['original_price_source'],
          'pdf_reference_confirmed': b['pdf_reference_confirmed'],
        },
        'inventory': {'quantity': (b['stock'] as num?)?.toInt() ?? 0, 'low_stock_threshold': (b['low_stock_threshold'] as num?)?.toInt() ?? 5},
        'book_authors': [
          for (final (i, a) in ((b['authors'] as List?) ?? const []).indexed) {'position': i, 'authors': {'name': a}},
        ],
        'book_formats': [
          {'format': 'hard', 'is_available': b['hard_available'] != false, 'rights': 'n/a'},
          {'format': 'pdf', 'is_available': b['pdf_available'] == true, 'rights': b['pdf_rights'] ?? 'none'},
        ],
        'publishers': {'name': b['publisher']},
        'book_categories': [for (final s in (b['category_slugs'] as List? ?? const [])) {'category_id': s}],
        'digital_files': b['pdf_path'] == null ? null : {'storage_path': b['pdf_path']},
        'sample_files': b['has_sample'] == true ? {'storage_path': b['sample_path']} : null,
      };

  Future<List<Map<String, dynamic>>> books({String? search, String filter = 'all'}) => g(() async {
        var r = (await db.collection('books').get()).docs.map((d) => _editorShape(docData(d))).toList();
        r.sort((a, b) => ((b['created_at'] ?? '') as String).compareTo((a['created_at'] ?? '') as String));
        if (search != null && search.isNotEmpty) {
          final s = search.toLowerCase();
          r = r.where((b) => '${b['title']} ${b['isbn13'] ?? ''} ${(b['authors'] as List?)?.join(' ')}'.toLowerCase().contains(s)).toList();
        }
        return switch (filter) {
          'archived' => r.where((b) => b['is_archived'] == true).toList(),
          'active' => r.where((b) => b['is_archived'] != true).toList(),
          'unverified' => r.where((b) => b['price_status'] == 'unverified').toList(),
          'low_stock' => r.where((b) => (b['stock'] as num? ?? 0) <= (b['low_stock_threshold'] as num? ?? 5)).toList(),
          _ => r,
        };
      });

  Future<Map<String, dynamic>> bookForEdit(String id) => g(() async => _editorShape(docData(await db.doc('books/$id').get())));

  Future<List<Map<String, dynamic>>> priceHistory(String bookId) => g(() async {
        final s = await db.collection('books/$bookId/priceHistory').get();
        final r = s.docs.map(docData).toList()..sort((a, b) => ((b['changed_at'] ?? '') as String).compareTo((a['changed_at'] ?? '') as String));
        return r.take(30).toList();
      });

  /// PDF prices are always derived on the server (exactly 50 % of the hard copy).
  Future<String> upsertBook(Map<String, dynamic> payload) => g(() async => await _call('adminUpsertBook', payload) as String);

  /// Uploads to Firebase Storage. Paid PDFs go to the private book-pdfs/ folder
  /// (no client read rule); covers and samples are public.
  Future<String> upload(String bucket, String path, Uint8List bytes, String contentType) => g(() async {
        final ref = FirebaseStorage.instance.ref('$bucket/$path');
        await ref.putData(bytes, SettableMetadata(contentType: contentType));
        return bucket == 'book-pdfs' || bucket == 'book-epubs' || bucket == 'samples' ? '$bucket/$path' : await ref.getDownloadURL();
      });

  Future<void> setDigitalFile(String bookId, String path, int size, String rights) =>
      g(() => _call('adminSetFiles', {'book_id': bookId, 'pdf_path': path.startsWith('book-pdfs/') ? path : 'book-pdfs/$path'}));

  Future<void> setEpubFile(String bookId, String path) =>
      g(() => _call('adminSetFiles', {'book_id': bookId, 'epub_path': path.startsWith('book-epubs/') ? path : 'book-epubs/$path'}));

  Future<void> setSampleFile(String bookId, String path) =>
      g(() => _call('adminSetFiles', {'book_id': bookId, 'sample_path': path.startsWith('samples/') ? path : 'samples/$path'}));

  Future<void> updateOrderStatus(String id, String status, {String? note, String? tracking, String? location}) =>
      g(() => _call('adminUpdateOrderStatus', {'order_id': id, 'status': status, 'note': note, 'tracking': tracking, 'location': location}));

  Future<void> resolveRefund(String id, bool approve, String? note) => g(() => _call('adminResolveRefund', {'request_id': id, 'approve': approve, 'note': note}));

  /// Block (disables sign-in everywhere) or unblock a customer.
  Future<void> setUserActive(String userId, bool active) => g(() => _call('adminSetUserActive', {'user_id': userId, 'active': active}));

  Future<void> respondComplaint(String id, String status, String? reply) => g(() => _call('adminRespondComplaint', {'complaint_id': id, 'status': status, 'reply': reply}));

  Future<void> setRole(String userId, String role, bool grant) => g(() => _call('adminSetRole', {'user_id': userId, 'role': role, 'grant': grant}));

  Future<void> upsert(String table, Map<String, dynamic> row, {String? onConflict}) => g(() async {
        final col = _col(table);
        final data = Map<String, dynamic>.from(row);
        String? id = data.remove('id') as String?;
        if (table == 'coupons') {
          final code = (data['code'] as String).trim().toUpperCase();
          data['code'] = code;
          id = code;
          data.putIfAbsent('times_used', () => 0);
        }
        if (table == 'categories') id ??= data['slug'] as String?;
        data.putIfAbsent('created_at', nowIso);
        final ref = id == null ? db.collection(col).doc() : db.doc('$col/$id');
        await ref.set(data, SetOptions(merge: true));
      });

  Future<void> update(String table, String id, Map<String, dynamic> row, {String key = 'id'}) => g(() async {
        if (table == 'app_settings') {
          await db.doc('settings/app').set({id: row['value'], 'updated_at': nowIso()}, SetOptions(merge: true));
          return;
        }
        await db.doc('${_col(table)}/$id').set(row, SetOptions(merge: true));
      });

  Future<void> delete(String table, String id, {String key = 'id'}) => g(() => db.doc('${_col(table)}/$id').delete());

  Future<void> resolveReports(String reviewId) => g(() async {
        final s = await db.collection('reviewReports').where('review_id', isEqualTo: reviewId).get();
        final b = db.batch();
        for (final d in s.docs) {
          b.update(d.reference, {'resolved': true});
        }
        await b.commit();
      });

  Future<void> retryEmail(String id) => g(() => _call('adminRetryEmail', {'id': id}));

  /// Re-sends every queued / failed email now (also runs hourly on the server).
  Future<void> processEmailQueue() => g(() => _call('adminRetryEmail'));

  Future<Map<String, dynamic>> sendPush({required String title, required String body, String? route, String audience = 'all'}) =>
      g(() async => Map<String, dynamic>.from(await _call('adminSendPush', {'title': title, 'body': body, 'route': route, 'audience': audience}) as Map));

  // ---------------------------------------------------------------- payments
  Future<Map<String, dynamic>> paymentStats({int days = 30}) =>
      g(() async => Map<String, dynamic>.from(await _call('adminPaymentStats', {'days': days}) as Map));

  /// Re-queries the gateway for the existing transaction (never marks anything paid by hand).
  Future<Map<String, dynamic>> recheckPayment(String id) => g(() async => Map<String, dynamic>.from(await _call('adminRecheckPayment', {'payment_id': id}) as Map));

  Future<Map<String, dynamic>> refundPayment(String id, {double? amount, required String reason}) =>
      g(() async => Map<String, dynamic>.from(await _call('adminRefundPayment', {'payment_id': id, 'amount': amount, 'reason': reason}) as Map));

  Future<List<Map<String, dynamic>>> _where(String col, String field, Object value) async =>
      (await db.collection(col).where(field, isEqualTo: value).get()).docs.map(docData).toList()
        ..sort((a, b) => '${a['at'] ?? a['created_at'] ?? ''}'.compareTo('${b['at'] ?? b['created_at'] ?? ''}'));

  /// Everything about one payment: attempts, status history, events, refunds.
  Future<Map<String, List<Map<String, dynamic>>>> paymentDetail(String id) => g(() async => {
        'attempts': await _where('paymentAttempts', 'payment_id', id),
        'history': await _where('paymentStatusHistory', 'payment_id', id),
        'events': await _where('paymentEvents', 'payment_id', id),
        'refunds': await _where('refunds', 'payment_id', id),
      });

  Future<List<Map<String, dynamic>>> paymentAudit() => g(() async {
        final s = await db.collection('paymentAuditLogs').orderBy('at', descending: true).limit(200).get();
        return s.docs.map(docData).toList();
      });

  /// Webhooks that failed verification or matched no payment.
  Future<List<Map<String, dynamic>>> unmatchedWebhooks() => g(() async {
        final s = await db.collection('paymentWebhooks').orderBy('received_at', descending: true).limit(300).get();
        return s.docs.map(docData).where((w) => !['paid', 'failed', 'expired', 'awaiting_customer_approval', 'processing'].contains(w['result'])).toList();
      });

  Future<void> revokePdf(String purchaseId, String reason) => g(() => _call('adminRevokePdf', {'purchase_id': purchaseId, 'reason': reason}));
}

final adminRepositoryProvider = Provider((ref) => AdminRepository(ref.watch(firestoreProvider), ref.watch(functionsProvider)));
final adminStatsProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, days) => ref.watch(adminRepositoryProvider).stats(days: days));
