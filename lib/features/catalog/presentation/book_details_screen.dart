import 'package:cached_network_image/cached_network_image.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../social/social_screens.dart' show shareBookWithFriend;

import '../../../core/animations/motion.dart';
import '../../../core/config/env.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/themes.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/auth_prompt.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fly_to_cart.dart';
import '../../../core/widgets/price_widgets.dart';
import '../../assistant/data/assistant_repository.dart';
import '../../cart/data/cart_repository.dart';
import '../../library/data/library_repository.dart';
import '../../library/data/pdf_download.dart';
import '../../wishlist/data/wishlist_repository.dart';
import '../data/catalog_repository.dart';
import '../domain/book.dart';
import 'book_card.dart';
import 'format_selector.dart';
import 'reviews_section.dart';

class BookDetailsScreen extends ConsumerStatefulWidget {
  const BookDetailsScreen({super.key, required this.bookId, this.heroTag});
  final String bookId;
  final String? heroTag;

  @override
  ConsumerState<BookDetailsScreen> createState() => _BookDetailsScreenState();
}

class _BookDetailsScreenState extends ConsumerState<BookDetailsScreen> {
  BookFormat? _format;
  int _qty = 1;
  bool _busy = false;
  Color? _bg;
  final _coverKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    ref.read(catalogRepositoryProvider).trackView(widget.bookId);
  }

  Future<void> _extractColor(Book b) async {
    if (_bg != null || b.coverUrl == null) return;
    try {
      final scheme = await ColorScheme.fromImageProvider(provider: CachedNetworkImageProvider(b.coverUrl!));
      if (mounted) setState(() => _bg = scheme.primary);
    } catch (_) {
      if (mounted) setState(() => _bg = AppColors.secondary);
    }
  }

  BookFormat _effective(Book b) => _format ?? (b.inStock ? BookFormat.hard : BookFormat.pdf);

  Future<bool> _add(Book b, {bool silent = false}) async {
    if (!await requireSignIn(context, ref, reason: 'buy this book')) return false;
    final f = _effective(b);
    if (!mounted) return false;
    if (f == BookFormat.hard && !b.inStock) {
      showAppSnack(context, 'The hard copy is out of stock. Add it to your wishlist for a back-in-stock alert.', error: true);
      return false;
    }
    setState(() => _busy = true);
    try {
      if (!silent && mounted) flyToCart(context, _coverKey, coverUrl: b.coverUrl, title: b.title);
      await ref.read(cartProvider.notifier).add(b.id, f, qty: _qty);
      if (mounted && !silent) showAppSnack(context, '${f.label} added to cart', actionLabel: bvT('View cart'), onAction: () => context.push('/cart'));
      return true;
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(bookProvider(widget.bookId));
    return async.when(
      loading: () => Scaffold(
        appBar: AppBar(),
        body: const Center(child: CircularProgressIndicator()),
      ),
      error: (e, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(error: e, onRetry: () => ref.invalidate(bookProvider(widget.bookId))),
      ),
      data: (b) {
        _extractColor(b);
        return _body(b);
      },
    );
  }

  Widget _body(Book b) {
    final t = Theme.of(context).textTheme;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final owns = ref.watch(ownsPdfProvider(b.id));
    final f = _effective(b);
    final price = b.pricing.of(f);
    final bg = _bg ?? AppColors.secondary;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final wished = ref.watch(isWishlistedProvider(b.id));

    final spec = BookVerseStyle.of(context);
    final coverW = wide ? 240.0 : 190.0;
    final flatCover = const {CardFrame.flat, CardFrame.market, CardFrame.editorial, CardFrame.poster, CardFrame.gold, CardFrame.neon}.contains(spec.frame);
    final coverWidget = KeyedSubtree(
      key: _coverKey,
      child: flatCover
          ? Container(
              width: coverW,
              height: coverW / 0.68,
              padding: frameInset(spec.frame),
              decoration: coverDecoration(spec),
              child: BookCover(url: b.coverUrl, title: b.title, radius: coverRadius(spec), heroTag: widget.heroTag),
            )
          : Book3D(coverUrl: b.coverUrl, title: b.title, width: coverW, heroTag: widget.heroTag),
    );
    // Dramatic themes get a blurred full-width backdrop of the cover.
    final backdrop = const {CardFrame.poster, CardFrame.gold, CardFrame.glass, CardFrame.neon}.contains(spec.frame);
    final hero = AnimatedContainer(
      duration: Motion.of(context, const Duration(milliseconds: 700)),
      width: double.infinity,
      padding: EdgeInsets.only(top: MediaQuery.paddingOf(context).top + 56, bottom: 24),
      decoration: BoxDecoration(
        image: backdrop && b.coverUrl != null ? DecorationImage(image: NetworkImage(b.coverUrl!), fit: BoxFit.cover, opacity: 0.22) : null,
        border: spec.frame == CardFrame.editorial ? const Border(bottom: BorderSide(color: Colors.black87, width: 2)) : null,
        gradient: spec.frame == CardFrame.editorial || spec.frame == CardFrame.flat
            ? null
            : LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  bg.withValues(alpha: dark ? 0.55 : 0.35),
                  dark ? AppColors.darkBackground : AppColors.background,
                ],
              ),
      ),
      child: Center(child: coverWidget),
    );

    final info = Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in b.categories) ActionChip(label: Text(c), onPressed: () => context.push('/category/${b.categorySlugs[b.categories.indexOf(c)]}')),
              if (b.isDemoPrice) Chip(label: Text(bvT('Demo pricing')), avatar: Icon(Icons.info_outline_rounded, size: 16)),
            ],
          ),
          const SizedBox(height: 10),
          Text(b.title, style: t.headlineMedium),
          const SizedBox(height: 4),
          InkWell(
            onTap: () => context.push('/search?author=${Uri.encodeComponent(b.authors.firstOrNull ?? '')}'),
            child: Text(bvT('by ${b.authorLine}'),
              style: t.titleMedium?.copyWith(color: AppColors.secondary, fontWeight: FontWeight.w500),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              RatingStars(rating: b.rating, size: 18),
              const SizedBox(width: 8),
              Text('${b.rating.toStringAsFixed(1)} · ${b.reviewCount} ${b.reviewCount == 1 ? 'review' : 'reviews'}', style: t.bodyMedium),
            ],
          ),
          const SizedBox(height: 22),
          FormatSelector(
            book: b,
            selected: f,
            ownsPdf: owns,
            onChanged: (v) => setState(() {
              _format = v;
              if (v == BookFormat.pdf) _qty = 1;
            }),
          ),
          const SizedBox(height: 20),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: PriceBlock(price: price, label: f == BookFormat.hard ? 'HARD COPY' : 'SOFT COPY (PDF)'),
                  ),
                  if (f == BookFormat.hard) _QtyStepper(value: _qty, max: b.stock.clamp(1, 20), onChanged: (v) => setState(() => _qty = v)),
                ],
              ),
            ),
          ),
          if (b.isDemoPrice)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(bvT('Reference prices on this demo store are illustrative and not verified retail prices.'),
                style: t.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ),
          if (!wide) const SizedBox(height: 8) else ...[const SizedBox(height: 16), _actions(b, owns, f)],
          const SizedBox(height: 18),
          if (b.freeRead && !owns)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: FilledButton.tonalIcon(
                onPressed: () => context.push('/read-free/${b.id}'),
                icon: const Icon(Icons.auto_stories_rounded),
                label: Text(bvT('Read for Free – complete book online')),
              ),
            ),
          Row(
            children: [
              if (b.hasSample)
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => context.push('/sample/${b.id}'),
                    icon: const Icon(Icons.chrome_reader_mode_rounded),
                    label: Text(bvT('Read sample')),
                  ),
                ),
              if (b.hasSample) const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => SharePlus.instance.share(ShareParams(text: '${b.title} by ${b.authorLine} on BookVerse – ${Env.liveUrl}/book/${b.id}')),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: Text(bvT('Share')),
                ),
              ),
              const SizedBox(width: 10),
              IconButton.outlined(
                tooltip: bvT('Send to a friend'),
                onPressed: () => shareBookWithFriend(context, ref, bookId: b.id, title: b.title),
                icon: const Icon(Icons.send_rounded),
              ),
            ],
          ),
          const SizedBox(height: 26),
          Text(bvT('About this book'), style: t.titleLarge),
          const SizedBox(height: 8),
          _ExpandableText(b.description ?? 'No description available.'),
          if (b.aiSummaryAllowed) _AiSummary(bookId: b.id),
          const SizedBox(height: 22),
          Text(bvT('Details'), style: t.titleLarge),
          const SizedBox(height: 8),
          _DetailsTable(
            rows: {
              'Publisher': b.publisher,
              'ISBN-13': b.isbn13,
              'Published': b.publicationYear?.toString(),
              'Pages': b.pages?.toString(),
              'Language': b.language,
              'Genre': b.categories.join(', '),
              'PDF rights': switch (b.pdfRights) {
                'public_domain' => 'Public domain',
                'licensed' => 'Licensed',
                'demo_placeholder' => 'Demo file',
                _ => null,
              },
            },
          ),
        ],
      ),
    );

    final similar = ref.watch(similarBooksProvider(b));
    final together = ref.watch(boughtTogetherProvider(b));

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        leading: backFallbackLeading(context, '/home'),
        actions: [
          HeartButton(
            active: wished,
            onTap: () async {
              if (!await requireSignIn(context, ref, reason: 'save to your wishlist')) return;
              await ref.read(wishlistProvider.notifier).toggle(b);
            },
          ),
          const SizedBox(width: 6),
          IconButton(
            onPressed: () => context.push('/cart'),
            icon: CountBadge(count: ref.watch(cartCountProvider), child: const Icon(Icons.shopping_bag_outlined)),
          ),
        ],
      ),
      bottomNavigationBar: wide ? null : _stickyBar(b, owns, f, price),
      body: CustomScrollView(
        slivers: [
          if (wide)
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1200),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 4, child: hero),
                      Expanded(
                        flex: 6,
                        child: Padding(padding: const EdgeInsets.only(top: 80), child: info),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else ...[
            SliverToBoxAdapter(child: hero),
            SliverToBoxAdapter(child: info),
          ],
          SliverToBoxAdapter(child: ReviewsSection(book: b)),
          SliverToBoxAdapter(
            child: together.when(
              data: (list) => list.isEmpty ? const SizedBox.shrink() : _BoughtTogether(book: b, others: list),
              loading: () => const SizedBox.shrink(),
              error: (_, _) => const SizedBox.shrink(),
            ),
          ),
          SliverToBoxAdapter(
            child: similar.when(
              data: (list) => list.isEmpty
                  ? const SizedBox.shrink()
                  : Column(
                      children: [
                        SectionHeader(title: bvT('Similar books')),
                        BookShelf(books: list, heroPrefix: 'similar-${b.id}'),
                      ],
                    ),
              loading: () => const ShelfShimmer(),
              error: (_, _) => const SizedBox.shrink(),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 40)),
        ],
      ),
    );
  }

  Widget _actions(Book b, bool owns, BookFormat f) {
    if (f == BookFormat.pdf && owns) {
      return Row(
        children: [
          Expanded(
            child: FilledButton.icon(
              onPressed: () => context.push('/reader/${b.id}'),
              icon: const Icon(Icons.auto_stories_rounded),
              label: Text(bvT('Read now')),
            ),
          ),
          if (b.hasEpub) ...[
            const SizedBox(width: 10),
            IconButton.outlined(tooltip: bvT('Read as EPUB'), onPressed: () => context.push('/epub/${b.id}'), icon: const Icon(Icons.chrome_reader_mode_rounded)),
          ],
          const SizedBox(width: 10),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () async {
                try {
                  await downloadPdf(ref.read(libraryRepositoryProvider), b.id);
                  if (mounted) showAppSnack(context, 'Downloading "${b.title}.pdf"…');
                } catch (e) {
                  if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
                }
              },
              icon: const Icon(Icons.download_rounded),
              label: Text(bvT('Download PDF')),
            ),
          ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _busy ? null : () => _add(b),
            icon: const Icon(Icons.add_shopping_cart_rounded),
            label: Text(bvT('Add to cart')),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: FilledButton(
            onPressed: _busy
                ? null
                : () async {
                    if (await _add(b, silent: true) && mounted) context.push('/checkout');
                  },
            child: Text(bvT('Buy now')),
          ),
        ),
      ],
    );
  }

  Widget _stickyBar(Book b, bool owns, BookFormat f, FormatPrice price) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.paddingOf(context).bottom),
      decoration: BoxDecoration(
        color: dark ? AppColors.darkSurface : Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 20, offset: const Offset(0, -4))],
      ),
      child: Row(
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(f == BookFormat.hard ? 'Hard copy × $_qty' : 'PDF', style: TextStyle(fontSize: 12, color: AppColors.muted)),
              AnimatedSwitcher(
                duration: Motion.of(context),
                child: Text(
                  Money.pkr(price.selling * dec(f == BookFormat.hard ? _qty : 1)),
                  key: ValueKey('$f$_qty'),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(width: 16),
          Expanded(child: _actions(b, owns, f)),
        ],
      ),
    );
  }
}

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({required this.value, required this.max, required this.onChanged});
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(tooltip: bvT('Decrease'), onPressed: value > 1 ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_rounded)),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
          child: Text(bvT('$value'),
            key: ValueKey(value),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
          ),
        ),
        IconButton(tooltip: bvT('Increase'), onPressed: value < max ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_rounded)),
      ],
    ),
  );
}

class _ExpandableText extends StatefulWidget {
  const _ExpandableText(this.text);
  final String text;

  @override
  State<_ExpandableText> createState() => _ExpandableTextState();
}

class _ExpandableTextState extends State<_ExpandableText> {
  bool _open = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      AnimatedSize(
        duration: Motion.of(context, Motion.slow),
        curve: Motion.emphasized,
        alignment: Alignment.topCenter,
        child: Text(widget.text, maxLines: _open ? null : 4, overflow: _open ? null : TextOverflow.fade, style: const TextStyle(height: 1.55)),
      ),
      if (widget.text.length > 220) TextButton(onPressed: () => setState(() => _open = !_open), child: Text(_open ? 'Show less' : 'Read more')),
    ],
  );
}

class _DetailsTable extends StatelessWidget {
  const _DetailsTable({required this.rows});
  final Map<String, String?> rows;

  @override
  Widget build(BuildContext context) {
    final entries = rows.entries.where((e) => e.value != null && e.value!.isNotEmpty).toList();
    return Card(
      child: Column(
        children: [
          for (var i = 0; i < entries.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  SizedBox(
                    width: 110,
                    child: Text(entries[i].key, style: TextStyle(color: AppColors.muted)),
                  ),
                  Expanded(
                    child: SelectableText(entries[i].value!, style: const TextStyle(fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
            if (i < entries.length - 1) const Divider(),
          ],
        ],
      ),
    );
  }
}

class _AiSummary extends ConsumerStatefulWidget {
  const _AiSummary({required this.bookId});
  final String bookId;

  @override
  ConsumerState<_AiSummary> createState() => _AiSummaryState();
}

class _AiSummaryState extends ConsumerState<_AiSummary> {
  String? _text;
  bool _busy = false;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Card(
      color: AppColors.secondary.withValues(alpha: 0.06),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: AppColors.secondary),
                const SizedBox(width: 8),
                Text(bvT('AI summary'), style: Theme.of(context).textTheme.titleMedium),
                const Spacer(),
                if (_text == null)
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () async {
                            setState(() => _busy = true);
                            try {
                              final s = await ref.read(assistantRepositoryProvider).summary(widget.bookId);
                              setState(() => _text = s);
                            } catch (e) {
                              if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                            } finally {
                              if (mounted) setState(() => _busy = false);
                            }
                          },
                    child: Text(_busy ? 'Thinking…' : 'Generate'),
                  ),
              ],
            ),
            AnimatedSize(
              duration: Motion.of(context, Motion.slow),
              child: _text == null
                  ? Text(bvT('A short, spoiler-free overview based on the book metadata.'), style: TextStyle(color: AppColors.muted))
                  : Text(_text!, style: const TextStyle(height: 1.5)),
            ),
          ],
        ),
      ),
    ),
  );
}

class _BoughtTogether extends ConsumerWidget {
  const _BoughtTogether({required this.book, required this.others});
  final Book book;
  final List<Book> others;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final all = [book, ...others.take(2)];
    final total = all.fold(dec(0), (s, b) => s + (b.inStock ? b.hard.selling : b.pdf.selling));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionHeader(title: bvT('Frequently bought together')),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < all.length; i++) ...[
                        Expanded(
                          child: AspectRatio(
                            aspectRatio: 0.68,
                            child: BookCover(url: all[i].coverUrl, title: all[i].title),
                          ),
                        ),
                        if (i < all.length - 1) const Padding(padding: EdgeInsets.symmetric(horizontal: 6), child: Icon(Icons.add_rounded)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(bvT('Total ${Money.pkr(total)}'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      FilledButton(
                        onPressed: () async {
                          if (!await requireSignIn(context, ref, reason: 'buy these books')) return;
                          try {
                            for (final b in all) {
                              await ref.read(cartRepositoryProvider).add(b.id, b.inStock ? BookFormat.hard : BookFormat.pdf);
                            }
                            await ref.read(cartProvider.notifier).refresh();
                            if (context.mounted) showAppSnack(context, 'All ${all.length} books added to cart');
                          } catch (e) {
                            if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                          }
                        },
                        child: Text(bvT('Add all')),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
