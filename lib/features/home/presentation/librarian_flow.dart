import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/config/site_config.dart';
import '../../../core/config/texts.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/key_nav.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/camera_mood.dart';
import '../../library/presentation/reading_companion.dart';
import '../../library/presentation/reading_scenes.dart';
import '../../auth/data/auth_repository.dart' show isAdminProvider;
import '../../world/domain/bookstores.dart';
import '../../world/presentation/library_counter.dart';
import '../../world/presentation/library_target.dart';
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
  // 2. reading environment – only the ones the admin enabled; camera / voice / history suggestions
  final history = prefs.getStringList('scene_history') ?? const [];
  final pick = await showDialog<({ReadingScene? scene, bool library})>(context: context, builder: (c) => _SceneStep(history: history));
  if (!context.mounted || pick == null) return;
  if (pick.library) {
    context.push(ref.read(isAdminProvider) ? '/stores' : libraryRoute(ref, guided: true));
    return;
  }
  final scene = pick.scene;
  ref.read(readingSceneProvider.notifier).set(scene);
  // self-learning: remember choices on this device so the librarian suggests favourites first
  if (scene != null) prefs.setStringList('scene_history', [...history, scene.id].reversed.take(20).toList().reversed.toList());
  // 3. book
  if (!context.mounted) return;
  final book = await showDialog<Book>(context: context, builder: (c) => const _BookStep());
  if (book == null || !context.mounted) return;
  // 4. open with the right access: owned copy → reader, free rights → free reader, else buying options
  final owned = (ref.read(libraryProvider).value ?? const []).any((e) => e.book.id == book.id);
  if (owned || book.freeRead) await cinematicEnter(context, scene, book.title);
  if (!context.mounted) return;
  if (owned) {
    context.push('/reader/${book.id}?lib=1');
  } else if (book.freeRead) {
    context.push('/read-free/${book.id}');
  } else {
    context.push('/book/${book.id}');
  }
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
  const _Step({required this.title, required this.options, this.alignment});
  final Alignment? alignment;
  final String title;
  final Map<String, String> options;
  @override
  ConsumerState<_Step> createState() => _StepState();
}

class _StepState extends ConsumerState<_Step> with _Voice<_Step> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak(widget.title));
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
    alignment: widget.alignment,
      constraints: _besideLibrarian(context, widget.alignment),
    icon: const Center(child: LibrarianFace()),
    title: Text(widget.title),
    content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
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
  List<Book>? _recs;
  bool _recLoading = false;
  Future<void> _rec() async {
    setState(() {
      _recLoading = true;
      _q = '';
    });
    try {
      final r = await recommendForMe(ref);
      if (mounted) setState(() => _recs = r);
      speak(r.isEmpty ? bvT('I could not find a recommendation right now.') : '${bvT('I recommend')} ${r.first.title}');
    } catch (_) {
      if (mounted) setState(() => _recs = const []);
    } finally {
      if (mounted) setState(() => _recLoading = false);
    }
  }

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
      icon: const Center(child: LibrarianFace()),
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
            for (final t in _topics) ChoiceChip(label: Text(bvT(t)), selected: _q == t, onSelected: (_) => setState(() {
                  _q = t;
                  _recs = null;
                })),
            ActionChip(avatar: const Icon(Icons.auto_awesome_rounded, size: 18), label: Text(bvT('Recommend something for me')), onPressed: _recLoading ? null : _rec),
          ]),
          if (_recLoading) const Padding(padding: EdgeInsets.all(8), child: LinearProgressIndicator()),
          if (_recs != null)
            SizedBox(
              height: 220,
              child: _recs!.isEmpty
                  ? Center(child: Text(bvT('No recommendation right now – try a topic.')))
                  : ListView(children: [
                      for (final b in _recs!)
                        ListTile(
                          leading: SizedBox(width: 36, child: BookCover(url: b.coverUrl, title: b.title, radius: 4)),
                          title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(b.freeRead ? '${b.authorLine} · ${bvT('free to read')}' : b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis),
                          onTap: () => Navigator.pop(context, b),
                        ),
                    ]),
            ),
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
        icon: const Center(child: LibrarianFace()),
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

/// In a library the dialogs stay narrow, so the librarian beside the table remains in view.
BoxConstraints? _besideLibrarian(BuildContext context, Alignment? a) {
  if (a == null) return null;
  final w = MediaQuery.sizeOf(context).width;
  return BoxConstraints(minWidth: 280, maxWidth: w >= 900 ? (w * .42).clamp(400, 560) : 560);
}

/// What the reader decided with the librarian at their table.
typedef LibraryVisit = ({Book book, ReadingScene? scene, bool buy});

/// The librarian's service at the reader's table (they have just sat down in a library):
///   1. welcome – read / buy / explore on my own
///   2. reading environment (animated previews; [onScene] lets the library change around them)
///   3. category and book – incl. "Continue my last book" and "Recommend something for me"
/// Steps 4 (the librarian fetches the book, cinematic entry) and 5 (the reading menu) follow in
/// [openLibraryBook]. Returns null when the reader wants to be left alone.
/// [dialogSide] keeps the dialogs clear of the librarian standing beside the table.
Future<LibraryVisit?> runLibraryService(
  BuildContext context,
  WidgetRef ref, {
  required String storeName,
  void Function(ReadingScene scene)? onScene,
  void Function(String line)? onSay,
  Alignment dialogSide = Alignment.centerRight,
  /// The reader already knows what they want (they asked for another book / environment).
  bool askWelcome = true,
  bool askScene = true,
}) async {
  final wide = MediaQuery.sizeOf(context).width >= 900;
  final at = wide ? dialogSide : Alignment.bottomCenter;
  Future<T?> ask<T>(Widget w) => showDialog<T>(context: context, barrierDismissible: false, routeSettings: KeyNav.escSkips, barrierColor: Colors.black26, builder: (_) => w);

  // 1. welcome
  final go = !askWelcome ? 'read' : await ask<String>(_Step(
    alignment: at,
    title: '${bvT('Welcome to')} $storeName! ${bvT('Would you like to read a book today?')}',
    options: {
      'read': bvT('Yes, I want to read'),
      'buy': bvT('I want to purchase a book'),
      'explore': bvT('I want to look around on my own'),
    },
  ));
  if (!context.mounted || go == null || go == 'explore') return null;
  final buy = go == 'buy';

  // 2. environment (not needed when the reader only wants to shop)
  ReadingScene? scene;
  if (!buy && askScene) {
    onSay?.call(bvT('What kind of environment would you like?'));
    final prefs = ref.read(sharedPrefsProvider);
    final history = prefs.getStringList('scene_history') ?? const <String>[];
    final pick = await ask<({ReadingScene? scene, bool library})>(_SceneStep(history: history, inLibrary: true, alignment: at));
    if (!context.mounted || pick == null) return null;
    scene = pick.scene;
    if (scene != null) {
      prefs.setStringList('scene_history', [...history, scene.id].reversed.take(20).toList().reversed.toList());
      ref.read(readingSceneProvider.notifier).set(scene);
      onScene?.call(scene);
      onSay?.call('${scene.label}. ${bvT('Excellent choice!')}');
      // a moment to watch the library change around you
      await Future<void>.delayed(const Duration(milliseconds: 2400));
      if (!context.mounted) return null;
    }
  }

  // 3. book
  onSay?.call(bvT('What would you like to read today?'));
  final book = await ask<Book>(_LibraryBookStep(storeName: storeName, buying: buy, alignment: at));
  if (book == null || !context.mounted) return null;
  return (book: book, scene: scene, buy: buy);
}

/// Steps 4 and 5, once the book lies on the table: cinematic entry, then the reader opens with
/// the librarian's reading menu. A paid book the reader does not own is never opened in full:
/// they get its free sample or the counter.
Future<bool> openLibraryBook(BuildContext context, WidgetRef ref, LibraryVisit v, {required String storeName, Alignment dialogSide = Alignment.centerRight}) async {
  final b = v.book;
  Future<bool> counter() async {
    ref.read(libraryBasketProvider.notifier).pick(b);
    await showLibrarianCounter(context, ref, storeName: storeName);
    return false;
  }

  final owns = ref.read(ownsPdfProvider(b.id));
  if (v.buy && !owns) return counter();
  var route = owns ? '/reader/${b.id}?lib=1' : b.freeRead ? '/read-free/${b.id}?lib=1' : null;
  if (route == null) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final choice = await showDialog<String>(
      context: context,
      barrierColor: Colors.black26,
      builder: (_) => _Step(
        alignment: wide ? dialogSide : Alignment.bottomCenter,
        title: '"${b.title}" ${bvT('is on your table')}',
        options: {
          if (b.hasSample) 'sample': bvT('Read the free sample here'),
          'buy': bvT('Buy it (PDF or hard copy)'),
          'details': bvT('See the book details'),
        },
      ),
    );
    if (!context.mounted || choice == null) return false;
    if (choice == 'buy') return counter();
    if (choice == 'details') {
      await context.push('/book/${b.id}');
      return true;
    }
    route = '/sample/${b.id}?lib=1';
  }
  await cinematicEnter(context, v.scene, b.title);
  if (!context.mounted) return false;
  await context.push(route); // completes when the reader closes the book
  return true;
}

/// After reading, the librarian comes back to the table: 'again', 'scene', 'buy' or null (done).
Future<String?> askAfterReading(BuildContext context, WidgetRef ref, Book b, {Alignment dialogSide = Alignment.centerRight}) => showDialog<String>(
      context: context,
      barrierColor: Colors.black26,
      builder: (_) => _Step(
        alignment: MediaQuery.sizeOf(context).width >= 900 ? dialogSide : Alignment.bottomCenter,
        title: '${bvT('I hope you enjoyed')} "${b.title}". ${bvT('What may I do for you now?')}',
        options: {
          'again': bvT('Bring me another book'),
          'scene': bvT('Change the environment'),
          if (b.inStock || (b.pdfAvailable && !ref.read(ownsPdfProvider(b.id)))) 'buy': bvT('I want to buy this book'),
          'done': bvT('That is all, thank you'),
        },
      ),
    );


class _LibraryBookStep extends ConsumerStatefulWidget {
  const _LibraryBookStep({required this.storeName, this.buying = false, this.alignment});
  final String storeName;
  final bool buying;
  final Alignment? alignment;
  @override
  ConsumerState<_LibraryBookStep> createState() => _LibraryBookStepState();
}

class _LibraryBookStepState extends ConsumerState<_LibraryBookStep> with _Voice<_LibraryBookStep> {
  String? _cat;
  /// true = free books only; false = all books (sample / buy); null = not touched yet.
  bool? _freeOnly;
  bool _recBusy = false;
  List<Book>? _recs;
  static const _minFree = 5;

  Future<void> _recommend() async {
    setState(() {
      _recBusy = true;
      _cat = null;
    });
    final r = await recommendForMe(ref).catchError((_) => <Book>[]);
    if (!mounted) return;
    setState(() {
      _recBusy = false;
      _recs = r;
    });
    speak(r.isEmpty ? bvT('I could not find a recommendation right now.') : '${bvT('I recommend')} ${r.first.title}');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => speak(widget.buying
        ? bvT('Which category would you like to see?')
        : bvT('What would you like to read today? Reading books marked free costs nothing here.')));
  }

  @override
  Widget build(BuildContext context) {
    final all = ref.watch(allBooksProvider).value ?? const <Book>[];
    final mine = ref.watch(libraryProvider).value ?? const [];
    final owned = {for (final e in mine) e.book.id};
    final last = widget.buying ? null : mine.where((e) => e.percent > 0 && e.percent < 100).firstOrNull;
    final freeCount = all.where((b) => b.freeRead || owned.contains(b.id)).length;
    // start with the free books when there is a real choice of them, else with everything
    final freeOnly = _freeOnly ?? (!widget.buying && freeCount >= _minFree);
    final cats = <String, int>{};
    for (final b in all) {
      if (freeOnly && !b.freeRead && !owned.contains(b.id)) continue;
      for (final c in b.categories.take(1)) {
        cats[c] = (cats[c] ?? 0) + (b.freeRead ? 1 : 0);
      }
    }
    final sortedCats = cats.keys.toList()..sort((a, b) => cats[b]!.compareTo(cats[a]!) != 0 ? cats[b]!.compareTo(cats[a]!) : a.compareTo(b));
    final books = _cat == null
        ? const <Book>[]
        : (all.where((b) => b.categories.contains(_cat) && (!freeOnly || b.freeRead || owned.contains(b.id))).toList()
          ..sort((a, b) => ((b.freeRead || owned.contains(b.id)) ? 1 : 0) - ((a.freeRead || owned.contains(a.id)) ? 1 : 0)));
    final t = Theme.of(context).textTheme;
    final shown = _recs ?? books;
    return AlertDialog(
      alignment: widget.alignment,
      constraints: _besideLibrarian(context, widget.alignment),
      icon: const Center(child: LibrarianFace()),
      title: Text(_recs != null
          ? bvT('Recommended for you')
          : _cat == null
              ? bvT(widget.buying ? 'Which category would you like to see?' : 'What would you like to read today?')
              : '${bvT('Which book would you like to read?')} · $_cat'),
      content: SizedBox(
        width: 560,
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (_cat == null && _recs == null) ...[
            if (!widget.buying) ...[
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.primaryContainer, borderRadius: BorderRadius.circular(10)),
                child: Text(bvT('Reading in the library is free for every book marked "Free to read". Other books show a free sample and their buying options.')),
              ),
              const SizedBox(height: 10),
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: true, icon: const Icon(Icons.lock_open_rounded), label: Text('${bvT('Free to read')} ($freeCount)')),
                  ButtonSegment(value: false, icon: const Icon(Icons.menu_book_rounded), label: Text('${bvT('All books')} (${all.length})')),
                ],
                selected: {freeOnly},
                onSelectionChanged: (v) => setState(() => _freeOnly = v.first),
              ),
              const SizedBox(height: 10),
            ],
            if (last != null)
              Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: const Icon(Icons.play_circle_rounded),
                  title: Text('${bvT('Continue my last book')}: ${last.book.title}', maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${last.percent.round()}% ${bvT('read')}'),
                  onTap: () => Navigator.pop(context, last.book),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: ActionChip(avatar: const Icon(Icons.auto_awesome_rounded, size: 18), label: Text(bvT('Recommend something for me')), onPressed: _recBusy ? null : _recommend),
            ),
            if (_recBusy) const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: LinearProgressIndicator()),
            const SizedBox(height: 8),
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
            ),
          ] else
            Flexible(
              child: shown.isEmpty
                  ? Padding(padding: const EdgeInsets.all(24), child: Text(bvT(_recs != null ? 'No recommendation right now – try a category.' : 'No books in this category yet.'), textAlign: TextAlign.center))
                  : ListView(shrinkWrap: true, children: [
                      for (final b in shown.take(30))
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
        if (_cat != null || _recs != null)
          TextButton(
            onPressed: () => setState(() {
              _cat = null;
              _recs = null;
            }),
            child: Text(bvT('Other category')),
          ),
        micButton((w) {
          final h = w.toLowerCase();
          if (_cat == null && _recs == null && last != null && wantsContinue(w)) {
            Navigator.pop(context, last.book);
          } else if (_cat == null && _recs == null && RegExp(r'\b(recommend|suggest|mashwara|batao)').hasMatch(h)) {
            _recommend();
          } else if (_cat == null && _recs == null && RegExp(r'\b(free|muft)\b').hasMatch(h)) {
            setState(() => _freeOnly = true);
          } else if (_cat == null && _recs == null) {
            final c = sortedCats.where((c) => h.contains(c.toLowerCase())).firstOrNull ?? sortedCats.where((c) => c.toLowerCase().split(' ').any((p) => p.length > 3 && h.contains(p))).firstOrNull;
            if (c != null) {
              setState(() => _cat = c);
              speak('$c. ${bvT('Which book would you like to read?')}');
            } else {
              speak(bvT('Sorry, which category?'));
            }
          } else {
            final q = spokenQuery(w);
            final b = shown.where((b) => q.isNotEmpty && b.title.toLowerCase().contains(q)).firstOrNull;
            if (b != null) Navigator.pop(context, b);
          }
        }),
        TextButton(onPressed: () => Navigator.pop(context), child: Text(bvT('Not now'))),
      ],
    );
  }
}


/// Step 2: "What kind of environment would you like to read in?" – animated previews of the
/// admin-enabled environments, a tentative camera suggestion (opt-in, on-device), mood by voice
/// ("I'm tired, take me somewhere peaceful"), and the reader's own favourites.
class _SceneStep extends ConsumerStatefulWidget {
  const _SceneStep({required this.history, this.inLibrary = false, this.alignment});
  /// Already seated in a library: no "walk into the library" option.
  final bool inLibrary;
  final Alignment? alignment;
  final List<String> history;
  @override
  ConsumerState<_SceneStep> createState() => _SceneStepState();
}

class _SceneStepState extends ConsumerState<_SceneStep> with _Voice<_SceneStep> {
  ReadingScene? _rec;
  String? _why;
  final _tried = <String>{};

  static const _moodWords = <String, List<String>>{
    'mountain_cabin': ['tired', 'sleepy', 'exhausted', 'thak', 'thaka', 'neend', 'cosy', 'cozy', 'cabin', 'snow'],
    'japanese_garden': ['sad', 'udaas', 'down', 'upset', 'garden', 'japan', 'blossom'],
    'beach': ['happy', 'khush', 'cheerful', 'beach', 'sea', 'samandar'],
    'forest': ['stressed', 'stress', 'tension', 'pareshan', 'anxious', 'forest', 'jungle', 'nature'],
    'space': ['excited', 'wow', 'space', 'stars', 'universe'],
    'ancient': ['thoughtful', 'thinking', 'soch', 'history', 'ancient', 'candle'],
    'rainy_cafe': ['relaxed', 'calm', 'peaceful', 'sukoon', 'rain', 'barish', 'cafe', 'coffee'],
    'cyberpunk': ['energetic', 'energy', 'josh', 'neon', 'cyberpunk', 'city'],
    'personal_room': ['focus', 'focused', 'study', 'parhai', 'quiet', 'room'],
    'royal': ['neutral', 'okay', 'fine', 'theek', 'royal', 'palace'],
  };

  List<ReadingScene> get _enabled => enabledScenes(ref);

  ReadingScene? _fromHistory() {
    final ok = _enabled.map((e) => e.id).toSet();
    final counts = <String, int>{};
    for (final h in widget.history) {
      if (ok.contains(h)) counts[h] = (counts[h] ?? 0) + 1;
    }
    if (counts.isEmpty) return null;
    final best = counts.entries.reduce((a, b) => a.value > b.value || (a.value == b.value && widget.history.lastIndexOf(a.key) > widget.history.lastIndexOf(b.key)) ? a : b);
    return ReadingScene.byId(best.key);
  }

  ReadingScene _allowed(ReadingScene s) => _enabled.contains(s) ? s : _enabled.first;

  void _recommend(ReadingScene s, String why) {
    s = _allowed(s);
    _tried.add(s.id);
    setState(() {
      _rec = s;
      _why = why;
    });
    speak('${bvT('I think you might enjoy')} ${s.label}. ${s.caption}. ${bvT('Shall I take you there?')}');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final h = _fromHistory();
      if (h != null) {
        _recommend(h, bvT('You often choose this one.'));
      } else {
        final d = defaultScene(ref);
        if (d != null) _recommend(d, bvT('Our featured reading environment.'));
        speak(bvT('Wonderful! What kind of environment would you like to read in?'));
      }
    });
  }

  void _another() {
    final rest = _enabled.where((e) => !_tried.contains(e.id)).toList();
    if (rest.isEmpty) _tried.clear();
    final next = (rest.isEmpty ? _enabled : rest).first;
    _recommend(next, bvT('Here is another idea.'));
  }

  Future<void> _camera() async {
    final s = await suggestSceneFromCamera(context);
    if (s != null && mounted) _recommend(s, bvT('Based on your expression (a tentative guess – you decide).'));
  }

  void _voice(String w) {
    final h = w.toLowerCase();
    if (!widget.inLibrary && RegExp(r'\b(library|walk in|andar)\b').hasMatch(h)) {
      Navigator.pop(context, (scene: null, library: true));
      return;
    }
    final id = matchSpokenOption(h, _moodWords.keys, keywords: _moodWords);
    if (id != null) {
      _recommend(ReadingScene.byId(id)!, bvT('Based on what you told me.'));
    } else if (_rec != null && matchSpokenOption(h, const ['yes'], keywords: const {'yes': ['yes', 'haan', 'han', 'ok', 'okay', 'sure', 'chalo', 'take me']}) != null) {
      Navigator.pop(context, (scene: _rec, library: false));
    } else {
      speak(bvT('Tell me how you feel – tired, happy, stressed, relaxed – or name a place.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cam = ref.watch(cameraMoodAvailableProvider);
    return AlertDialog(
      alignment: widget.alignment,
      constraints: _besideLibrarian(context, widget.alignment),
      icon: const Center(child: LibrarianFace()),
      title: Text(bvT('Wonderful! What kind of environment would you like to read in?')),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_rec != null)
              Card(
                clipBehavior: Clip.antiAlias,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(height: (MediaQuery.sizeOf(context).height * .2).clamp(84.0, 170.0), child: ReadingSceneView(scene: _rec!)),
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${bvT('How about the')} ${_rec!.label}?', style: t.titleMedium),
                      Text(_rec!.caption),
                      if (_why != null) Text(_why!, style: t.bodySmall),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        FilledButton.icon(onPressed: () => Navigator.pop(context, (scene: _rec, library: false)), icon: const Icon(Icons.check_rounded), label: Text(bvT('Yes, take me there'))),
                        OutlinedButton.icon(onPressed: _another, icon: const Icon(Icons.autorenew_rounded), label: Text(bvT('Suggest another'))),
                      ]),
                    ]),
                  ),
                ]),
              ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (cam) FilledButton.tonalIcon(onPressed: _camera, icon: const Icon(Icons.photo_camera_front_rounded), label: Text(bvT('AI recommendation (camera)'))),
              if (!widget.inLibrary && ((ref.watch(configProvider).design['home_experience'] as String? ?? 'library') == 'library' || ref.watch(isAdminProvider)))
                OutlinedButton.icon(onPressed: () => Navigator.pop(context, (scene: null, library: true)), icon: const Icon(Icons.account_balance_rounded), label: Text(bvT('Walk into the library'))),
              TextButton(onPressed: () => Navigator.pop(context, (scene: null, library: false)), child: Text(widget.inLibrary ? bvT('Keep the library as it is') : bvT('No setting – plain reader'))),
            ]),
            const SizedBox(height: 10),
            Text(bvT('Or choose one yourself:'), style: t.titleSmall),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final sc in _enabled)
                Semantics(
                  button: true,
                  label: '${sc.label}. ${sc.caption}',
                  child: InkWell(
                    onTap: () => Navigator.pop(context, (scene: sc, library: false)),
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      width: 150,
                      child: Column(children: [
                        ClipRRect(borderRadius: BorderRadius.circular(12), child: SizedBox(height: 84, child: ReadingSceneView(scene: sc))),
                        Padding(padding: const EdgeInsets.only(top: 4), child: Text(sc.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelLarge)),
                      ]),
                    ),
                  ),
                ),
            ]),
            heardLine(context),
          ]),
        ),
      ),
      actions: [micButton(_voice), TextButton(onPressed: () => Navigator.pop(context), child: Text(bvT('Skip')))],
    );
  }
}

/// "Recommend something for me": asks the BookVerse assistant (catalogue-grounded) using the
/// reader's own library and recent categories; only real catalogue books come back.
Future<List<Book>> recommendForMe(WidgetRef ref) async {
  final lib = ref.read(libraryProvider).value ?? const [];
  final cats = <String>{for (final e in lib.take(10)) ...e.book.categories.take(1)};
  final msg = cats.isEmpty
      ? 'Recommend a few popular, highly rated books I could start reading today.'
      : 'Recommend books for a reader who enjoys ${cats.join(', ')}. Avoid books they already own: ${lib.take(10).map((e) => e.book.title).join('; ')}.';
  final r = Map<String, dynamic>.from(await callFn(ref.read(functionsProvider), 'assistant', {'message': msg}) as Map);
  final ids = [for (final x in (r['book_ids'] as List? ?? const [])) '$x'];
  final all = ref.read(allBooksProvider).value ?? const <Book>[];
  return [for (final id in ids) ...all.where((b) => b.id == id)];
}
