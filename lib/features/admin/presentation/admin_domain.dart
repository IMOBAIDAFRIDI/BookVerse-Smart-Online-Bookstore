import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../data/cms_repository.dart';
import 'admin_shell.dart';

/// Admin → Website address.
///
/// The website *title* (Branding) and the website *address* (URL) are edited
/// separately here. Address changes run entirely on the server (validation,
/// availability, admin check, Firebase Hosting API); this screen only shows
/// the preview, the DNS records to add and the verification status, and asks
/// for confirmation before anything changes.
class AdminDomainScreen extends ConsumerStatefulWidget {
  const AdminDomainScreen({super.key});
  @override
  ConsumerState<AdminDomainScreen> createState() => _AdminDomainScreenState();
}

class _AdminDomainScreenState extends ConsumerState<AdminDomainScreen> {
  Map<String, dynamic>? _overview;
  Map<String, dynamic>? _check;
  String _kind = 'firebase';
  final _name = TextEditingController();
  final _title = TextEditingController();
  bool _busy = false;
  bool _matchAddress = true;
  String? _error;
  Timer? _poll;

  Future<dynamic> _call(String fn, [Map<String, dynamic>? data]) => callFn(ref.read(functionsProvider), fn, data);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _poll?.cancel();
    _name.dispose();
    _title.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
    } catch (e) {
      setState(() => _error = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _load() => _run(() async {
    final r = Map<String, dynamic>.from(await _call('adminDomainOverview') as Map);
    setState(() => _overview = r);
    final p = r['pending'] as Map?;
    if (p != null && p['status'] == 'verifying') _refreshStatus();
  });

  Future<void> _refreshStatus() => _run(() async {
    final r = Map<String, dynamic>.from(await _call('adminDomainStatus') as Map);
    setState(() => _overview = {...?_overview, 'pending': r['pending']});
    if (r['activated'] == true) {
      final o = Map<String, dynamic>.from(await _call('adminDomainOverview') as Map);
      setState(() => _overview = o);
    }
    _poll?.cancel();
    final p = r['pending'] as Map?;
    if (p != null && p['status'] == 'verifying') _poll = Timer(const Duration(seconds: 45), _refreshStatus);
  });

  Future<void> _checkName() => _run(() async {
    final r = Map<String, dynamic>.from(await _call('adminDomainCheck', {'kind': _kind, 'name': _name.text}) as Map);
    setState(() => _check = r);
  });

  Future<void> _start() async {
    final host = '${_check?['host'] ?? ''}';
    final confirm = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Change the website address?'),
          content: SizedBox(
            width: 460,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              _fromTo('${_check?['current_url']}', '${_check?['proposed_url']}'),
              const SizedBox(height: 12),
              const Text('The current address keeps working while the new one is set up and verified. Nothing switches until you press “Activate” after HTTPS works.'),
              const SizedBox(height: 12),
              Text('Type $host to confirm:', style: const TextStyle(fontWeight: FontWeight.w600)),
              TextField(controller: confirm, autofocus: true, onChanged: (_) => set(() {})),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
            FilledButton(onPressed: confirm.text.trim().toLowerCase() == host ? () => Navigator.pop(c, true) : null, child: const Text('Start')),
          ],
        ),
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await _call('adminDomainStart', {'kind': _kind, 'name': _name.text, 'confirm_host': host});
      _check = null;
    });
    await _load();
    await _refreshStatus();
  }

  Future<void> _activate(Map p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Activate the new address?'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            _fromTo('${p['from_url']}', '${p['url']}'),
            const SizedBox(height: 12),
            const Text('Old links will open the same page on the new address. E-mails, payment confirmations and PDF links will use the new address from now on.'),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Not yet')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Activate')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async => _call('adminDomainActivate'));
    await _load();
    if (mounted && _error == null) showAppSnack(context, 'The store now lives at ${p['url']}');
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this address change?'),
        content: const Text('The current address stays as it is.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep it')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel change')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async => _call('adminDomainCancel'));
    await _load();
  }

  Widget _fromTo(String from, String to) => Wrap(crossAxisAlignment: WrapCrossAlignment.center, spacing: 8, runSpacing: 6, children: [
    Chip(avatar: const Icon(Icons.link_rounded, size: 16), label: Text(from)),
    const Icon(Icons.arrow_forward_rounded),
    Chip(avatar: Icon(Icons.public_rounded, size: 16, color: AppColors.secondary), label: Text(to, style: const TextStyle(fontWeight: FontWeight.w700))),
  ]);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cfg = ref.watch(siteConfigProvider).value ?? SiteConfig.empty;
    if (_title.text.isEmpty) _title.text = cfg.appName;
    final o = _overview;
    final p = (o?['pending'] as Map?)?.cast<String, dynamic>();
    final inProgress = p != null && (p['status'] == 'verifying' || p['status'] == 'verified');
    Widget card(String title, String sub, List<Widget> children) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: t.titleMedium),
          Text(sub, style: t.bodySmall?.copyWith(color: AppColors.muted)),
          const SizedBox(height: 12),
          ...children,
        ]),
      ),
    );
    return AdminPage(children: [
      if (_busy) const LinearProgressIndicator(),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Material(
            color: AppColors.discount.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(12),
            child: ListTile(leading: Icon(Icons.error_outline_rounded, color: AppColors.discount), title: Text(_error!)),
          ),
        ),
      // ---------------------------------------------------------------- title
      card('Website title', 'The name shown in the browser tab, logo, e-mails and app. Changing it does not change the address.', [
        Wrap(spacing: 12, runSpacing: 12, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(width: 360, child: TextField(controller: _title, decoration: const InputDecoration(labelText: 'Website / app name'))),
          FilledButton.tonalIcon(
            onPressed: _busy
                ? null
                : () async {
                    await _run(() async {
                      final repo = ref.read(cmsRepositoryProvider);
                      await repo.saveSection('branding', {...cfg.branding, 'app_name': _title.text.trim()});
                      await repo.publish(note: 'Website title → ${_title.text.trim()}');
                      if (_matchAddress && !inProgress) {
                        final r = Map<String, dynamic>.from(await _call('adminDomainFromTitle', {'title': _title.text.trim()}) as Map);
                        if (r['pending'] != null) setState(() => _overview = {...?_overview, 'pending': r['pending']});
                      }
                    });
                    if (!context.mounted) return;
                    showAppSnack(context, _error == null ? (_matchAddress && !inProgress ? 'Title updated – the matching web address is being set up and switches automatically once HTTPS works' : 'Title updated everywhere') : _error!, error: _error != null);
                    if (_error == null && _matchAddress) await _refreshStatus();
                  },
            icon: const Icon(Icons.publish_rounded),
            label: Text(_matchAddress && !inProgress ? 'Save title & change address' : 'Save & publish title'),
          ),
        ]),
        const SizedBox(height: 6),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _matchAddress && !inProgress,
          onChanged: inProgress ? null : (v) => setState(() => _matchAddress = v ?? false),
          title: const Text('Also change the website address to match the name'),
          subtitle: Text(inProgress
              ? 'An address change is already in progress below.'
              : 'Example: “Kitab Ghar” → kitabghar.web.app (or the closest free name). The current address keeps working and forwards visitors once the new one works over HTTPS.'),
        ),
      ]),
      const SizedBox(height: 16),
      // ---------------------------------------------------------------- current
      card('Website address', 'Where customers open the store. The address can be changed independently of the title.', [
        if (o == null && !_busy) TextButton(onPressed: _load, child: const Text('Load')),
        if (o != null)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.verified_rounded, color: AppColors.success),
            title: SelectableText('${o['primary_url']}', style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: const Text('Live address · HTTPS'),
            trailing: IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded), onPressed: () => Clipboard.setData(ClipboardData(text: '${o['primary_url']}'))),
          ),
        if (o != null && !inProgress) ...[
          const Divider(),
          Text('Change the address', style: t.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'firebase', label: Text('Free address (.web.app)'), icon: Icon(Icons.cloud_rounded)),
              ButtonSegment(value: 'custom', label: Text('My own domain'), icon: Icon(Icons.dns_rounded)),
            ],
            selected: {_kind},
            onSelectionChanged: (s) => setState(() {
              _kind = s.first;
              _check = null;
            }),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 12, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
            SizedBox(
              width: 360,
              child: TextField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: _kind == 'firebase' ? 'New name' : 'Domain',
                  hintText: _kind == 'firebase' ? 'kitabghar' : 'kitabghar.example.com',
                  suffixText: _kind == 'firebase' ? '.web.app' : null,
                ),
                onChanged: (_) => setState(() => _check = null),
                onSubmitted: (_) => _checkName(),
              ),
            ),
            OutlinedButton.icon(onPressed: _busy || _name.text.trim().isEmpty ? null : _checkName, icon: const Icon(Icons.search_rounded), label: const Text('Check availability')),
          ]),
          if (_kind == 'custom')
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('You need to own this domain. After starting, the DNS records to add at your domain registrar are shown here.', style: t.bodySmall?.copyWith(color: AppColors.muted)),
            ),
          if (_check != null) ...[
            const SizedBox(height: 14),
            Text('Preview', style: t.labelLarge),
            const SizedBox(height: 6),
            _fromTo('${_check!['current_url']}', '${_check!['proposed_url']}'),
            const SizedBox(height: 6),
            Row(children: [
              Icon(_check!['ok'] == true ? Icons.check_circle_rounded : Icons.cancel_rounded, color: _check!['ok'] == true ? AppColors.success : AppColors.discount),
              const SizedBox(width: 6),
              Expanded(child: Text('${_check!['reason']}')),
            ]),
            const SizedBox(height: 10),
            if (_check!['ok'] == true) FilledButton.icon(onPressed: _busy ? null : _start, icon: const Icon(Icons.rocket_launch_rounded), label: const Text('Start address change')),
          ],
        ],
      ]),
      // ---------------------------------------------------------------- pending
      if (inProgress) ...[
        const SizedBox(height: 16),
        card('New address: ${p['url']}', p['auto_activate'] == true ? 'Switches automatically as soon as it is verified and works over HTTPS (checked every few minutes, even if you close this page).' : 'The current address stays active until the new one is verified and works over HTTPS.', [
          _fromTo('${p['from_url']}', '${p['url']}'),
          const SizedBox(height: 12),
          _StatusRow('Domain connected', p['host_state'] == 'HOST_ACTIVE', '${p['host_state'] ?? 'checking…'}'),
          _StatusRow('Ownership verified', p['ownership_state'] == 'OWNERSHIP_ACTIVE', '${p['ownership_state'] ?? 'checking…'}'),
          _StatusRow('HTTPS certificate', p['cert_state'] == 'CERT_ACTIVE', '${p['cert_state'] ?? 'checking…'}'),
          _StatusRow('Store loads over HTTPS', p['https_ok'] == true, '${p['https_detail'] ?? 'checking…'}'),
          if ((p['records'] as List?)?.isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            Text('Add these DNS records at your domain registrar', style: t.titleSmall),
            const SizedBox(height: 6),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: DataTable(
                columns: const [DataColumn(label: Text('Action')), DataColumn(label: Text('Type')), DataColumn(label: Text('Host / name')), DataColumn(label: Text('Value'))],
                rows: [
                  for (final r in (p['records'] as List).cast<Map>())
                    DataRow(cells: [
                      DataCell(Text('${r['action']}', style: TextStyle(color: r['action'] == 'REMOVE' ? AppColors.discount : AppColors.success, fontWeight: FontWeight.w700))),
                      DataCell(Text('${r['type']}')),
                      DataCell(SelectableText('${r['host']}')),
                      DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                        SelectableText('${r['value']}'),
                        IconButton(tooltip: 'Copy', icon: const Icon(Icons.copy_rounded, size: 16), onPressed: () => Clipboard.setData(ClipboardData(text: '${r['value']}'))),
                      ])),
                    ]),
                ],
              ),
            ),
            Text('DNS changes can take from a few minutes up to 24 hours. This page re-checks automatically.', style: t.bodySmall?.copyWith(color: AppColors.muted)),
          ],
          if ((p['issues'] as List?)?.isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            for (final i in (p['issues'] as List)) Text('• $i', style: t.bodySmall?.copyWith(color: AppColors.discount)),
          ],
          const SizedBox(height: 12),
          Wrap(spacing: 10, runSpacing: 8, children: [
            OutlinedButton.icon(onPressed: _busy ? null : _refreshStatus, icon: const Icon(Icons.refresh_rounded), label: Text(p['checked_at'] == null ? 'Check status' : 'Check again')),
            FilledButton.icon(
              onPressed: _busy || p['status'] != 'verified' ? null : () => _activate(p),
              icon: const Icon(Icons.check_rounded),
              label: const Text('Activate new address'),
            ),
            TextButton(onPressed: _busy ? null : _cancel, child: const Text('Cancel change')),
          ]),
        ]),
      ],
      // ---------------------------------------------------------------- history
      if (((o?['history'] as List?) ?? const []).isNotEmpty) ...[
        const SizedBox(height: 16),
        card('Previous addresses', 'Old addresses forward visitors to the same page on the current one.', [
          for (final h in (o!['history'] as List).cast<Map>().reversed)
            ListTile(dense: true, contentPadding: EdgeInsets.zero, leading: const Icon(Icons.history_rounded), title: Text('${h['from']} → ${h['to']}'), subtitle: Text('${h['at']}')),
        ]),
      ],
      const SizedBox(height: 8),
      TextButton.icon(onPressed: () => context.go('/admin/cms'), icon: const Icon(Icons.web_rounded), label: const Text('Open site content (CMS)')),
    ]);
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow(this.label, this.ok, this.detail);
  final String label, detail;
  final bool ok;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(children: [
      Icon(ok ? Icons.check_circle_rounded : Icons.hourglass_top_rounded, size: 20, color: ok ? AppColors.success : const Color(0xFFF59E0B)),
      const SizedBox(width: 8),
      SizedBox(width: 190, child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600))),
      Expanded(child: Text(detail, style: TextStyle(color: AppColors.muted))),
    ]),
  );
}
