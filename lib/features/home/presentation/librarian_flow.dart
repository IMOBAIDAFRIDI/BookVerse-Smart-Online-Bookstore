import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/texts.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import '../../../core/widgets/book_cover.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/reading_scenes.dart';

/// The robot librarian's reading journey: welcome → reading setting → book → read.
/// Every step can be skipped; purchase goes straight to shopping; nothing needs camera,
/// microphone, points or a purchase. The setting suggestion is camera-free: it uses only the
/// reader's own recent choices on this device (the validated baseline – see ml/README.md).
Future<void> showLibrarian(BuildContext context, WidgetRef ref, {bool firstVisit = false}) async {
  final prefs = ref.read(sharedPrefsProvider);
  if (firstVisit) {
    if (prefs.getBool('librarian_seen') == true) return;
    prefs.setBool('librarian_seen', true);
  }
  final go = await showDialog<String>(
    context: context,
    builder: (c) => _Step(
      title: bvT('Welcome to BookVerse! Would you like to read a book today?'),
      options: {
        'read': bvT('Yes, I want to read'),
        'buy': bvT('I want to purchase a book'),
        'explore': bvT('I want to explore the world'),
      },
    ),
  );
  if (!context.mounted || go == null || go == 'explore') return;
  if (go == 'buy') {
    context.go('/search');
    return;
  }
  // 2. reading setting
  final history = prefs.getStringList('scene_history') ?? const [];
  final suggestion = _suggest(history);
  final how = await showDialog<String>(
    context: context,
    builder: (c) => _Step(
      title: bvT('Wonderful! What kind of environment would you like to read in?'),
      subtitle: suggestion == null ? null : '${bvT('Based on your recent choices you might enjoy')} ${suggestion.label} – ${suggestion.caption}',
      options: {
        if (suggestion != null) 'suggested': '${bvT('Yes, take me to')} ${suggestion.label}',
        'pick': bvT('Let me choose manually'),
        'none': bvT('No setting – plain reader'),
      },
    ),
  );
  if (!context.mounted || how == null) return;
  ReadingScene? scene = ref.read(readingSceneProvider);
  if (how == 'suggested') scene = suggestion;
  if (how == 'none') scene = null;
  if (how == 'pick') {
    final r = await pickReadingScene(context, current: scene);
    if (r == null || !context.mounted) return;
    scene = r.scene;
  }
  ref.read(readingSceneProvider.notifier).set(scene);
  if (scene != null) prefs.setStringList('scene_history', [...history, scene.id].reversed.take(20).toList().reversed.toList());
  // 3. book
  if (!context.mounted) return;
  final book = await showDialog<Book>(context: context, builder: (c) => const _BookStep());
  if (book == null || !context.mounted) return;
  // 4. open with the right access: owned copy → reader, free rights → free reader, else buying options
  final owned = (ref.read(libraryProvider).value ?? const []).any((e) => e.book.id == book.id);
  if (owned) {
    context.push('/reader/${book.id}');
  } else if (book.freeRead) {
    context.push('/read-free/${book.id}');
  } else {
    context.push('/book/${book.id}');
  }
}

/// Camera-free baseline: the reader's most frequent recent setting (latest choice breaks ties).
ReadingScene? _suggest(List<String> history) {
  if (history.isEmpty) return null;
  final counts = <String, int>{};
  for (final h in history) {
    counts[h] = (counts[h] ?? 0) + 1;
  }
  final best = counts.entries.reduce((a, b) => a.value > b.value || (a.value == b.value && history.lastIndexOf(a.key) > history.lastIndexOf(b.key)) ? a : b);
  return ReadingScene.byId(best.key);
}

class _Step extends StatelessWidget {
  const _Step({required this.title, this.subtitle, required this.options});
  final String title;
  final String? subtitle;
  final Map<String, String> options;
  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.smart_toy_rounded, size: 36),
    title: Text(title),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (subtitle != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(subtitle!)),
      for (final (i, e) in options.entries.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: i == 0 ? FilledButton(onPressed: () => Navigator.pop(context, e.key), child: Text(e.value)) : OutlinedButton(onPressed: () => Navigator.pop(context, e.key), child: Text(e.value)),
        ),
    ]),
    actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(bvT('Skip')))],
  );
}

class _BookStep extends ConsumerStatefulWidget {
  const _BookStep();
  @override
  ConsumerState<_BookStep> createState() => _BookStepState();
}

class _BookStepState extends ConsumerState<_BookStep> {
  String _q = '';
  static const _topics = ['Programming', 'Horror', 'Mystery', 'History', 'Science', 'Business', 'Romance'];

  @override
  Widget build(BuildContext context) {
    final lib = ref.watch(libraryProvider).value ?? const [];
    final last = lib.where((e) => e.percent > 0 && e.percent < 100).firstOrNull;
    final results = _q.isEmpty ? null : ref.watch(searchResultsProvider(SearchFilters(query: _q)));
    return AlertDialog(
      icon: const Icon(Icons.smart_toy_rounded, size: 36),
      title: Text(bvT('Excellent choice! What would you like to read today?')),
      content: SizedBox(
        width: 520,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (last != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.play_circle_rounded),
                title: Text('${bvT('Continue my last book')}: ${last.book.title}'),
                subtitle: Text('${last.percent.round()}% ${bvT('read')}'),
                onTap: () => Navigator.pop(context, last.book),
              ),
            ),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final t in _topics) ChoiceChip(label: Text(bvT(t)), selected: _q == t, onSelected: (_) => setState(() => _q = t)),
          ]),
          const SizedBox(height: 8),
          TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: bvT('Search the catalogue…')), onSubmitted: (v) => setState(() => _q = v.trim())),
          const SizedBox(height: 8),
          if (results != null)
            SizedBox(
              height: 260,
              child: results.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Center(child: Text(bvT('Could not search right now.'))),
                data: (list) => list.isEmpty
                    ? Center(child: Text(bvT('No books found – try another topic.')))
                    : ListView(children: [
                        for (final b in list.take(12))
                          ListTile(
                            leading: SizedBox(width: 36, child: BookCover(url: b.coverUrl, title: b.title, radius: 4)),
                            title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                            subtitle: Text(b.freeRead ? '${b.authorLine} · ${bvT('free to read')}' : b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis),
                            trailing: Text(bvT('Choose'), style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                            onTap: () => Navigator.pop(context, b),
                          ),
                      ]),
              ),
            ),
        ]),
      ),
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(bvT('Skip')))],
    );
  }
}
