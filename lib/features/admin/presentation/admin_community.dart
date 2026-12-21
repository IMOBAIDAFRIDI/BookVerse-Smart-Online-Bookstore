import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../data/cms_repository.dart';
import '../../library/presentation/reading_scenes.dart';
import '../../world/domain/bookstores.dart';
import 'admin_shell.dart';

final _liveRaw = StreamProvider<Map<String, dynamic>>((ref) =>
    ref.watch(firestoreProvider).doc('siteConfig/live').snapshots().map((d) => d.data() ?? <String, dynamic>{}));
final _openReports = StreamProvider<List<Map<String, dynamic>>>((ref) => ref.watch(firestoreProvider).collection('socialReports')
    .where('status', isEqualTo: 'open').limit(100).snapshots().map((s) => s.docs.map(docData).toList()));
final _allClubs = StreamProvider<List<Map<String, dynamic>>>((ref) => ref.watch(firestoreProvider).collection('clubs')
    .orderBy('created_at', descending: true).limit(100).snapshots().map((s) => s.docs.map(docData).toList()));
final _faceModel = FutureProvider<Map<String, dynamic>>((ref) async =>
    jsonDecode(await rootBundle.loadString('assets/ml/face_mood_model.json')) as Map<String, dynamic>);

/// Admin → Community & reading features: social switches, moderation queue, camera-mood switch
/// and the honest status of the on-device ML model.
class AdminCommunityScreen extends ConsumerStatefulWidget {
  const AdminCommunityScreen({super.key});
  @override
  ConsumerState<AdminCommunityScreen> createState() => _AdminCommunityState();
}

class _AdminCommunityState extends ConsumerState<AdminCommunityScreen> {
  Map<String, dynamic>? _social, _design;
  bool _busy = false;

  Future<void> _act(Future<void> Function() f, String done) async {
    setState(() => _busy = true);
    try {
      await f();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _publish() => _act(() async {
        final repo = ref.read(cmsRepositoryProvider);
        await repo.saveSection('social', _social);
        await repo.saveSection('design', _design);
        await repo.publish(note: 'Community & reading features');
      }, 'Published live');

  Future<void> _moderate(Map<String, dynamic> data, String done) =>
      _act(() async => callFn(ref.read(functionsProvider), 'adminSocialModerate', data), done);

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(_liveRaw).value;
    if (live != null && _social == null) {
      _social = Map<String, dynamic>.from(live['social'] as Map? ?? {});
      _design = Map<String, dynamic>.from(live['design'] as Map? ?? {});
    }
    final s = _social ?? {}, d = _design ?? {};
    final t = Theme.of(context).textTheme;
    Widget sw(String title, String sub, bool v, void Function(bool) on) =>
        SwitchListTile(contentPadding: EdgeInsets.zero, value: v, onChanged: _busy ? null : (x) => setState(() => on(x)), title: Text(title), subtitle: Text(sub));
    final reports = ref.watch(_openReports).value ?? const [];
    final clubs = ref.watch(_allClubs).value ?? const [];
    final face = ref.watch(_faceModel).value;
    return AdminPage(
      actions: [FilledButton.icon(onPressed: _busy || live == null ? null : _publish, icon: const Icon(Icons.publish_rounded), label: const Text('Save & publish'))],
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Community', style: t.titleLarge),
              sw('Social features', 'Reader profiles, avatars, friends', s['enabled'] != false, (x) => s['enabled'] = x),
              sw('Chat between friends', 'Only accepted friends can message; blocking and reporting always available', s['chat'] != false, (x) => s['chat'] = x),
              sw('Book clubs', 'Join and post in clubs', s['clubs'] != false, (x) => s['clubs'] = x),
              sw('Readers can create clubs', 'Max 3 new clubs per reader per day', s['club_creation'] != false, (x) => s['club_creation'] = x),
              const Divider(),
              Text('Reading & store', style: t.titleLarge),
              sw('Buy controls on the flipped book card', 'Format choice, Add to cart, Buy now', d['card_purchase_controls'] != false, (x) => d['card_purchase_controls'] = x),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: () {
                  final v = (d['library_mode'] as String?) ?? 'store:oak_ember';
                  return v == 'classic' ? 'store:oak_ember' : v;
                }(),
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Library readers are taken to (only admins see the other options)'),
                items: [
                  for (final b in bookstores) DropdownMenuItem(value: 'store:${b.id}', child: Text('Walk-in library – ${b.name}')),
                  const DropdownMenuItem(value: 'realtime_station', child: Text('Universe real-time 3D – Orbital Station')),
                  const DropdownMenuItem(value: 'realtime_dome', child: Text('Universe real-time 3D – Glass Dome (sci-fi dome)')),
                  const DropdownMenuItem(value: 'panorama_station', child: Text('Universe 360° photo – Orbital Station')),
                  const DropdownMenuItem(value: 'panorama_dome', child: Text('Universe 360° photo – Glass Dome')),
                ],
                onChanged: _busy ? null : (v) => setState(() => d['library_mode'] = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: (d['library_view'] as String?) ?? 'walk',
                decoration: const InputDecoration(labelText: 'Walk-in library view'),
                items: const [
                  DropdownMenuItem(value: 'walk', child: Text('First-person (real library)')),
                  DropdownMenuItem(value: 'top', child: Text('Top view (3D overview)')),
                ],
                onChanged: _busy ? null : (v) => setState(() => d['library_view'] = v),
              ),
              const SizedBox(height: 12),
              Text('Reading environments readers can choose', style: t.titleMedium),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final sc in ReadingScene.values)
                  FilterChip(
                    label: Text(sc.label),
                    selected: ((d['reading_scenes'] as List?)?.cast<String>() ?? ReadingScene.values.map((e) => e.id).toList()).contains(sc.id),
                    onSelected: _busy
                        ? null
                        : (v) => setState(() {
                              final cur = ((d['reading_scenes'] as List?)?.cast<String>() ?? ReadingScene.values.map((e) => e.id).toList()).toList();
                              v ? cur.add(sc.id) : cur.remove(sc.id);
                              if (cur.isNotEmpty) d['reading_scenes'] = cur;
                            }),
                  ),
              ]),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: d['default_scene'] as String?,
                decoration: const InputDecoration(labelText: 'Featured environment (librarian suggests it to new readers)'),
                items: [const DropdownMenuItem<String>(value: null, child: Text('None')), for (final sc in ReadingScene.values) DropdownMenuItem(value: sc.id, child: Text(sc.label))],
                onChanged: _busy ? null : (v) => setState(() => d['default_scene'] = v),
              ),
              sw('Environment sounds', 'Rain, birds, waves, fire… play quietly while reading (readers can mute)', d['ambient_sounds'] != false, (x) => d['ambient_sounds'] = x),
              sw('Camera mood suggestion (experimental, opt-in)',
                  'Readers can let the camera suggest a reading setting. Runs only on their device; nothing is uploaded or stored.',
                  d['camera_mood'] == true, (x) => d['camera_mood'] = x),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        if (face != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('On-device mood model', style: t.titleLarge),
                Text('Dataset: ${face['dataset']} · test macro-F1 ${face['test_macro_f1']} · '
                    '${face['accepted'] == true ? 'passed' : 'did NOT pass'} the accuracy gate.'),
                const Text('Trained on synthetic faces only. Strong for "happy", weak for "tired" and "focused" – it only suggests; readers confirm.'),
              ]),
            ),
          ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Reports (${reports.length} open)', style: t.titleLarge),
              if (reports.isEmpty) const Text('Nothing to review.'),
              for (final r in reports)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(switch (r['kind']) { 'club' => Icons.groups_rounded, 'post' => Icons.forum_rounded, _ => Icons.person_rounded }),
                  title: Text('${r['kind']} · ${r['target']}'),
                  subtitle: Text('${r['reason'] ?? ''} · ${r['created_at'] ?? ''}'),
                  trailing: Wrap(spacing: 4, children: [
                    if (r['kind'] == 'club' || r['kind'] == 'post')
                      TextButton(
                        onPressed: _busy ? null : () => _moderate({'action': 'hide', 'path': r['kind'] == 'club' ? 'clubs/${r['target']}' : r['target'], 'report_id': r['id']}, 'Hidden'),
                        child: const Text('Hide'),
                      ),
                    TextButton(onPressed: _busy ? null : () => _moderate({'report_id': r['id']}, 'Resolved'), child: const Text('Dismiss')),
                  ]),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Book clubs (${clubs.length})', style: t.titleLarge),
              for (final c in clubs)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('${c['name']}${c['hidden'] == true ? '  (hidden)' : ''}'),
                  subtitle: Text('${c['members_count'] ?? 1} members · ${c['is_public'] == true ? 'public' : 'private'}'),
                  trailing: Wrap(spacing: 4, children: [
                    TextButton(
                      onPressed: _busy ? null : () => _moderate({'action': c['hidden'] == true ? 'unhide' : 'hide', 'path': 'clubs/${c['id']}'}, 'Updated'),
                      child: Text(c['hidden'] == true ? 'Unhide' : 'Hide'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Delete club?'),
                                  content: Text('"${c['name']}" and all its posts will be deleted permanently.'),
                                  actions: [TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')), FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete'))],
                                ),
                              );
                              if (ok == true) await _moderate({'action': 'delete', 'path': 'clubs/${c['id']}'}, 'Deleted');
                            },
                      child: const Text('Delete'),
                    ),
                  ]),
                ),
            ]),
          ),
        ),
      ],
    );
  }
}
