import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/common.dart';
import '../../auth/data/auth_repository.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../orders/data/orders_repository.dart';
import '../../orders/presentation/orders_screens.dart' show DeliveryTracker;
import '../data/admin_repository.dart';
import 'admin_shell.dart';
import 'export_utils.dart';

String _dt(Object? iso) => iso == null ? '—' : DateFormat('d MMM yy, HH:mm').format(DateTime.parse(iso as String).toLocal());

Future<void> _run(BuildContext context, Future<void> Function() f, [String? ok]) async {
  try {
    await f();
    if (ok != null && context.mounted) showAppSnack(context, ok);
  } catch (e) {
    if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
  }
}

/// Generic provider for simple admin lists.
final adminListProvider = FutureProvider.autoDispose.family<List<Map<String, dynamic>>, String>((ref, key) {
  final repo = ref.watch(adminRepositoryProvider);
  final parts = key.split('|');
  return switch (parts[0]) {
    'orders' => repo.rows(
      'orders',
      select: '*, order_items(format, quantity)',
      order: 'created_at',
      limit: 300,
      eq: parts.length > 1 && parts[1] != 'all' ? {'status': parts[1]} : null,
    ),
    'payments' => repo.rows(
      'payments',
      select: '*, orders(order_number), payment_events(event_type, signature_valid, received_at)',
      order: 'created_at',
      limit: 300,
    ),
    'refunds' => repo.rows('refund_requests', select: '*, orders(order_number, grand_total, payment_method)', order: 'created_at'),
    'pdf' => repo.rows('admin_digital_purchases', order: 'granted_at', limit: 300),
    'customers' => repo.rows('admin_customers', order: 'created_at', limit: 500, search: parts.length > 1 ? parts[1] : null, searchCol: 'email'),
    'coupons' => repo.rows('coupons', order: 'created_at'),
    'banners' => repo.rows('promotional_banners', order: 'sort_order', asc: true),
    'flash' => repo.rows('flash_sales', select: '*, flash_sale_items(book_id)', order: 'starts_at'),
    'reviews' => repo.rows('reviews', select: '*, books(title), review_reports(id, reason, resolved)', order: 'created_at', limit: 300),
    'emails' => repo.rows('email_logs', order: 'created_at', limit: 300),
    'templates' => repo.rows('email_templates', order: 'key', asc: true),
    'settings' => repo.rows('app_settings', order: 'key', asc: true),
    'audit' => repo.rows('admin_audit_logs', order: 'created_at', limit: 300),
    'categories' => repo.rows('categories', order: 'sort_order', asc: true),
    _ => Future.value(const <Map<String, dynamic>>[]),
  };
});

Widget _async(WidgetRef ref, String key, Widget Function(List<Map<String, dynamic>>) build) => ref
    .watch(adminListProvider(key))
    .when(
      loading: () => const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(adminListProvider(key))),
      data: build,
    );

// ---------------------------------------------------------------- Orders
class AdminOrdersScreen extends ConsumerStatefulWidget {
  const AdminOrdersScreen({super.key});
  @override
  ConsumerState<AdminOrdersScreen> createState() => _AdminOrdersScreenState();
}

class _AdminOrdersScreenState extends ConsumerState<AdminOrdersScreen> {
  String _status = 'all';

  @override
  Widget build(BuildContext context) {
    final key = 'orders|$_status';
    return AdminPage(
      actions: [
        OutlinedButton.icon(
          onPressed: () {
            final rows = ref.read(adminListProvider(key)).value ?? const [];
            exportCsv(
              'bookverse_orders',
              ['Order', 'Date', 'Status', 'Payment', 'Method', 'Subtotal', 'Coupon', 'Delivery', 'Total'],
              [
                for (final o in rows)
                  [
                    o['order_number'],
                    o['created_at'],
                    o['status'] ?? 'digital',
                    o['payment_status'],
                    o['payment_method'],
                    o['subtotal'],
                    o['coupon_discount'],
                    o['delivery_fee'],
                    o['grand_total'],
                  ],
              ],
            );
          },
          icon: const Icon(Icons.table_view_rounded),
          label: const Text('Export Excel (CSV)'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            final rows = ref.read(adminListProvider(key)).value ?? const [];
            exportPdf(
              'Orders report',
              ['Order', 'Date', 'Status', 'Payment', 'Total'],
              [
                for (final o in rows) [o['order_number'], _dt(o['created_at']), o['status'] ?? 'digital', o['payment_status'], Money.pkr(o['grand_total'])],
              ],
            );
          },
          icon: const Icon(Icons.picture_as_pdf_rounded),
          label: const Text('Export PDF'),
        ),
      ],
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final s in const [
              'all',
              'pending',
              'confirmed',
              'processing',
              'packed',
              'shipped',
              'out_for_delivery',
              'delivered',
              'cancelled',
              'returned',
              'refunded',
            ])
              ChoiceChip(label: Text(s.replaceAll('_', ' ')), selected: _status == s, onSelected: (_) => setState(() => _status = s)),
          ],
        ),
        const SizedBox(height: 12),
        _async(
          ref,
          key,
          (rows) => AdminTable(
            columns: const ['Order', 'Placed', 'Items', 'Shipping status', 'Payment', 'Total'],
            onRowTap: (i) => context.go('/admin/orders/${rows[i]['id']}'),
            rows: [
              for (final o in rows)
                [
                  Text(o['order_number'] as String, style: const TextStyle(fontWeight: FontWeight.w700)),
                  Text(_dt(o['created_at'])),
                  Text(((o['order_items'] as List?) ?? const []).map((i) => i['format'] == 'pdf' ? 'PDF' : 'Hard×${i['quantity']}').join(', ')),
                  o['status'] == null ? StatusChip('digital only', color: AppColors.secondary) : StatusChip(o['status'] as String),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusChip(o['payment_status'] as String),
                      const SizedBox(width: 6),
                      Text((o['payment_method'] as String).toUpperCase(), style: const TextStyle(fontSize: 11)),
                    ],
                  ),
                  Text(Money.pkr(o['grand_total']), style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

const _next = <String, List<String>>{
  'pending': ['confirmed', 'cancelled'],
  'confirmed': ['processing', 'cancelled'],
  'processing': ['packed', 'cancelled'],
  'packed': ['shipped', 'cancelled'],
  'shipped': ['out_for_delivery', 'returned'],
  'out_for_delivery': ['delivered', 'returned'],
  'delivered': ['returned'],
  'returned': ['refunded'],
  'cancelled': ['refunded'],
};

class AdminOrderDetail extends ConsumerStatefulWidget {
  const AdminOrderDetail({super.key, required this.orderId});
  final String orderId;
  @override
  ConsumerState<AdminOrderDetail> createState() => _AdminOrderDetailState();
}

class _AdminOrderDetailState extends ConsumerState<AdminOrderDetail> {
  final _note = TextEditingController();
  final _tracking = TextEditingController();
  final _location = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return ref
        .watch(orderProvider(widget.orderId))
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(orderProvider(widget.orderId))),
          data: (o) {
            final next = _next[o.status] ?? const [];
            return AdminPage(
              children: [
                Row(
                  children: [
                    IconButton(onPressed: () => context.go('/admin/orders'), icon: const Icon(Icons.arrow_back_rounded)),
                    Text(o.number, style: Theme.of(context).textTheme.headlineSmall),
                    const SizedBox(width: 12),
                    StatusChip(o.displayStatus.toLowerCase()),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    SizedBox(
                      width: 520,
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Items', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                              for (final i in o.items)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(i.title),
                                  subtitle: Text('${i.format.label} × ${i.quantity}${i.digitalStatus != null ? ' · ${i.digitalStatus}' : ''}'),
                                  trailing: Text(Money.pkr(i.lineTotal)),
                                ),
                              const Divider(),
                              Text('Subtotal ${Money.pkr(o.subtotal)} · Coupon −${Money.pkr(o.couponDiscount)} · Delivery ${Money.pkr(o.deliveryFee)}'),
                              Text('Total ${Money.pkr(o.grandTotal)}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                              Text('Payment: ${o.paymentMethod.toUpperCase()} · ${o.paymentStatus}'),
                              if (o.address != null) ...[
                                const Divider(),
                                Text('${o.address!['recipient']} · ${o.address!['phone']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                                Text(
                                  [
                                    o.address!['line1'],
                                    o.address!['line2'],
                                    o.address!['city'],
                                    o.address!['province'],
                                    o.address!['postal_code'],
                                  ].whereType<String>().join(', '),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (o.hasPhysical)
                      SizedBox(
                        width: 420,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text('Update shipment status', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                Text(
                                  'The customer app updates in real time and the matching email + push is sent automatically.',
                                  style: TextStyle(color: AppColors.muted, fontSize: 12.5),
                                ),
                                const SizedBox(height: 10),
                                if (next.contains('shipped'))
                                  TextField(
                                    controller: _tracking,
                                    decoration: const InputDecoration(labelText: 'Tracking number (optional – auto-generated)'),
                                  ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _location,
                                  decoration: const InputDecoration(labelText: 'Current location (optional)'),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _note,
                                  decoration: const InputDecoration(labelText: 'Note to customer (optional)'),
                                ),
                                const SizedBox(height: 12),
                                if (next.isEmpty) const Text('No further status changes are possible.'),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: [
                                    for (final s in next)
                                      FilledButton.tonal(
                                        onPressed: () => _run(context, () async {
                                          await ref
                                              .read(adminRepositoryProvider)
                                              .updateOrderStatus(
                                                o.id,
                                                s,
                                                note: _note.text.trim().isEmpty ? null : _note.text.trim(),
                                                tracking: _tracking.text.trim().isEmpty ? null : _tracking.text.trim(),
                                                location: _location.text.trim().isEmpty ? null : _location.text.trim(),
                                              );
                                          _note.clear();
                                          ref.invalidate(orderProvider(o.id));
                                          ref.invalidate(adminListProvider);
                                        }, 'Order marked ${s.replaceAll('_', ' ')}'),
                                        style: s == 'cancelled' || s == 'returned' ? FilledButton.styleFrom(foregroundColor: AppColors.discount) : null,
                                        child: Text('Mark ${s.replaceAll('_', ' ')}'),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (o.hasPhysical) ...[const SizedBox(height: 16), SizedBox(width: 960, child: DeliveryTracker(order: o))],
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Full history', style: TextStyle(fontWeight: FontWeight.w800)),
                        for (final h in o.history)
                          ListTile(
                            dense: true,
                            title: Text((h['status'] as String).replaceAll('_', ' ')),
                            subtitle: Text('${_dt(h['created_at'])}${h['note'] != null ? ' · ${h['note']}' : ''}'),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        );
  }
}

// ---------------------------------------------------------------- Payments
// ---------------------------------------------------------------- PDF access
class AdminPdfAccessScreen extends ConsumerWidget {
  const AdminPdfAccessScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminPage(
    children: [
      Text(
        'Every PDF licence granted after a verified payment. Revoking removes the book from the customer\'s library immediately.',
        style: TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 12),
      _async(
        ref,
        'pdf',
        (rows) => AdminTable(
          empty: 'No digital purchases yet',
          columns: const ['Book', 'Customer', 'Granted', 'Status', ''],
          rows: [
            for (final d in rows)
              [
                SizedBox(width: 260, child: Text(d['title'] as String? ?? '', overflow: TextOverflow.ellipsis)),
                Text('${d['full_name'] ?? ''}\n${d['email'] ?? ''}'),
                Text(_dt(d['granted_at'])),
                d['revoked_at'] == null
                    ? StatusChip('active', color: AppColors.success)
                    : StatusChip('revoked: ${d['revoke_reason']}', color: AppColors.discount),
                d['revoked_at'] != null
                    ? const SizedBox()
                    : TextButton(
                        style: TextButton.styleFrom(foregroundColor: AppColors.discount),
                        onPressed: () => _run(context, () async {
                          await ref.read(adminRepositoryProvider).revokePdf(d['id'] as String, 'Revoked by administrator');
                          ref.invalidate(adminListProvider('pdf'));
                        }, 'Access revoked'),
                        child: const Text('Revoke'),
                      ),
              ],
          ],
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------- Customers & roles
class AdminCustomersScreen extends ConsumerStatefulWidget {
  const AdminCustomersScreen({super.key});
  @override
  ConsumerState<AdminCustomersScreen> createState() => _AdminCustomersScreenState();
}

class _AdminCustomersScreenState extends ConsumerState<AdminCustomersScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final isSuper = ref.watch(isSuperAdminProvider);
    final key = 'customers|$_q';
    return AdminPage(
      actions: [
        OutlinedButton.icon(
          onPressed: () {
            final rows = ref.read(adminListProvider(key)).value ?? const [];
            exportCsv(
              'bookverse_customers',
              ['Name', 'Email', 'Phone', 'Joined', 'Marketing opt-in', 'Active'],
              [
                for (final c in rows) [c['full_name'], c['email'], c['phone'], c['created_at'], c['marketing_opt_in'], c['is_active']],
              ],
            );
          },
          icon: const Icon(Icons.table_view_rounded),
          label: const Text('Export Excel (CSV)'),
        ),
      ],
      children: [
        SizedBox(
          width: 360,
          child: TextField(
            decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search), hintText: 'Search by email'),
            onSubmitted: (v) => setState(() => _q = v.trim()),
          ),
        ),
        const SizedBox(height: 12),
        _async(
          ref,
          key,
          (rows) => AdminTable(
            columns: const ['Customer', 'Phone', 'Joined', 'Orders', 'Lifetime value', 'Roles', 'Active', ''],
            rows: [
              for (final c in rows)
                () {
                  final roles = ((c['roles'] as List?) ?? const []).cast<String>().toSet();
                  return <Widget>[
                    Text('${c['full_name'] ?? '—'}\n${c['email'] ?? ''}'),
                    Text((c['phone'] as String?) ?? '—'),
                    Text(_dt(c['created_at'])),
                    Text('${c['orders_count']}'),
                    Text(Money.pkr(c['lifetime_value'])),
                    Wrap(spacing: 4, children: [for (final r in roles) StatusChip(r)]),
                    Switch(
                      value: c['is_active'] as bool,
                      onChanged: (v) => _run(context, () async {
                        await ref.read(adminRepositoryProvider).setUserActive(c['id'] as String, v);
                        ref.invalidate(adminListProvider(key));
                      }),
                    ),
                    if (isSuper)
                      PopupMenuButton<String>(
                        tooltip: 'Administrator permissions',
                        onSelected: (v) => _run(context, () async {
                          final parts = v.split(':');
                          await ref.read(adminRepositoryProvider).setRole(c['id'] as String, parts[1], parts[0] == 'grant');
                          ref.invalidate(adminListProvider(key));
                        }, 'Permissions updated'),
                        itemBuilder: (_) => [
                          if (!roles.contains('admin')) const PopupMenuItem(value: 'grant:admin', child: Text('Make administrator')),
                          if (roles.contains('admin')) const PopupMenuItem(value: 'revoke:admin', child: Text('Remove administrator')),
                          if (!roles.contains('super_admin')) const PopupMenuItem(value: 'grant:super_admin', child: Text('Make super administrator')),
                          if (roles.contains('super_admin')) const PopupMenuItem(value: 'revoke:super_admin', child: Text('Remove super administrator')),
                        ],
                      )
                    else
                      const SizedBox(),
                  ];
                }(),
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Generic JSON-ish form dialog
Future<Map<String, dynamic>?> _formDialog(
  BuildContext context,
  String title,
  List<(String key, String label, String type)> fields, [
  Map<String, dynamic>? initial,
]) {
  final ctrls = {for (final f in fields) f.$1: TextEditingController(text: initial?[f.$1]?.toString() ?? '')};
  final bools = {for (final f in fields.where((f) => f.$3 == 'bool')) f.$1: (initial?[f.$1] as bool?) ?? true};
  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final f in fields)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: f.$3 == 'bool'
                        ? SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(f.$2), value: bools[f.$1]!, onChanged: (v) => setS(() => bools[f.$1] = v))
                        : TextField(
                            controller: ctrls[f.$1],
                            maxLines: f.$3 == 'long' ? 4 : 1,
                            keyboardType: f.$3 == 'num' ? const TextInputType.numberWithOptions(decimal: true) : null,
                            decoration: InputDecoration(labelText: f.$2, hintText: f.$3 == 'date' ? 'YYYY-MM-DD HH:MM' : null),
                          ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              final out = <String, dynamic>{if (initial?['id'] != null) 'id': initial!['id']};
              for (final f in fields) {
                if (f.$3 == 'bool') {
                  out[f.$1] = bools[f.$1];
                  continue;
                }
                final t = ctrls[f.$1]!.text.trim();
                out[f.$1] = t.isEmpty
                    ? null
                    : switch (f.$3) {
                        'num' => num.tryParse(t),
                        'date' => DateTime.tryParse(t)?.toUtc().toIso8601String(),
                        _ => t,
                      };
              }
              Navigator.pop(ctx, out);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

// ---------------------------------------------------------------- Coupons
class AdminCouponsScreen extends ConsumerWidget {
  const AdminCouponsScreen({super.key});
  static const _fields = [
    ('code', 'Code (A-Z, 0-9)', 'text'),
    ('description', 'Description', 'text'),
    ('discount_type', 'Type: percent or fixed', 'text'),
    ('value', 'Value (% or Rs.)', 'num'),
    ('min_order', 'Minimum order (Rs.)', 'num'),
    ('max_discount', 'Maximum discount (Rs.)', 'num'),
    ('applies_to', 'Applies to: all / hard / pdf', 'text'),
    ('ends_at', 'Expires at', 'date'),
    ('usage_limit', 'Total usage limit', 'num'),
    ('per_user_limit', 'Uses per customer', 'num'),
    ('is_active', 'Active', 'bool'),
  ];

  Future<void> _edit(BuildContext context, WidgetRef ref, [Map<String, dynamic>? c]) async {
    final v = await _formDialog(
      context,
      c == null ? 'New coupon' : 'Edit coupon',
      _fields,
      c ?? {'discount_type': 'percent', 'applies_to': 'all', 'per_user_limit': 1, 'min_order': 0},
    );
    if (v == null || !context.mounted) return;
    v['min_order'] ??= 0;
    v['per_user_limit'] ??= 1;
    await _run(context, () async {
      await ref.read(adminRepositoryProvider).upsert('coupons', v);
      ref.invalidate(adminListProvider('coupons'));
    }, 'Coupon saved');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminPage(
    actions: [FilledButton.icon(onPressed: () => _edit(context, ref), icon: const Icon(Icons.add), label: const Text('New coupon'))],
    children: [
      _async(
        ref,
        'coupons',
        (rows) => AdminTable(
          columns: const ['Code', 'Discount', 'Min order', 'Applies to', 'Used', 'Expires', 'Active'],
          onRowTap: (i) => _edit(context, ref, rows[i]),
          rows: [
            for (final c in rows)
              [
                Text(c['code'] as String, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  c['discount_type'] == 'percent'
                      ? '${c['value']}%${c['max_discount'] != null ? ' (max ${Money.pkr(c['max_discount'])})' : ''}'
                      : Money.pkr(c['value']),
                ),
                Text(Money.pkr(c['min_order'])),
                Text(c['applies_to'] as String),
                Text('${c['times_used']}${c['usage_limit'] != null ? ' / ${c['usage_limit']}' : ''}'),
                Text(_dt(c['ends_at'])),
                StatusChip(c['is_active'] == true ? 'active' : 'inactive', color: c['is_active'] == true ? AppColors.success : AppColors.muted),
              ],
          ],
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------- Banners & flash sales
class AdminPromotionsScreen extends ConsumerWidget {
  const AdminPromotionsScreen({super.key});
  static const _bannerFields = [
    ('title', 'Title', 'text'),
    ('subtitle', 'Subtitle', 'text'),
    ('cta_label', 'Button label', 'text'),
    ('cta_route', 'In-app route (e.g. /category/programming)', 'text'),
    ('sort_order', 'Sort order', 'num'),
    ('ends_at', 'Ends at', 'date'),
    ('is_active', 'Active', 'bool'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> editBanner([Map<String, dynamic>? b]) async {
      final v = await _formDialog(context, b == null ? 'New banner' : 'Edit banner', _bannerFields, b);
      if (v == null || !context.mounted) return;
      await _run(context, () async {
        await ref.read(adminRepositoryProvider).upsert('promotional_banners', v);
        ref.invalidate(adminListProvider('banners'));
        ref.invalidate(bannersProvider);
      }, 'Banner saved');
    }

    Future<void> newFlashSale() async {
      final v = await _formDialog(context, 'New flash sale', const [
        ('title', 'Title', 'text'),
        ('starts_at', 'Starts at', 'date'),
        ('ends_at', 'Ends at', 'date'),
        ('isbns', 'Book IDs (comma separated, optional – defaults to top discounted)', 'long'),
      ]);
      if (v == null || !context.mounted) return;
      await _run(context, () async {
        final repo = ref.read(adminRepositoryProvider);
        var ids = ((v['isbns'] as String?) ?? '').split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
        if (ids.isEmpty) {
          final top = (await repo.books(filter: 'active')).where((b) => b['price_status'] != 'unverified').toList()
            ..sort((x, y) => ((y['discount_percent'] as num?) ?? 0).compareTo((x['discount_percent'] as num?) ?? 0));
          ids = top.take(10).map((r) => r['id'] as String).toList();
        }
        await repo.upsert('flash_sales', {
          'title': v['title'] ?? 'Flash sale',
          'starts_at': v['starts_at'] ?? DateTime.now().toUtc().toIso8601String(),
          'ends_at': v['ends_at'] ?? DateTime.now().add(const Duration(days: 1)).toUtc().toIso8601String(),
          'is_active': true,
          'book_ids': ids,
        });
        ref.invalidate(adminListProvider('flash'));
        ref.invalidate(flashSaleProvider);
      }, 'Flash sale created');
    }

    return AdminPage(
      actions: [
        OutlinedButton.icon(onPressed: newFlashSale, icon: const Icon(Icons.bolt_rounded), label: const Text('New flash sale')),
        FilledButton.icon(onPressed: () => editBanner(), icon: const Icon(Icons.add), label: const Text('New banner')),
      ],
      children: [
        const Text('Promotional banners', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 8),
        _async(
          ref,
          'banners',
          (rows) => AdminTable(
            columns: const ['Title', 'Subtitle', 'Route', 'Order', 'Active'],
            onRowTap: (i) => editBanner(rows[i]),
            rows: [
              for (final b in rows)
                [
                  Text(b['title'] as String),
                  SizedBox(width: 260, child: Text((b['subtitle'] as String?) ?? '')),
                  Text((b['cta_route'] as String?) ?? ''),
                  Text('${b['sort_order']}'),
                  StatusChip(b['is_active'] == true ? 'active' : 'inactive'),
                ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Text('Flash sales', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(
          'Flash sales showcase books with a countdown. Prices are never inflated – change genuine selling prices in Books & pricing.',
          style: TextStyle(color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        _async(
          ref,
          'flash',
          (rows) => AdminTable(
            columns: const ['Title', 'Starts', 'Ends', 'Books', 'Active'],
            rows: [
              for (final f in rows)
                [
                  Text(f['title'] as String),
                  Text(_dt(f['starts_at'])),
                  Text(_dt(f['ends_at'])),
                  Text('${(f['flash_sale_items'] as List).length}'),
                  Switch(
                    value: f['is_active'] as bool,
                    onChanged: (v) => _run(context, () async {
                      await ref.read(adminRepositoryProvider).update('flash_sales', f['id'] as String, {'is_active': v});
                      ref.invalidate(adminListProvider('flash'));
                    }),
                  ),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Reviews moderation
class AdminReviewsScreen extends ConsumerStatefulWidget {
  const AdminReviewsScreen({super.key});
  @override
  ConsumerState<AdminReviewsScreen> createState() => _AdminReviewsScreenState();
}

class _AdminReviewsScreenState extends ConsumerState<AdminReviewsScreen> {
  bool _reportedOnly = true;

  @override
  Widget build(BuildContext context) => AdminPage(
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Show reported reviews only'),
        value: _reportedOnly,
        onChanged: (v) => setState(() => _reportedOnly = v),
      ),
      _async(ref, 'reviews', (all) {
        final rows = _reportedOnly ? all.where((r) => ((r['review_reports'] as List?) ?? const []).any((x) => x['resolved'] == false)).toList() : all;
        return AdminTable(
          empty: _reportedOnly ? 'No open reports' : 'No reviews',
          columns: const ['Book', 'Rating', 'Review', 'Reports', 'Status', 'Actions'],
          rows: [
            for (final r in rows)
              [
                SizedBox(width: 200, child: Text((r['books'] as Map?)?['title'] as String? ?? '', overflow: TextOverflow.ellipsis)),
                RatingStars(rating: (r['rating'] as num).toDouble()),
                SizedBox(width: 300, child: Text('${r['title'] ?? ''} ${r['body'] ?? ''}', maxLines: 3, overflow: TextOverflow.ellipsis)),
                Text(((r['review_reports'] as List?) ?? const []).map((x) => x['reason']).join('; ')),
                StatusChip(r['status'] as String),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => _run(context, () async {
                        final repo = ref.read(adminRepositoryProvider);
                        await repo.update('reviews', r['id'] as String, {'status': r['status'] == 'hidden' ? 'published' : 'hidden'});
                        await repo.resolveReports(r['id'] as String);
                        ref.invalidate(adminListProvider('reviews'));
                      }),
                      child: Text(r['status'] == 'hidden' ? 'Publish' : 'Hide'),
                    ),
                    TextButton(
                      onPressed: () => _run(context, () async {
                        await ref.read(adminRepositoryProvider).resolveReports(r['id'] as String);
                        ref.invalidate(adminListProvider('reviews'));
                      }, 'Report dismissed'),
                      child: const Text('Dismiss report'),
                    ),
                  ],
                ),
              ],
          ],
        );
      }),
    ],
  );
}

// ---------------------------------------------------------------- Emails
class AdminEmailsScreen extends ConsumerWidget {
  const AdminEmailsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        const TabBar(
          tabs: [
            Tab(text: 'Delivery logs (SMTP / Resend)'),
            Tab(text: 'Templates'),
          ],
        ),
        Expanded(
          child: TabBarView(
            children: [
              AdminPage(
                actions: [
                  OutlinedButton.icon(
                    onPressed: () => _run(context, () async {
                      await ref.read(adminRepositoryProvider).processEmailQueue();
                      ref.invalidate(adminListProvider('emails'));
                    }, 'Queue processed'),
                    icon: const Icon(Icons.send_rounded),
                    label: const Text('Process queue now'),
                  ),
                ],
                children: [
                  _async(
                    ref,
                    'emails',
                    (rows) => AdminTable(
                      columns: const ['Template', 'To', 'Subject', 'Status', 'Attempts', 'Error', 'Created', ''],
                      rows: [
                        for (final e in rows)
                          [
                            Text(e['template_key'] as String),
                            Text(e['to_email'] as String),
                            SizedBox(width: 240, child: Text(e['subject'] as String, overflow: TextOverflow.ellipsis)),
                            StatusChip(e['status'] as String),
                            Text('${e['attempts']}'),
                            SizedBox(width: 200, child: Text((e['last_error'] as String?) ?? '', maxLines: 2, overflow: TextOverflow.ellipsis)),
                            Text(_dt(e['created_at'])),
                            e['status'] == 'failed'
                                ? TextButton(
                                    onPressed: () => _run(context, () async {
                                      await ref.read(adminRepositoryProvider).retryEmail(e['id'] as String);
                                      ref.invalidate(adminListProvider('emails'));
                                    }, 'Retry queued'),
                                    child: const Text('Retry'),
                                  )
                                : const SizedBox(),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
              AdminPage(
                children: [
                  Text(
                    'Use {{placeholders}} such as {{customer_name}}, {{order_number}}, {{tracking_number}}. The branded HTML layout, order table, prices and savings are added automatically.',
                    style: TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 12),
                  _async(
                    ref,
                    'templates',
                    (rows) => AdminTable(
                      columns: const ['Key', 'Subject', 'Marketing', 'Active'],
                      onRowTap: (i) async {
                        final t = rows[i];
                        final v = await _formDialog(context, 'Edit template: ${t['key']}', const [
                          ('subject', 'Subject', 'text'),
                          ('heading', 'Heading', 'text'),
                          ('intro', 'Intro paragraph', 'long'),
                          ('cta_label', 'Button label', 'text'),
                          ('cta_url', 'Button URL', 'text'),
                          ('is_active', 'Active', 'bool'),
                        ], t);
                        if (v == null || !context.mounted) return;
                        v.remove('id');
                        await _run(context, () async {
                          await ref.read(adminRepositoryProvider).update('email_templates', t['key'] as String, v, key: 'key');
                          ref.invalidate(adminListProvider('templates'));
                        }, 'Template saved');
                      },
                      rows: [
                        for (final t in rows)
                          [
                            Text(t['key'] as String),
                            SizedBox(width: 360, child: Text(t['subject'] as String)),
                            Text(t['is_marketing'] == true ? 'Yes (consent)' : 'No'),
                            StatusChip(t['is_active'] == true ? 'active' : 'inactive'),
                          ],
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// ---------------------------------------------------------------- Push notifications
class AdminPushScreen extends ConsumerStatefulWidget {
  const AdminPushScreen({super.key});
  @override
  ConsumerState<AdminPushScreen> createState() => _AdminPushScreenState();
}

class _AdminPushScreenState extends ConsumerState<AdminPushScreen> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _route = TextEditingController();
  String _audience = 'all';
  bool _busy = false;

  @override
  Widget build(BuildContext context) => AdminPage(
    children: [
      SizedBox(
        width: 560,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Send a notification', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(
                  'Appears in the in-app notification centre and is pushed via Firebase Cloud Messaging to devices with a registered token.',
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _title,
                  decoration: const InputDecoration(labelText: 'Title'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _body,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Message'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _route,
                  decoration: const InputDecoration(labelText: 'Open route (optional)', hintText: '/search?sort=discount'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: _audience,
                  decoration: const InputDecoration(labelText: 'Audience'),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All customers')),
                    DropdownMenuItem(value: 'marketing', child: Text('Customers who opted in to offers')),
                    DropdownMenuItem(value: 'buyers', child: Text('Customers with at least one order')),
                  ],
                  onChanged: (v) => setState(() => _audience = v!),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: _busy
                      ? null
                      : () async {
                          if (_title.text.trim().isEmpty || _body.text.trim().isEmpty) return;
                          setState(() => _busy = true);
                          await _run(context, () async {
                            final r = await ref
                                .read(adminRepositoryProvider)
                                .sendPush(
                                  title: _title.text.trim(),
                                  body: _body.text.trim(),
                                  route: _route.text.trim().isEmpty ? null : _route.text.trim(),
                                  audience: _audience,
                                );
                            if (context.mounted) showAppSnack(context, 'Delivered to ${r['notified']} customers (${r['pushed']} devices)');
                          });
                          if (mounted) setState(() => _busy = false);
                        },
                  icon: const Icon(Icons.send_rounded),
                  label: const Text('Send notification'),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------- Settings & AI configuration
class AdminSettingsScreen extends ConsumerWidget {
  const AdminSettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminPage(
    children: [
      Text(
        'Business settings are read by the server when calculating every order. Secrets (API keys) are never stored here – they live in Cloud Functions Secret Manager.',
        style: TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 12),
      _async(
        ref,
        'settings',
        (rows) => AdminTable(
          columns: const ['Setting', 'Value', 'Updated'],
          onRowTap: (i) async {
            final s = rows[i];
            final c = TextEditingController(text: const JsonEncoder.withIndent('  ').convert(s['value']));
            final v = await showDialog<String>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(s['key'] as String),
                content: SizedBox(
                  width: 460,
                  child: TextField(
                    controller: c,
                    maxLines: 8,
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ),
                actions: [FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: const Text('Save'))],
              ),
            );
            if (v == null || !context.mounted) return;
            await _run(context, () async {
              final parsed = jsonDecode(v);
              await ref.read(adminRepositoryProvider).update('app_settings', s['key'] as String, {'value': parsed}, key: 'key');
              ref.invalidate(adminListProvider('settings'));
            }, 'Setting saved');
          },
          rows: [
            for (final s in rows)
              [
                Text(switch (s['key']) {
                  'ai_assistant' => 'AI assistant (Gemini) configuration',
                  'delivery_fee' => 'Delivery fee (Rs.)',
                  'free_delivery_threshold' => 'Free delivery above (Rs.)',
                  _ => s['key'] as String,
                }),
                SizedBox(
                  width: 380,
                  child: Text(jsonEncode(s['value']), style: const TextStyle(fontFamily: 'monospace')),
                ),
                Text(_dt(s['updated_at'])),
              ],
          ],
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------- Categories
class AdminCategoriesScreen extends ConsumerWidget {
  const AdminCategoriesScreen({super.key});
  static const _fields = [
    ('name', 'Name', 'text'),
    ('slug', 'Slug (lowercase-with-dashes)', 'text'),
    ('icon', 'Material icon name', 'text'),
    ('color_hex', 'Colour (#RRGGBB)', 'text'),
    ('sort_order', 'Sort order', 'num'),
    ('is_active', 'Active', 'bool'),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> edit([Map<String, dynamic>? c]) async {
      final v = await _formDialog(context, c == null ? 'New category' : 'Edit category', _fields, c);
      if (v == null || !context.mounted) return;
      await _run(context, () async {
        await ref.read(adminRepositoryProvider).upsert('categories', v);
        ref.invalidate(adminListProvider('categories'));
        ref.invalidate(categoriesProvider);
      }, 'Category saved');
    }

    return AdminPage(
      actions: [FilledButton.icon(onPressed: () => edit(), icon: const Icon(Icons.add), label: const Text('New category'))],
      children: [
        _async(
          ref,
          'categories',
          (rows) => AdminTable(
            columns: const ['Name', 'Slug', 'Icon', 'Colour', 'Order', 'Active'],
            onRowTap: (i) => edit(rows[i]),
            rows: [
              for (final c in rows)
                [
                  Text(c['name'] as String),
                  Text(c['slug'] as String),
                  Text((c['icon'] as String?) ?? ''),
                  Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(color: AppColors.fromHex(c['color_hex'] as String?), borderRadius: BorderRadius.circular(6)),
                  ),
                  Text('${c['sort_order']}'),
                  StatusChip(c['is_active'] == true ? 'active' : 'inactive'),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- Audit log
class AdminAuditScreen extends ConsumerWidget {
  const AdminAuditScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminPage(
    children: [
      _async(
        ref,
        'audit',
        (rows) => AdminTable(
          columns: const ['When', 'Action', 'Entity', 'Before', 'After'],
          rows: [
            for (final a in rows)
              [
                Text(_dt(a['created_at'])),
                StatusChip(a['action'] as String, color: AppColors.secondary),
                Text('${a['entity']} ${(a['entity_id'] as String?)?.substring(0, 8) ?? ''}'),
                SizedBox(
                  width: 260,
                  child: Text(
                    a['before_data'] == null ? '—' : jsonEncode(a['before_data']),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
                SizedBox(
                  width: 260,
                  child: Text(
                    a['after_data'] == null ? '—' : jsonEncode(a['after_data']),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11),
                  ),
                ),
              ],
          ],
        ),
      ),
    ],
  );
}
