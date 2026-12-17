import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';

class RefundRequest {
  const RefundRequest(this.raw);
  final Map<String, dynamic> raw;
  String get id => raw['id'] as String;
  String get orderId => '${raw['order_id']}';
  String get orderNumber => '${raw['order_number'] ?? ''}';
  String get status => '${raw['status'] ?? 'pending'}';
  String get reason => '${raw['reason'] ?? ''}';
  String get details => '${raw['details'] ?? ''}';
  double get paid => (raw['paid_amount'] as num?)?.toDouble() ?? (raw['grand_total'] as num?)?.toDouble() ?? 0;
  double get deduction => (raw['deduction_amount'] as num?)?.toDouble() ?? 0;
  double get refund => (raw['refund_amount'] as num?)?.toDouble() ?? (raw['grand_total'] as num?)?.toDouble() ?? 0;
  bool get waived => raw['deduction_waived'] == true;
  List<Map<String, dynamic>> get items => ((raw['items'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  List<String> get evidence => ((raw['evidence'] as List?) ?? const []).map((e) => '$e').toList();
  List<Map<String, dynamic>> get history => ((raw['history'] as List?) ?? const []).whereType<Map>().map((e) => e.cast<String, dynamic>()).toList();
  String? get adminNote => raw['admin_note'] as String?;
  DateTime get createdAt => DateTime.tryParse('${raw['created_at']}')?.toLocal() ?? DateTime.now();

  String get statusLabel => refundStatusLabel(status);
}

String refundStatusLabel(String s) => switch (s) {
  'pending' => 'Under review',
  'approved' => 'Approved – processing',
  'awaiting_return' => 'Approved – send the book back',
  'refunded' => 'Refunded',
  'rejected' => 'Rejected',
  _ => s,
};

class RefundsRepository {
  RefundsRepository(this._db, this._ref);
  final FirebaseFirestore _db;
  final Ref _ref;

  String? get _uid => _ref.read(currentUserProvider)?.uid;

  Stream<List<RefundRequest>> myRequests() {
    final u = _uid;
    if (u == null) return Stream.value(const []);
    return _db.collection('refundRequests').where('user_id', isEqualTo: u).snapshots().map((s) {
      final l = s.docs.map((d) => RefundRequest(docData(d))).toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      return l;
    });
  }

  Stream<List<Map<String, dynamic>>> myTransactions() {
    final u = _uid;
    if (u == null) return Stream.value(const []);
    return _db.collection('refunds').where('user_id', isEqualTo: u).snapshots().map((s) {
      final l = s.docs.map(docData).toList()..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
      return l;
    });
  }

  /// Uploads one evidence file into the customer's private folder; returns its Storage path.
  Future<String> uploadEvidence(Uint8List bytes, String name, String contentType) async {
    final u = _uid;
    if (u == null) throw const AppException('Please sign in again');
    final safe = name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
    final path = 'refundEvidence/$u/${DateTime.now().millisecondsSinceEpoch}_$safe';
    await FirebaseStorage.instance.ref(path).putData(bytes, SettableMetadata(contentType: contentType));
    return path;
  }

  Future<String> evidenceUrl(String path) => FirebaseStorage.instance.ref(path).getDownloadURL();

  Future<Map<String, dynamic>> submit({required String orderId, required List<String> items, required String reason, required String details, required List<String> evidence}) async {
    try {
      final r = await callFn(_ref.read(functionsProvider), 'requestRefund', {'order_id': orderId, 'items': items, 'reason': reason, 'details': details, 'evidence': evidence});
      return Map<String, dynamic>.from(r as Map);
    } catch (e) {
      throw AppException.from(e);
    }
  }
}

final refundsRepositoryProvider = Provider((ref) => RefundsRepository(ref.watch(firestoreProvider), ref));
final myRefundRequestsProvider = StreamProvider<List<RefundRequest>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(refundsRepositoryProvider).myRequests();
});
final myRefundTransactionsProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  ref.watch(currentUserProvider);
  return ref.watch(refundsRepositoryProvider).myTransactions();
});
