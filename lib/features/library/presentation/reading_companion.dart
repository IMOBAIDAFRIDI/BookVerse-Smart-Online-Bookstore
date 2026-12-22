import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/config/texts.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/utils/money.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import '../../cart/data/cart_repository.dart';
import '../../catalog/domain/book.dart';
import 'reading_scenes.dart';

// ---------------------------------------------------------------- who the librarian is
/// Admin → Libraries: real people (default) or robots.
bool librariansAreRobots(WidgetRef ref) => ref.watch(configProvider).design['library_people'] == 'robot';

/// The librarian's face in dialogs: a portrait, or the robot icon when the admin chose robots.
class LibrarianFace extends ConsumerWidget {
  const LibrarianFace({super.key, this.size = 56});
  final double size;
  @override
  Widget build(BuildContext context, WidgetRef ref) => librariansAreRobots(ref)
      ? Icon(Icons.smart_toy_rounded, size: size * .65)
      : ClipOval(child: Image.asset('assets/images/librarian.webp', width: size, height: size, fit: BoxFit.cover, semanticLabel: 'Librarian'));
}

// ---------------------------------------------------------------- environments chosen by the admin
/// The reading environments readers may use (Admin → Community & reading). Default: all ten.
List<ReadingScene> enabledScenes(WidgetRef ref) {
  final ids = (ref.read(configProvider).design['reading_scenes'] as List?)?.cast<String>();
  if (ids == null || ids.isEmpty) return ReadingScene.values;
  final out = ReadingScene.values.where((s) => ids.contains(s.id)).toList();
  return out.isEmpty ? ReadingScene.values : out;
}

ReadingScene? defaultScene(WidgetRef ref) => ReadingScene.byId(ref.read(configProvider).design['default_scene'] as String?);

// ---------------------------------------------------------------- ambient sound of each environment
/// Loops the environment's sound (generated in-house, see tools/make_ambience.py) quietly while
/// reading. Admin can turn it off for everyone; readers can mute it.
class Ambience {
  Ambience(this.ref);
  final Ref ref;
  AudioPlayer? _p;
  String? _current;

  bool get _allowed => ref.read(configProvider).design['ambient_sounds'] != false && (ref.read(sharedPrefsProvider).getBool('ambient_on') ?? true);

  Future<void> play(ReadingScene? scene) async {
    if (scene == null || !_allowed) return stop();
    if (_current == scene.id) return;
    try {
      _p ??= AudioPlayer()..setReleaseMode(ReleaseMode.loop);
      _current = scene.id;
      await _p!.stop();
      await _p!.setVolume(.32);
      await _p!.play(AssetSource('sounds/${scene.id}.mp3'));
    } catch (_) {
      _current = null; // browsers may block sound until the first tap; the scope retries
    }
  }

  Future<void> stop() async {
    _current = null;
    try {
      await _p?.stop();
    } catch (_) {}
  }

  Future<void> setMuted(bool muted) async {
    await ref.read(sharedPrefsProvider).setBool('ambient_on', !muted);
    if (muted) await stop();
  }
}

final ambienceProvider = Provider<Ambience>((ref) {
  final a = Ambience(ref);
  ref.onDispose(a.stop);
  return a;
});

/// Plays the current reading environment's sound while [child] is on screen.
class AmbienceScope extends ConsumerStatefulWidget {
  const AmbienceScope({super.key, required this.child, this.scene});
  final Widget child;
  /// Fixed environment (e.g. a walk-in library); otherwise follows the reader's chosen setting.
  final ReadingScene? scene;
  @override
  ConsumerState<AmbienceScope> createState() => _AmbienceScopeState();
}

class _AmbienceScopeState extends ConsumerState<AmbienceScope> {
  late final Ambience _amb = ref.read(ambienceProvider);
  @override
  void initState() {
    super.initState();
    _amb;
    WidgetsBinding.instance.addPostFrameCallback((_) => ref.read(ambienceProvider).play(widget.scene ?? ref.read(readingSceneProvider)));
  }

  @override
  void dispose() {
    _amb.stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.scene == null) ref.listen(readingSceneProvider, (_, s) => ref.read(ambienceProvider).play(s));
    // a first tap unlocks audio on browsers that block autoplay
    return Listener(onPointerDown: (_) => ref.read(ambienceProvider).play(widget.scene ?? ref.read(readingSceneProvider)), child: widget.child);
  }
}

// ---------------------------------------------------------------- cinematic transition
/// Fades through black into the environment, slowly pushing in, with its name – then returns.
Future<void> cinematicEnter(BuildContext context, ReadingScene? scene, String title) async {
  if (scene == null || MediaQuery.of(context).disableAnimations) return;
  await showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black,
    transitionDuration: const Duration(milliseconds: 350),
    pageBuilder: (ctx, _, _) => Material(type: MaterialType.transparency, child: _Cinematic(scene: scene, title: title)),
  );
}

class _Cinematic extends StatefulWidget {
  const _Cinematic({required this.scene, required this.title});
  final ReadingScene scene;
  final String title;
  @override
  State<_Cinematic> createState() => _CinematicState();
}

class _CinematicState extends State<_Cinematic> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward().whenComplete(() => mounted ? Navigator.pop(context) : null);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => Navigator.pop(context),
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) {
            final t = _c.value;
            final fade = t < .2 ? t / .2 : (t > .85 ? (1 - t) / .15 : 1.0);
            return Opacity(
              opacity: fade.clamp(0, 1),
              child: Stack(fit: StackFit.expand, children: [
                Transform.scale(scale: 1.25 - .25 * Curves.easeOut.transform(t), child: ReadingSceneView(scene: widget.scene)),
                Container(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.black.withValues(alpha: .1), Colors.black.withValues(alpha: .6)]))),
                Align(
                  alignment: const Alignment(0, .55),
                  child: Opacity(
                    opacity: ((t - .25) / .25).clamp(0, 1),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(widget.scene.label, style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: 1.2)),
                      const SizedBox(height: 6),
                      Text(widget.title, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white70, fontSize: 16)),
                    ]),
                  ),
                ),
              ]),
            );
          },
        ),
      );
}

// ---------------------------------------------------------------- the librarian's reading menu
/// "Would you like to read yourself, or shall I read it for you?" – read aloud, explain in Urdu,
/// summarise, change environment, buy. [pageText] returns the text of the page on screen
/// (null when the reader has no text, e.g. the free page-image reader).
Future<void> showReadingMenu(BuildContext context, WidgetRef ref, {required Book? book, Future<String?> Function()? pageText, bool owned = false}) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (_) => _ReadingMenu(book: book, pageText: pageText, owned: owned),
  );
}

class _ReadingMenu extends ConsumerStatefulWidget {
  const _ReadingMenu({required this.book, required this.pageText, required this.owned});
  final Book? book;
  final Future<String?> Function()? pageText;
  final bool owned;
  @override
  ConsumerState<_ReadingMenu> createState() => _ReadingMenuState();
}

class _ReadingMenuState extends ConsumerState<_ReadingMenu> {
  static final _tts = FlutterTts();
  static bool speaking = false;
  bool _busy = false;
  String? _answer;

  @override
  void initState() {
    super.initState();
    if (!speaking && (ref.read(sharedPrefsProvider).getBool('world_talk') ?? true)) {
      _tts.speak(bvT('Would you like to read yourself, or shall I read it for you?')).catchError((_) => null);
    }
  }

  Future<void> _readAloud() async {
    final text = await widget.pageText?.call();
    if (text == null || text.trim().isEmpty) return _say(bvT('This page has no readable text to read aloud.'));
    speaking = true;
    await _tts.setSpeechRate(.45);
    await _tts.speak(text.length > 3800 ? text.substring(0, 3800) : text);
    if (mounted) Navigator.pop(context);
  }

  Future<void> _ai(String action) async {
    final b = widget.book;
    if (b == null) return;
    setState(() {
      _busy = true;
      _answer = null;
    });
    try {
      final text = await widget.pageText?.call();
      final fns = ref.read(functionsProvider);
      final r = (text == null || text.trim().isEmpty)
          ? await callFn(fns, 'assistant', {'mode': 'summary', 'book_id': b.id})
          : await callFn(fns, 'assistant', {'mode': 'passage', 'action': action, 'book_id': b.id, 'text': text.length > 6000 ? text.substring(0, 6000) : text});
      if (mounted) setState(() => _answer = (r as Map)['reply'] as String?);
    } catch (e) {
      if (mounted) setState(() => _answer = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _say(String m) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));

  Future<void> _buy(BookFormat f) async {
    final b = widget.book;
    if (b == null) return;
    try {
      await ref.read(cartRepositoryProvider).add(b.id, f);
      if (mounted) {
        Navigator.pop(context);
        context.push('/checkout');
      }
    } catch (e) {
      _say(AppException.from(e).message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final b = widget.book;
    Widget opt(IconData i, String label, VoidCallback? on) => ListTile(leading: Icon(i), title: Text(label), onTap: _busy ? null : on, enabled: on != null);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              const LibrarianFace(size: 40),
              const SizedBox(width: 12),
              Expanded(child: Text(bvT('Would you like to read yourself, or shall I read it for you?'), style: Theme.of(context).textTheme.titleMedium)),
            ]),
            const SizedBox(height: 8),
            opt(Icons.menu_book_rounded, bvT('Read myself'), () {
              _tts.stop();
              speaking = false;
              Navigator.pop(context);
            }),
            opt(Icons.record_voice_over_rounded, speaking ? bvT('Stop reading aloud') : bvT('AI read aloud'), widget.pageText == null ? null : () {
              if (speaking) {
                _tts.stop();
                speaking = false;
                Navigator.pop(context);
              } else {
                _readAloud();
              }
            }),
            opt(Icons.translate_rounded, bvT('Explain in Urdu'), b == null ? null : () => _ai('explain_urdu')),
            opt(Icons.summarize_rounded, bvT('Summarize this chapter'), b == null ? null : () => _ai('summarize')),
            opt(Icons.landscape_rounded, bvT('Change environment'), () async {
              final r = await pickReadingScene(context, current: ref.read(readingSceneProvider));
              if (r != null) ref.read(readingSceneProvider.notifier).set(r.scene);
              if (context.mounted) Navigator.pop(context);
            }),
            if (b != null && !widget.owned && b.pdfAvailable) opt(Icons.picture_as_pdf_rounded, '${bvT('Buy PDF')} · ${Money.pkr(b.pdf.selling)}', () => _buy(BookFormat.pdf)),
            if (b != null && b.inStock) opt(Icons.local_shipping_rounded, '${bvT('Buy Hard Copy')} · ${Money.pkr(b.hard.selling)}', () => _buy(BookFormat.hard)),
            if (_busy) const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
            if (_answer != null)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SelectableText(_answer!),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton.icon(onPressed: () => _tts.speak(_answer!), icon: const Icon(Icons.volume_up_rounded), label: Text(bvT('Listen'))),
                    ),
                  ]),
                ),
              ),
            Text(bvT('AI answers can be wrong – they explain, they never buy, pay or change anything for you.'), style: Theme.of(context).textTheme.bodySmall),
          ]),
        ),
      ),
    );
  }
}
