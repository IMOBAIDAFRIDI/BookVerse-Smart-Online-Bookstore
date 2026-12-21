import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import '../../../core/animations/card_fx.dart';
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../catalog/data/search_engine.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/animations/motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/price_widgets.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../catalog/presentation/book_card.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initial = const SearchFilters(), this.startVoice = false, this.title});
  final SearchFilters initial;
  final bool startVoice;
  final String? title;

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late SearchFilters _f = widget.initial;
  late final _q = TextEditingController(text: widget.initial.query);
  Timer? _debounce;
  List<Suggestion> _suggestions = [];
  List<String> _history = [];
  bool _grid = true;
  final _speech = SpeechToText();
  bool _listening = false;

  @override
  void initState() {
    super.initState();
    ref.read(catalogRepositoryProvider).searchHistory().then((h) => mounted ? setState(() => _history = h) : null).catchError((_) => null);
    if (widget.startVoice) WidgetsBinding.instance.addPostFrameCallback((_) => _voice());
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  void _onType(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      try {
        final s = await ref.read(catalogRepositoryProvider).suggestions(v);
        if (mounted) setState(() => _suggestions = s);
      } catch (_) {}
      if (mounted) setState(() => _f = _f.copyWith(query: v));
    });
  }

  void _submit(String v) {
    ref.read(catalogRepositoryProvider).saveSearch(v);
    setState(() {
      _suggestions = [];
      _f = _f.copyWith(query: v);
      if (!_history.contains(v) && v.isNotEmpty) _history = [v, ..._history];
    });
  }

  Future<void> _voice() async {
    final ok = await _speech.initialize(onError: (_) => setState(() => _listening = false));
    if (!ok) {
      if (mounted) showAppSnack(context, 'Voice search is not available on this device', error: true);
      return;
    }
    setState(() => _listening = true);
    await _speech.listen(
      listenOptions: SpeechListenOptions(partialResults: true),
      onResult: (r) {
        _q.text = r.recognizedWords;
        if (r.finalResult) {
          setState(() => _listening = false);
          _submit(r.recognizedWords);
        }
      },
    );
  }

  Future<void> _filters() async {
    final cats = ref.read(categoriesProvider).value ?? const [];
    final next = await showModalBottomSheet<SearchFilters>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FilterSheet(initial: _f, categories: cats),
    );
    if (next != null) setState(() => _f = next);
  }

  @override
  Widget build(BuildContext context) {
    final hasQuery = (_f.query ?? '').isNotEmpty || _f.activeCount > 0 || _f.sort != 'relevance';
    return Scaffold(
      appBar: AppBar(
        title: widget.title != null
            ? Text(widget.title!)
            : Hero(
                tag: 'search-bar',
                child: Material(
                  color: Colors.transparent,
                  child: TextField(
                    controller: _q,
                    autofocus: !widget.startVoice && widget.initial.query == null && widget.initial.activeCount == 0,
                    textInputAction: TextInputAction.search,
                    onChanged: _onType,
                    onSubmitted: _submit,
                    decoration: InputDecoration(
                      hintText: bvT('Title, author, ISBN, genre…'),
                      prefixIcon: const Icon(Icons.search_rounded),
                      contentPadding: const EdgeInsets.symmetric(vertical: 10),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (_q.text.isNotEmpty)
                            IconButton(
                              tooltip: bvT('Clear'),
                              onPressed: () => setState(() {
                                _q.clear();
                                _f = _f.copyWith(query: '');
                              }),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          IconButton(
                            tooltip: bvT('Voice search'),
                            onPressed: _voice,
                            icon: Icon(_listening ? Icons.mic_rounded : Icons.mic_none_rounded, color: _listening ? AppColors.discount : null),
                          ),
                          IconButton(tooltip: bvT('Scan barcode'), onPressed: () => context.push('/scan'), icon: const Icon(Icons.qr_code_scanner_rounded)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
      ),
      body: Column(
        children: [
          SizedBox(
            height: 52,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              scrollDirection: Axis.horizontal,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.tune_rounded, size: 18),
                  label: Text(_f.activeCount == 0 ? 'Filters' : 'Filters (${_f.activeCount})'),
                  onPressed: _filters,
                ),
                const SizedBox(width: 8),
                for (final (k, l) in const [
                  ('relevance', 'Relevance'),
                  ('popularity', 'Popular'),
                  ('newest', 'Newest'),
                  ('price_asc', 'Price ↑'),
                  ('price_desc', 'Price ↓'),
                  ('discount', 'Biggest discount'),
                  ('rating', 'Top rated'),
                ])
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(l),
                      selected: _f.sort == k,
                      onSelected: (_) => setState(() => _f = _f.copyWith(sort: k)),
                    ),
                  ),
                IconButton(
                  tooltip: _grid ? 'List view' : 'Grid view',
                  onPressed: () => setState(() => _grid = !_grid),
                  icon: Icon(_grid ? Icons.view_list_rounded : Icons.grid_view_rounded),
                ),
              ],
            ),
          ),
          if (_listening) LinearProgressIndicator(color: AppColors.discount),
          Expanded(
            child: AnimatedSwitcher(
              duration: Motion.of(context),
              child: _suggestions.isNotEmpty
                  ? _SuggestionList(
                      suggestions: _suggestions,
                      onPick: (s) {
                        if (s.bookId != null) {
                          context.push('/book/${s.bookId}');
                        } else if (s.kind == 'author') {
                          _q.text = s.label;
                          _submit(s.label);
                        } else {
                          _q.text = s.label;
                          _submit(s.label);
                        }
                      },
                    )
                  : !hasQuery
                  ? _History(
                      history: _history,
                      onPick: (h) {
                        _q.text = h;
                        _submit(h);
                      },
                      onClear: () async {
                        await ref.read(catalogRepositoryProvider).clearSearchHistory();
                        setState(() => _history = []);
                      },
                    )
                  : _Results(filters: _f, grid: _grid),
            ),
          ),
        ],
      ),
    );
  }
}

class _SuggestionList extends StatelessWidget {
  const _SuggestionList({required this.suggestions, required this.onPick});
  final List<Suggestion> suggestions;
  final ValueChanged<Suggestion> onPick;

  @override
  Widget build(BuildContext context) => ListView(
    children: [
      for (final s in suggestions)
        ListTile(
          leading: Icon(switch (s.kind) {
            'author' => Icons.person_rounded,
            'category' => Icons.category_rounded,
            _ => Icons.menu_book_rounded,
          }),
          title: SpaceText(s.label),
          subtitle: Text(s.kind[0].toUpperCase() + s.kind.substring(1)),
          onTap: () => onPick(s),
        ),
    ],
  );
}

class _History extends StatelessWidget {
  const _History({required this.history, required this.onPick, required this.onClear});
  final List<String> history;
  final ValueChanged<String> onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    const trending = ['Sherlock Holmes', 'Shakespeare', 'Python', 'JavaScript', 'Dracula', 'Calculus'];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (history.isNotEmpty) ...[
          Row(
            children: [
              Text(bvT('Recent searches'), style: Theme.of(context).textTheme.titleMedium),
              const Spacer(),
              TextButton(onPressed: onClear, child: Text(bvT('Clear'))),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final h in history) InputChip(avatar: const Icon(Icons.history_rounded, size: 16), label: Text(h), onPressed: () => onPick(h))],
          ),
          const SizedBox(height: 24),
        ],
        Text(bvT('Popular searches'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [for (final t in trending) ActionChip(avatar: const Icon(Icons.trending_up_rounded, size: 16), label: Text(t), onPressed: () => onPick(t))],
        ),
      ],
    );
  }
}

class _Results extends ConsumerWidget {
  const _Results({required this.filters, required this.grid});
  final SearchFilters filters;
  final bool grid;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(searchResultsProvider(filters))
        .when(
          loading: () => GridView.count(
            padding: const EdgeInsets.all(20),
            crossAxisCount: 2,
            childAspectRatio: 0.55,
            crossAxisSpacing: 14,
            mainAxisSpacing: 14,
            children: List.generate(4, (_) => const ShimmerBox()),
          ),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(searchResultsProvider(filters))),
          data: (books) {
            if (books.isEmpty) {
              return EmptyState(
                icon: Icons.search_off_rounded,
                title: bvT('No books found'),
                message: bvT('Try a different spelling, fewer filters or browse a category.'),
              );
            }
            if (!grid) {
              return ListView.separated(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                itemCount: books.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) => Entrance3D(index: i, child: _BudgetTag(book: books[i], filters: filters, child: BookListTile(book: books[i]))),
              );
            }
            return LayoutBuilder(
              builder: (context, c) {
                final cols = (c.maxWidth / 190).floor().clamp(2, 7);
                return GridView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    childAspectRatio: 0.48,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 18,
                  ),
                  itemCount: books.length,
                  itemBuilder: (_, i) => Entrance3D(index: i, child: _BudgetTag(book: books[i], filters: filters, child: BookCard(book: books[i], heroPrefix: 'search-$i'))),
                );
              },
            );
          },
        );
  }
}

/// Shows which format fits the price range when the customer did not choose a format.
class _BudgetTag extends StatelessWidget {
  const _BudgetTag({required this.book, required this.filters, required this.child});
  final Book book;
  final SearchFilters filters;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    if ((filters.minPrice == null && filters.maxPrice == null) || filters.hardOnly || filters.pdfOnly) return child;
    final f = SearchEngine.budgetFormats(book, filters);
    if (f.length != 1) return child;
    return Stack(children: [
      child,
      Positioned(
        left: 8,
        bottom: 8,
        child: Semantics(
          label: f.first == 'pdf' ? 'Only the PDF fits your budget' : 'Only the hard copy fits your budget',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: AppColors.success, borderRadius: BorderRadius.circular(8)),
            child: Text(bvT(f.first == 'pdf' ? 'PDF fits budget' : 'Hard copy fits budget'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ),
      ),
    ]);
  }
}

class BookListTile extends StatelessWidget {
  const BookListTile({super.key, required this.book, this.trailing});
  final Book book;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => CardFx(radius: 16, tilt: 0.05, child: Card(
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push('/book/${book.id}'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 72,
              height: 106,
              child: BookCover(url: book.coverUrl, title: book.title, radius: 8),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
                  Text(book.authorLine, style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
                  const SizedBox(height: 4),
                  RatingStars(rating: book.rating, count: book.reviewCount, size: 13),
                  const SizedBox(height: 6),
                  DualPriceRow(pricing: book.pricing),
                ],
              ),
            ),
            if (trailing != null) trailing! else if (book.discountPercent > 0) DiscountBadge(percent: book.discountPercent, compact: true),
          ],
        ),
      ),
    ),
  ));
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.initial, required this.categories});
  final SearchFilters initial;
  final List<Category> categories;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late SearchFilters f = widget.initial;
  late RangeValues _price = RangeValues(f.minPrice ?? 0, f.maxPrice ?? 10000);
  late final _author = TextEditingController(text: f.author);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      builder: (_, sc) => ListView(
        controller: sc,
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        children: [
          Row(
            children: [
              Text(bvT('Filters'), style: t.titleLarge),
              const Spacer(),
              TextButton(
                onPressed: () => Navigator.pop(context, SearchFilters(query: f.query, sort: f.sort)),
                child: Text(bvT('Reset')),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(bvT('Category'), style: t.titleSmall),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in widget.categories)
                FilterChip(
                  label: Text(c.name),
                  selected: f.category == c.slug,
                  onSelected: (s) => setState(() => f = f.copyWith(category: () => s ? c.slug : null)),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text('Price range (hard copy or PDF): Rs. ${_price.start.round()} – Rs. ${_price.end.round()}${_price.end >= 10000 ? '+' : ''}', style: t.titleSmall),
          RangeSlider(values: _price, min: 0, max: 10000, divisions: 100, onChanged: (v) => setState(() => _price = v)),
          Text(bvT('Minimum discount'), style: t.titleSmall),
          Wrap(
            spacing: 6,
            children: [
              for (final d in [10.0, 25.0, 50.0, 70.0])
                ChoiceChip(
                  label: Text(bvT('${d.round()}%+')),
                  selected: f.minDiscount == d,
                  onSelected: (s) => setState(() => f = f.copyWith(minDiscount: () => s ? d : null)),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(bvT('Customer rating'), style: t.titleSmall),
          Wrap(
            spacing: 6,
            children: [
              for (final r in [3.0, 4.0, 4.5])
                ChoiceChip(
                  label: Text(bvT('$r★ & up')),
                  selected: f.minRating == r,
                  onSelected: (s) => setState(() => f = f.copyWith(minRating: () => s ? r : null)),
                ),
            ],
          ),
          const SizedBox(height: 18),
          Text(bvT('Language'), style: t.titleSmall),
          Wrap(
            spacing: 6,
            children: [
              for (final l in ['English', 'Urdu'])
                ChoiceChip(
                  label: Text(l),
                  selected: f.language == l,
                  onSelected: (s) => setState(() => f = f.copyWith(language: () => s ? l : null)),
                ),
            ],
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _author,
            decoration: InputDecoration(labelText: bvT('Author'), prefixIcon: Icon(Icons.person_search_rounded)),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: SpaceText(bvT('Hard copy in stock')),
            value: f.hardOnly,
            onChanged: (v) => setState(() => f = f.copyWith(hardOnly: v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: SpaceText(bvT('PDF available')),
            value: f.pdfOnly,
            onChanged: (v) => setState(() => f = f.copyWith(pdfOnly: v)),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              f.copyWith(
                minPrice: () => _price.start > 0 ? _price.start : null,
                maxPrice: () => _price.end < 10000 ? _price.end : null,
                author: () => _author.text.trim().isEmpty ? null : _author.text.trim(),
              ),
            ),
            child: Text(bvT('Show results')),
          ),
        ],
      ),
    );
  }
}

/// ISBN barcode scanner → search by ISBN.
class BarcodeScanScreen extends StatefulWidget {
  const BarcodeScanScreen({super.key});

  @override
  State<BarcodeScanScreen> createState() => _BarcodeScanScreenState();
}

class _BarcodeScanScreenState extends State<BarcodeScanScreen> {
  bool _done = false;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: BackAwareAppBar(title: SpaceText(bvT('Scan ISBN barcode')), fallback: '/search'),
    body: Stack(
      children: [
        MobileScanner(
          onDetect: (capture) {
            if (_done) return;
            final code = capture.barcodes.map((b) => b.rawValue).whereType<String>().firstWhere((v) => RegExp(r'^97[89]\d{10}$').hasMatch(v), orElse: () => '');
            if (code.isEmpty) return;
            _done = true;
            context.pushReplacement('/search?q=$code');
          },
          errorBuilder: (_, e) => EmptyState(
            icon: Icons.no_photography_rounded,
            title: bvT('Camera unavailable'),
            message: e.errorDetails?.message ?? 'Allow camera access to scan barcodes.',
          ),
        ),
        Center(
          child: Container(
            width: 280,
            height: 150,
            decoration: BoxDecoration(
              border: Border.all(color: AppColors.accent, width: 3),
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 60,
          child: Text(bvT('Point at the barcode on the back cover'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );
}
