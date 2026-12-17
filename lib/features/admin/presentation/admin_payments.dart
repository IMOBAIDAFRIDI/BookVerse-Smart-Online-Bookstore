import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/common.dart';
import '../data/admin_repository.dart';
import 'admin_shell.dart';
import 'export_utils.dart';

String _dt(Object? iso) => iso == null || '$iso'.isEmpty ? '—' : DateFormat('d MMM yy, HH:mm').format(DateTime.parse('$iso').toLocal());

const _methodLabels = {
  'credit_card': 'Credit Card',
  'card': 'Credit Card',
  'debit_card': 'Debit Card',
  'jazzcash': 'JazzCash',
  'easypaisa': 'Easypaisa',
  'bank_transfer': 'Bank Transfer',
  'other_wallet': 'Other wallet',
  'sandbox': 'Sandbox',
  'cod': 'Cash on Delivery',
};
const _methodColors = {
  'credit_card': Color(0xFF1E3A8A),
  'debit_card': Color(0xFF0F766E),
  'jazzcash': Color(0xFFB91C1C),
  'easypaisa': Color(0xFF15803D),
  'bank_transfer': Color(0xFF334155),
  'other_wallet': Color(0xFF7C3AED),
  'sandbox': Color(0xFF6D28D9),
  'cod': Color(0xFFB45309),
};

final paymentStatsProvider = FutureProvider.autoDispose.family<Map<String, dynamic>, int>((ref, days) => ref.watch(adminRepositoryProvider).paymentStats(days: days));
final paymentRowsProvider = FutureProvider.autoDispose<List<Map<String, dynamic>>>(
  (ref) => ref.watch(adminRepositoryProvider).rows('payments', order: 'created_at', limit: 1000),
);

/// Payment Management: revenue, method analytics, transactions, re-check,
/// refunds, reconciliation, audit log and Excel/PDF reports.
class AdminPaymentsScreen extends ConsumerStatefulWidget {
  const AdminPaymentsScreen({super.key});

  @override
  ConsumerState<AdminPaymentsScreen> createState() => _AdminPaymentsScreenState();
}

class _AdminPaymentsScreenState extends ConsumerState<AdminPaymentsScreen> with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 4, vsync: this);
  int _days = 30;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _refresh() {
    ref.invalidate(paymentStatsProvider(_days));
    ref.invalidate(paymentRowsProvider);
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Material(
        color: Colors.transparent,
        child: Row(
          children: [
            Expanded(
              child: TabBar(
                controller: _tabs,
                isScrollable: true,
                tabs: const [
                  Tab(icon: Icon(Icons.insights_rounded), text: 'Overview'),
                  Tab(icon: Icon(Icons.receipt_long_rounded), text: 'Transactions'),
                  Tab(icon: Icon(Icons.rule_rounded), text: 'Reconciliation'),
                  Tab(icon: Icon(Icons.policy_rounded), text: 'Audit log'),
                ],
              ),
            ),
            IconButton(tooltip: 'Refresh', onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
      ),
      Expanded(
        child: TabBarView(
          controller: _tabs,
          children: [
            _Overview(days: _days, onDays: (d) => setState(() => _days = d)),
            const _Transactions(),
            const _Reconciliation(),
            const _AuditLog(),
          ],
        ),
      ),
    ],
  );
}

// ---------------------------------------------------------------- overview
class _Overview extends ConsumerWidget {
  const _Overview({required this.days, required this.onDays});
  final int days;
  final ValueChanged<int> onDays;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(paymentStatsProvider(days));
    return stats.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(paymentStatsProvider(days))),
      data: (s) {
        final kpis = <(String, String, IconData, Color)>[
          ('Total revenue', Money.pkr(s['total_revenue']), Icons.account_balance_wallet_rounded, AppColors.secondary),
          ("Today's revenue", Money.pkr(s['today_revenue']), Icons.today_rounded, AppColors.success),
          ('This month', Money.pkr(s['month_revenue']), Icons.calendar_month_rounded, const Color(0xFF0EA5E9)),
          ('Successful', '${s['successful']}', Icons.check_circle_rounded, AppColors.success),
          ('Pending', '${s['pending']}', Icons.hourglass_top_rounded, AppColors.accent),
          ('Failed / expired', '${s['failed']}', Icons.cancel_rounded, AppColors.discount),
          ('Refunded', '${s['refunded']}', Icons.undo_rounded, const Color(0xFF64748B)),
          ('Needs reconciliation', '${s['reconciliation']}', Icons.rule_rounded, const Color(0xFFF97316)),
          ('JazzCash', '${s['jazzcash']}', Icons.account_balance_wallet_rounded, const Color(0xFFB91C1C)),
          ('Easypaisa', '${s['easypaisa']}', Icons.phone_android_rounded, const Color(0xFF15803D)),
          ('Credit card', '${s['credit_card']}', Icons.credit_card_rounded, const Color(0xFF1E3A8A)),
          ('Debit card', '${s['debit_card']}', Icons.credit_card_rounded, const Color(0xFF0F766E)),
          ('Cash on Delivery', '${s['cod']}', Icons.payments_rounded, const Color(0xFFB45309)),
        ];
        final series = ((s['series'] as List?) ?? const []).cast<Map>();
        final byMethod = Map<String, dynamic>.from((s['by_method'] as Map?) ?? const {});
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final d in const [7, 30, 90, 365]) ChoiceChip(label: Text(d == 365 ? '1 year' : '$d days'), selected: days == d, onSelected: (_) => onDays(d)),
              ],
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, c) {
                final cols = c.maxWidth > 1100 ? 5 : c.maxWidth > 800 ? 4 : c.maxWidth > 520 ? 3 : 2;
                return GridView.count(
                  crossAxisCount: cols,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 2.1,
                  children: [
                    for (final (i, k) in kpis.indexed) Entrance3D(index: i, space: false, child: _Kpi(label: k.$1, value: k.$2, icon: k.$3, color: k.$4)),
                  ],
                );
              },
            ),
            const SizedBox(height: 20),
            LayoutBuilder(
              builder: (context, c) {
                final wide = c.maxWidth > 900;
                final revenue = _ChartBox(title: 'Revenue (PKR) – last $days days', child: _RevenueChart(series: series));
                final methods = _ChartBox(title: 'Payment method analytics', child: _MethodChart(byMethod: byMethod));
                return wide
                    ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 3, child: revenue), const SizedBox(width: 16), Expanded(flex: 2, child: methods)])
                    : Column(children: [revenue, const SizedBox(height: 16), methods]);
              },
            ),
            const SizedBox(height: 16),
            _ChartBox(
              title: 'By method',
              child: AdminTable(
                columns: const ['Method', 'Transactions', 'Successful', 'Success rate', 'Revenue'],
                rows: [
                  for (final e in byMethod.entries)
                    [
                      Text(_methodLabels[e.key] ?? e.key),
                      Text('${e.value['count']}'),
                      Text('${e.value['paid']}'),
                      Text('${((e.value['paid'] as num) / ((e.value['count'] as num) == 0 ? 1 : e.value['count'] as num) * 100).toStringAsFixed(0)}%'),
                      Text(Money.pkr(e.value['revenue'])),
                    ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({required this.label, required this.value, required this.icon, required this.color});
  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Tilt3D(
    maxAngle: 0.1,
    radius: 16,
    lift: 4,
    child: Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: Theme.of(context).cardTheme.color,
        border: Border.all(color: color.withValues(alpha: 0.35)),
        gradient: LinearGradient(colors: [color.withValues(alpha: 0.16), Colors.transparent], begin: Alignment.topLeft, end: Alignment.bottomRight),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18))),
                Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _ChartBox extends StatelessWidget {
  const _ChartBox({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), const SizedBox(height: 12), child],
      ),
    ),
  );
}

class _RevenueChart extends StatelessWidget {
  const _RevenueChart({required this.series});
  final List<Map> series;

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return const SizedBox(height: 220, child: Center(child: Text('No data yet')));
    final spots = [for (final (i, p) in series.indexed) FlSpot(i.toDouble(), (p['revenue'] as num).toDouble())];
    final maxY = spots.map((s) => s.y).fold<double>(0, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 240,
      child: LineChart(
        LineChartData(
          minY: 0,
          maxY: maxY <= 0 ? 1000 : maxY * 1.2,
          gridData: const FlGridData(drawVerticalLine: false),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipItems: (items) => [
                for (final it in items) LineTooltipItem('${series[it.x.toInt()]['date']}\n${Money.pkr(it.y)} · ${series[it.x.toInt()]['count']} paid', const TextStyle(color: Colors.white, fontSize: 12)),
              ],
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 56, getTitlesWidget: (v, _) => Text(NumberFormat.compact().format(v), style: const TextStyle(fontSize: 10)))),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                interval: (series.length / 6).ceilToDouble().clamp(1, 999),
                getTitlesWidget: (v, _) {
                  final i = v.toInt();
                  if (i < 0 || i >= series.length) return const SizedBox();
                  return Text('${series[i]['date']}'.substring(5), style: const TextStyle(fontSize: 10));
                },
              ),
            ),
          ),
          lineBarsData: [
            LineChartBarData(
              spots: spots,
              isCurved: true,
              curveSmoothness: 0.25,
              color: AppColors.secondary,
              barWidth: 3,
              dotData: const FlDotData(show: false),
              belowBarData: BarAreaData(
                show: true,
                gradient: LinearGradient(colors: [AppColors.secondary.withValues(alpha: 0.35), AppColors.secondary.withValues(alpha: 0)], begin: Alignment.topCenter, end: Alignment.bottomCenter),
              ),
            ),
          ],
        ),
        duration: Motion.of(context, Motion.slow),
      ),
    );
  }
}

class _MethodChart extends StatefulWidget {
  const _MethodChart({required this.byMethod});
  final Map<String, dynamic> byMethod;

  @override
  State<_MethodChart> createState() => _MethodChartState();
}

class _MethodChartState extends State<_MethodChart> {
  int _touched = -1;

  @override
  Widget build(BuildContext context) {
    final entries = widget.byMethod.entries.where((e) => (e.value['count'] as num) > 0).toList();
    if (entries.isEmpty) return const SizedBox(height: 220, child: Center(child: Text('No transactions yet')));
    final total = entries.fold<num>(0, (s, e) => s + (e.value['count'] as num));
    return Column(
      children: [
        SizedBox(
          height: 200,
          child: PieChart(
            PieChartData(
              centerSpaceRadius: 46,
              sectionsSpace: 2,
              pieTouchData: PieTouchData(touchCallback: (ev, r) => setState(() => _touched = ev.isInterestedForInteractions ? (r?.touchedSection?.touchedSectionIndex ?? -1) : -1)),
              sections: [
                for (final (i, e) in entries.indexed)
                  PieChartSectionData(
                    value: (e.value['count'] as num).toDouble(),
                    color: _methodColors[e.key] ?? AppColors.secondary,
                    radius: _touched == i ? 64 : 54,
                    title: '${((e.value['count'] as num) / total * 100).round()}%',
                    titleStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11),
                  ),
              ],
            ),
            duration: Motion.of(context, Motion.slow),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 12,
          runSpacing: 6,
          children: [
            for (final e in entries)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(width: 10, height: 10, decoration: BoxDecoration(color: _methodColors[e.key] ?? AppColors.secondary, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                  Text('${_methodLabels[e.key] ?? e.key} (${e.value['count']})', style: const TextStyle(fontSize: 12)),
                ],
              ),
          ],
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- transactions
class _Transactions extends ConsumerStatefulWidget {
  const _Transactions();

  @override
  ConsumerState<_Transactions> createState() => _TransactionsState();
}

class _TransactionsState extends ConsumerState<_Transactions> {
  String _q = '';
  String _status = 'all';
  String _method = 'all';

  List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> rows) => rows.where((p) {
    if (_status != 'all') {
      final st = '${p['status']}';
      final group = switch (_status) {
        'pending' => ['pending', 'awaiting_customer_approval', 'processing', 'verifying'].contains(st),
        'failed' => ['failed', 'expired', 'cancelled'].contains(st),
        'refunded' => ['refunded', 'partially_refunded'].contains(st),
        _ => st == _status,
      };
      if (!group) return false;
    }
    if (_method != 'all' && (p['method'] == 'card' ? 'credit_card' : p['method']) != _method) return false;
    if (_q.isEmpty) return true;
    final hay = '${p['order_number']} ${p['customer_name']} ${p['customer_email']} ${p['current_reference']} ${p['gateway_txn_id']} ${p['card_last4']}'.toLowerCase();
    return hay.contains(_q.toLowerCase());
  }).toList();

  static const _headers = ['Order ID', 'Customer', 'Payment reference', 'Gateway transaction ID', 'Method', 'Amount (PKR)', 'Date & time', 'Status', 'Card', 'Refunded (PKR)', 'Environment'];

  List<Object?> _row(Map<String, dynamic> p) => [
    p['order_number'] ?? p['order_id'],
    p['customer_name'],
    p['current_reference'] ?? '—',
    p['gateway_txn_id'] ?? p['provider_ref'] ?? '—',
    _methodLabels[p['method']] ?? p['method'],
    (p['amount'] as num?)?.toDouble(),
    _dt(p['paid_at'] ?? p['created_at']),
    p['status'],
    p['card_last4'] == null ? '—' : '${'${p['card_brand']}'.toUpperCase()} •••• ${p['card_last4']}',
    ((p['refunded_paisa'] as num?) ?? 0) / 100,
    p['environment'] ?? '—',
  ];

  @override
  Widget build(BuildContext context) {
    final rows = ref.watch(paymentRowsProvider);
    return rows.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(paymentRowsProvider)),
      data: (all) {
        final list = _filter(all);
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 320,
                  child: TextField(
                    decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Order, customer, reference, last 4…', isDense: true),
                    onChanged: (v) => setState(() => _q = v.trim()),
                  ),
                ),
                DropdownButton<String>(
                  value: _status,
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('All statuses')),
                    DropdownMenuItem(value: 'paid', child: Text('Paid')),
                    DropdownMenuItem(value: 'pending', child: Text('Pending / in progress')),
                    DropdownMenuItem(value: 'failed', child: Text('Failed / expired / cancelled')),
                    DropdownMenuItem(value: 'refunded', child: Text('Refunded')),
                    DropdownMenuItem(value: 'requires_reconciliation', child: Text('Needs reconciliation')),
                  ],
                  onChanged: (v) => setState(() => _status = v!),
                ),
                DropdownButton<String>(
                  value: _method,
                  items: [
                    const DropdownMenuItem(value: 'all', child: Text('All methods')),
                    for (final e in _methodLabels.entries.where((e) => e.key != 'card')) DropdownMenuItem(value: e.key, child: Text(e.value)),
                  ],
                  onChanged: (v) => setState(() => _method = v!),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: () => exportXlsx('BookVerse_Payments_${DateFormat('yyyyMMdd').format(DateTime.now())}', 'Payments', _headers, list.map(_row).toList()),
                  icon: const Icon(Icons.grid_on_rounded),
                  label: const Text('Excel'),
                ),
                OutlinedButton.icon(
                  onPressed: () => exportPdf('Payment Transactions Report', _headers, list.map(_row).toList()),
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('PDF'),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text('${list.length} transactions', style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 8),
            AdminTable(
              empty: 'No transactions match',
              onRowTap: (i) => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => PaymentDetailSheet(payment: list[i])),
              columns: const ['Order', 'Customer', 'Reference', 'Gateway txn', 'Method', 'Amount', 'Date', 'Status', 'Card', 'Refund'],
              rows: [
                for (final p in list)
                  [
                    Text('${p['order_number'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${p['customer_name']}'),
                    SelectableText('${p['current_reference'] ?? '—'}'),
                    SelectableText('${p['gateway_txn_id'] ?? p['provider_ref'] ?? '—'}'),
                    Text(_methodLabels[p['method']] ?? '${p['method']}'),
                    Text(Money.pkr(p['amount'])),
                    Text(_dt(p['paid_at'] ?? p['created_at'])),
                    StatusChip('${p['status']}'),
                    Text(p['card_last4'] == null ? '—' : '•••• ${p['card_last4']}'),
                    Text(((p['refunded_paisa'] as num?) ?? 0) > 0 ? Money.pkr(((p['refunded_paisa'] as num) / 100)) : '—'),
                  ],
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Transaction details with timeline and the two allowed admin actions:
/// re-check with the gateway, and authorised refunds.
class PaymentDetailSheet extends ConsumerStatefulWidget {
  const PaymentDetailSheet({super.key, required this.payment});
  final Map<String, dynamic> payment;

  @override
  ConsumerState<PaymentDetailSheet> createState() => _PaymentDetailSheetState();
}

class _PaymentDetailSheetState extends ConsumerState<PaymentDetailSheet> {
  late Future<Map<String, List<Map<String, dynamic>>>> _detail = ref.read(adminRepositoryProvider).paymentDetail(widget.payment['id'] as String);
  bool _busy = false;

  Future<void> _do(Future<Map<String, dynamic>> Function() f, String ok) async {
    setState(() => _busy = true);
    try {
      final r = await f();
      if (mounted) showAppSnack(context, '$ok – status: ${r['status']}');
      ref.invalidate(paymentRowsProvider);
      setState(() => _detail = ref.read(adminRepositoryProvider).paymentDetail(widget.payment['id'] as String));
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _refund() async {
    final amount = TextEditingController();
    final reason = TextEditingController();
    final paid = (widget.payment['amount'] as num?)?.toDouble() ?? 0;
    final refunded = ((widget.payment['refunded_paisa'] as num?) ?? 0) / 100;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Refund payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Paid ${Money.pkr(paid)} · already refunded ${Money.pkr(refunded)}'),
            const SizedBox(height: 12),
            TextField(controller: amount, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (PKR) – leave empty for full remaining')),
            const SizedBox(height: 8),
            TextField(controller: reason, decoration: const InputDecoration(labelText: 'Reason (required)')),
            const SizedBox(height: 8),
            Text('Processed through the payment gateway. A full refund revokes PDF access.', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Refund')),
        ],
      ),
    );
    if (ok != true) return;
    await _do(
      () => ref.read(adminRepositoryProvider).refundPayment(widget.payment['id'] as String, amount: double.tryParse(amount.text.trim()), reason: reason.text.trim()),
      'Refund processed',
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payment;
    final st = '${p['status']}';
    final online = p['method'] != 'cod';
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (context, sc) => ListView(
        controller: sc,
        padding: const EdgeInsets.all(20),
        children: [
          Row(
            children: [
              Expanded(child: Text('Payment ${p['order_number'] ?? ''}', style: Theme.of(context).textTheme.titleLarge)),
              StatusChip(st),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              Chip(label: Text('Customer: ${p['customer_name']}')),
              Chip(label: Text(_methodLabels[p['method']] ?? '${p['method']}')),
              Chip(label: Text(Money.pkr(p['amount']))),
              Chip(label: Text('Ref: ${p['current_reference'] ?? '—'}')),
              Chip(label: Text('Gateway: ${p['gateway_txn_id'] ?? '—'}')),
              if (p['card_last4'] != null) Chip(label: Text('${'${p['card_brand']}'.toUpperCase()} •••• ${p['card_last4']}')),
              if (p['mobile_masked'] != null) Chip(label: Text('${p['mobile_masked']}')),
              Chip(label: Text('Env: ${p['environment'] ?? '—'}')),
              if (p['reconciliation_note'] != null) Chip(backgroundColor: AppColors.accent.withValues(alpha: .25), label: Text('${p['reconciliation_note']}')),
            ],
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              if (online && p['current_reference'] != null)
                FilledButton.tonalIcon(
                  onPressed: _busy ? null : () => _do(() => ref.read(adminRepositoryProvider).recheckPayment(p['id'] as String), 'Re-checked with gateway'),
                  icon: const Icon(Icons.sync_rounded),
                  label: const Text('Re-check with gateway'),
                ),
              if (online && ['paid', 'partially_refunded', 'requires_reconciliation'].contains(st))
                FilledButton.icon(onPressed: _busy ? null : _refund, icon: const Icon(Icons.undo_rounded), label: const Text('Refund')),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Online payments can only become "paid" through a verified gateway notification or status inquiry – there is no manual "mark as paid".',
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
          const SizedBox(height: 16),
          FutureBuilder(
            future: _detail,
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()));
              final d = snap.data!;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Status history', style: Theme.of(context).textTheme.titleMedium),
                  for (final h in d['history']!)
                    ListTile(
                      dense: true,
                      leading: const Icon(Icons.timeline_rounded),
                      title: Text('${h['from']} → ${h['to']}'),
                      subtitle: Text('${h['note']} · ${h['source']} · ${_dt(h['at'])}'),
                    ),
                  const SizedBox(height: 8),
                  Text('Attempts', style: Theme.of(context).textTheme.titleMedium),
                  for (final a in d['attempts']!)
                    ListTile(
                      dense: true,
                      leading: Text('#${a['attempt_no']}'),
                      title: Text('${a['reference']} · ${_methodLabels[a['method']] ?? a['method']}'),
                      subtitle: Text('${a['status']} · ${a['gateway']} (${a['environment']}) · ${_dt(a['created_at'])}'),
                    ),
                  const SizedBox(height: 8),
                  Text('Gateway events', style: Theme.of(context).textTheme.titleMedium),
                  for (final e in d['events']!)
                    ListTile(dense: true, leading: const Icon(Icons.bolt_rounded), title: Text('${e['type']}'), subtitle: Text('${e['source']} · ${_dt(e['at'])}')),
                  if (d['refunds']!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text('Refunds', style: Theme.of(context).textTheme.titleMedium),
                    for (final r in d['refunds']!)
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.undo_rounded),
                        title: Text('${Money.pkr(r['amount'])} · ${r['status']}'),
                        subtitle: Text('${r['reason']} · ${r['gateway_refund_id'] ?? ''} · ${_dt(r['created_at'])}'),
                      ),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------- reconciliation
final _unmatchedProvider = FutureProvider.autoDispose((ref) => ref.watch(adminRepositoryProvider).unmatchedWebhooks());

class _Reconciliation extends ConsumerWidget {
  const _Reconciliation();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rows = ref.watch(paymentRowsProvider);
    final hooks = ref.watch(_unmatchedProvider);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text('Payments needing review', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 4),
        Text('Money received for a closed order, duplicate attempts or amount mismatches. Re-check with the gateway, then refund if needed.',
            style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 10),
        rows.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => ErrorView(error: e),
          data: (all) {
            final list = all.where((p) => p['status'] == 'requires_reconciliation').toList();
            return AdminTable(
              empty: 'Nothing to reconcile 🎉',
              onRowTap: (i) => showModalBottomSheet<void>(context: context, isScrollControlled: true, builder: (_) => PaymentDetailSheet(payment: list[i])),
              columns: const ['Order', 'Customer', 'Reference', 'Amount', 'Note', 'Updated'],
              rows: [
                for (final p in list)
                  [
                    Text('${p['order_number']}'),
                    Text('${p['customer_name']}'),
                    Text('${p['current_reference']}'),
                    Text(Money.pkr(p['amount'])),
                    SizedBox(width: 260, child: Text('${p['reconciliation_note'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis)),
                    Text(_dt(p['updated_at'])),
                  ],
              ],
            );
          },
        ),
        const SizedBox(height: 24),
        Text('Unmatched / rejected gateway notifications', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        hooks.when(
          loading: () => const LinearProgressIndicator(),
          error: (e, _) => ErrorView(error: e),
          data: (list) => AdminTable(
            empty: 'No unmatched notifications',
            columns: const ['Received', 'Source', 'Reference', 'Signature', 'Result'],
            rows: [
              for (final w in list)
                [
                  Text(_dt(w['received_at'])),
                  Text('${w['source'] ?? ''}'),
                  Text('${w['reference'] ?? '—'}'),
                  Icon(w['signature_valid'] == true ? Icons.verified_rounded : Icons.gpp_bad_rounded, color: w['signature_valid'] == true ? AppColors.success : AppColors.discount),
                  StatusChip('${w['result']}'),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------- audit
final _auditProvider = FutureProvider.autoDispose((ref) => ref.watch(adminRepositoryProvider).paymentAudit());

class _AuditLog extends ConsumerWidget {
  const _AuditLog();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(_auditProvider).when(
    loading: () => const Center(child: CircularProgressIndicator()),
    error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(_auditProvider)),
    data: (list) => ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Row(
          children: [
            Expanded(child: Text('Payment audit log', style: Theme.of(context).textTheme.titleMedium)),
            OutlinedButton.icon(
              onPressed: () => exportXlsx('BookVerse_Payment_Audit', 'Audit', const ['When', 'Actor', 'Action', 'Payment', 'Details'],
                  [for (final a in list) [_dt(a['at']), a['actor_id'] ?? 'system', a['action'], a['payment_id'], '${a['details'] ?? ''}']]),
              icon: const Icon(Icons.grid_on_rounded),
              label: const Text('Excel'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        AdminTable(
          empty: 'No payment actions yet',
          columns: const ['When', 'Actor', 'Action', 'Payment', 'Details'],
          rows: [
            for (final a in list)
              [
                Text(_dt(a['at'])),
                Text('${a['actor_id'] ?? 'system'}'),
                StatusChip('${a['action']}'),
                SelectableText('${a['payment_id']}'),
                SizedBox(width: 320, child: Text('${a['details'] ?? ''}', maxLines: 2, overflow: TextOverflow.ellipsis)),
              ],
          ],
        ),
      ],
    ),
  );
}
