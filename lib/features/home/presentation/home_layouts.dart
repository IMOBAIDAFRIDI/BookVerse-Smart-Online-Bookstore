import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';
import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/card_fx.dart';
import '../../../core/animations/space_fx.dart';
import '../../../core/config/site_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/themes.dart';
import '../../../core/widgets/book_cover.dart';
import '../../catalog/domain/book.dart';
import '../../pages/presentation/site_pages.dart';

/// The three home groups (the home page shows section cards only).
const homeGroups = [
  ('field', 'Browse by field', 'Study and professional books – programming, electrical, science and more', Icons.school_rounded),
  ('genre', 'Stories', 'Horror, mystery & suspense, adventure, romance and more', Icons.auto_stories_rounded),
  ('author', 'Famous authors', 'Shakespeare, Marlowe, Dickens and other great writers', Icons.history_edu_rounded),
];

/// Groups in the order the CMS chose, without hidden ones.
List<(String, String, String, IconData)> orderedGroups(SiteConfig c) {
  final order = c.homeSectionOrder;
  final list = homeGroups.where((g) => c.sectionVisible(g.$1)).toList();
  int rank(String k) => order.contains(k) ? order.indexOf(k) : 99;
  if (order.isNotEmpty) list.sort((a, b) => rank(a.$1).compareTo(rank(b.$1)));
  return list;
}

void _open(BuildContext context, Category c) => context.push('/category/${c.slug}');

String? _cover(Category c, [int i = 0]) => c.coverUrls.length > i ? c.coverUrls[i] : (i == 0 ? c.coverUrl : null);

Widget _searchPill(BuildContext context, {Color? fill, Color? fg, double radius = 14, String hint = 'Search title, author, ISBN or genre'}) => InkWell(
  borderRadius: BorderRadius.circular(radius),
  onTap: () => context.push('/search'),
  child: Container(
    height: 54,
    padding: const EdgeInsets.symmetric(horizontal: 18),
    decoration: BoxDecoration(
      color: fill ?? (Theme.of(context).brightness == Brightness.dark ? AppColors.darkSurface : Colors.white),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: (fg ?? AppColors.muted).withValues(alpha: 0.3)),
    ),
    child: Row(children: [Icon(Icons.search_rounded, color: fg ?? AppColors.muted), const SizedBox(width: 12), Expanded(child: Text(hint, style: TextStyle(color: fg ?? AppColors.muted)))]),
  ),
);

/// Theme-specific home page bodies (all show the store's sections).
class ThemedHome extends ConsumerWidget {
  const ThemedHome({super.key, required this.all, required this.layout});
  final List<Category> all;
  final HomeLayout layout;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cfg = ref.watch(configProvider);
    final groups = orderedGroups(cfg);
    final body = switch (layout) {
      HomeLayout.minimalList => _MinimalHome(all: all, groups: groups),
      HomeLayout.luxuryHero => _LuxuryHome(all: all, groups: groups),
      HomeLayout.floatingGlass => _GlassHome(all: all, groups: groups),
      HomeLayout.shelves => _ShelvesHome(all: all, groups: groups),
      HomeLayout.neonGrid => _NeonHome(all: all, groups: groups),
      HomeLayout.bubbles => _BubblesHome(all: all, groups: groups),
      HomeLayout.marketplace => _MarketHome(all: all, groups: groups),
      HomeLayout.cinematicRows => _CinemaHome(all: all, groups: groups),
      HomeLayout.editorial => _EditorialHome(all: all, groups: groups),
      HomeLayout.sectionGrid => const SizedBox(),
    };
    return ListView(padding: EdgeInsets.zero, children: [body, const SiteFooter(), const SizedBox(height: 100)]);
  }
}

typedef _G = List<(String, String, String, IconData)>;

double _hPad(BuildContext c) => MediaQuery.sizeOf(c).width >= 900 ? 48 : 18;
int _cols(BuildContext c, {int max = 5, double min = 220}) => (MediaQuery.sizeOf(c).width / min).floor().clamp(2, max);

// --------------------------------------------------------------------------- 01 Minimal
class _MinimalHome extends StatelessWidget {
  const _MinimalHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _hPad(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1000),
        child: Padding(
          padding: EdgeInsets.fromLTRB(p, 48, p, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(bvT('Find your next book.'), style: t.displaySmall?.copyWith(fontWeight: FontWeight.w300, letterSpacing: -1)),
            const SizedBox(height: 8),
            Text(bvT('${all.fold(0, (n, c) => n + c.bookCount)} books in ${all.length} sections.'), style: t.bodyLarge?.copyWith(color: AppColors.muted)),
            const SizedBox(height: 28),
            _searchPill(context, radius: 8),
            for (final g in groups) ...[
              const SizedBox(height: 56),
              SpaceText(g.$2.toUpperCase(), style: t.labelLarge?.copyWith(letterSpacing: 2, color: AppColors.muted)),
              const Divider(height: 24),
              for (final c in all.where((c) => c.kind == g.$1))
                CardFx(radius: 18, child: InkWell(
                  onTap: () => _open(context, c),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Row(children: [
                      SizedBox(width: 34, height: 48, child: BookCover(url: _cover(c), title: c.name, radius: 3)),
                      const SizedBox(width: 18),
                      Expanded(child: Text(c.name, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w500))),
                      Text(bvT('${c.bookCount}'), style: t.bodyMedium?.copyWith(color: AppColors.muted)),
                      const SizedBox(width: 14),
                      const Icon(Icons.arrow_forward, size: 18),
                    ]),
                  ),
                )),
            ],
          ]),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- 02 Luxury
class _LuxuryHome extends StatelessWidget {
  const _LuxuryHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final gold = AppColors.secondary;
    final p = _hPad(context);
    final hero = all.isEmpty ? null : all.first;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        height: 420,
        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: gold.withValues(alpha: 0.4)))),
        child: Stack(fit: StackFit.expand, children: [
          if (hero != null)
            Opacity(opacity: 0.22, child: ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 12, sigmaY: 12), child: BookCover(url: _cover(hero), title: hero.name, radius: 0))),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x66000000), Color(0xFF070707)]))),
          Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(bvT('THE BOOKVERSE COLLECTION'), style: t.labelLarge?.copyWith(color: gold, letterSpacing: 6)),
              const SizedBox(height: 18),
              Text(bvT('Timeless Stories.\nExquisitely Curated.'), textAlign: TextAlign.center, style: t.displayMedium?.copyWith(color: Colors.white, height: 1.1)),
              const SizedBox(height: 26),
              Container(width: 80, height: 1, color: gold),
              const SizedBox(height: 26),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: gold, side: BorderSide(color: gold), padding: const EdgeInsets.symmetric(horizontal: 34, vertical: 18)),
                onPressed: () => context.push('/search'),
                child: Text(bvT('EXPLORE THE LIBRARY'), style: TextStyle(letterSpacing: 3)),
              ),
            ]),
          ),
        ]),
      ),
      for (final g in groups)
        Padding(
          padding: EdgeInsets.fromLTRB(p, 56, p, 0),
          child: Column(children: [
            SpaceText(g.$2.toUpperCase(), style: t.headlineSmall?.copyWith(color: gold, letterSpacing: 4)),
            const SizedBox(height: 8),
            Text(g.$3, textAlign: TextAlign.center, style: t.bodyMedium?.copyWith(color: Colors.white60)),
            const SizedBox(height: 28),
            Wrap(spacing: 22, runSpacing: 28, alignment: WrapAlignment.center, children: [
              for (final c in all.where((c) => c.kind == g.$1))
                CardFx(radius: 18, child: InkWell(
                  onTap: () => _open(context, c),
                  child: SizedBox(
                    width: 180,
                    child: Column(children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(border: Border.all(color: gold.withValues(alpha: 0.7)), boxShadow: [BoxShadow(color: gold.withValues(alpha: 0.15), blurRadius: 24)]),
                        child: AspectRatio(aspectRatio: 0.7, child: BookCover(url: _cover(c), title: c.name, radius: 0)),
                      ),
                      const SizedBox(height: 12),
                      Text(c.name.toUpperCase(), textAlign: TextAlign.center, maxLines: 2, style: t.titleSmall?.copyWith(color: Colors.white, letterSpacing: 2)),
                      Text(bvT('${c.bookCount} titles'), style: t.bodySmall?.copyWith(color: gold)),
                    ]),
                  ),
                )),
            ]),
          ]),
        ),
    ]);
  }
}

// --------------------------------------------------------------------------- 03 Glass
class _GlassHome extends StatefulWidget {
  const _GlassHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  State<_GlassHome> createState() => _GlassHomeState();
}

class _GlassHomeState extends State<_GlassHome> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _glass(Widget child, {double r = 24, EdgeInsets pad = const EdgeInsets.all(18)}) => ClipRRect(
    borderRadius: BorderRadius.circular(r),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
      child: Container(
        padding: pad,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(r),
          gradient: LinearGradient(colors: [Colors.white.withValues(alpha: 0.14), Colors.white.withValues(alpha: 0.04)]),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _hPad(context);
    final cols = _cols(context, max: 4, min: 260);
    return Padding(
      padding: EdgeInsets.fromLTRB(p, 28, p, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _glass(
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ShaderMask(
              shaderCallback: (r) => LinearGradient(colors: [AppColors.accent, AppColors.secondary, const Color(0xFFEC4899)]).createShader(r),
              child: Text(bvT('Read the future.'), style: t.displaySmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(height: 8),
            Text(bvT('${widget.all.length} glowing sections, one tap away.'), style: t.bodyLarge?.copyWith(color: Colors.white70)),
            const SizedBox(height: 20),
            _searchPill(context, fill: Colors.white.withValues(alpha: 0.08), fg: Colors.white70, radius: 30),
          ]),
          pad: const EdgeInsets.all(28),
        ),
        for (final g in widget.groups) ...[
          const SizedBox(height: 34),
          SpaceText(g.$2, style: t.headlineSmall?.copyWith(color: Colors.white)),
          const SizedBox(height: 16),
          LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - (cols - 1) * 18) / cols;
            final list = widget.all.where((c) => c.kind == g.$1).toList();
            return Wrap(spacing: 18, runSpacing: 18, children: [
              for (var i = 0; i < list.length; i++)
                AnimatedBuilder(
                  animation: _c,
                  builder: (_, child) => Transform.translate(offset: Offset(0, math.sin((_c.value + i * 0.17) * math.pi * 2) * 5), child: child),
                  child: SizedBox(
                    width: w,
                    child: CardFx(radius: 18, child: InkWell(
                      borderRadius: BorderRadius.circular(24),
                      onTap: () => _open(context, list[i]),
                      child: _glass(Row(children: [
                        SizedBox(width: 62, height: 90, child: BookCover(url: _cover(list[i]), title: list[i].name, radius: 10)),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(list[i].name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleMedium?.copyWith(color: Colors.white)),
                            const SizedBox(height: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                              decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), gradient: LinearGradient(colors: [AppColors.secondary, AppColors.accent])),
                              child: Text(bvT('${list[i].bookCount} books'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
                            ),
                          ]),
                        ),
                      ])),
                    )),
                  ),
                ),
            ]);
          }),
        ],
      ]),
    );
  }
}

// --------------------------------------------------------------------------- 04 Vintage shelves
class _ShelvesHome extends StatelessWidget {
  const _ShelvesHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _hPad(context);
    const wood = Color(0xFF6B4226);
    return Padding(
      padding: EdgeInsets.fromLTRB(p, 34, p, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: Text(bvT('~ The Reading Room ~'), style: t.headlineMedium?.copyWith(fontStyle: FontStyle.italic, color: AppColors.primary))),
        const SizedBox(height: 6),
        Center(child: Text(bvT('Est. 2026 · Karachi'), style: t.bodySmall?.copyWith(letterSpacing: 3, color: AppColors.secondary))),
        const SizedBox(height: 22),
        _searchPill(context, radius: 4, fill: const Color(0xFFFBF5E6)),
        for (final g in groups) ...[
          const SizedBox(height: 40),
          Row(children: [
            const Expanded(child: Divider(color: wood)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: SpaceText(g.$2, style: t.titleLarge?.copyWith(color: wood))),
            const Expanded(child: Divider(color: wood)),
          ]),
          const SizedBox(height: 14),
          // one wooden shelf, books standing on it; each "book" is a section
          Container(
            decoration: BoxDecoration(
              color: const Color(0xFF3B2413),
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 16, offset: Offset(0, 8))],
            ),
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 0),
            child: Column(children: [
              SizedBox(
                height: 210,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final c in all.where((c) => c.kind == g.$1))
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Tooltip(
                          message: bvT('${c.name} · ${c.bookCount} books'),
                          child: CardFx(radius: 18, child: InkWell(
                            onTap: () => _open(context, c),
                            child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                              Container(
                                width: 118,
                                height: 168,
                                decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x88000000), blurRadius: 8, offset: Offset(3, 0))]),
                                child: BookCover(url: _cover(c), title: c.name, radius: 2),
                              ),
                              const SizedBox(height: 4),
                              SizedBox(
                                width: 118,
                                child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFF3E9D2), fontSize: 12, fontStyle: FontStyle.italic)),
                              ),
                            ]),
                          )),
                        ),
                      ),
                  ],
                ),
              ),
              Container(height: 16, decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFF8B5A2B), Color(0xFF5C3A1E), Color(0xFF8B5A2B)]))),
            ]),
          ),
        ],
      ]),
    );
  }
}

// --------------------------------------------------------------------------- 05 Neon
class _NeonHome extends StatelessWidget {
  const _NeonHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cyan = AppColors.accent, pink = AppColors.secondary;
    final p = _hPad(context);
    final cols = _cols(context, max: 5, min: 230);
    var n = 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(p, 34, p, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Stack(children: [
          Transform.translate(offset: const Offset(3, 0), child: Text(bvT('BOOKVERSE://2077'), style: t.displaySmall?.copyWith(color: pink.withValues(alpha: 0.7)))),
          Transform.translate(offset: const Offset(-3, 0), child: Text(bvT('BOOKVERSE://2077'), style: t.displaySmall?.copyWith(color: cyan.withValues(alpha: 0.7)))),
          Text(bvT('BOOKVERSE://2077'), style: t.displaySmall?.copyWith(color: Colors.white)),
        ]),
        const SizedBox(height: 8),
        Text(bvT('> ${all.length} data sectors online. Jack in.'), style: t.titleMedium?.copyWith(color: cyan)),
        const SizedBox(height: 22),
        _searchPill(context, radius: 0, fill: Colors.black.withValues(alpha: 0.6), fg: cyan, hint: 'QUERY THE ARCHIVE…'),
        for (final g in groups) ...[
          const SizedBox(height: 36),
          Text(bvT('// ${g.$2.toUpperCase()}'), style: t.titleLarge?.copyWith(color: pink, shadows: [Shadow(color: pink, blurRadius: 12)])),
          const SizedBox(height: 14),
          LayoutBuilder(builder: (context, box) {
            final w = (box.maxWidth - (cols - 1) * 14) / cols;
            return Wrap(spacing: 14, runSpacing: 14, children: [
              for (final c in all.where((c) => c.kind == g.$1))
                CardFx(radius: 18, child: InkWell(
                  onTap: () => _open(context, c),
                  child: Container(
                    width: w,
                    height: 150,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      border: Border.all(color: cyan, width: 1.2),
                      boxShadow: [BoxShadow(color: cyan.withValues(alpha: 0.35), blurRadius: 14)],
                    ),
                    child: Stack(children: [
                      Positioned(right: 0, top: 0, bottom: 0, width: w * 0.42, child: Opacity(opacity: 0.55, child: BookCover(url: _cover(c), title: c.name, radius: 0))),
                      Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(colors: [Colors.black, Colors.black.withValues(alpha: 0.1)])))),
                      Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text((++n).toString().padLeft(2, '0'), style: t.headlineSmall?.copyWith(color: pink, shadows: [Shadow(color: pink, blurRadius: 10)])),
                          const Spacer(),
                          Text(c.name.toUpperCase(), maxLines: 2, style: t.titleSmall?.copyWith(color: Colors.white, letterSpacing: 1)),
                          Text(bvT('${c.bookCount} FILES'), style: t.labelSmall?.copyWith(color: cyan)),
                        ]),
                      ),
                    ]),
                  ),
                )),
            ]);
          }),
        ],
      ]),
    );
  }
}

// --------------------------------------------------------------------------- 06 Pastel bubbles
class _BubblesHome extends StatelessWidget {
  const _BubblesHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  static const _cols = [Color(0xFFFBCFE8), Color(0xFFBBF7D0), Color(0xFFDDD6FE), Color(0xFFFDE68A), Color(0xFFBAE6FD), Color(0xFFFECACA)];
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _hPad(context);
    var i = 0;
    return Padding(
      padding: EdgeInsets.fromLTRB(p, 30, p, 0),
      child: Column(children: [
        Text(bvT('Hello, bookworm! 🌸'), style: t.displaySmall?.copyWith(color: AppColors.primary)),
        const SizedBox(height: 6),
        Text(bvT('Pick a bubble and start reading'), style: t.titleMedium?.copyWith(color: AppColors.muted)),
        const SizedBox(height: 20),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: _searchPill(context, radius: 40)),
        for (final g in groups) ...[
          const SizedBox(height: 40),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 8),
            decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(40)),
            child: SpaceText(g.$2, style: t.titleLarge?.copyWith(color: AppColors.primary)),
          ),
          const SizedBox(height: 18),
          Wrap(spacing: 18, runSpacing: 22, alignment: WrapAlignment.center, children: [
            for (final c in all.where((c) => c.kind == g.$1))
              _Bubble(category: c, color: _cols[i++ % _cols.length]),
          ]),
        ],
      ]),
    );
  }
}

class _Bubble extends StatefulWidget {
  const _Bubble({required this.category, required this.color});
  final Category category;
  final Color color;
  @override
  State<_Bubble> createState() => _BubbleState();
}

class _BubbleState extends State<_Bubble> {
  bool _h = false;
  @override
  Widget build(BuildContext context) {
    final c = widget.category;
    return MouseRegion(
      onEnter: (_) => setState(() => _h = true),
      onExit: (_) => setState(() => _h = false),
      child: AnimatedScale(
        scale: _h ? 1.08 : 1,
        duration: const Duration(milliseconds: 380),
        curve: Curves.elasticOut,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: () => _open(context, c),
          child: Container(
            width: 150,
            height: 150,
            decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color, boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.8), blurRadius: 20, offset: const Offset(0, 8))]),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              ClipOval(child: SizedBox(width: 54, height: 54, child: BookCover(url: _cover(c), title: c.name, radius: 0))),
              const SizedBox(height: 8),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Text(c.name, textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF3F3D56)))),
              Text(bvT('${c.bookCount} books'), style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
            ]),
          ),
        ),
      ),
    );
  }
}

// --------------------------------------------------------------------------- 07 Marketplace
class _MarketHome extends StatefulWidget {
  const _MarketHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  State<_MarketHome> createState() => _MarketHomeState();
}

class _MarketHomeState extends State<_MarketHome> {
  String _kind = 'all';
  final _page = PageController();
  int _banner = 0;

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _hPad(context);
    final banners = [
      ('Free delivery on orders over Rs. 5,000', 'Hard copies delivered across Pakistan', Icons.local_shipping_rounded, AppColors.secondary),
      ('Every PDF is half price', 'Instant download · read in the app', Icons.picture_as_pdf_rounded, AppColors.accent),
      ('Genuine discounts only', 'Real original prices, verified at checkout', Icons.verified_rounded, const Color(0xFF059669)),
    ];
    final list = widget.all.where((c) => _kind == 'all' || c.kind == _kind).toList()..sort((a, b) => b.bookCount.compareTo(a.bookCount));
    final cols = _cols(context, max: 6, min: 190);
    return Padding(
      padding: EdgeInsets.fromLTRB(p, 18, p, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (MediaQuery.sizeOf(context).width < 900) ...[_searchPill(context, radius: 8), const SizedBox(height: 14)],
        SizedBox(
          height: 150,
          child: PageView(
            controller: _page,
            onPageChanged: (i) => setState(() => _banner = i),
            children: [
              for (final b in banners)
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 28),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), gradient: LinearGradient(colors: [b.$4, b.$4.withValues(alpha: 0.7)])),
                  child: Row(children: [
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(b.$1, style: t.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 6),
                        Text(b.$2, style: t.bodyLarge?.copyWith(color: Colors.white70)),
                      ]),
                    ),
                    Icon(b.$3, size: 72, color: Colors.white24),
                  ]),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          for (var i = 0; i < banners.length; i++)
            GestureDetector(
              onTap: () => _page.animateToPage(i, duration: const Duration(milliseconds: 400), curve: Curves.easeOut),
              child: AnimatedContainer(duration: const Duration(milliseconds: 250), margin: const EdgeInsets.all(3), width: i == _banner ? 22 : 8, height: 8, decoration: BoxDecoration(color: i == _banner ? AppColors.secondary : AppColors.border, borderRadius: BorderRadius.circular(4))),
            ),
        ]),
        const SizedBox(height: 18),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in [('all', 'All sections'), ...widget.groups.map((g) => (g.$1, g.$2))])
            ChoiceChip(label: Text(k.$2), selected: _kind == k.$1, onSelected: (_) => setState(() => _kind = k.$1)),
          ActionChip(avatar: const Icon(Icons.tune_rounded, size: 18), label: Text(bvT('Advanced filters')), onPressed: () => context.push('/search')),
        ]),
        const SizedBox(height: 14),
        Text(bvT('Shop by section (${list.length})'), style: t.titleLarge),
        const SizedBox(height: 10),
        LayoutBuilder(builder: (context, box) {
          final w = (box.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final c in list)
              SizedBox(
                width: w,
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: CardFx(radius: 18, child: InkWell(
                    onTap: () => _open(context, c),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Container(
                        height: 150,
                        color: AppColors.background,
                        padding: const EdgeInsets.all(12),
                        child: Center(child: AspectRatio(aspectRatio: 0.68, child: BookCover(url: _cover(c), title: c.name, radius: 4))),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.titleSmall),
                          Text(bvT('${c.bookCount} books in stock'), style: t.bodySmall?.copyWith(color: const Color(0xFF059669))),
                          const SizedBox(height: 6),
                          Text(bvT('Shop now ›'), style: t.labelLarge?.copyWith(color: AppColors.secondary)),
                        ]),
                      ),
                    ]),
                  )),
                ),
              ),
          ]);
        }),
      ]),
    );
  }
}

// --------------------------------------------------------------------------- 08 Cinematic
class _CinemaHome extends StatelessWidget {
  const _CinemaHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final hero = all.isEmpty ? null : (List.of(all)..sort((a, b) => b.bookCount.compareTo(a.bookCount))).first;
    final h = MediaQuery.sizeOf(context).height;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (hero != null)
        SizedBox(
          height: (h * 0.72).clamp(380.0, 640.0),
          child: Stack(fit: StackFit.expand, children: [
            ImageFiltered(imageFilter: ImageFilter.blur(sigmaX: 3, sigmaY: 3), child: BookCover(url: _cover(hero), title: hero.name, radius: 0)),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [Color(0xF20A0A0A), Color(0x660A0A0A)]))),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x000A0A0A), Color(0xFF0A0A0A)], stops: [0.6, 1]))),
            Padding(
              padding: EdgeInsets.fromLTRB(_hPad(context), 90, _hPad(context), 40),
              child: Column(mainAxisAlignment: MainAxisAlignment.end, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(bvT('FEATURED COLLECTION'), style: t.labelLarge?.copyWith(color: AppColors.secondary, letterSpacing: 3)),
                const SizedBox(height: 8),
                Text(hero.name.toUpperCase(), style: t.displayLarge?.copyWith(color: Colors.white, height: 0.95)),
                const SizedBox(height: 10),
                Text('${hero.bookCount} books · ${hero.tagline ?? 'Now streaming on your bookshelf'}', style: t.titleMedium?.copyWith(color: Colors.white70)),
                const SizedBox(height: 20),
                Row(children: [
                  FilledButton.icon(style: FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: Colors.black), onPressed: () => _open(context, hero), icon: const Icon(Icons.play_arrow_rounded), label: Text(bvT('Explore'))),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)), onPressed: () => context.push('/search'), icon: const Icon(Icons.search_rounded), label: Text(bvT('Search'))),
                ]),
              ]),
            ),
          ]),
        ),
      for (final g in groups) ...[
        Padding(padding: EdgeInsets.fromLTRB(_hPad(context), 26, _hPad(context), 10), child: SpaceText(g.$2, style: t.headlineSmall?.copyWith(color: Colors.white))),
        SizedBox(
          height: 230,
          child: ListView(
            padding: EdgeInsets.symmetric(horizontal: _hPad(context)),
            scrollDirection: Axis.horizontal,
            children: [for (final c in all.where((c) => c.kind == g.$1)) _PosterTile(c: c)],
          ),
        ),
      ],
    ]);
  }
}

class _PosterTile extends StatefulWidget {
  const _PosterTile({required this.c});
  final Category c;
  @override
  State<_PosterTile> createState() => _PosterTileState();
}

class _PosterTileState extends State<_PosterTile> {
  bool _h = false;
  @override
  Widget build(BuildContext context) => MouseRegion(
    onEnter: (_) => setState(() => _h = true),
    onExit: (_) => setState(() => _h = false),
    child: GestureDetector(
      onTap: () => _open(context, widget.c),
      child: AnimatedScale(
        scale: _h ? 1.08 : 1,
        duration: const Duration(milliseconds: 260),
        child: Container(
          width: 150,
          margin: const EdgeInsets.only(right: 10, top: 10, bottom: 10),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), boxShadow: _h ? [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.5), blurRadius: 20)] : null),
          clipBehavior: Clip.antiAlias,
          child: Stack(fit: StackFit.expand, children: [
            BookCover(url: _cover(widget.c), title: widget.c.name, radius: 0),
            const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0xE6000000)], stops: [0.45, 1]))),
            Positioned(
              left: 10,
              right: 10,
              bottom: 10,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.c.name, maxLines: 2, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                Text(bvT('${widget.c.bookCount} books'), style: const TextStyle(color: Colors.white60, fontSize: 11)),
              ]),
            ),
          ]),
        ),
      ),
    ),
  );
}

// --------------------------------------------------------------------------- 10 Editorial
class _EditorialHome extends StatelessWidget {
  const _EditorialHome({required this.all, required this.groups});
  final List<Category> all;
  final _G groups;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final p = _hPad(context);
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final lead = all.isEmpty ? null : (List.of(all)..sort((a, b) => b.bookCount.compareTo(a.bookCount))).first;
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'];
    final now = DateTime.now();
    var n = 0;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: EdgeInsets.fromLTRB(p, 26, p, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Text(bvT('THE READING ISSUE'), style: t.labelMedium?.copyWith(letterSpacing: 3)),
              const Spacer(),
              Text(bvT('${months[now.month - 1]} ${now.year}').toUpperCase(), style: t.labelMedium?.copyWith(letterSpacing: 3)),
            ]),
            const Divider(thickness: 2, color: Colors.black87, height: 20),
            Text(bvT('Stories worth\nyour evening.'), style: t.displayLarge?.copyWith(fontSize: wide ? 84 : 48, height: 0.95, color: AppColors.primary)),
            const SizedBox(height: 26),
            if (lead != null)
              CardFx(radius: 18, child: InkWell(
                onTap: () => _open(context, lead),
                child: Flex(direction: wide ? Axis.horizontal : Axis.vertical, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: wide ? 380 : double.infinity, height: 420, child: BookCover(url: _cover(lead), title: lead.name, radius: 0)),
                  SizedBox(width: wide ? 36 : 0, height: wide ? 0 : 16),
                  (wide ? (Widget c) => Expanded(child: c) : (Widget c) => c)(
                    Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(bvT('COVER STORY'), style: t.labelMedium?.copyWith(color: AppColors.secondary, letterSpacing: 3)),
                      const SizedBox(height: 10),
                      Text(lead.name, style: t.displaySmall),
                      const SizedBox(height: 12),
                      Text(
                        lead.tagline ?? 'Our largest collection this month: ${lead.bookCount} carefully chosen books, from celebrated classics to quiet discoveries.',
                        style: t.titleMedium?.copyWith(height: 1.6, fontWeight: FontWeight.w400),
                      ),
                      const SizedBox(height: 18),
                      Text(bvT('Read the collection →'), style: t.titleSmall?.copyWith(color: AppColors.secondary, decoration: TextDecoration.underline)),
                    ]),
                  ),
                ]),
              )),
            for (final g in groups) ...[
              const SizedBox(height: 48),
              const Divider(thickness: 1, color: Colors.black54),
              SpaceText(g.$2, style: t.headlineMedium),
              Text(g.$3, style: t.bodyMedium?.copyWith(fontStyle: FontStyle.italic, color: AppColors.muted)),
              const SizedBox(height: 16),
              LayoutBuilder(builder: (context, box) {
                final cols = wide ? 3 : 1;
                final w = (box.maxWidth - (cols - 1) * 30) / cols;
                return Wrap(spacing: 30, children: [
                  for (final c in all.where((c) => c.kind == g.$1))
                    SizedBox(
                      width: w,
                      child: CardFx(radius: 18, child: InkWell(
                        onTap: () => _open(context, c),
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Colors.black12))),
                          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text((++n).toString().padLeft(2, '0'), style: t.headlineSmall?.copyWith(color: AppColors.secondary)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(c.name, style: t.titleLarge?.copyWith(fontFamily: t.displaySmall?.fontFamily, fontWeight: FontWeight.w400)),
                                Text(bvT('${c.bookCount} titles'), style: t.bodySmall?.copyWith(letterSpacing: 1.5)),
                              ]),
                            ),
                            SizedBox(width: 46, height: 64, child: BookCover(url: _cover(c), title: c.name, radius: 0)),
                          ]),
                        ),
                      )),
                    ),
                ]);
              }),
            ],
          ]),
        ),
      ),
    );
  }
}
