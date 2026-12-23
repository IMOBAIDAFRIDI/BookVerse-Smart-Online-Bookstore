import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../library/presentation/reading_scenes.dart';
import '../../world/domain/bookstores.dart';
import '../../world/presentation/real_library.dart';
import '../data/cms_repository.dart';
import 'admin_shell.dart';

final _live = StreamProvider<Map<String, dynamic>>((ref) =>
    ref.watch(firestoreProvider).doc('siteConfig/live').snapshots().map((d) => d.data() ?? <String, dynamic>{}));

/// Admin → Libraries: pick the ONE library readers are taken to, its view, the reading
/// environments readers may choose, the featured environment and environment sounds.
/// Readers never see these options.
class AdminLibrariesScreen extends ConsumerStatefulWidget {
  const AdminLibrariesScreen({super.key});
  @override
  ConsumerState<AdminLibrariesScreen> createState() => _AdminLibrariesState();
}

class _AdminLibrariesState extends ConsumerState<AdminLibrariesScreen> {
  Map<String, dynamic>? _design;
  bool _busy = false;

  static const _universe = [
    ('realtime_station', 'Orbital Station', 'Real-time 3D · galaxy window, planets, people reading', Icons.rocket_launch_rounded, '/universe/station'),
    ('realtime_dome', 'Glass Dome', 'Real-time 3D · sci-fi dome under the stars', Icons.public_rounded, '/universe/dome'),
    ('panorama_station', 'Orbital Station 360°', 'Photo-like 360° views, jump between spots', Icons.panorama_photosphere_rounded, '/universe/station?view=360'),
    ('panorama_dome', 'Glass Dome 360°', 'Photo-like 360° views, jump between spots', Icons.panorama_photosphere_select_rounded, '/universe/dome?view=360'),
  ];

  Future<void> _publish() async {
    setState(() => _busy = true);
    try {
      final repo = ref.read(cmsRepositoryProvider);
      await repo.saveSection('design', _design);
      await repo.publish(note: 'Libraries');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Published – readers now go to the selected library')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(AppException.from(e).message)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final live = ref.watch(_live).value;
    if (live != null && _design == null) _design = Map<String, dynamic>.from(live['design'] as Map? ?? {});
    final d = _design ?? {};
    final t = Theme.of(context).textTheme;
    var mode = (d['library_mode'] as String?) ?? 'realtime_station';
    if (mode == 'classic') mode = 'store:oak_ember';
    final scenes = (d['reading_scenes'] as List?)?.cast<String>() ?? ReadingScene.values.map((e) => e.id).toList();
    final w = MediaQuery.sizeOf(context).width;
    final cardW = math.min(300.0, (w - 80) / 2);

    Widget card({required String value, required String title, required String sub, required Widget preview, required String route}) {
      final selected = mode == value;
      return SizedBox(
        width: cardW,
        child: Card(
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(width: selected ? 3 : 1, color: selected ? Theme.of(context).colorScheme.primary : Colors.black12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(height: 150, child: preview),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text(title, style: t.titleSmall, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  if (selected) const Chip(label: Text('Readers go here'), visualDensity: VisualDensity.compact),
                ]),
                Text(sub, style: t.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
              ]),
            ),
            OverflowBar(alignment: MainAxisAlignment.end, children: [
              TextButton.icon(onPressed: () => context.push(route), icon: const Icon(Icons.visibility_rounded, size: 18), label: const Text('Preview')),
              FilledButton.tonal(onPressed: selected || _busy ? null : () => setState(() => d['library_mode'] = value), child: Text(selected ? 'Selected' : 'Choose')),
            ]),
          ]),
        ),
      );
    }

    return AdminPage(
      actions: [FilledButton.icon(onPressed: _busy || live == null ? null : _publish, icon: const Icon(Icons.publish_rounded), label: const Text('Save & publish'))],
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('What do readers see on the home page?', style: t.titleLarge),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'world', icon: Icon(Icons.public_rounded), label: Text('3D World')),
                  ButtonSegment(value: 'library', icon: Icon(Icons.local_library_rounded), label: Text('Library')),
                ],
                selected: {(d['home_experience'] as String?) ?? 'library'},
                onSelectionChanged: _busy ? null : (v) => setState(() => d['home_experience'] = v.first),
              ),
              const SizedBox(height: 6),
              const Text('Readers only see the one you choose. A "Classic view" button is always available with both.'),
            ]),
          ),
        ),
        const SizedBox(height: 16),
        Text('Which library do readers enter?', style: t.titleLarge),
        Text('The librarian and every "3D Bookstores" button take readers to this one library. Only admins see the others.', style: t.bodyMedium),
        const SizedBox(height: 12),
        Text('Walk-in libraries', style: t.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final b in bookstores)
            card(
              value: 'store:${b.id}',
              title: b.name,
              sub: b.tagline,
              route: '/stores/${b.id}',
              preview: RepaintBoundary(
                child: CustomPaint(
                  painter: RealLibraryPainter(
                    scene: LibraryScene(b),
                    cam: () => (x: b.start.$1 + .5, y: b.start.$2 + .5, yaw: -math.pi / 2, eye: 1.62),
                    stock: const {},
                    highlight: () => null,
                    detail: 1,
                  ),
                ),
              ),
            ),
        ]),
        const SizedBox(height: 16),
        Text('Universe libraries', style: t.titleMedium),
        const SizedBox(height: 8),
        Wrap(spacing: 12, runSpacing: 12, children: [
          for (final u in _universe)
            card(
              value: u.$1,
              title: u.$2,
              sub: u.$3,
              route: u.$5,
              preview: Container(
                decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF0B1030), Color(0xFF2A1450), Color(0xFF05060F)], begin: Alignment.topLeft, end: Alignment.bottomRight)),
                child: Center(child: Icon(u.$4, size: 56, color: const Color(0xFF5EEAD4))),
              ),
            ),
        ]),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Inside the library', style: t.titleLarge),
              const SizedBox(height: 8),
              Text('Who do readers meet in the library?', style: t.titleMedium),
              const SizedBox(height: 6),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'human', icon: Icon(Icons.person_rounded), label: Text('Humans')),
                  ButtonSegment(value: 'robot', icon: Icon(Icons.smart_toy_rounded), label: Text('Robots')),
                ],
                selected: {(d['library_people'] as String?) ?? 'human'},
                onSelectionChanged: _busy ? null : (v) => setState(() => d['library_people'] = v.first),
              ),
              const SizedBox(height: 4),
              Text('Used for the librarian, the reader and the people reading at the tables in the Universe libraries.', style: t.bodySmall),
              const SizedBox(height: 14),
              DropdownButtonFormField<String>(
                initialValue: (d['library_view'] as String?) ?? 'walk',
                decoration: const InputDecoration(labelText: 'Walk-in library camera'),
                items: const [
                  DropdownMenuItem(value: 'walk', child: Text('Real library view (behind the reader)')),
                  DropdownMenuItem(value: 'top', child: Text('Top view (3D overview)')),
                ],
                onChanged: _busy ? null : (v) => setState(() => d['library_view'] = v),
              ),
              const SizedBox(height: 14),
              Text('Reading environments readers can choose', style: t.titleMedium),
              const SizedBox(height: 6),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final sc in ReadingScene.values)
                  SizedBox(
                    width: 150,
                    child: Column(children: [
                      ClipRRect(borderRadius: BorderRadius.circular(10), child: SizedBox(height: 70, child: ReadingSceneView(scene: sc))),
                      FilterChip(
                        label: Text(sc.label, overflow: TextOverflow.ellipsis),
                        selected: scenes.contains(sc.id),
                        onSelected: _busy
                            ? null
                            : (v) => setState(() {
                                  final cur = scenes.toList();
                                  v ? cur.add(sc.id) : cur.remove(sc.id);
                                  if (cur.isNotEmpty) d['reading_scenes'] = cur;
                                }),
                      ),
                    ]),
                  ),
              ]),
              const SizedBox(height: 10),
              DropdownButtonFormField<String>(
                initialValue: d['default_scene'] as String?,
                decoration: const InputDecoration(labelText: 'Featured environment (the librarian suggests it to new readers)'),
                items: [const DropdownMenuItem<String>(value: null, child: Text('None')), for (final sc in ReadingScene.values) DropdownMenuItem(value: sc.id, child: Text(sc.label))],
                onChanged: _busy ? null : (v) => setState(() => d['default_scene'] = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: d['ambient_sounds'] != false,
                onChanged: _busy ? null : (v) => setState(() => d['ambient_sounds'] = v),
                title: const Text('Environment sounds'),
                subtitle: const Text('Rain, birds, waves, fire… play quietly while reading (readers can mute)'),
              ),
            ]),
          ),
        ),
      ],
    );
  }
}
