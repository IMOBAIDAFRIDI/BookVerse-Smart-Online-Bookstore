import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';


import '../../../core/widgets/key_nav.dart';
import '../../../core/animations/motion.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../catalog/data/catalog_repository.dart';
import '../data/library_repository.dart';
import '../data/pdf_download.dart';
import '../../catalog/domain/book.dart';
import 'reading_companion.dart';
import 'reading_scenes.dart';

enum ReadingMode { day, night, sepia }

const _sepia = ColorFilter.matrix([
  0.393, 0.769, 0.189, 0, 0, //
  0.349, 0.686, 0.168, 0, 0,
  0.272, 0.534, 0.131, 0, 0,
  0, 0, 0, 1, 0,
]);
const _invert = ColorFilter.matrix([
  -1, 0, 0, 0, 255, //
  0, -1, 0, 0, 255,
  0, 0, -1, 0, 255,
  0, 0, 0, 1, 0,
]);

/// Secure in-app PDF reader.
/// * Paid books: short-lived 5-minute link from the pdfAccess Cloud Function
///   (ownership verified server-side; the URL expires in minutes).
/// * Samples: public sample file.
/// Features: realistic page turning, zoom, page jump, table of contents,
/// bookmarks, text search, highlights, night/sepia modes, progress and
/// reading-time tracking, remembered last page, personal watermark.
class ReaderScreen extends ConsumerStatefulWidget {
  const ReaderScreen({super.key, required this.bookId, this.sample = false, this.librarian = false});
  final String bookId;
  final bool sample;
  /// Opened by the librarian: offer the reading menu (read aloud, explain, buy…) once loaded.
  final bool librarian;

  @override
  ConsumerState<ReaderScreen> createState() => _ReaderScreenState();
}

class _ReaderScreenState extends ConsumerState<ReaderScreen> {
  Uri? _uri;
  String _watermark = '';
  Object? _error;
  PageController? _pc;
  int _page = 1;
  int _total = 0;
  double _pageOffset = 0;
  ReadingMode _mode = ReadingMode.day;
  Color get _barFg => _mode == ReadingMode.night ? Colors.white : const Color(0xFF1F2937);
  bool _chrome = true;
  final _sw = Stopwatch();
  Timer? _flush;
  final _zoom = TransformationController();
  PdfDocument? _doc;

  // Captured while the screen is alive: Riverpod forbids `ref` inside dispose().
  late final LibraryRepository _repo = ref.read(libraryRepositoryProvider);
  late final ProviderContainer _container = ProviderScope.containerOf(context, listen: false);

  @override
  void initState() {
    super.initState();
    _repo;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _container;
    });
    _open();
  }

  Future<void> _open() async {
    setState(() => _error = null);
    try {
      if (widget.sample) {
        final url = await ref.read(catalogRepositoryProvider).sampleUrl(widget.bookId);
        if (url == null) throw const AppException('No sample is available for this book.');
        _uri = Uri.parse(url);
        _page = 1;
      } else {
        final s = await _repo.signedUrl(widget.bookId);
        _uri = Uri.parse(s.url);
        _watermark = s.watermark;
        _page = await _repo.lastPage(widget.bookId);
        _sw.start();
        _flush = Timer.periodic(const Duration(seconds: 60), (_) => _save());
      }
      _pc = PageController(initialPage: _page - 1)..addListener(() => setState(() => _pageOffset = _pc!.page ?? 0));
      _pageOffset = (_page - 1).toDouble();
      if (mounted) setState(() {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    if (widget.sample || _total == 0) return;
    final secs = _sw.elapsed.inSeconds;
    _sw
      ..reset()
      ..start();
    try {
      await _repo.cacheLastPage(widget.bookId, _page);
      await _repo.recordReading(widget.bookId, seconds: secs, page: _page, totalPages: _total, mode: _mode.name);
    } catch (_) {
      /* offline: retried on next flush */
    }
  }

  @override
  void dispose() {
    _flush?.cancel();
    if (!widget.sample) {
      _save();
      _container.invalidate(libraryProvider);
    }
    _pc?.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    final p = page.clamp(1, math.max(1, _total)).toInt();
    _pc?.animateToPage(p - 1, duration: Motion.of(context, Motion.slow), curve: Motion.emphasized);
  }

  void _setZoom(double factor) {
    final s = (_zoom.value.getMaxScaleOnAxis() * factor).clamp(1.0, 4.0);
    _zoom.value = Matrix4.identity()..scaleByDouble(s, s, 1, 1);
  }

  Future<void> _toc() async {
    final outline = await _doc?.loadOutline() ?? const <PdfOutlineNode>[];
    if (!mounted) return;
    final flat = <(int, PdfOutlineNode)>[];
    void walk(List<PdfOutlineNode> n, int d) {
      for (final x in n) {
        flat.add((d, x));
        walk(x.children, d + 1);
      }
    }

    walk(outline, 0);
    final bookmarks = widget.sample ? const <Bookmark>[] : await _repo.bookmarks(widget.bookId).catchError((_) => <Bookmark>[]);
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => DefaultTabController(
        length: 2,
        child: SizedBox(
          height: MediaQuery.sizeOf(context).height * 0.7,
          child: Column(
            children: [
              const TabBar(
                tabs: [
                  Tab(text: 'Contents'),
                  Tab(text: 'Bookmarks'),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    flat.isEmpty
                        ? ListView(
                            children: [
                              for (var i = 1; i <= _total; i += math.max(1, _total ~/ 20))
                                ListTile(
                                  title: SpaceText(bvT('Page $i')),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _goTo(i);
                                  },
                                ),
                            ],
                          )
                        : ListView(
                            children: [
                              for (final (d, n) in flat)
                                ListTile(
                                  contentPadding: EdgeInsets.only(left: 16.0 + d * 16, right: 16),
                                  title: SpaceText(n.title),
                                  trailing: n.dest == null ? null : Text(bvT('${n.dest!.pageNumber}')),
                                  onTap: n.dest == null
                                      ? null
                                      : () {
                                          Navigator.pop(ctx);
                                          _goTo(n.dest!.pageNumber);
                                        },
                                ),
                            ],
                          ),
                    bookmarks.isEmpty
                        ? Center(child: Text(bvT('No bookmarks yet – tap the bookmark icon while reading.')))
                        : ListView(
                            children: [
                              for (final b in bookmarks)
                                ListTile(
                                  leading: Icon(Icons.bookmark_rounded, color: AppColors.secondary),
                                  title: SpaceText(bvT('Page ${b.page}')),
                                  subtitle: b.note == null ? null : Text(b.note!),
                                  onTap: () {
                                    Navigator.pop(ctx);
                                    _goTo(b.page);
                                  },
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () async {
                                      await _repo.removeBookmark(b.id);
                                      if (ctx.mounted) Navigator.pop(ctx);
                                    },
                                  ),
                                ),
                            ],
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

  Future<void> _search() async {
    final doc = _doc;
    if (doc == null) return;
    final q = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final c = TextEditingController();
        return AlertDialog(
          title: SpaceText(bvT('Search in book')),
          content: TextField(
            controller: c,
            autofocus: true,
            decoration: InputDecoration(hintText: bvT('Word or phrase')),
            onSubmitted: (v) => Navigator.pop(ctx, v),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(bvT('Search')))],
        );
      },
    );
    if (q == null || q.trim().isEmpty || !mounted) return;
    final hits = <(int, String)>[];
    for (final p in doc.pages) {
      final text = await p.loadSearchText(ensureLoaded: true) ?? '';
      final idx = text.toLowerCase().indexOf(q.toLowerCase());
      if (idx >= 0) {
        final start = math.max(0, idx - 40);
        hits.add((p.pageNumber, text.substring(start, math.min(text.length, idx + q.length + 60)).replaceAll('\n', ' ')));
      }
      if (hits.length >= 50) break;
    }
    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => hits.isEmpty
          ? Padding(padding: EdgeInsets.all(32), child: Text(bvT('No matches (scanned PDFs may not contain searchable text).')))
          : ListView(
              children: [
                for (final (page, snippet) in hits)
                  ListTile(
                    title: SpaceText(bvT('Page $page')),
                    subtitle: Text(bvT('…$snippet…')),
                    onTap: () {
                      Navigator.pop(ctx);
                      _goTo(page);
                    },
                    trailing: widget.sample
                        ? null
                        : IconButton(
                            tooltip: bvT('Save highlight'),
                            icon: const Icon(Icons.border_color_rounded),
                            onPressed: () async {
                              await _repo.addHighlight(widget.bookId, page, snippet);
                              if (ctx.mounted) showAppSnack(ctx, 'Highlight saved');
                            },
                          ),
                  ),
              ],
            ),
    );
  }

  bool _menuShown = false;
  Future<void> _menu() async {
    Book? b;
    try {
      b = await ref.read(bookProvider(widget.bookId).future);
    } catch (_) {}
    if (!mounted) return;
    await showReadingMenu(context, ref, book: b, owned: !widget.sample, pageText: () async {
      final d = _doc;
      if (d == null || _page < 1 || _page > d.pages.length) return null;
      return d.pages[_page - 1].loadSearchText(ensureLoaded: true);
    });
  }

  @override
  Widget build(BuildContext context) => AmbienceScope(child: ReaderKeys(onNext: () => _goTo(_page + 1), onPrevious: () => _goTo(_page - 1), onMenu: _menu, child: _build(context)));

  Widget _build(BuildContext context) {
    if (_uri != null && _pc != null && widget.librarian && !_menuShown) {
      _menuShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _menu() : null);
    }
    if (_error != null) {
      final e = AppException.from(_error!);
      return Scaffold(
        appBar: AppBar(),
        body: e.code == 'FUNCTION_403' || e.code == 'PDF_ACCESS_DENIED'
            ? EmptyState(
                icon: Icons.lock_rounded,
                title: bvT('PDF access denied'),
                message: bvT('This PDF is only available to the account that purchased it.'),
                actionLabel: bvT('View book'),
                onAction: () => context.pushReplacement('/book/${widget.bookId}'),
              )
            : ErrorView(error: _error!, onRetry: _open),
      );
    }
    if (_uri == null || _pc == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final bg = switch (_mode) {
      ReadingMode.night => const Color(0xFF111111),
      ReadingMode.sepia => const Color(0xFFF4ECD8),
      _ => const Color(0xFFE9EDF3),
    };
    final base = Theme.of(context);
    final readerTheme = base.copyWith(
      // The reader has its own light/dark look (day, sepia, night) independent of the app theme.
      colorScheme: base.colorScheme.copyWith(
        brightness: _mode == ReadingMode.night ? Brightness.dark : Brightness.light,
        onSurface: _barFg,
        onSurfaceVariant: _barFg.withValues(alpha: 0.75),
      ),
      iconTheme: base.iconTheme.copyWith(color: _barFg),
      textTheme: base.textTheme.apply(bodyColor: _barFg, displayColor: _barFg),
    );
    return Theme(
      data: readerTheme,
      child: Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          // reading setting: painted behind the pages, outside the document's lifecycle
          if (ref.watch(readingSceneProvider) case final scene?) Positioned.fill(child: ReadingSceneView(scene: scene)),
          PdfDocumentViewBuilder.uri(
            _uri!,
            loadingBuilder: (_) => const Center(child: CircularProgressIndicator()),
            errorBuilder: (_, e, _) => ErrorView(error: e, onRetry: _open),
            builder: (context, document) {
              if (document == null) return const Center(child: CircularProgressIndicator());
              if (_doc != document) {
                _doc = document;
                WidgetsBinding.instance.addPostFrameCallback((_) => setState(() => _total = document.pages.length));
              }
              return GestureDetector(
                onTap: () => setState(() => _chrome = !_chrome),
                child: PageView.builder(
                  controller: _pc,
                  itemCount: document.pages.length,
                  onPageChanged: (i) => setState(() => _page = i + 1),
                  itemBuilder: (_, i) {
                    // 3D page-turn: the outgoing page hinges on its left edge.
                    final delta = (_pageOffset - i).clamp(-1.0, 1.0);
                    final turning = delta > 0;
                    Widget page = PdfPageView(document: document, pageNumber: i + 1, maximumDpi: 220, backgroundColor: Colors.white);
                    if (_mode != ReadingMode.day) page = ColorFiltered(colorFilter: _mode == ReadingMode.night ? _invert : _sepia, child: page);
                    page = InteractiveViewer(
                      transformationController: i + 1 == _page ? _zoom : null,
                      maxScale: 4,
                      child: Center(child: page),
                    );
                    if (ref.watch(readingSceneProvider) != null) page = Padding(padding: const EdgeInsets.fromLTRB(24, 56, 24, 70), child: page);
                    if (Motion.reduced(context)) return page;
                    return Transform(
                      alignment: Alignment.centerLeft,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0012)
                        ..rotateY(turning ? -delta * math.pi / 2.2 : 0),
                      child: Stack(
                        children: [
                          page,
                          if (turning)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      colors: [
                                        Colors.transparent,
                                        Colors.black.withValues(alpha: 0.35 * delta),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
          if (_watermark.isNotEmpty)
            Positioned.fill(
              child: IgnorePointer(
                child: Center(
                  child: Transform.rotate(
                    angle: -0.5,
                    child: Text(
                      _watermark,
                      style: TextStyle(fontSize: 18, color: Colors.grey.withValues(alpha: 0.18), fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          // top bar
          AnimatedPositioned(
            duration: Motion.of(context),
            top: _chrome ? 0 : -120,
            left: 0,
            right: 0,
            child: Material(
              // Bars follow the reading mode, not the app theme – otherwise white text sits on a white bar.
              color: (_mode == ReadingMode.night ? Colors.black : Colors.white).withValues(alpha: 0.94),
              textStyle: TextStyle(color: _barFg),
              child: SafeArea(
                bottom: false,
                child: Row(
                  children: [
                    IconButton(tooltip: bvT('Close'), onPressed: () => context.pop(), icon: const Icon(Icons.close_rounded)),
                    Expanded(
                      child: Text(widget.sample ? 'Free sample' : (_total > 0 ? 'Page $_page of $_total' : 'Page $_page'), style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    IconButton(tooltip: bvT('Librarian'), onPressed: _menu, icon: const LibrarianFace(size: 26)),
                    IconButton(tooltip: bvT('Contents & bookmarks'), onPressed: _toc, icon: const Icon(Icons.toc_rounded)),
                    IconButton(tooltip: bvT('Search'), onPressed: _search, icon: const Icon(Icons.search_rounded)),
                    IconButton(
                      tooltip: bvT('Reading setting'),
                      icon: const Icon(Icons.landscape_rounded),
                      onPressed: () async {
                        final r = await pickReadingScene(context, current: ref.read(readingSceneProvider));
                        if (r != null) ref.read(readingSceneProvider.notifier).set(r.scene);
                      },
                    ),
                    if (!widget.sample)
                      IconButton(
                        tooltip: bvT('Download PDF'),
                        icon: const Icon(Icons.download_rounded),
                        onPressed: () async {
                          final messenger = ScaffoldMessenger.of(context);
                          showMessengerSnack(messenger, 'Preparing your PDF download…');
                          try {
                            await downloadPdf(_repo, widget.bookId);
                            showMessengerSnack(messenger, 'Download started – check your Downloads folder');
                          } catch (e) {
                            showMessengerSnack(messenger, AppException.from(e).message, error: true);
                          }
                        },
                      ),
                    if (!widget.sample)
                      IconButton(
                        tooltip: bvT('Bookmark this page'),
                        onPressed: () async {
                          try {
                            await _repo.addBookmark(widget.bookId, _page);
                            if (context.mounted) showAppSnack(context, 'Page $_page bookmarked');
                          } catch (e) {
                            if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                          }
                        },
                        icon: const Icon(Icons.bookmark_add_outlined),
                      ),
                    PopupMenuButton<ReadingMode>(
                      tooltip: bvT('Reading mode'),
                      icon: const Icon(Icons.contrast_rounded),
                      onSelected: (m) => setState(() => _mode = m),
                      itemBuilder: (_) => [
                        PopupMenuItem(value: ReadingMode.day, child: Text(bvT('Day'))),
                        PopupMenuItem(value: ReadingMode.night, child: Text(bvT('Night'))),
                        PopupMenuItem(value: ReadingMode.sepia, child: Text(bvT('Sepia'))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          // bottom bar
          AnimatedPositioned(
            duration: Motion.of(context),
            bottom: _chrome ? 0 : -140,
            left: 0,
            right: 0,
            child: Material(
              // Bars follow the reading mode, not the app theme – otherwise white text sits on a white bar.
              color: (_mode == ReadingMode.night ? Colors.black : Colors.white).withValues(alpha: 0.94),
              textStyle: TextStyle(color: _barFg),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: Row(
                    children: [
                      IconButton(tooltip: bvT('Previous page'), onPressed: _page > 1 ? () => _goTo(_page - 1) : null, icon: const Icon(Icons.chevron_left_rounded)),
                      Expanded(
                        child: _total <= 1
                            ? const SizedBox()
                            : Slider(
                                value: _page.toDouble().clamp(1, _total.toDouble()),
                                min: 1,
                                max: _total.toDouble(),
                                divisions: _total - 1,
                                label: bvT('Page $_page'),
                                onChanged: (v) => setState(() => _page = v.round()),
                                onChangeEnd: (v) => _pc?.jumpToPage(v.round() - 1),
                              ),
                      ),
                      IconButton(tooltip: bvT('Zoom out'), onPressed: () => _setZoom(1 / 1.25), icon: const Icon(Icons.zoom_out_rounded)),
                      IconButton(tooltip: bvT('Zoom in'), onPressed: () => _setZoom(1.25), icon: const Icon(Icons.zoom_in_rounded)),
                      IconButton(
                        tooltip: bvT('Next page'),
                        onPressed: _page < _total ? () => _goTo(_page + 1) : null,
                        icon: const Icon(Icons.chevron_right_rounded),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (widget.sample && _page == _total && _total > 0)
            Positioned(
              left: 20,
              right: 20,
              bottom: 110,
              child: FilledButton.icon(
                onPressed: () => context.pushReplacement('/book/${widget.bookId}'),
                icon: const Icon(Icons.shopping_bag_rounded),
                label: Text(bvT('Enjoyed the sample? Buy the full book')),
              ),
            ),
        ],
      ),
    ),
    );
  }
}
