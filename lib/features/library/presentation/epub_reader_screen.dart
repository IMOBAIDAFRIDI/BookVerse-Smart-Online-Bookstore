import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/key_nav.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import '../domain/epub_parser.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import 'reading_companion.dart';
import 'reading_scenes.dart';

/// EPUB reader for purchased digital editions. Access uses the same server check as the PDF
/// (digitalPurchases + short-lived token); the file is kept in memory only, never written to disk.
class EpubReaderScreen extends ConsumerStatefulWidget {
  const EpubReaderScreen({super.key, required this.bookId});
  final String bookId;
  @override
  ConsumerState<EpubReaderScreen> createState() => _EpubReaderState();
}

class _EpubReaderState extends ConsumerState<EpubReaderScreen> {
  EpubBook? _book;
  String? _error;
  int _chapter = 0;
  double _font = 18;
  final _scroll = ScrollController();

  String get _posKey => 'epub_pos_${widget.bookId}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = Map<String, dynamic>.from(await callFn(ref.read(functionsProvider), 'pdfAccess', {'book_id': widget.bookId, 'file': 'epub'}) as Map);
      final res = await http.get(Uri.parse(r['url'] as String));
      if (res.statusCode != 200) throw Exception('EPUB_DOWNLOAD_${res.statusCode}');
      final book = await compute(parseEpub, res.bodyBytes);
      final prefs = ref.read(sharedPrefsProvider);
      final saved = prefs.getInt(_posKey) ?? 0;
      _font = prefs.getDouble('epub_font') ?? 18;
      if (mounted) {
        setState(() {
          _book = book;
          _chapter = saved.clamp(0, book.chapters.length - 1);
        });
      }
    } on EpubFormatException catch (e) {
      if (mounted) setState(() => _error = 'This EPUB could not be opened (${e.message}).');
    } catch (e) {
      if (mounted) setState(() => _error = AppException.from(e).message);
    }
  }

  void _go(int i) {
    if (_book == null) return;
    final b = _book!;
    setState(() => _chapter = i.clamp(0, b.chapters.length - 1));
    ref.read(sharedPrefsProvider).setInt(_posKey, _chapter);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _setFont(double f) {
    setState(() => _font = f.clamp(13, 30));
    ref.read(sharedPrefsProvider).setDouble('epub_font', _font);
  }

  Future<void> _menu() async {
    Book? book;
    try {
      book = await ref.read(bookProvider(widget.bookId).future);
    } catch (_) {}
    if (!mounted) return;
    await showReadingMenu(context, ref, book: book, owned: true, pageText: () async {
      final b = _book;
      if (b == null) return null;
      return b.chapters[_chapter].blocks.map((e) => e.text).join('\n');
    });
  }

  @override
  Widget build(BuildContext context) => AmbienceScope(child: ReaderKeys(onNext: () => _go(_chapter + 1), onPrevious: () => _go(_chapter - 1), onMenu: _menu, child: _build(context)));

  Widget _build(BuildContext context) {
    final b = _book;
    final scene = ref.watch(readingSceneProvider);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(b?.title ?? 'EPUB'),
        actions: [
          IconButton(tooltip: 'Librarian', onPressed: _menu, icon: const LibrarianFace(size: 26)),
          IconButton(tooltip: 'Smaller text', onPressed: b == null ? null : () => _setFont(_font - 1), icon: const Icon(Icons.text_decrease_rounded)),
          IconButton(tooltip: 'Larger text', onPressed: b == null ? null : () => _setFont(_font + 1), icon: const Icon(Icons.text_increase_rounded)),
          IconButton(
            tooltip: 'Reading setting',
            onPressed: () async {
              final r = await pickReadingScene(context, current: ref.read(readingSceneProvider));
              if (r != null) ref.read(readingSceneProvider.notifier).set(r.scene);
            },
            icon: const Icon(Icons.landscape_rounded),
          ),
          if (b != null)
            PopupMenuButton<int>(
              tooltip: 'Chapters',
              icon: const Icon(Icons.toc_rounded),
              onSelected: _go,
              itemBuilder: (_) => [for (var i = 0; i < b.chapters.length; i++) CheckedPopupMenuItem(value: i, checked: i == _chapter, child: Text(b.chapters[i].title, maxLines: 1, overflow: TextOverflow.ellipsis))],
            ),
        ],
      ),
      body: Stack(children: [
        if (scene != null) Positioned.fill(child: ReadingSceneView(scene: scene)),
        if (_error != null)
          Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(_error!, textAlign: TextAlign.center)))
        else if (b == null)
          const Center(child: CircularProgressIndicator())
        else
          Center(
            child: Container(
              constraints: const BoxConstraints(maxWidth: 760),
              margin: scene == null ? EdgeInsets.zero : const EdgeInsets.fromLTRB(16, 24, 16, 24),
              decoration: BoxDecoration(color: cs.surface.withValues(alpha: scene == null ? 1 : .94), borderRadius: BorderRadius.circular(scene == null ? 0 : 16)),
              child: SelectionArea(
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 96),
                  itemCount: b.chapters[_chapter].blocks.length,
                  itemBuilder: (_, i) {
                    final bl = b.chapters[_chapter].blocks[i];
                    return Padding(
                      padding: EdgeInsets.only(bottom: bl.heading > 0 ? 16 : 12, top: bl.heading > 0 ? 12 : 0),
                      child: Text(
                        bl.text,
                        style: TextStyle(fontSize: bl.heading > 0 ? _font + 10 - bl.heading * 2 : _font, height: 1.55, fontWeight: bl.heading > 0 ? FontWeight.w700 : FontWeight.w400),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
      ]),
      bottomNavigationBar: b == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(children: [
                  IconButton(tooltip: 'Previous chapter', onPressed: _chapter > 0 ? () => _go(_chapter - 1) : null, icon: const Icon(Icons.chevron_left_rounded)),
                  Expanded(child: Text('${b.chapters[_chapter].title} · ${_chapter + 1}/${b.chapters.length}', textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis)),
                  IconButton(tooltip: 'Next chapter', onPressed: _chapter < b.chapters.length - 1 ? () => _go(_chapter + 1) : null, icon: const Icon(Icons.chevron_right_rounded)),
                ]),
              ),
            ),
    );
  }
}
