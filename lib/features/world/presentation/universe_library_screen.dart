import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/book_cover.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../home/presentation/librarian_flow.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/reading_scenes.dart';
import 'embed/universe_view.dart';
import 'library_counter.dart';

/// The real-time (three.js) and 360° Universe libraries. The 3D page reports taps on shelves,
/// chairs and the librarian; this screen does the reading / picking-up / counter flows.
class UniverseLibraryScreen extends ConsumerStatefulWidget {
  const UniverseLibraryScreen({super.key, required this.scene, required this.panorama});
  /// 'station' or 'dome'
  final String scene;
  final bool panorama;
  @override
  ConsumerState<UniverseLibraryScreen> createState() => _UniverseLibraryState();
}

class _UniverseLibraryState extends ConsumerState<UniverseLibraryScreen> {
  String get _name => widget.scene == 'dome' ? 'Glass Dome Library' : 'Orbital Station Library';

  List<(String, List<Book>)> _shelves(List<Book> all) {
    final byCat = <String, List<Book>>{};
    for (final b in all) {
      byCat.putIfAbsent(b.categories.isEmpty ? 'More books' : b.categories.first, () => []).add(b);
    }
    return (byCat.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length))).map((e) => (e.key, e.value)).toList();
  }

  Future<void> _readOrBuy(Book b) async {
    ref.read(readingSceneProvider.notifier).set(ReadingScene.byId(widget.scene == 'dome' ? 'space' : 'space'));
    if (ref.read(ownsPdfProvider(b.id))) {
      context.push('/reader/${b.id}');
    } else if (b.freeRead) {
      context.push('/read-free/${b.id}');
    } else {
      ref.read(libraryBasketProvider.notifier).pick(b);
      await showLibrarianCounter(context, ref, storeName: _name);
    }
  }

  void _onMessage(Map<String, dynamic> m) {
    if (!mounted) return;
    switch (m['type']) {
      case 'shelf':
        final shelves = _shelves(ref.read(allBooksProvider).value ?? const []);
        if (shelves.isEmpty) return;
        _openShelf(shelves[((m['index'] as num?)?.toInt() ?? 0) % shelves.length]);
      case 'librarian':
        _desk();
      case 'sit':
        askLibraryBook(context, storeName: _name).then((b) {
          if (b != null && mounted) _readOrBuy(b);
        });
    }
  }

  Future<void> _desk() async {
    if (ref.read(libraryBasketProvider).isNotEmpty) {
      await showLibrarianCounter(context, ref, storeName: _name);
      return;
    }
    final b = await askLibraryBook(context, storeName: _name);
    if (b != null && mounted) await _readOrBuy(b);
  }

  void _openShelf((String, List<Book>) st) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        builder: (ctx, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
          Text('${st.$1} shelf', style: Theme.of(ctx).textTheme.titleLarge),
          Text('$_name · ${st.$2.length} books', style: Theme.of(ctx).textTheme.bodySmall),
          const SizedBox(height: 8),
          for (final b in st.$2.take(60))
            Builder(builder: (_) {
              final owns = ref.read(ownsPdfProvider(b.id));
              return ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(width: 40, height: 58, child: BookCover(url: b.coverUrl, title: b.title, radius: 4)),
                title: Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(b.freeRead ? '${b.authorLine} · free to read here' : b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: Wrap(spacing: 4, children: [
                  if (owns || b.freeRead)
                    FilledButton.tonal(
                      onPressed: () {
                        Navigator.pop(ctx);
                        _readOrBuy(b);
                      },
                      child: Text(owns ? 'Read' : 'Read free'),
                    ),
                  if (!owns)
                    IconButton(
                      tooltip: 'Pick up – take it to the librarian',
                      onPressed: () {
                        ref.read(libraryBasketProvider.notifier).pick(b);
                        Navigator.pop(ctx);
                        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('You picked up "${b.title}". Take it to the librarian to buy.')));
                      },
                      icon: const Icon(Icons.back_hand_rounded),
                    ),
                ]),
              );
            }),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final basket = ref.watch(libraryBasketProvider);
    final path = '/universe/index.html?scene=${widget.scene}${widget.panorama ? '&mode=pano' : ''}';
    return Scaffold(
      backgroundColor: const Color(0xFF02030A),
      body: Stack(fit: StackFit.expand, children: [
        UniverseView(path: path, onMessage: _onMessage),
        Positioned(
          top: 0,
          left: 0,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(children: [
                IconButton.filledTonal(tooltip: 'Leave', onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back_rounded)),
                const SizedBox(width: 8),
                IconButton.filledTonal(tooltip: 'Ask the librarian', onPressed: _desk, icon: const Icon(Icons.smart_toy_rounded)),
              ]),
            ),
          ),
        ),
        if (basket.isNotEmpty)
          Positioned(
            top: 64,
            left: 10,
            child: SafeArea(
              child: FilledButton.icon(
                onPressed: () => showLibrarianCounter(context, ref, storeName: _name),
                icon: const Icon(Icons.menu_book_rounded),
                label: Text('${basket.length} in hand · take to librarian'),
              ),
            ),
          ),
      ]),
    );
  }
}
