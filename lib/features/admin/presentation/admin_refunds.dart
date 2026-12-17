import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/common.dart';
import '../../refunds/data/refunds_repository.dart';
import '../../refunds/domain/refund_math.dart';
import '../data/cms_repository.dart';
import 'admin_shell.dart';

final _adminRefundsProvider = StreamProvider.autoDispose<List<RefundRequest>>((ref) => ref
    .watch(firestoreProvider)
    .collection('refundRequests')
    .orderBy('created_at', descending: true)
    .limit(300)
    .snapshots()
    .map((s) => s.docs.map((d) => RefundRequest(docData(d))).toList()));

String _dt(DateTime d) => DateFormat('d MMM yy, HH:mm').format(d);

Future<void> _act(BuildContext context, Future<void> Function() f, String ok) async {
  try {
    await f();
    if (context.mounted) showAppSnack(context, ok);
  } catch (e) {
    if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
  }
}

Future<void> _resolve(WidgetRef ref, String id, String action, {String? note, bool waive = false}) =>
    callFn(ref.read(functionsProvider), 'adminResolveRefund', {'request_id': id, 'action': action, 'note': note, 'waive_deduction': waive}).catchError((Object e) => throw AppException.from(e));

/// Admin → Refunds: requests with items, evidence, automatic calculation,
/// approve (optionally waiving the deduction) / reject / confirm the return,
/// plus the deduction percentages used by the policy.
class AdminRefundsScreen extends ConsumerStatefulWidget {
  const AdminRefundsScreen({super.key});
  @override
  ConsumerState<AdminRefundsScreen> createState() => _AdminRefundsScreenState();
}

class _AdminRefundsScreenState extends ConsumerState<AdminRefundsScreen> {
  String _filter = 'open';

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(_adminRefundsProvider);
    return AdminPage(
      children: [
        const _RefundSettingsCard(),
        const SizedBox(height: 16),
        async.when(
          loading: () => const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(_adminRefundsProvider)),
          data: (all) {
            final open = all.where((r) => ['pending', 'awaiting_return', 'approved'].contains(r.status)).toList();
            final list = switch (_filter) {
              'open' => open,
              'refunded' => all.where((r) => r.status == 'refunded').toList(),
              'rejected' => all.where((r) => r.status == 'rejected').toList(),
              _ => all,
            };
            final refunded = all.where((r) => r.status == 'refunded');
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _Stat('Open requests', '${open.length}', Icons.pending_actions_rounded, const Color(0xFFF59E0B)),
                    _Stat('Refunded', '${refunded.length}', Icons.check_circle_rounded, AppColors.success),
                    _Stat('Amount refunded', Money.pkr(refunded.fold<double>(0, (a, r) => a + r.refund)), Icons.payments_rounded, AppColors.secondary),
                    _Stat('Deductions kept', Money.pkr(refunded.fold<double>(0, (a, r) => a + r.deduction)), Icons.percent_rounded, AppColors.discount),
                  ],
                ),
                const SizedBox(height: 16),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'open', label: Text('Open')),
                    ButtonSegment(value: 'refunded', label: Text('Refunded')),
                    ButtonSegment(value: 'rejected', label: Text('Rejected')),
                    ButtonSegment(value: 'all', label: Text('All')),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                ),
                const SizedBox(height: 12),
                if (list.isEmpty) const Padding(padding: EdgeInsets.all(30), child: Center(child: Text('No refund requests here'))),
                for (final r in list) _AdminRefundCard(r: r),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value, this.icon, this.color);
  final String label, value;
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 220,
    child: Card(
      child: ListTile(
        leading: CircleAvatar(backgroundColor: color.withValues(alpha: 0.14), child: Icon(icon, color: color)),
        title: Text(value, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(label),
      ),
    ),
  );
}

class _AdminRefundCard extends ConsumerWidget {
  const _AdminRefundCard({required this.r});
  final RefundRequest r;

  Future<void> _approve(BuildContext context, WidgetRef ref) async {
    var waive = r.raw['shop_fault_suggested'] == true;
    final note = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Approve refund'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Paid for items: ${Money.pkr(r.paid)}'),
                Text('Deduction: ${waive ? 'waived' : Money.pkr(r.deduction)}'),
                Text('Refund: ${Money.pkr(waive ? r.paid : r.refund)}', style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.success)),
                const SizedBox(height: 8),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: waive,
                  onChanged: (v) => set(() => waive = v),
                  title: const Text('Waive the deduction'),
                  subtitle: const Text('Use when BookVerse is at fault (wrong/damaged book, corrupted file) or the law requires a full refund'),
                ),
                if (r.items.any((i) => i['format'] == 'hard'))
                  const Padding(padding: EdgeInsets.only(bottom: 8), child: Text('Hard copies: the customer is asked to send the book back; the money is refunded after you confirm the return.', style: TextStyle(fontSize: 12))),
                TextField(controller: note, decoration: const InputDecoration(labelText: 'Note to customer (optional)')),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Approve')),
          ],
        ),
      ),
    );
    if (ok != true || !context.mounted) return;
    await _act(context, () => _resolve(ref, r.id, 'approve', note: note.text.trim(), waive: waive), 'Refund approved');
  }

  Future<void> _reject(BuildContext context, WidgetRef ref) async {
    final note = TextEditingController(text: 'Does not meet the refund policy');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject request'),
        content: TextField(controller: note, maxLines: 3, decoration: const InputDecoration(labelText: 'Reason shown to the customer')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Back')),
          FilledButton(style: FilledButton.styleFrom(backgroundColor: AppColors.discount), onPressed: () => Navigator.pop(ctx, true), child: const Text('Reject')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    await _act(context, () => _resolve(ref, r.id, 'reject', note: note.text.trim()), 'Request rejected');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                InkWell(onTap: () => context.go('/admin/orders/${r.orderId}'), child: Text('Order ${r.orderNumber}', style: t.titleMedium?.copyWith(color: AppColors.secondary))),
                const SizedBox(width: 10),
                StatusChip(r.status),
                const SizedBox(width: 8),
                if (r.raw['kind'] != null) StatusChip('${r.raw['kind']}', color: AppColors.muted),
                const Spacer(),
                Text(_dt(r.createdAt), style: t.bodySmall),
              ],
            ),
            const SizedBox(height: 8),
            Text('Reason: ${pdfReasons[r.reason] ?? hardReasons[r.reason] ?? r.reason}${r.raw['payment_method'] != null ? '  ·  Paid by ${r.raw['payment_method']}' : ''}', style: t.bodyMedium),
            if (r.details.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('“${r.details}”', style: t.bodyMedium?.copyWith(fontStyle: FontStyle.italic))),
            if (r.items.isNotEmpty) ...[
              const SizedBox(height: 10),
              Table(
                columnWidths: const {0: FlexColumnWidth(3), 1: FlexColumnWidth(), 2: FlexColumnWidth(), 3: FlexColumnWidth()},
                children: [
                  TableRow(children: [for (final h in ['Item', 'Paid', 'Deduction', 'Refund']) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text(h, style: t.labelMedium?.copyWith(color: AppColors.muted)))]),
                  for (final i in r.items)
                    TableRow(children: [
                      Text('${i['title']} (${i['format'] == 'pdf' ? 'PDF' : 'Hard ×${i['quantity']}'})'),
                      Text(Money.pkr(((i['paid_paisa'] as num?) ?? 0) / 100)),
                      Text('${i['deduction_percent']}% · ${Money.pkr(((i['deduction_paisa'] as num?) ?? 0) / 100)}'),
                      Text(Money.pkr(((i['refund_paisa'] as num?) ?? 0) / 100)),
                    ]),
                ],
              ),
            ],
            const SizedBox(height: 8),
            Text('Total refund ${Money.pkr(r.refund)}  (paid ${Money.pkr(r.paid)}, deduction ${r.waived ? 'waived' : Money.pkr(r.deduction)})', style: t.titleSmall?.copyWith(color: AppColors.success)),
            if (r.evidence.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final p in r.evidence) _EvidenceThumb(path: p)]),
            ],
            if (r.history.isNotEmpty) ...[
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('History (${r.history.length})', style: t.labelLarge),
                children: [
                  for (final h in r.history)
                    ListTile(dense: true, leading: const Icon(Icons.history_rounded, size: 18), title: Text('${h['status']} – ${h['note'] ?? ''}'), trailing: Text(_dt(DateTime.tryParse('${h['at']}')?.toLocal() ?? DateTime.now()), style: t.bodySmall)),
                ],
              ),
            ],
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                if (r.status == 'pending') ...[
                  FilledButton.icon(onPressed: () => _approve(context, ref), icon: const Icon(Icons.check_rounded), label: const Text('Approve')),
                  OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: AppColors.discount), onPressed: () => _reject(context, ref), icon: const Icon(Icons.close_rounded), label: const Text('Reject')),
                ],
                if (r.status == 'awaiting_return') ...[
                  FilledButton.icon(
                    onPressed: () => _act(context, () => _resolve(ref, r.id, 'receive'), 'Return received – refund paid'),
                    icon: const Icon(Icons.inventory_2_rounded),
                    label: const Text('Book received – pay refund'),
                  ),
                  OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: AppColors.discount), onPressed: () => _reject(context, ref), child: const Text('Reject (not returned / damaged)')),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceThumb extends ConsumerWidget {
  const _EvidenceThumb({required this.path});
  final String path;
  @override
  Widget build(BuildContext context, WidgetRef ref) => FutureBuilder<String>(
    future: ref.read(refundsRepositoryProvider).evidenceUrl(path),
    builder: (context, s) => InkWell(
      onTap: s.data == null
          ? null
          : () => showDialog<void>(context: context, builder: (_) => Dialog(child: InteractiveViewer(child: Image.network(s.data!)))),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 84,
          height: 84,
          child: s.data == null ? const ColoredBox(color: Colors.black12, child: Icon(Icons.image_outlined)) : Image.network(s.data!, fit: BoxFit.cover, errorBuilder: (_, _, _) => const Icon(Icons.picture_as_pdf_rounded)),
        ),
      ),
    ),
  );
}

/// Deduction percentages and request windows (saved to the draft config and published).
class _RefundSettingsCard extends ConsumerStatefulWidget {
  const _RefundSettingsCard();
  @override
  ConsumerState<_RefundSettingsCard> createState() => _RefundSettingsCardState();
}

class _RefundSettingsCardState extends ConsumerState<_RefundSettingsCard> {
  final _c = {for (final k in ['pdf_deduction_percent', 'hard_deduction_percent', 'pdf_window_days', 'hard_window_days']) k: TextEditingController()};
  bool _loaded = false, _saving = false;

  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(siteConfigProvider).value ?? SiteConfig.empty;
    if (!_loaded && ref.watch(siteConfigProvider).hasValue) {
      _loaded = true;
      _c['pdf_deduction_percent']!.text = '${live.pdfDeduction}'.replaceAll('.0', '');
      _c['hard_deduction_percent']!.text = '${live.hardDeduction}'.replaceAll('.0', '');
      _c['pdf_window_days']!.text = '${live.pdfWindowDays}';
      _c['hard_window_days']!.text = '${live.hardWindowDays}';
    }
    Widget f(String k, String label, String suffix) => SizedBox(
      width: 190,
      child: TextField(controller: _c[k], keyboardType: TextInputType.number, decoration: InputDecoration(labelText: label, suffixText: suffix)),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Refund policy settings', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Live: PDF ${live.pdfDeduction}% · Hard copy ${live.hardDeduction}% deduction. Saving publishes immediately for new requests.', style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, children: [
              f('pdf_deduction_percent', 'PDF deduction', '%'),
              f('hard_deduction_percent', 'Hard copy deduction', '%'),
              f('pdf_window_days', 'PDF request window', 'days'),
              f('hard_window_days', 'Return window', 'days'),
            ]),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _saving
                  ? null
                  : () async {
                      final v = {for (final e in _c.entries) e.key: num.tryParse(e.value.text.trim())};
                      if (v.values.any((x) => x == null || x < 0) || (v['pdf_deduction_percent']! > 100) || (v['hard_deduction_percent']! > 100)) {
                        showAppSnack(context, 'Enter valid numbers (percentages 0–100)', error: true);
                        return;
                      }
                      setState(() => _saving = true);
                      await _act(context, () async {
                        final repo = ref.read(cmsRepositoryProvider);
                        await repo.saveSection('refund', v);
                        await repo.publish(note: 'Refund policy updated');
                      }, 'Refund settings published');
                      if (mounted) setState(() => _saving = false);
                    },
              icon: const Icon(Icons.publish_rounded),
              label: const Text('Save & publish'),
            ),
          ],
        ),
      ),
    );
  }
}
