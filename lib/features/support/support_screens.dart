import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/errors/app_exception.dart';
import '../../core/services/firebase_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/widgets/back_aware_app_bar.dart';
import '../../core/widgets/common.dart';

const complaintTypes = {
  'order': 'Order or delivery',
  'payment': 'Payment',
  'pdf': 'PDF / reader problem',
  'refund': 'Refund',
  'account': 'Account',
  'other': 'Other',
};

final myComplaintsProvider = StreamProvider<List<Map<String, dynamic>>>((ref) {
  final u = ref.watch(currentUserProvider);
  if (u == null) return Stream.value(const []);
  return ref.watch(firestoreProvider).collection('complaints').where('user_id', isEqualTo: u.uid).snapshots().map((s) {
    final l = s.docs.map(docData).toList()..sort((a, b) => '${b['created_at']}'.compareTo('${a['created_at']}'));
    return l;
  });
});

Color complaintColor(String s) => switch (s) {
  'resolved' || 'closed' => AppColors.success,
  'in_progress' => const Color(0xFFF59E0B),
  _ => AppColors.secondary,
};

/// Customer: send a complaint / support request and follow the replies.
class SupportScreen extends ConsumerStatefulWidget {
  const SupportScreen({super.key});
  @override
  ConsumerState<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends ConsumerState<SupportScreen> {
  final _subject = TextEditingController();
  final _message = TextEditingController();
  final _order = TextEditingController();
  String _type = 'order';
  bool _sending = false;

  @override
  void dispose() {
    _subject.dispose();
    _message.dispose();
    _order.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final u = ref.read(currentUserProvider);
    if (u == null) return;
    if (_subject.text.trim().length < 4 || _message.text.trim().length < 10) {
      showAppSnack(context, 'Please add a subject and describe the problem (10+ characters)', error: true);
      return;
    }
    setState(() => _sending = true);
    try {
      final now = DateTime.now().toUtc().toIso8601String();
      await ref.read(firestoreProvider).collection('complaints').add({
        'user_id': u.uid,
        'email': u.email,
        'type': _type,
        'subject': _subject.text.trim(),
        'message': _message.text.trim(),
        'order_number': _order.text.trim().isEmpty ? null : _order.text.trim().toUpperCase(),
        'status': 'open',
        'replies': <Map<String, dynamic>>[],
        'created_at': now,
        'updated_at': now,
      });
      _subject.clear();
      _message.clear();
      _order.clear();
      if (mounted) showAppSnack(context, 'Sent – we will reply here and notify you');
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = ref.watch(myComplaintsProvider).value ?? const [];
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Support & complaints')), fallback: '/profile'),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Text(bvT('New complaint'), style: t.titleMedium),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: _type,
                      decoration: InputDecoration(labelText: bvT('Topic')),
                      items: [for (final e in complaintTypes.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                      onChanged: (v) => setState(() => _type = v ?? 'other'),
                    ),
                    const SizedBox(height: 10),
                    TextField(controller: _order, decoration: InputDecoration(labelText: bvT('Order number (optional)'), hintText: bvT('BV-2026-001006'))),
                    const SizedBox(height: 10),
                    TextField(controller: _subject, maxLength: 160, decoration: InputDecoration(labelText: bvT('Subject'))),
                    TextField(controller: _message, maxLines: 5, maxLength: 3000, decoration: InputDecoration(labelText: bvT('Describe the problem'))),
                    const SizedBox(height: 6),
                    FilledButton.icon(onPressed: _sending ? null : _send, icon: const Icon(Icons.send_rounded), label: Text(_sending ? 'Sending…' : 'Send')),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              if (list.isNotEmpty) Text(bvT('Your complaints'), style: t.titleMedium),
              for (final c in list)
                Card(
                  margin: const EdgeInsets.only(top: 10),
                  child: ExpansionTile(
                    shape: const Border(),
                    title: SpaceText('${c['subject']}'),
                    subtitle: Text('${complaintTypes[c['type']] ?? c['type']} · ${DateFormat.yMMMd().format(DateTime.tryParse('${c['created_at']}')?.toLocal() ?? DateTime.now())}'),
                    trailing: StatusPill('${c['status']}'.replaceAll('_', ' '), color: complaintColor('${c['status']}')),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${c['message']}'),
                      for (final r in ((c['replies'] as List?) ?? const []).whereType<Map>())
                        Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12)),
                          child: Text('${r['by']}: ${r['text']}'),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  const StatusPill(this.text, {super.key, required this.color});
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(20)),
    child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12)),
  );
}

/// Admin: all complaints with status changes and replies.
final adminComplaintsProvider = StreamProvider.autoDispose<List<Map<String, dynamic>>>((ref) => ref
    .watch(firestoreProvider)
    .collection('complaints')
    .orderBy('created_at', descending: true)
    .limit(300)
    .snapshots()
    .map((s) => s.docs.map(docData).toList()));

class AdminComplaintsScreen extends ConsumerWidget {
  const AdminComplaintsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(adminComplaintsProvider);
    return async.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(adminComplaintsProvider)),
      data: (list) => list.isEmpty
          ? EmptyState(icon: Icons.support_agent_rounded, title: bvT('No complaints'), message: bvT('Customer complaints and support requests appear here.'))
          : ListView(
              padding: const EdgeInsets.all(20),
              children: [
                for (final c in list)
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text('${c['subject']}', style: Theme.of(context).textTheme.titleMedium)),
                          StatusPill('${c['status']}'.replaceAll('_', ' '), color: complaintColor('${c['status']}')),
                        ]),
                        Text('${c['email'] ?? ''} · ${complaintTypes[c['type']] ?? c['type']}${c['order_number'] != null ? ' · ${c['order_number']}' : ''} · ${DateFormat('d MMM yy, HH:mm').format(DateTime.tryParse('${c['created_at']}')?.toLocal() ?? DateTime.now())}', style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(height: 8),
                        Text('${c['message']}'),
                        for (final r in ((c['replies'] as List?) ?? const []).whereType<Map>()) Padding(padding: const EdgeInsets.only(top: 6), child: Text('↳ ${r['by']}: ${r['text']}', style: const TextStyle(fontStyle: FontStyle.italic))),
                        const SizedBox(height: 10),
                        Wrap(spacing: 8, children: [
                          FilledButton.tonalIcon(onPressed: () => _reply(context, ref, c), icon: const Icon(Icons.reply_rounded), label: Text(bvT('Reply / update'))),
                        ]),
                      ]),
                    ),
                  ),
              ],
            ),
    );
  }

  Future<void> _reply(BuildContext context, WidgetRef ref, Map<String, dynamic> c) async {
    final reply = TextEditingController();
    var status = c['status'] == 'open' ? 'in_progress' : '${c['status']}';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: SpaceText('Reply: ${c['subject']}'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              DropdownButtonFormField<String>(
                initialValue: status,
                decoration: InputDecoration(labelText: bvT('Status')),
                items: [
                  DropdownMenuItem(value: 'open', child: Text(bvT('Open'))),
                  DropdownMenuItem(value: 'in_progress', child: Text(bvT('In progress'))),
                  DropdownMenuItem(value: 'resolved', child: Text(bvT('Resolved'))),
                  DropdownMenuItem(value: 'closed', child: Text(bvT('Closed'))),
                ],
                onChanged: (v) => set(() => status = v!),
              ),
              const SizedBox(height: 10),
              TextField(controller: reply, maxLines: 4, decoration: InputDecoration(labelText: bvT('Reply to the customer (optional)'))),
            ]),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(bvT('Cancel'))), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(bvT('Send')))],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await callFn(ref.read(functionsProvider), 'adminRespondComplaint', {'complaint_id': c['id'], 'status': status, 'reply': reply.text.trim().isEmpty ? null : reply.text.trim()});
      if (context.mounted) showAppSnack(context, 'Customer notified');
    } catch (e) {
      if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
    }
  }
}
