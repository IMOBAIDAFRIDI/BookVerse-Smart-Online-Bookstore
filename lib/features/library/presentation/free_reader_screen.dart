import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import '../../../core/config/texts.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import 'reading_companion.dart';
import 'reading_scenes.dart';

/// Read for Free: a complete online reading session for titles whose edition grants free
/// reading. Pages arrive one at a time from the server (never the original PDF); nothing is
/// downloaded or kept offline; only the reading position is remembered on this device.
class FreeReaderScreen extends ConsumerStatefulWidget {
  const FreeReaderScreen({super.key, required this.bookId, this.librarian = false});
  final String bookId;
  /// Opened by the librarian: offer the reading menu once loaded.
  final bool librarian;
  @override
  ConsumerState<FreeReaderScreen> createState() => _FreeReaderScreenState();
}

class _FreeReaderScreenState extends ConsumerState<FreeReaderScreen> {
  String? _session, _title, _error;
  int _count = 0, _page = 1;
  Timer? _renew;
  bool _menuShown = false;
  final _focus = FocusNode();

  String get _posKey => 'free_pos_${widget.bookId}';

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    setState(() => _error = null);
    try {
      final r = Map<String, dynamic>.from(await callFn(ref.read(functionsProvider), 'freeReadStart', {'book_id': widget.bookId}) as Map);
      final saved = ref.read(sharedPrefsProvider).getInt(_posKey) ?? 1;
      setState(() {
        _session = '${r['session']}';
        _count = (r['page_count'] as num).toInt();
        _title = '${r['title'] ?? ''}';
        _page = saved.clamp(1, _count);
      });
      if (widget.librarian && !_menuShown) {
        _menuShown = true;
        WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _menu() : null);
      }
      _renew?.cancel();
      _renew = Timer.periodic(const Duration(minutes: 20), (_) async {
        try {
          await callFn(ref.read(functionsProvider), 'freeReadRenew', {'session': _session});
        } catch (e) {
          if (mounted) setState(() => _error = AppException.from(e).message);
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  void _go(int p) {
    if (_count == 0) return;
    final n = p.clamp(1, _count);
    if (n == _page) return;
    setState(() => _page = n);
    ref.read(sharedPrefsProvider).setInt(_posKey, n); // position only – nothing else is stored
  }

  late final _fns = ref.read(functionsProvider);

  @override
  void dispose() {
    _renew?.cancel();
    _focus.dispose();
    final s = _session;
    if (s != null) callFn(_fns, 'freeReadEnd', {'session': s}).catchError((_) => null);
    super.dispose();
  }

  Future<void> _menu() async {
    Book? b;
    try {
      b = await ref.read(bookProvider(widget.bookId).future);
    } catch (_) {}
    if (mounted) await showReadingMenu(context, ref, book: b);
  }

  @override
  Widget build(BuildContext context) => AmbienceScope(child: _build(context));

  Widget _build(BuildContext context) {
    _fns;
    final scene = ref.watch(readingSceneProvider);
    final t = Theme.of(context).textTheme;
    return KeyboardListener(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: (e) {
        if (e is! KeyDownEvent) return;
        if (!_focus.hasPrimaryFocus) return;
        if (e.logicalKey == LogicalKeyboardKey.enter) _menu();
        if (e.logicalKey == LogicalKeyboardKey.escape && Navigator.canPop(context)) Navigator.maybePop(context);
        if (e.logicalKey == LogicalKeyboardKey.arrowRight || e.logicalKey == LogicalKeyboardKey.pageDown) _go(_page + 1);
        if (e.logicalKey == LogicalKeyboardKey.arrowLeft || e.logicalKey == LogicalKeyboardKey.pageUp) _go(_page - 1);
      },
      child: Scaffold(
        backgroundColor: const Color(0xFF1F2937),
        appBar: AppBar(
          title: Text(_title?.isNotEmpty == true ? _title! : bvT('Read for Free')),
          actions: [
            IconButton(tooltip: bvT('Librarian'), onPressed: _menu, icon: const LibrarianFace(size: 26)),
            IconButton(
              tooltip: bvT('Reading setting'),
              icon: const Icon(Icons.landscape_rounded),
              onPressed: () async {
                final r = await pickReadingScene(context, current: scene);
                if (r != null) ref.read(readingSceneProvider.notifier).set(r.scene);
              },
            ),
            TextButton(onPressed: () => context.push('/book/${widget.bookId}'), child: Text(bvT('Buy PDF / Hard copy'))),
          ],
        ),
        body: Stack(children: [
          // the scene lives outside the page widget: changing it never reloads or moves the page
          if (scene != null) Positioned.fill(child: ReadingSceneView(scene: scene)),
          if (scene == ReadingScene.personalRoom)
            Positioned(
              left: 12,
              top: 8,
              child: SizedBox(
                width: 180,
                child: Slider(
                  value: ref.watch(roomWarmthProvider),
                  label: bvT('Lamp warmth'),
                  onChanged: (v) => ref.read(roomWarmthProvider.notifier).set(v),
                ),
              ),
            ),
          if (_error != null)
            Center(
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Text(_error!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    Wrap(spacing: 8, children: [
                      FilledButton(onPressed: _start, child: Text(bvT('Try again'))),
                      OutlinedButton(onPressed: () => context.push('/book/${widget.bookId}'), child: Text(bvT('See buying options'))),
                    ]),
                  ]),
                ),
              ),
            )
          else if (_session == null)
            const Center(child: CircularProgressIndicator())
          else
            Column(children: [
              Expanded(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Container(
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(6), boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 24, offset: Offset(0, 10))]),
                      clipBehavior: Clip.antiAlias,
                      child: PdfDocumentViewBuilder.uri(
                        Uri.parse('$functionsBaseUrl/freeReadPage?s=$_session&p=$_page'),
                        key: ValueKey('$_session-$_page'),
                        loadingBuilder: (_) => const SizedBox(width: 300, height: 420, child: Center(child: CircularProgressIndicator())),
                        errorBuilder: (_, e, _) => SizedBox(
                          width: 300,
                          height: 200,
                          child: Center(child: TextButton(onPressed: _start, child: Text(bvT('Page could not load – tap to retry')))),
                        ),
                        builder: (context, doc) => doc == null
                            ? const SizedBox(width: 300, height: 420)
                            : InteractiveViewer(maxScale: 4, child: PdfPageView(document: doc, pageNumber: 1, maximumDpi: 220, backgroundColor: Colors.white)),
                      ),
                    ),
                  ),
                ),
              ),
              Material(
                color: Colors.black54,
                child: SafeArea(
                  top: false,
                  child: Row(children: [
                    IconButton(tooltip: bvT('Previous page'), color: Colors.white, onPressed: _page > 1 ? () => _go(_page - 1) : null, icon: const Icon(Icons.chevron_left_rounded)),
                    Expanded(
                      child: Slider(
                        value: _page.toDouble(),
                        min: 1,
                        max: _count.toDouble().clamp(1, double.infinity),
                        divisions: _count > 1 ? _count - 1 : null,
                        label: '$_page',
                        onChanged: (v) => _go(v.round()),
                      ),
                    ),
                    Text('$_page / $_count', style: t.labelLarge?.copyWith(color: Colors.white)),
                    IconButton(tooltip: bvT('Next page'), color: Colors.white, onPressed: _page < _count ? () => _go(_page + 1) : null, icon: const Icon(Icons.chevron_right_rounded)),
                  ]),
                ),
              ),
            ]),
        ]),
      ),
    );
  }
}
