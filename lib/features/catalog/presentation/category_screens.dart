import 'dart:math' as math;
import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:bookverse/features/home/presentation/space_home.dart';
import 'package:bookverse/features/home/presentation/robot_world.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/site_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../home/presentation/home_screen.dart' show SectionCard, classicHomeProvider;
import '../../../core/widgets/book_cover.dart';
import '../domain/book.dart';
import 'book_card.dart';
import '../data/catalog_repository.dart';
import '../../../core/animations/motion.dart';

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: BackAwareAppBar(title: SpaceText(bvT('All categories'))),
    body: ref
        .watch(categoriesProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(categoriesProvider)),
          data: (cats) => GridView.builder(
            padding: const EdgeInsets.all(20),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 230,
              mainAxisExtent: 250,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
            ),
            itemCount: cats.length,
            itemBuilder: (_, i) => SectionCard(section: cats[i], index: i),
          ),
        ),
  );
}

/// Section page: every book of one field, story genre or author.
class CategoryScreen extends ConsumerStatefulWidget {
  const CategoryScreen({super.key, required this.slug});
  final String slug;

  @override
  ConsumerState<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends ConsumerState<CategoryScreen> {
  String _sort = 'popular';
  String _q = '';
  bool get _grid => ref.watch(classicHomeProvider);

  @override
  Widget build(BuildContext context) {
    final cats = ref.watch(categoriesProvider).value ?? const <Category>[];
    final cat = cats.where((c) => c.slug == widget.slug).firstOrNull;
    final color = AppColors.fromHex(cat?.colorHex);
    final books = ref.watch(sectionBooksProvider(widget.slug));
    return Scaffold(
      body: books.when(
        loading: () => GridView.builder(
          padding: const EdgeInsets.fromLTRB(16, 250, 16, 16),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: 190, childAspectRatio: 0.48, crossAxisSpacing: 14, mainAxisSpacing: 18),
          itemCount: 10,
          itemBuilder: (_, _) => const ShimmerBox(height: 300),
        ),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(sectionBooksProvider(widget.slug))),
        data: (all) {
          var list = all.toList();
          if (_q.isNotEmpty) {
            final q = _q.toLowerCase();
            list = list.where((b) => b.title.toLowerCase().contains(q) || b.authors.any((a) => a.toLowerCase().contains(q))).toList();
          }
          switch (_sort) {
            case 'az':
              list.sort((a, b) => a.title.compareTo(b.title));
            case 'price_low':
              list.sort((a, b) => a.hard.selling.compareTo(b.hard.selling));
            case 'price_high':
              list.sort((a, b) => b.hard.selling.compareTo(a.hard.selling));
            case 'discount':
              list.sort((a, b) => b.hard.discountPercent.compareTo(a.hard.discountPercent));
            default:
              list.sort((a, b) => b.popularity.compareTo(a.popularity));
          }
          // Robot World: the section's books are portals on the Earth map too.
          if (spaceVariant.value.id == 'robot_world' && !_grid && list.isNotEmpty) {
            final zones = <SpaceGroup>[
              for (var g = 0; g * 12 < list.length; g++)
                SpaceGroup('b$g', 'Books ${g * 12 + 1}–${math.min(list.length, g * 12 + 12)}', Icons.auto_stories_rounded, [
                  for (var j = g * 12; j < math.min(list.length, g * 12 + 12); j++) SpaceItem.book(list[j], j),
                ]),
            ];
            return LayoutBuilder(
              builder: (context, box) => Stack(children: [
                RobotWorld(title: cat?.name ?? 'Books', height: box.maxHeight, zones: zones, avatar: ref.watch(configProvider).worldAvatar, scene: 'cat/${widget.slug}'),
                Positioned(
                  top: 8,
                  right: 8,
                  child: SafeArea(
                    child: Row(children: [
                      IconButton.filledTonal(tooltip: bvT('Show as grid'), onPressed: () => ref.read(classicHomeProvider.notifier).set(true), icon: const Icon(Icons.grid_view_rounded)),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(tooltip: bvT('Back'), onPressed: () => context.canPop() ? context.pop() : context.go('/home'), icon: const Icon(Icons.arrow_back_rounded)),
                    ]),
                  ),
                ),
              ]),
            );
          }
          return CustomScrollView(
            slivers: [
              SliverAppBar(
                pinned: true,
                expandedHeight: 230,
                backgroundColor: color,
                foregroundColor: Colors.white,
                flexibleSpace: FlexibleSpaceBar(
                  title: SpaceText(cat?.name ?? 'Books', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                  background: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.6)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
                    ),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 56),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    cat?.kind == 'author' ? 'AUTHOR' : (cat?.kind == 'genre' ? 'STORIES' : 'FIELD'),
                                    style: const TextStyle(color: Colors.white60, letterSpacing: 2, fontSize: 11, fontWeight: FontWeight.w700),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(bvT('${all.length} real books · every PDF is the complete book'),
                                    style: const TextStyle(color: Colors.white70),
                                  ),
                                ],
                              ),
                            ),
                            if (cat?.coverUrl != null)
                              Transform.rotate(
                                angle: 0.06,
                                child: BookCover(url: cat!.coverUrl, title: cat.coverTitle ?? cat.name, width: 86, height: 126, radius: 6),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                  child: TextField(
                    decoration: InputDecoration(
                      hintText: 'Search in ${cat?.name ?? 'this section'}',
                      prefixIcon: const Icon(Icons.search_rounded),
                    ),
                    onChanged: (v) => setState(() => _q = v.trim()),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 50,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    children: [
                      for (final (k, l) in const [
                        ('popular', 'Popular'),
                        ('az', 'A–Z'),
                        ('discount', 'Biggest discount'),
                        ('price_low', 'Price: low to high'),
                        ('price_high', 'Price: high to low'),
                      ])
                        Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(label: Text(l), selected: _sort == k, onSelected: (_) => setState(() => _sort = k)),
                        ),
                    ],
                  ),
                ),
              ),
              if (list.isNotEmpty && spaceStyle.value != null)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
                    child: Row(children: [
                      Expanded(child: SpaceText(bvT('All ${list.length} books'), style: Theme.of(context).textTheme.titleLarge)),
                      TextButton.icon(
                        onPressed: () => ref.read(classicHomeProvider.notifier).set(!_grid),
                        icon: Icon(_grid ? Icons.public_rounded : Icons.grid_view_rounded),
                        label: Text(bvT(_grid ? 'Back to 3D space' : 'Show as grid')),
                      ),
                    ]),
                  ),
                ),
              if (list.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(icon: Icons.menu_book_rounded, title: bvT('No books found'), message: bvT('Try another search.')),
                )
              else if (spaceStyle.value != null && !_grid)
                // every book of the section orbits inside the 3D space, 36 per explorer
                SliverPadding(
                  padding: const EdgeInsets.only(bottom: 120),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, c) {
                        final chunk = list.skip(c * 36).take(36).toList();
                        final groups = <SpaceGroup>[];
                        for (var g = 0; g * 12 < chunk.length; g++) {
                          final part = chunk.skip(g * 12).take(12).toList();
                          final from = c * 36 + g * 12 + 1;
                          groups.add(SpaceGroup('g$c-$g', 'Books $from–${from + part.length - 1}', Icons.auto_stories_rounded,
                              [for (var j = 0; j < part.length; j++) SpaceItem.book(part[j], from - 1 + j)]));
                        }
                        return Padding(
                          padding: const EdgeInsets.only(top: 10, bottom: 10),
                          child: SpaceExplorer(
                            key: ValueKey('sx-$c-${list.length}-$_sort-$_q'),
                            mode: SpaceMode.values[spaceStyle.value!.index],
                            height: (MediaQuery.sizeOf(context).height * 0.55).clamp(340.0, 560.0),
                            enterLabel: 'Open',
                            groups: groups,
                          ),
                        );
                      },
                      childCount: (list.length / 36).ceil(),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                  sliver: SliverLayoutBuilder(
                    builder: (context, c) {
                      final cols = (c.crossAxisExtent / 190).floor().clamp(2, 7);
                      return SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: cols,
                          childAspectRatio: 0.48,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 18,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (_, i) => Entrance3D(index: i, child: BookCard(book: list[i], heroPrefix: 'sec-${widget.slug}-$i')),
                          childCount: list.length,
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
