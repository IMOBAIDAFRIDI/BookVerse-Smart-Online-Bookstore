import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import '../../../core/animations/card_fx.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/common.dart';
import '../data/library_repository.dart';
import '../data/pdf_download.dart';
import '../../../core/animations/motion.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  String _filter = 'all';

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(isSignedInProvider)) {
      return Scaffold(
        appBar: AppBar(title: SpaceText(bvT('My Library'))),
        body: EmptyState(
          icon: Icons.auto_stories_outlined,
          title: bvT('Your digital library'),
          message: bvT('Sign in to read the PDFs you own on any device.'),
          actionLabel: bvT('Sign in'),
          onAction: () => context.push('/login?from=/library'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: SpaceText(bvT('My Library')),
        actions: [IconButton(tooltip: bvT('Reading stats'), onPressed: () => context.push('/profile/goals'), icon: const Icon(Icons.insights_rounded))],
      ),
      body: ref
          .watch(libraryProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(libraryProvider)),
            data: (all) {
              if (all.isEmpty) {
                return EmptyState(
                  icon: Icons.auto_stories_outlined,
                  title: bvT('No PDFs yet'),
                  message: bvT('PDFs you buy appear here instantly after payment – always at half the hard-copy price.'),
                  actionLabel: bvT('Browse PDFs'),
                  onAction: () => context.push('/search?pdf=1'),
                );
              }
              final list = switch (_filter) {
                'reading' => all.where((e) => !e.completed && e.percent > 0).toList(),
                'done' => all.where((e) => e.completed).toList(),
                'new' => all.where((e) => e.percent == 0).toList(),
                _ => all,
              };
              return Column(
                children: [
                  SizedBox(
                    height: 52,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      children: [
                        for (final (k, l) in const [('all', 'All'), ('reading', 'Reading'), ('new', 'Not started'), ('done', 'Finished')])
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(label: Text(l), selected: _filter == k, onSelected: (_) => setState(() => _filter = k)),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: () async => ref.invalidate(libraryProvider),
                      child: GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 190,
                          childAspectRatio: 0.5,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 16,
                        ),
                        itemCount: list.length,
                        itemBuilder: (_, i) => Entrance3D(index: i, child: _LibraryCard(entry: list[i])),
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
    );
  }
}

class _LibraryCard extends ConsumerWidget {
  const _LibraryCard({required this.entry});
  final LibraryEntry entry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = entry.book;
    return CardFx(radius: 14, child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => context.push('/reader/${b.id}'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AspectRatio(
            aspectRatio: 0.68,
            child: BookCover(url: b.coverUrl, title: b.title, radius: 12, heroTag: 'lib-${b.id}'),
          ),
          const SizedBox(height: 8),
          Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
          if (b.hasEpub)
            TextButton.icon(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero),
              onPressed: () => context.push('/epub/${b.id}'),
              icon: const Icon(Icons.chrome_reader_mode_rounded, size: 16),
              label: const Text('EPUB'),
            ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(value: entry.percent / 100, minHeight: 5, color: entry.completed ? AppColors.success : AppColors.secondary),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                child: Text(
                  entry.completed ? 'Finished ✓' : '${entry.percent.toStringAsFixed(0)}% read',
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              PopupMenuButton<String>(
                padding: EdgeInsets.zero,
                iconSize: 18,
                onSelected: (v) async {
                  if (v == 'download') {
                    try {
                      await downloadPdf(ref.read(libraryRepositoryProvider), b.id);
                      if (context.mounted) showAppSnack(context, 'Downloading "${b.title}.pdf"…');
                    } catch (e) {
                      if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                    }
                  } else if (v == 'details') {
                    context.push('/book/${b.id}');
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: 'download', child: Text(bvT('Download PDF'))),
                  PopupMenuItem(value: 'details', child: Text(bvT('Book details'))),
                ],
              ),
            ],
          ),
        ],
      ),
    ));
  }
}
