import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/config/site_config.dart';
import '../../../core/config/texts.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import '../../../core/widgets/book_cover.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/reading_scenes.dart';
import '../../world/domain/bookstores.dart';
import '../domain/librarian_voice.dart';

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
        'pick': bvT('Let me choose a library myself'),
        'none': bvT('No setting – plain reader'),
      },
    ),
  );
  if (!context.mounted || how == null) return;
  ReadingScene? scene = ref.read(readingSceneProvider);
  if (how == 'suggested') scene = suggestion;
  if (how == 'none') scene = null;
  if (how == 'pick') {
    // admin decides which library experience readers get: classic (10 stores) or a Universe library
    final mode = ref.read(configProvider).design['library_mode'] as String? ?? 'classic';
    if (mode != 'classic') {
      final parts = mode.split('_'); // realtime_station, realtime_dome, panorama_station, panorama_dome
      context.push('/universe/${parts.last}${parts.first == 'panorama' ? '?view=360' : ''}');
      return;
    }
    // the reader chooses one of the ten libraries; the librarian walks them in and seats them
    final store = await showDialog<Bookstore>(context: context, builder: (c) => const _StoreStep());
    if (store == null || !context.mounted) return;
    ref.read(readingSceneProvider.notifier).set(ReadingScene.byId(store.scene));
    context.push('/stores/${store.id}?guide=1');
    return;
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

/// Shared voice: the librarian reads each question aloud (unless the reader turned speech off in
/// the 3D world) and can listen for the answer. Audio is processed by the device's own speech
/// service; BookVerse stores no recording.
mixin _Voice<T extends ConsumerStatefulWidget> on ConsumerState<T> {
  static final _tts = FlutterTts();
  static final _stt = SpeechToText();
  bool listening = false;
  String? heard;
  bool get _talk => ref.read(sharedPrefsProvider).getBool('world_talk') ?? true;
  bool get _urdu => ref.read(sharedPrefsProvider).getBool('world_urdu') ?? false;

  void speak(String text) {
    if (!_talk) return;
    _tts.stop().then((_) => _tts.speak(text)).catchError((_) => null);
  }

  Future<void> listen(void Function(String words) onFinal) async {
    try {
      await _tts.stop();
      final ok = await _stt.initialize(onError: (_) => mounted ? setState(() => listening = false) : null);
      if (!ok) {
        if (mounted) setState(() => heard = bvT('Voice is not available on this device'));
        return;
      }
      setState(() {
        listening = true;
        heard = null;
      });
      await _stt.listen(
        listenOptions: SpeechListenOptions(partialResults: true, localeId: _urdu ? 'ur_PK' : 'en_US'),
        onResult: (r) {
          if (!mounted) return;
          setState(() => heard = r.recognizedWords);
          if (r.finalResult) {
            setState(() => listening = false);
            onFinal(r.recognizedWords);
          }
        },
      );
    } catch (_) {
      if (mounted) setState(() => listening = false);
    }
  }

  @override
  void dispose() {
    _stt.stop();
    _tts.stop();
    super.dispose();
  }

  Widget micButton(void Function(String) onFinal) => Semantics(
        button: true,
        label: listening ? bvT('Listening') : bvT('Answer by voice'),
        child: IconButton.filledTonal(
          tooltip: bvT('Answer by voice'),
          onPressed: listening ? () => _stt.stop() : () => listen(onFinal),
          icon: Icon(listening ? Icons.hearing_rounded : Icons.mic_rounded),
        ),
      );

  Widget heardLine(BuildContext context) => heard == null
      ? const SizedBox.shrink()
      : Padding(padding: const EdgeInsets.only(top: 6), child: Text('"$heard"', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontStyle: FontStyle.italic)));
}

class _Step extends ConsumerStatefulWidget {
  const _Step({required this.title, this.subtitle, required this.options});
  final String title;
  final String? subtitle;
  final Map<String, String> options;
  @override
  ConsumerState<_Step> createState() => _StepState();
}

class _StepState extends ConsumerState<_Step> with _Voice<_Step> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak('${widget.title} ${widget.subtitle ?? ''}'));
  }

  void _onWords(String w) {
    final k = matchSpokenOption(w, widget.options.keys);
    if (k != null) {
      Navigator.pop(context, k);
    } else {
      setState(() => heard = '$w – ${bvT('sorry, please tap an option or try again')}');
      speak(bvT('Sorry, I did not catch that. Please try again.'));
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.smart_toy_rounded, size: 36),
    title: Text(widget.title),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (widget.subtitle != null) Padding(padding: const EdgeInsets.only(bottom: 12), child: Text(widget.subtitle!)),
      for (final (i, e) in widget.options.entries.indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: i == 0 ? FilledButton(onPressed: () => Navigator.pop(context, e.key), child: Text(e.value)) : OutlinedButton(onPressed: () => Navigator.pop(context, e.key), child: Text(e.value)),
        ),
      heardLine(context),
    ]),
    actions: [micButton(_onWords), TextButton(onPressed: () => Navigator.pop(context), child: Text(bvT('Skip')))],
  );
}

class _BookStep extends ConsumerStatefulWidget {
  const _BookStep();
  @override
  ConsumerState<_BookStep> createState() => _BookStepState();
}

class _BookStepState extends ConsumerState<_BookStep> with _Voice<_BookStep> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak(bvT('Excellent choice! What would you like to read today?')));
  }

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
          Row(children: [
            Expanded(child: TextField(decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: bvT('Search the catalogue…')), onSubmitted: (v) => setState(() => _q = v.trim()))),
            const SizedBox(width: 8),
            micButton((w) {
              if (wantsContinue(w) && last != null) {
                Navigator.pop(context, last.book);
                return;
              }
              final q = spokenQuery(w);
              if (q.isNotEmpty) {
                setState(() => _q = q);
                speak('${bvT('Here are books about')} $q');
              }
            }),
          ]),
          heardLine(context),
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

/// "Which library would you like to read in?" – the ten 3D libraries, by tap or by voice.
class _StoreStep extends ConsumerStatefulWidget {
  const _StoreStep();
  @override
  ConsumerState<_StoreStep> createState() => _StoreStepState();
}

class _StoreStepState extends ConsumerState<_StoreStep> with _Voice<_StoreStep> {
  static const _icons = <String, IconData>{
    'oak_ember': Icons.fireplace_rounded, 'orbital': Icons.rocket_launch_rounded, 'coral_dome': Icons.beach_access_rounded,
    'treetop': Icons.park_rounded, 'frost': Icons.ac_unit_rounded, 'oasis': Icons.wb_sunny_rounded, 'clockwork': Icons.settings_rounded,
    'sakura': Icons.local_florist_rounded, 'neon': Icons.water_drop_rounded, 'royal': Icons.castle_rounded,
  };
  /// spoken words that pick a library (English + Roman Urdu)
  static const _words = <String, List<String>>{
    'oak_ember': ['oak', 'fire', 'fireplace', 'cozy', 'aag', 'wood'],
    'orbital': ['space', 'orbital', 'stars', 'station', 'khala'],
    'coral_dome': ['beach', 'sea', 'ocean', 'coral', 'underwater', 'samandar', 'pani'],
    'treetop': ['forest', 'tree', 'jungle', 'treehouse', 'darakht'],
    'frost': ['ice', 'snow', 'frost', 'winter', 'baraf', 'cold'],
    'oasis': ['desert', 'oasis', 'sand', 'bazaar', 'sehra'],
    'clockwork': ['clock', 'steampunk', 'gear', 'clockwork', 'ghari'],
    'sakura': ['sakura', 'japanese', 'garden', 'blossom', 'zen', 'japan'],
    'neon': ['neon', 'rain', 'rainy', 'city', 'cyberpunk', 'barish'],
    'royal': ['royal', 'castle', 'palace', 'king', 'shahi', 'mahal'],
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak(bvT('Which library would you like to read in? Beach, space, forest, rainy city, snow and more.')));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        icon: const Icon(Icons.smart_toy_rounded, size: 36),
        title: Text(bvT('Which library would you like to read in?')),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final b in bookstores)
                  SizedBox(
                    width: 260,
                    child: Card(
                      margin: EdgeInsets.zero,
                      child: ListTile(
                        leading: CircleAvatar(backgroundColor: b.accent.withValues(alpha: .25), child: Icon(_icons[b.id], color: b.accent)),
                        title: Text(b.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(b.tagline, maxLines: 2, overflow: TextOverflow.ellipsis),
                        onTap: () => Navigator.pop(context, b),
                      ),
                    ),
                  ),
              ]),
              heardLine(context),
            ]),
          ),
        ),
        actions: [
          micButton((w) {
            final id = matchSpokenOption(w, _words.keys, keywords: _words);
            if (id != null) {
              Navigator.pop(context, bookstoreById(id));
            } else {
              speak(bvT('Sorry, which library? For example beach, space or rainy city.'));
            }
          }),
          TextButton(onPressed: () => Navigator.pop(context), child: Text(bvT('Skip'))),
        ],
      );
}

/// After the reader is seated in a library: explains that free-to-read books cost nothing here,
/// asks for a category, then a book. Returns the chosen book.
Future<Book?> askLibraryBook(BuildContext context, {required String storeName}) =>
    showDialog<Book>(context: context, builder: (c) => _LibraryBookStep(storeName: storeName));

class _LibraryBookStep extends ConsumerStatefulWidget {
  const _LibraryBookStep({required this.storeName});
  final String storeName;
  @override
  ConsumerState<_LibraryBookStep> createState() => _LibraryBookStepState();
}

class _LibraryBookStepState extends ConsumerState<_LibraryBookStep> with _Voice<_LibraryBookStep> {
  String? _cat;
  /// null = still choosing; true = free books only; false = all books (sample / buy).
  bool? _freeOnly;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak(
        '${bvT('Welcome to')} ${widget.storeName}. ${bvT('Please have a seat. Inside the library you can read free books at no cost. Would you like to read for free, or see all books?')}'));
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(allBooksProvider).value ?? const <Book>[];
    final owned = {for (final e in ref.watch(libraryProvider).value ?? const []) e.book.id};
    final cats = <String, int>{};
    for (final b in all) {
      if (_freeOnly == true && !b.freeRead && !owned.contains(b.id)) continue;
      for (final c in b.categories.take(1)) {
        cats[c] = (cats[c] ?? 0) + (b.freeRead ? 1 : 0);
      }
    }
    final sortedCats = cats.keys.toList()..sort((a, b) => cats[b]!.compareTo(cats[a]!) != 0 ? cats[b]!.compareTo(cats[a]!) : a.compareTo(b));
    final books = _cat == null
        ? const <Book>[]
        : (all.where((b) => b.categories.contains(_cat) && (_freeOnly != true || b.freeRead || owned.contains(b.id))).toList()
          ..sort((a, b) => ((b.freeRead || owned.contains(b.id)) ? 1 : 0) - ((a.freeRead || owned.contains(a.id)) ? 1 : 0)));
    final t = Theme.of(context).textTheme;
    return AlertDialog(
      icon: const Icon(Icons.smart_toy_rounded, size: 36),
      title: Text(_freeOnly == null
          ? bvT('Inside the library you can read for free')
          : _cat == null
              ? bvT('Which category would you like to read?')
              : '${bvT('Which book would you like to read?')} · $_cat'),
      content: SizedBox(
        width: 560,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(10)),
            child: Text(bvT('Reading in the library is free for every book marked "Free to read" – no payment, no sign-up needed. Other books show their sample and buying options.')),
          ),
          const SizedBox(height: 10),
          if (_freeOnly == null) ...[
            FilledButton.icon(
              onPressed: () {
                setState(() => _freeOnly = true);
                speak(bvT('Great! Which category would you like to read?'));
              },
              icon: const Icon(Icons.menu_book_rounded),
              label: Text(bvT('Read for free in this library')),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                setState(() => _freeOnly = false);
                speak(bvT('Which category would you like to see?'));
              },
              icon: const Icon(Icons.shopping_bag_rounded),
              label: Text(bvT('See all books (sample and buy)')),
            ),
          ] else if (_cat == null)
            Flexible(
              child: SingleChildScrollView(
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final c in sortedCats)
                    ActionChip(
                      avatar: cats[c]! > 0 ? const Icon(Icons.lock_open_rounded, size: 16) : null,
                      label: Text(cats[c]! > 0 ? '$c · ${cats[c]} ${bvT('free')}' : c),
                      onPressed: () {
                        setState(() => _cat = c);
                        speak('$c. ${bvT('Which book would you like to read?')}');
                      },
                    ),
                ]),
              ),
            )
          else
            SizedBox(
              height: 320,
              child: books.isEmpty
                  ? Center(child: Text(bvT('No books in this category yet.')))
                  : ListView(children: [
                      for (final b in books.take(30))
                        ListTile(
                          leading: SizedBox(width: 36, child: BookCover(url: b.coverUrl, title: b.title, radius: 4)),
                          title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: owned.contains(b.id)
                              ? Chip(label: Text(bvT('Yours')))
                              : b.freeRead
                                  ? Chip(label: Text(bvT('Free to read')), backgroundColor: Colors.green.withValues(alpha: .18))
                                  : Text(bvT('Sample / buy'), style: t.bodySmall),
                          onTap: () => Navigator.pop(context, b),
                        ),
                    ]),
            ),
          heardLine(context),
        ]),
      ),
      actions: [
        if (_cat != null) TextButton(onPressed: () => setState(() => _cat = null), child: Text(bvT('Other category'))),
        micButton((w) {
          final h = w.toLowerCase();
          if (_freeOnly == null) {
            final m = matchSpokenOption(w, const ['free', 'all'], keywords: const {
              'free': ['free', 'muft', 'read', 'parhna', 'yes', 'haan'],
              'all': ['all', 'buy', 'sab', 'saari', 'kharid', 'purchase'],
            });
            if (m != null) setState(() => _freeOnly = m == 'free');
            speak(m == null ? bvT('Free reading, or all books?') : bvT('Which category would you like to read?'));
          } else if (_cat == null) {
            final c = sortedCats.where((c) => h.contains(c.toLowerCase())).firstOrNull ?? sortedCats.where((c) => c.toLowerCase().split(' ').any((p) => p.length > 3 && h.contains(p))).firstOrNull;
            if (c != null) {
              setState(() => _cat = c);
              speak('$c. ${bvT('Which book would you like to read?')}');
            } else {
              speak(bvT('Sorry, which category?'));
            }
          } else {
            final q = spokenQuery(w);
            final b = books.where((b) => q.isNotEmpty && b.title.toLowerCase().contains(q)).firstOrNull;
            if (b != null) Navigator.pop(context, b);
          }
        }),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(bvT('Not now'))),
      ],
    );
  }
}
