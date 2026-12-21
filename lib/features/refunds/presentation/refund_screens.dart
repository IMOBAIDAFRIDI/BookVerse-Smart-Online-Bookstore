import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/simple_markdown.dart';
import '../../orders/data/orders_repository.dart';
import '../data/refunds_repository.dart';
import '../domain/refund_math.dart';

String _pct(double v) => v == v.roundToDouble() ? '${v.round()}%' : '$v%';

/// The built-in policy text, with the live deduction percentages and worked examples.
String defaultRefundPolicy(SiteConfig c) {
  String ex(double amount, double pct) {
    final d = (amount * pct / 100).roundToDouble();
    return 'Purchase amount = ${Money.pkr(amount)}\n- Deduction (${_pct(pct)}) = ${Money.pkr(d)}\n- **Final refund = ${Money.pkr(amount - d)}**';
  }

  return '''
# Refund and Return Policy

We want every BookVerse purchase to be right. This policy explains when a refund or return is possible and how much is refunded. It never reduces any right you have under the consumer protection laws that apply to you.

## A. Digital books (PDF)
- Digital book purchases are generally **non-refundable and non-returnable**, because the file is delivered instantly.
- A refund may be requested only if the PDF has **missing pages, incomplete content or a corrupted file**.
- Supporting evidence (for example a screenshot of the problem) is required with the request.
- Requests must be made within **${c.pdfWindowDays} days** of payment.
- Every request is verified and approved by a BookVerse administrator.
- A **${_pct(c.pdfDeduction)} deduction** applies to approved refunds where legally permitted; the remaining **${_pct(100 - c.pdfDeduction)}** is refunded.
- After the refund, the PDF is removed from your library.

**Example**
- ${ex(1500, c.pdfDeduction)}

## B. Hard copy books
- Return or refund requests are submitted from **My orders → Request refund** in your account, within **${c.hardWindowDays} days** of delivery.
- A **${_pct(c.hardDeduction)} deduction** applies to approved returns and refunds where legally permitted; the remaining **${_pct(100 - c.hardDeduction)}** is refunded after the returned book has been received and checked.

**Example**
- ${ex(3000, c.hardDeduction)}

## C. When there is no deduction
If BookVerse is at fault – for example a wrong or damaged book was sent, a file is corrupted, or we cancel your order – the administrator can refund the full amount paid for the item.

## D. How refunds are paid
- Card, JazzCash, Easypaisa and other online payments are refunded to the original payment method through the payment gateway.
- Cash on Delivery orders are refunded by bank transfer or cash after approval.
- Delivery charges are not part of an item refund unless the whole order is cancelled by BookVerse.

## E. Tracking your request
You can follow every request under **Account → My refunds**, and you are notified at each step (received, approved, refunded or rejected).

Questions? Contact us at ${c.contactEmail}.
''';
}

class RefundPolicyScreen extends ConsumerWidget {
  const RefundPolicyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(configProvider);
    final body = c.page('refund') ?? defaultRefundPolicy(c);
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(c.pageTitle('refund') ?? 'Refund & Return Policy')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              _DeductionBanner(c: c),
              const SizedBox(height: 18),
              Card(child: Padding(padding: const EdgeInsets.all(22), child: SimpleMarkdown(body))),
            ],
          ),
        ),
      ),
    );
  }
}

class _DeductionBanner extends StatelessWidget {
  const _DeductionBanner({required this.c});
  final SiteConfig c;

  @override
  Widget build(BuildContext context) {
    Widget tile(IconData icon, String title, String pct, String sub, Color color) => Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(16), border: Border.all(color: color.withValues(alpha: 0.35))),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [Icon(icon, color: color), const SizedBox(width: 8), Expanded(child: Text(title, style: Theme.of(context).textTheme.titleSmall))]),
            const SizedBox(height: 8),
            Text(pct, style: Theme.of(context).textTheme.headlineSmall?.copyWith(color: color)),
            Text(sub, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
      ),
    );
    return Row(
      children: [
        tile(Icons.picture_as_pdf_rounded, 'Digital (PDF)', '${_pct(c.pdfDeduction)} deduction', 'Only for missing pages, incomplete or corrupted files', AppColors.secondary),
        const SizedBox(width: 12),
        tile(Icons.menu_book_rounded, 'Hard copy', '${_pct(c.hardDeduction)} deduction', 'Refunded after the returned book is checked', const Color(0xFFF59E0B)),
      ],
    );
  }
}

/// Small notice shown before purchase (checkout, book page) and before submitting a request.
class RefundNotice extends ConsumerWidget {
  const RefundNotice({super.key, this.hasPdf = true, this.hasHard = true});
  final bool hasPdf, hasHard;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.watch(configProvider);
    final parts = [
      if (hasPdf) 'PDFs are non-refundable except for missing pages, incomplete or corrupted files (${_pct(c.pdfDeduction)} deduction)',
      if (hasHard) 'hard copy returns carry a ${_pct(c.hardDeduction)} deduction',
    ];
    if (parts.isEmpty) return const SizedBox();
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => context.push('/refund-policy'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.policy_outlined, size: 18, color: AppColors.muted),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(
                TextSpan(
                  text: '${parts.join('; ')}. ',
                  children: [TextSpan(text: 'Refund policy', style: TextStyle(color: AppColors.secondary, fontWeight: FontWeight.w600, decoration: TextDecoration.underline))],
                ),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- request form
class RefundRequestScreen extends ConsumerStatefulWidget {
  const RefundRequestScreen({super.key, required this.orderId});
  final String orderId;
  @override
  ConsumerState<RefundRequestScreen> createState() => _RefundRequestScreenState();
}

class _Evidence {
  _Evidence(this.name, this.path, this.isImage, this.bytes);
  final String name, path;
  final bool isImage;
  final Uint8List bytes;
}

class _RefundRequestScreenState extends ConsumerState<RefundRequestScreen> {
  final _selected = <String>{};
  String? _reason;
  final _details = TextEditingController();
  final _evidence = <_Evidence>[];
  bool _uploading = false, _sending = false, _agreed = false;
  String? _error;

  @override
  void dispose() {
    _details.dispose();
    super.dispose();
  }

  bool _eligible(OrderItem i, Order o) {
    final s = i.raw['refund_status'];
    if (s != null && s != 'rejected') return false;
    if (i.format.name == 'pdf') return true;
    return o.status == 'delivered';
  }

  Future<void> _addEvidence() async {
    if (_evidence.length >= 6) return;
    final picked = await ImagePicker().pickMultiImage(maxWidth: 1800, imageQuality: 80, limit: 6 - _evidence.length);
    if (picked.isEmpty) return;
    setState(() {
      _uploading = true;
      _error = null;
    });
    try {
      for (final x in picked) {
        final bytes = await x.readAsBytes();
        final type = x.mimeType ?? (x.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
        final path = await ref.read(refundsRepositoryProvider).uploadEvidence(bytes, x.name, type);
        _evidence.add(_Evidence(x.name, path, true, bytes));
      }
    } catch (e) {
      _error = 'Upload failed: ${AppException.from(e).message}';
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  Future<void> _submit(Order o) async {
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final r = await ref.read(refundsRepositoryProvider).submit(
        orderId: o.id,
        items: _selected.toList(),
        reason: _reason!,
        details: _details.text.trim(),
        evidence: _evidence.map((e) => e.path).toList(),
      );
      ref.invalidate(orderProvider(o.id));
      ref.invalidate(myOrdersProvider);
      if (!mounted) return;
      showAppSnack(context, 'Request submitted – estimated refund ${Money.pkr(r['refund'])}');
      context.go('/refunds');
    } catch (e) {
      setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(orderProvider(widget.orderId));
    final cfg = ref.watch(configProvider);
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Request a refund')), fallback: '/orders/${widget.orderId}'),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(orderProvider(widget.orderId))),
        data: (o) {
          final items = o.items;
          final eligible = items.where((i) => _eligible(i, o)).toList();
          final selectedItems = items.where((i) => _selected.contains(refundItemKey(i.bookId, i.format.name))).toList();
          final hasPdf = selectedItems.any((i) => i.format.name == 'pdf');
          final hasHard = selectedItems.any((i) => i.format.name == 'hard');
          final reasons = hasPdf ? pdfReasons : hardReasons;
          if (_reason != null && !reasons.containsKey(_reason)) _reason = null;
          final calc = calculateRefund(
            subtotal: o.subtotal.toDouble(),
            deliveryFee: o.deliveryFee.toDouble(),
            grandTotal: o.grandTotal.toDouble(),
            items: items.map((i) => i.raw).toList(),
            keys: _selected,
            pdfPercent: cfg.pdfDeduction,
            hardPercent: cfg.hardDeduction,
            couponDiscount: o.couponDiscount.toDouble(),
            couponAppliesTo: o.raw['coupon_applies_to'] as String?,
          );
          final needsEvidence = hasPdf;
          final canSubmit = _selected.isNotEmpty && _reason != null && (!needsEvidence || _evidence.isNotEmpty) && (_reason != 'other' || _details.text.trim().length >= 10) && _agreed && !_uploading && !_sending;
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
                children: [
                  Text(bvT('Order ${o.number}'), style: t.titleLarge),
                  const SizedBox(height: 4),
                  Text(bvT('Paid ${Money.pkr(o.grandTotal)} · ${DateFormat.yMMMd().format(o.createdAt)}'), style: t.bodyMedium?.copyWith(color: AppColors.muted)),
                  const SizedBox(height: 18),
                  Text(bvT('1. Select the items'), style: t.titleMedium),
                  const SizedBox(height: 8),
                  Card(
                    child: Column(
                      children: [
                        for (final i in items)
                          Builder(builder: (_) {
                            final key = refundItemKey(i.bookId, i.format.name);
                            final ok = eligible.contains(i);
                            final st = i.raw['refund_status'] as String?;
                            final why = !ok
                                ? (st != null && st != 'rejected' ? 'Refund ${refundStatusLabel(st == 'requested' ? 'pending' : st).toLowerCase()}' : 'Can be returned after delivery')
                                : (i.format.name == 'pdf' ? 'PDF · only for missing pages / corrupted file' : 'Hard copy × ${i.quantity}');
                            return CheckboxListTile(
                              value: _selected.contains(key),
                              onChanged: ok ? (v) => setState(() => v == true ? _selected.add(key) : _selected.remove(key)) : null,
                              title: SpaceText(i.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text(why),
                              secondary: Text(Money.pkr(i.lineTotal), style: t.titleSmall),
                            );
                          }),
                      ],
                    ),
                  ),
                  if (eligible.isEmpty)
                    Padding(padding: const EdgeInsets.only(top: 8), child: Text(bvT('No items of this order can be refunded right now.'), style: t.bodyMedium?.copyWith(color: AppColors.discount))),
                  const SizedBox(height: 20),
                  Text(bvT('2. Reason'), style: t.titleMedium),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey(hasPdf),
                    initialValue: _reason,
                    decoration: InputDecoration(labelText: hasPdf ? 'What is wrong with the PDF?' : 'Reason for return', helperText: hasPdf && hasHard ? 'Mixed selection: PDF reasons apply to all items' : null),
                    items: [for (final e in reasons.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                    onChanged: _selected.isEmpty ? null : (v) => setState(() => _reason = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _details,
                    maxLines: 4,
                    maxLength: 2000,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(labelText: bvT('Describe the problem'), hintText: hasPdf ? 'e.g. pages 45–60 are blank' : 'e.g. the cover was torn on arrival'),
                  ),
                  const SizedBox(height: 12),
                  Text('3. Evidence ${needsEvidence ? '(required for PDFs)' : '(optional)'}', style: t.titleMedium),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final e in _evidence)
                        Stack(
                          children: [
                            ClipRRect(borderRadius: BorderRadius.circular(12), child: Image.memory(e.bytes, width: 92, height: 92, fit: BoxFit.cover)),
                            Positioned(
                              right: 2,
                              top: 2,
                              child: IconButton.filledTonal(
                                tooltip: bvT('Remove'),
                                visualDensity: VisualDensity.compact,
                                onPressed: () => setState(() => _evidence.remove(e)),
                                icon: const Icon(Icons.close_rounded, size: 16),
                              ),
                            ),
                          ],
                        ),
                      if (_evidence.length < 6)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _uploading ? null : _addEvidence,
                          child: Container(
                            width: 92,
                            height: 92,
                            decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.secondary.withValues(alpha: 0.5))),
                            child: Center(child: _uploading ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(Icons.add_photo_alternate_outlined, color: AppColors.secondary)),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Text(bvT('4. Your refund'), style: t.titleMedium),
                  const SizedBox(height: 8),
                  _RefundBreakdown(calc: calc),
                  const SizedBox(height: 10),
                  RefundNotice(hasPdf: hasPdf || selectedItems.isEmpty, hasHard: hasHard || selectedItems.isEmpty),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _agreed,
                    onChanged: (v) => setState(() => _agreed = v ?? false),
                    title: SpaceText(bvT('I have read the Refund & Return Policy and understand the deduction shown above')),
                  ),
                  if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: t.bodyMedium?.copyWith(color: AppColors.discount))),
                  FilledButton.icon(
                    onPressed: canSubmit ? () => _submit(o) : null,
                    icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.send_rounded),
                    label: Text(_sending ? 'Submitting…' : 'Submit request'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _RefundBreakdown extends StatelessWidget {
  const _RefundBreakdown({required this.calc});
  final RefundCalc calc;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget row(String a, String b, {Color? color, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Expanded(child: Text(a, style: bold ? t.titleMedium : t.bodyMedium)), Text(b, style: (bold ? t.titleMedium : t.bodyMedium)?.copyWith(color: color))]),
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: calc.lines.isEmpty
            ? Text(bvT('Select items to see the refund amount'), style: t.bodyMedium?.copyWith(color: AppColors.muted))
            : Column(
                children: [
                  for (final l in calc.lines) ...[
                    row(l.title.isEmpty ? (l.format == 'pdf' ? 'PDF' : 'Hard copy') : '${l.title} (${l.format == 'pdf' ? 'PDF' : 'Hard copy'})', Money.pkr(l.paid)),
                    row('   Deduction ${_pct(l.percent)}', '− ${Money.pkr(l.deduction)}', color: AppColors.discount),
                  ],
                  const Divider(height: 18),
                  row('Amount paid for items', Money.pkr(calc.paid)),
                  row('Total deduction', '− ${Money.pkr(calc.deduction)}', color: AppColors.discount),
                  row('Estimated refund', Money.pkr(calc.refund), color: AppColors.success, bold: true),
                ],
              ),
      ),
    );
  }
}

// ---------------------------------------------------------------- my refunds
class MyRefundsScreen extends ConsumerWidget {
  const MyRefundsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reqs = ref.watch(myRefundRequestsProvider);
    final tx = ref.watch(myRefundTransactionsProvider).value ?? const [];
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: BackAwareAppBar(
        title: SpaceText(bvT('My refunds')),
        fallback: '/profile',
        actions: [TextButton.icon(onPressed: () => context.push('/refund-policy'), icon: const Icon(Icons.policy_outlined), label: Text(bvT('Policy')))],
      ),
      body: reqs.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(myRefundRequestsProvider)),
        data: (list) => list.isEmpty && tx.isEmpty
            ? EmptyState(icon: Icons.currency_exchange_rounded, title: bvT('No refund requests'), message: bvT('Requests you make from My orders appear here with their status.'), actionLabel: bvT('My orders'), onAction: () => context.go('/orders'))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                    children: [
                      for (final r in list) _RefundCard(r: r),
                      if (tx.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        Text(bvT('Refund transactions'), style: t.titleMedium),
                        const SizedBox(height: 8),
                        Card(
                          child: Column(
                            children: [
                              for (final x in tx)
                                ListTile(
                                  leading: Icon(x['status'] == 'failed' ? Icons.error_outline : Icons.call_received_rounded, color: x['status'] == 'failed' ? AppColors.discount : AppColors.success),
                                  title: SpaceText(Money.pkr(x['amount'] ?? 0)),
                                  subtitle: Text('${x['status'] == 'manual' ? 'Manual (Cash on Delivery)' : x['status'] == 'completed' ? 'Refunded to original payment method' : '${x['status']}'} · ${DateFormat.yMMMd().add_jm().format(DateTime.tryParse('${x['created_at']}')?.toLocal() ?? DateTime.now())}'),
                                  trailing: x['gateway_refund_id'] == null ? null : Text('${x['gateway_refund_id']}', style: t.bodySmall),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

class _RefundCard extends StatelessWidget {
  const _RefundCard({required this.r});
  final RefundRequest r;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final color = switch (r.status) {
      'refunded' => AppColors.success,
      'rejected' => AppColors.discount,
      'awaiting_return' || 'approved' => const Color(0xFFF59E0B),
      _ => AppColors.secondary,
    };
    const steps = ['pending', 'approved', 'refunded'];
    final idx = r.status == 'rejected' ? -1 : r.status == 'awaiting_return' ? 1 : steps.indexOf(r.status);
    return SpaceEntrance(child: Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(bvT('Order ${r.orderNumber}'), style: t.titleMedium)),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                  child: Text(r.statusLabel, style: t.labelMedium?.copyWith(color: color)),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(bvT('${hardReasons[r.reason] ?? pdfReasons[r.reason] ?? r.reason} · ${DateFormat.yMMMd().format(r.createdAt)}'), style: t.bodySmall?.copyWith(color: AppColors.muted)),
            if (r.items.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final i in r.items) Text('• ${i['title']} (${i['format'] == 'pdf' ? 'PDF' : 'Hard copy'})', style: t.bodyMedium),
            ],
            const SizedBox(height: 10),
            if (idx >= 0)
              Row(
                children: [
                  for (var s = 0; s < 3; s++) ...[
                    Icon(s <= idx ? Icons.check_circle_rounded : Icons.radio_button_unchecked, size: 18, color: s <= idx ? color : AppColors.muted),
                    const SizedBox(width: 4),
                    Text(['Received', r.status == 'awaiting_return' ? 'Send book back' : 'Approved', 'Refunded'][s], style: t.labelSmall),
                    if (s < 2) Expanded(child: Divider(indent: 6, endIndent: 6, color: s < idx ? color : null)),
                  ],
                ],
              ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(child: Text('Paid ${Money.pkr(r.paid)}  ·  Deduction ${r.waived ? 'waived' : Money.pkr(r.deduction)}', style: t.bodySmall)),
                Text(bvT('Refund ${Money.pkr(r.refund)}'), style: t.titleSmall?.copyWith(color: AppColors.success)),
              ],
            ),
            if (r.adminNote != null && r.adminNote!.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(bvT('Note from BookVerse: ${r.adminNote}'), style: t.bodySmall)),
            Align(alignment: Alignment.centerRight, child: TextButton(onPressed: () => context.push('/orders/${r.orderId}'), child: Text(bvT('View order')))),
          ],
        ),
      ),
    ));
  }
}
