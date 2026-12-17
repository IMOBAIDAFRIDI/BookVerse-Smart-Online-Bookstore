import 'package:bookverse/core/animations/space_fx.dart';
import '../../../core/config/site_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/services/firebase_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/auth_prompt.dart';
import '../../../core/widgets/common.dart';
import '../data/catalog_repository.dart';
import '../domain/book.dart';

class ReviewsSection extends ConsumerStatefulWidget {
  const ReviewsSection({super.key, required this.book});
  final Book book;

  @override
  ConsumerState<ReviewsSection> createState() => _ReviewsSectionState();
}

class _ReviewsSectionState extends ConsumerState<ReviewsSection> {
  String _sort = 'recent';
  int? _stars;

  void _reload() {
    ref.invalidate(reviewsProvider((widget.book.id, _sort, _stars)));
    ref.invalidate(ratingDistributionProvider(widget.book.id));
    ref.invalidate(bookProvider(widget.book.id));
    // The server adds the reviewer's name and "verified purchase" a few seconds later.
    Future<void>.delayed(const Duration(seconds: 4), () {
      if (mounted) ref.invalidate(reviewsProvider((widget.book.id, _sort, _stars)));
    });
  }

  Future<void> _write([Review? existing]) async {
    if (!await requireSignIn(context, ref, reason: 'write a review')) return;
    if (!mounted) return;
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ReviewForm(bookId: widget.book.id, existing: existing),
    );
    if (saved == true) _reload();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(configProvider).feature('reviews')) return const SizedBox();
    final t = Theme.of(context).textTheme;
    final distAsync = ref.watch(ratingDistributionProvider(widget.book.id));
    final dist = distAsync.value ?? const {};
    final total = dist.values.fold(0, (a, b) => a + b);
    // Average from the live distribution, so a new review counts at once
    // (the stored book rating is refreshed by a server trigger a moment later).
    final avg = total == 0 ? (distAsync.hasValue ? 0.0 : widget.book.rating.toDouble()) : dist.entries.fold<int>(0, (a, e) => a + e.key * e.value) / total;
    final reviews = ref.watch(reviewsProvider((widget.book.id, _sort, _stars)));
    final me = ref.watch(currentUserProvider)?.uid;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('Ratings & reviews', style: t.titleLarge)),
              TextButton.icon(onPressed: () => _write(), icon: const Icon(Icons.rate_review_rounded), label: const Text('Write a review')),
            ],
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Column(
                    children: [
                      Text(avg.toStringAsFixed(1), style: t.displaySmall),
                      RatingStars(rating: avg, size: 16),
                      Text(total == 1 ? '1 rating' : '$total ratings', style: TextStyle(color: AppColors.muted, fontSize: 12)),
                    ],
                  ),
                  const SizedBox(width: 20),
                  Expanded(
                    child: Column(
                      children: [
                        for (var s = 5; s >= 1; s--)
                          InkWell(
                            onTap: () => setState(() => _stars = _stars == s ? null : s),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 3),
                              child: Row(
                                children: [
                                  Text(
                                    '$s',
                                    style: TextStyle(fontWeight: FontWeight.w700, color: _stars == s ? AppColors.secondary : null),
                                  ),
                                  Icon(Icons.star_rounded, size: 14, color: AppColors.accent),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: TweenAnimationBuilder<double>(
                                      tween: Tween(begin: 0, end: total == 0 ? 0 : (dist[s] ?? 0) / total),
                                      duration: Motion.of(context, const Duration(milliseconds: 700)),
                                      curve: Curves.easeOutCubic,
                                      builder: (_, v, _) => ClipRRect(
                                        borderRadius: BorderRadius.circular(6),
                                        child: LinearProgressIndicator(value: v, minHeight: 8, color: AppColors.accent, backgroundColor: Theme.of(context).brightness == Brightness.dark ? AppColors.borderDark : AppColors.border),
                                      ),
                                    ),
                                  ),
                                  SizedBox(
                                    width: 30,
                                    child: Text(
                                      '${dist[s] ?? 0}',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(color: AppColors.muted, fontSize: 12),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final (k, l) in const [('recent', 'Most recent'), ('helpful', 'Most helpful'), ('highest', 'Highest'), ('lowest', 'Lowest')])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(label: Text(l), selected: _sort == k, onSelected: (_) => setState(() => _sort = k)),
                  ),
                if (_stars != null) InputChip(label: Text('$_stars stars'), onDeleted: () => setState(() => _stars = null)),
              ],
            ),
          ),
          const SizedBox(height: 8),
          reviews.when(
            loading: () => const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (e, _) => ErrorView(error: e, onRetry: _reload),
            data: (list) => list.isEmpty
                ? Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text('No reviews yet – be the first to share your thoughts.', style: TextStyle(color: AppColors.muted)),
                  )
                : Column(
                    children: [for (final r in list) _ReviewTile(review: r, mine: r.userId == me, onEdit: () => _write(r), onChanged: _reload)],
                  ),
          ),
        ],
      ),
    );
  }
}

class _ReviewTile extends ConsumerWidget {
  const _ReviewTile({required this.review, required this.mine, required this.onEdit, required this.onChanged});
  final Review review;
  final bool mine;
  final VoidCallback onEdit;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.read(catalogRepositoryProvider);
    Future<void> run(Future<void> Function() f, [String? ok]) async {
      try {
        await f();
        onChanged();
        if (ok != null && context.mounted) showAppSnack(context, ok);
      } catch (e) {
        if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
      }
    }

    return SpaceEntrance(child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(radius: 16, child: Text((review.authorName ?? 'R')[0])),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(review.authorName ?? 'Reader', style: const TextStyle(fontWeight: FontWeight.w700)),
                        ),
                        if (review.verified) ...[
                          const SizedBox(width: 6),
                          Icon(Icons.verified_rounded, size: 15, color: AppColors.success),
                          Text(
                            ' Verified purchase',
                            style: TextStyle(fontSize: 11.5, color: AppColors.success, fontWeight: FontWeight.w600),
                          ),
                        ],
                        if (review.isDemo) Text('  · Demo review', style: TextStyle(fontSize: 11, color: AppColors.muted)),
                      ],
                    ),
                    Text(DateFormat.yMMMd().format(review.createdAt), style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                onSelected: (v) async {
                  if (v == 'edit') onEdit();
                  if (v == 'delete') {
                    await run(() => repo.deleteReview(review.id), 'Review deleted');
                    return;
                  }
                  if (v == 'report' && context.mounted) {
                    if (!await requireSignIn(context, ref, reason: 'report a review')) return;
                    await run(() => repo.reportReview(review.id, 'Inappropriate content'), 'Thanks – our moderators will take a look');
                  }
                },
                itemBuilder: (_) => [
                  if (mine) const PopupMenuItem(value: 'edit', child: Text('Edit')),
                  if (mine) const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  if (!mine) const PopupMenuItem(value: 'report', child: Text('Report')),
                ],
              ),
            ],
          ),
          const SizedBox(height: 6),
          RatingStars(rating: review.rating.toDouble()),
          if (review.title != null && review.title!.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(review.title!, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          if (review.body != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(review.body!, style: const TextStyle(height: 1.45)),
            ),
          TextButton.icon(
            onPressed: mine
                ? null
                : () async {
                    if (!await requireSignIn(context, ref, reason: 'like reviews')) return;
                    await run(() => repo.toggleLike(review));
                  },
            icon: Icon(review.likedByMe ? Icons.thumb_up_alt_rounded : Icons.thumb_up_alt_outlined, size: 18),
            label: Text('Helpful (${review.likes})'),
          ),
          const Divider(),
        ],
      ),
    ));
  }
}

class _ReviewForm extends ConsumerStatefulWidget {
  const _ReviewForm({required this.bookId, this.existing});
  final String bookId;
  final Review? existing;

  @override
  ConsumerState<_ReviewForm> createState() => _ReviewFormState();
}

class _ReviewFormState extends ConsumerState<_ReviewForm> {
  late int _rating = widget.existing?.rating ?? 0;
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _body = TextEditingController(text: widget.existing?.body);
  bool _busy = false;
  String? _error;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(widget.existing == null ? 'Write a review' : 'Edit your review', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                tooltip: '$i stars',
                iconSize: 38,
                onPressed: () => setState(() => _rating = i),
                icon: AnimatedScale(
                  scale: _rating >= i ? 1.12 : 1,
                  duration: Motion.of(context, Motion.fast),
                  child: Icon(_rating >= i ? Icons.star_rounded : Icons.star_outline_rounded, color: AppColors.accent),
                ),
              ),
          ],
        ),
        TextField(
          controller: _title,
          decoration: const InputDecoration(labelText: 'Title (optional)'),
          maxLength: 120,
        ),
        TextField(
          controller: _body,
          decoration: const InputDecoration(labelText: 'Your review'),
          maxLines: 4,
          maxLength: 4000,
        ),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(_error!, style: const TextStyle(color: Color(0xFFFCA5A5), fontWeight: FontWeight.w600)),
          ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: _rating == 0 || _busy
              ? null
              : () async {
                  setState(() {
                    _busy = true;
                    _error = null;
                  });
                  try {
                    await ref
                        .read(catalogRepositoryProvider)
                        .upsertReview(bookId: widget.bookId, rating: _rating, title: _title.text.trim(), body: _body.text.trim());
                    if (context.mounted) Navigator.pop(context, true);
                  } catch (e) {
                    // shown inside the sheet – a snackbar would be hidden behind it
                    if (mounted) setState(() => _error = AppException.from(e).message);
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: const Text('Submit review'),
        ),
      ],
    ),
  );
}
