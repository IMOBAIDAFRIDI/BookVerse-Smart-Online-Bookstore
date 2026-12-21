// Older home widgets are kept for reuse elsewhere.
// ignore_for_file: unused_element
import '../../../core/web/splash.dart';
import 'dart:async';
import 'package:bookverse/core/config/texts.dart';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../pages/presentation/site_pages.dart';
import '../../../core/config/site_config.dart';
import '../../../core/theme/themes.dart';
import 'home_layouts.dart';
import 'space_home.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import 'robot_world.dart';
import 'librarian_flow.dart';
import '../../world/presentation/library_home.dart';
import '../../../core/animations/space_fx.dart';
import '../../../core/animations/card_fx.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/price_widgets.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../catalog/presentation/book_card.dart';
import '../../library/data/library_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../../shell/presentation/app_shell.dart';

/// Home: greeting, search, then section cards only – Fields, Stories and
/// Famous authors. Each card shows the section (or author) name and one
/// real book cover; tapping opens that section's page with all its books.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> refresh() async {
      ref.invalidate(categoriesProvider);
      ref.invalidate(allBooksProvider);
    }

    final cats = ref.watch(categoriesProvider);
    final layout = BookVerseStyle.of(context).home;
    // 3D space explorer chosen by the administrator (Admin → Themes → 3D Space home)
    final spaceCfg = ref.watch(configProvider);
    // ?spaceHome=planets lets the admin preview a mode in one tab without publishing
    final spaceMode = spaceModeFrom(Uri.base.queryParameters['spaceHome'] ?? spaceCfg.spaceHome);
    // Admin → Libraries: the home is either the 3D world or the chosen library (classic always available)
    final libraryHome = (spaceCfg.design['home_experience'] as String? ?? 'library') == 'library';
    if (libraryHome && !ref.watch(classicHomeProvider)) return const LibraryHome();
    WidgetsBinding.instance.addPostFrameCallback((_) => releaseSplash());
    final robot = !libraryHome && (Uri.base.queryParameters['spaceHome'] ?? spaceCfg.spaceHome) == 'robot_world' && !ref.watch(classicHomeProvider);
    if (robot) {
      Color col(int i) => const [Color(0xFF7C3AED), Color(0xFF0EA5E9), Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF10B981), Color(0xFF6366F1), Color(0xFF14B8A6), Color(0xFFEF4444)][i % 8];
      SpaceItem dest(int i, String name, String sub, IconData icon, String route, {bool tab = false}) => SpaceItem(
        name: bvT(name), kindLabel: spaceCfg.appName.toUpperCase(), sub: bvT(sub), covers: const [], color: col(i), icon: icon,
        open: (c) => tab ? c.go(route) : c.push(route),
      );
      return Scaffold(
        backgroundColor: const Color(0xFF03040C),
        body: cats.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(categoriesProvider)),
          data: (all) => LayoutBuilder(
            builder: (context, box) => Stack(children: [
              RobotWorld(
                title: '${spaceCfg.appName} World',
                avatar: spaceCfg.worldAvatar,
                scene: 'home',
                height: box.maxHeight,
                zones: [
                  SpaceGroup('menu', bvT('Menu'), Icons.explore_rounded, [
                    dest(0, 'Search', 'Find any book', Icons.search_rounded, '/search', tab: true),
                    dest(1, 'Library', 'Your PDFs', Icons.auto_stories_rounded, '/library', tab: true),
                    dest(2, 'Wishlist', 'Saved books', Icons.favorite_rounded, '/wishlist', tab: true),
                    dest(3, 'Profile', 'Account', Icons.person_rounded, '/profile', tab: true),
                    dest(4, 'Cart', 'Checkout', Icons.shopping_bag_rounded, '/cart'),
                    dest(5, 'My orders', 'Track & invoices', Icons.receipt_long_rounded, '/orders'),
                    dest(6, 'Notifications', 'Updates', Icons.notifications_rounded, '/notifications'),
                    dest(7, 'My refunds', 'Requests & status', Icons.currency_exchange_rounded, '/refunds'),
                  ]),
                  ...categoryGroups(all),
                  // Library planet: the reader's purchased PDFs
                  if ((ref.watch(libraryProvider).value ?? const []).isNotEmpty)
                    SpaceGroup('library', bvT('My Library'), Icons.auto_stories_rounded, [
                      for (final (i, e) in ref.watch(libraryProvider).value!.take(16).indexed)
                        SpaceItem(name: e.book.title, kindLabel: 'MY LIBRARY', sub: '${e.percent.round()}% read', covers: [if (e.book.coverUrl != null) e.book.coverUrl!], color: col(i + 3), icon: Icons.menu_book_rounded, open: (c) => c.push('/reader/${e.book.id}')),
                    ]),
                  SpaceGroup('help', bvT('Help & info'), Icons.info_rounded, [
                    dest(0, 'About Us', 'Who we are', Icons.info_rounded, '/page/about'),
                    dest(1, 'Contact Us', spaceCfg.contactEmail, Icons.mail_rounded, '/page/contact'),
                    dest(2, 'FAQ', 'Quick answers', Icons.help_rounded, '/faq'),
                    dest(3, 'Support', 'Complaints & help', Icons.support_agent_rounded, '/support'),
                    dest(4, 'Refund & Return', 'Policy', Icons.currency_exchange_rounded, '/refund-policy'),
                    dest(5, 'Privacy Policy', 'Your data', Icons.lock_rounded, '/page/privacy'),
                    dest(6, 'Terms & Conditions', 'The rules', Icons.gavel_rounded, '/page/terms'),
                    if (spaceCfg.feature('assistant')) dest(7, 'AI assistant', 'Ask for a book', Icons.auto_awesome_rounded, '/assistant'),
                  ]),
                ],
              ),
              Positioned(
                top: 10,
                right: 12,
                child: SafeArea(
                  child: box.maxWidth < 600
                      ? IconButton(tooltip: bvT('Classic view'), color: Colors.white70, onPressed: () => ref.read(classicHomeProvider.notifier).set(true), icon: const Icon(Icons.grid_view_rounded))
                      : TextButton.icon(
                          style: TextButton.styleFrom(foregroundColor: Colors.white70),
                          onPressed: () => ref.read(classicHomeProvider.notifier).set(true),
                          icon: const Icon(Icons.grid_view_rounded, size: 18),
                          label: Text(bvT('Classic view')),
                        ),
                ),
              ),
            ]),
          ),
        ),
      );
    }
    final spaceOn = spaceMode != null && (spaceCfg.spaceScope == 'all' || BookVerseStyle.of(context).baseId == 'aurora') && !ref.watch(classicHomeProvider);
    if (spaceOn) {
      return Scaffold(
        body: RefreshIndicator(
          onRefresh: refresh,
          child: cats.when(
            loading: () => const Padding(padding: EdgeInsets.all(20), child: ShimmerBox(height: 420)),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(categoriesProvider)),
            data: (all) => ListView(
              padding: EdgeInsets.zero,
              children: [
                const _Header(),
                const SizedBox(height: 8),
                Center(
                  child: SpaceText(
                    switch (spaceMode) {
                      SpaceMode.galaxy => 'Spin the BookVerse galaxy',
                      SpaceMode.planets => 'Explore the BookVerse planets',
                      SpaceMode.warp => 'Warp through the BookVerse',
                    },
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
                const SizedBox(height: 10),
                SpaceHome(all: all, mode: spaceMode),
                Center(
                  child: TextButton.icon(
                    onPressed: () => ref.read(classicHomeProvider.notifier).set(true),
                    icon: const Icon(Icons.grid_view_rounded),
                    label: Text(bvT('Show all sections as cards')),
                  ),
                ),
                const SiteFooter(),
                const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      );
    }
    if (layout != HomeLayout.sectionGrid) {
      return Scaffold(
        body: RefreshIndicator(
          onRefresh: refresh,
          child: cats.when(
            loading: () => const Padding(padding: EdgeInsets.all(20), child: ShimmerBox(height: 420)),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(categoriesProvider)),
            data: (all) => ThemedHome(all: all, layout: layout),
          ),
        ),
      );
    }
    final cfg = ref.watch(configProvider);
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: refresh,
        child: CustomScrollView(
          slivers: [
            const SliverToBoxAdapter(child: _Header()),
            // always-available mode switch + the librarian's reading journey (also in Classic)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
                  OutlinedButton.icon(onPressed: () => showLibrarian(context, ref), icon: const Icon(Icons.smart_toy_rounded), label: Text(bvT('Help me read a book'))),
                  if (libraryHome && ref.watch(classicHomeProvider))
                    FilledButton.tonalIcon(
                      onPressed: () => ref.read(classicHomeProvider.notifier).set(false),
                      icon: const Icon(Icons.local_library_rounded),
                      label: Text(bvT('Enter the library')),
                    ),
                  if (!libraryHome && spaceMode != null && ref.watch(classicHomeProvider))
                    FilledButton.tonalIcon(
                      onPressed: () => ref.read(classicHomeProvider.notifier).set(false),
                      icon: const Icon(Icons.rocket_launch_rounded),
                      label: Text(bvT('Explore 3D World')),
                    ),
                ]),
              ),
            ),
            const SliverToBoxAdapter(child: _SearchBar()),
            ...cats.when(
              loading: () => [
                const SliverPadding(
                  padding: EdgeInsets.all(20),
                  sliver: SliverToBoxAdapter(child: ShimmerBox(height: 420)),
                ),
              ],
              error: (e, _) => [
                SliverToBoxAdapter(
                  child: ErrorView(
                    error: e,
                    onRetry: () => ref.invalidate(categoriesProvider),
                  ),
                ),
              ],
              data: (all) => [
                for (final (kind, title, sub, icon) in orderedGroups(cfg))
                  if (all.any((c) => c.kind == kind)) ...[
                    SliverToBoxAdapter(
                      child: _GroupHeader(
                        title: title,
                        subtitle: sub,
                        icon: icon,
                        sections: all.where((c) => c.kind == kind).length,
                        books: all
                            .where((c) => c.kind == kind)
                            .fold(0, (n, c) => n + c.bookCount),
                      ),
                    ),
                    _SectionGrid(
                      sections: all.where((c) => c.kind == kind).toList(),
                    ),
                  ],
              ],
            ),
            if (cfg.feature('assistant')) const SliverToBoxAdapter(child: _AssistantCard()),
            const SliverToBoxAdapter(child: SiteFooter()),
            const SliverToBoxAdapter(child: SizedBox(height: 100)),
          ],
        ),
      ),
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.sections,
    required this.books,
  });
  final String title;
  final String subtitle;
  final IconData icon;
  final int sections;
  final int books;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 30, 20, 14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              gradient: LinearGradient(
                colors: [AppColors.secondary, Color(0xFF4F46E5)],
              ),
            ),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SpaceText(
                  title,
                  style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.muted, fontSize: 13),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.secondary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(30),
              border: Border.all(
                color: AppColors.secondary.withValues(alpha: 0.3),
              ),
            ),
            child: Text(bvT('$sections sections · $books books'),
              style: TextStyle(
                color: AppColors.secondary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionGrid extends StatelessWidget {
  const _SectionGrid({required this.sections});
  final List<Category> sections;

  @override
  Widget build(BuildContext context) => SliverPadding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
    sliver: SliverLayoutBuilder(
      builder: (context, c) {
        final w = c.crossAxisExtent;
        final cols = w >= 1300
            ? 5
            : w >= 1000
            ? 4
            : w >= 680
            ? 3
            : 2;
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            mainAxisExtent: w < 680 ? 290 : 320,
            crossAxisSpacing: 18,
            mainAxisSpacing: 18,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => SectionCard(section: sections[i], index: i),
            childCount: sections.length,
          ),
        );
      },
    ),
  );
}

/// Advanced section card: fanned stack of three real covers, frosted icon,
/// book-count pill, tagline and an Explore call-to-action. On hover (web /
/// desktop) the card lifts, the covers fan out and a light sheen sweeps across.
class SectionCard extends StatefulWidget {
  const SectionCard({super.key, required this.section, this.index = 0});
  final Category section;
  final int index;

  @override
  State<SectionCard> createState() => _SectionCardState();
}

class _SectionCardState extends State<SectionCard> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.section;
    final color = AppColors.fromHex(s.colorHex);
    final dark = Color.lerp(color, const Color(0xFF0B1120), 0.62)!;
    final covers = s.coverUrls.isNotEmpty
        ? s.coverUrls
        : [if (s.coverUrl != null) s.coverUrl!];
    final label = switch (s.kind) {
      'author' => 'AUTHOR',
      'genre' => 'STORIES',
      _ => 'FIELD',
    };
    final reduce = MediaQuery.of(context).disableAnimations;
    final d = reduce ? Duration.zero : const Duration(milliseconds: 260);
    return Entrance3D(
      index: widget.index,
      child: CardFx(
        radius: 24,
        entrance: false,
        glow: color,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            onTap: () => context.push('/category/${s.slug}'),
            child: AnimatedSlide(
              duration: d,
              curve: Curves.easeOutCubic,
              offset: Offset(0, _hover ? -0.025 : 0),
              child: AnimatedContainer(
                duration: d,
                curve: Curves.easeOutCubic,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [color, dark],
                  ),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: _hover ? 0.28 : 0.10),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: color.withValues(alpha: _hover ? 0.45 : 0.22),
                      blurRadius: _hover ? 34 : 18,
                      offset: Offset(0, _hover ? 16 : 8),
                    ),
                  ],
                ),
                child: Stack(
                  children: [
                    // soft glow + big watermark icon
                    Positioned(
                      left: -60,
                      top: -60,
                      child: Container(
                        width: 200,
                        height: 200,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              Colors.white.withValues(alpha: 0.22),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: -24,
                      bottom: 40,
                      child: Icon(
                        categoryIcon(s.icon),
                        size: 150,
                        color: Colors.white.withValues(alpha: 0.06),
                      ),
                    ),
                    // sheen sweep on hover
                    AnimatedPositioned(
                      duration: reduce
                          ? Duration.zero
                          : const Duration(milliseconds: 700),
                      curve: Curves.easeOut,
                      top: -40,
                      bottom: -40,
                      left: _hover ? 320 : -160,
                      child: Transform.rotate(
                        angle: 0.35,
                        child: Container(
                          width: 70,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                Colors.white.withValues(alpha: 0),
                                Colors.white.withValues(alpha: 0.16),
                                Colors.white.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 38,
                                height: 38,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: Icon(
                                  s.kind == 'author'
                                      ? Icons.person_rounded
                                      : categoryIcon(s.icon),
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.28),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(
                                      Icons.menu_book_rounded,
                                      size: 13,
                                      color: Colors.white,
                                    ),
                                    const SizedBox(width: 5),
                                    Text(bvT('${s.bookCount}'),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w800,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Expanded(
                            child: _CoverFan(
                              covers: covers,
                              title: s.coverTitle ?? s.name,
                              open: _hover,
                              duration: d,
                            ),
                          ),
                          Text(
                            label,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.65),
                              fontSize: 10.5,
                              letterSpacing: 1.8,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            s.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 17,
                              height: 1.15,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            s.tagline ?? '${s.bookCount} books',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.75),
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Text(bvT('Explore ${s.bookCount} books'),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                              AnimatedPadding(
                                duration: d,
                                padding: EdgeInsets.only(left: _hover ? 10 : 4),
                                child: const Icon(
                                  Icons.arrow_forward_rounded,
                                  color: Colors.white,
                                  size: 16,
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
          ),
        ),
      ),
    );
  }
}

class _CoverFan extends StatelessWidget {
  const _CoverFan({
    required this.covers,
    required this.title,
    required this.open,
    required this.duration,
  });
  final List<String> covers;
  final String title;
  final bool open;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    Widget cover(String? url, double w, double h) => Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Colors.black54,
            blurRadius: 14,
            offset: Offset(3, 8),
          ),
        ],
      ),
      child: BookCover(url: url, title: title, width: w, height: h, radius: 6),
    );
    final side = covers.length > 1;
    return LayoutBuilder(
      builder: (context, c) {
        final h = (c.maxHeight - 12).clamp(60.0, 150.0);
        final w = h * 0.68;
        return Stack(
          alignment: Alignment.center,
          children: [
            SizedBox(width: c.maxWidth, height: c.maxHeight),
            if (side && covers.length > 2)
              AnimatedSlide(
                duration: duration,
                curve: Curves.easeOutBack,
                offset: Offset(open ? 0.62 : 0.38, 0.04),
                child: AnimatedRotation(
                  duration: duration,
                  turns: open ? 0.035 : 0.022,
                  child: Opacity(
                    opacity: 0.9,
                    child: cover(covers[2], w * 0.86, h * 0.86),
                  ),
                ),
              ),
            if (side)
              AnimatedSlide(
                duration: duration,
                curve: Curves.easeOutBack,
                offset: Offset(open ? -0.62 : -0.38, 0.04),
                child: AnimatedRotation(
                  duration: duration,
                  turns: open ? -0.035 : -0.022,
                  child: Opacity(
                    opacity: 0.9,
                    child: cover(covers[1], w * 0.86, h * 0.86),
                  ),
                ),
              ),
            AnimatedScale(
              duration: duration,
              curve: Curves.easeOutBack,
              scale: open ? 1.06 : 1,
              child: cover(covers.firstOrNull, w, h),
            ),
          ],
        );
      },
    );
  }
}

class _Header extends ConsumerWidget {
  const _Header();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(profileProvider).value;
    final unread = ref.watch(unreadCountProvider);
    final hour = DateTime.now().hour;
    final greet = hour < 12
        ? 'Good morning'
        : (hour < 17 ? 'Good afternoon' : 'Good evening');
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 12, 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (!wide) const BrandLogo(size: 18),
                  if (!wide) const SizedBox(height: 14),
                  SpaceText(
                    '$greet, ${profile?.firstName ?? 'Reader'} 👋',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  Text(bvT('What will you read today?'),
                    style: TextStyle(color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if (!wide) ...[
              IconButton(
                tooltip: bvT('Notifications'),
                onPressed: () => context.push('/notifications'),
                icon: CountBadge(
                  count: unread,
                  child: const Icon(Icons.notifications_none_rounded),
                ),
              ),
              GestureDetector(
                onTap: () => context.go('/profile'),
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: AppColors.secondary.withValues(alpha: 0.15),
                  backgroundImage: profile?.avatarUrl == null
                      ? null
                      : NetworkImage(profile!.avatarUrl!),
                  child: profile?.avatarUrl == null
                      ? Icon(
                          Icons.person_rounded,
                          color: AppColors.secondary,
                        )
                      : null,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SearchBar extends ConsumerWidget {
  const _SearchBar();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showVoice = ref.watch(configProvider).feature('voice_search');
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
      child: Hero(
        tag: 'search-bar',
        child: Material(
          color: dark ? AppColors.darkSurface : Colors.white,
          borderRadius: BorderRadius.circular(18),
          elevation: 0,
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () => context.push('/search'),
            child: Container(
              height: 56,
              padding: const EdgeInsets.only(left: 16),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: dark ? AppColors.borderDark : AppColors.border,
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: AppColors.muted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(bvT('Search title, author, ISBN or genre'),
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ),
                  if (showVoice) ...[
                  IconButton(
                    tooltip: bvT('Voice search'),
                    onPressed: () => context.push('/search?voice=1'),
                    icon: const Icon(Icons.mic_none_rounded),
                  ),
                  IconButton(
                    tooltip: bvT('Scan ISBN barcode'),
                    onPressed: () => context.push('/scan'),
                    icon: const Icon(Icons.qr_code_scanner_rounded),
                  ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Interactive 3D carousel: neighbours rotate away in perspective.
class _FeaturedCarousel extends StatefulWidget {
  const _FeaturedCarousel({required this.books});
  final AsyncValue<List<Book>> books;

  @override
  State<_FeaturedCarousel> createState() => _FeaturedCarouselState();
}

class _FeaturedCarouselState extends State<_FeaturedCarousel> {
  PageController? _pc;
  double _page = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final w = MediaQuery.sizeOf(context).width;
    final fraction = w >= 1200 ? 0.42 : (w >= 700 ? 0.6 : 0.82);
    if (_pc == null || _pc!.viewportFraction != fraction) {
      _pc?.dispose();
      _pc = PageController(
        viewportFraction: fraction,
        initialPage: _page.round(),
      )..addListener(() => setState(() => _page = _pc!.page ?? 0));
    }
  }

  @override
  void dispose() {
    _pc?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return widget.books.when(
      loading: () => const Padding(
        padding: EdgeInsets.all(20),
        child: ShimmerBox(height: 250, radius: 26),
      ),
      error: (e, _) => const SizedBox.shrink(),
      data: (books) {
        if (books.isEmpty) return const SizedBox.shrink();
        return SizedBox(
          height: 268,
          child: PageView.builder(
            controller: _pc,
            itemCount: books.length,
            itemBuilder: (_, i) {
              final b = books[i];
              final d = (_page - i).clamp(-1.0, 1.0);
              final color = AppColors.fromHex(
                b.dominantColor,
                fallback: [
                  AppColors.secondary,
                  const Color(0xFF0F766E),
                  const Color(0xFFB45309),
                  const Color(0xFF1D4ED8),
                ][i % 4],
              );
              return Transform(
                alignment: d > 0 ? Alignment.centerRight : Alignment.centerLeft,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(d * 0.45),
                child: Transform.scale(
                  scale: 1 - d.abs() * 0.1,
                  child: GestureDetector(
                    onTap: () =>
                        context.push('/book/${b.id}?hero=feat-${b.id}'),
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(6, 14, 6, 10),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(26),
                        gradient: LinearGradient(
                          colors: [color, AppColors.primary],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: color.withValues(alpha: 0.35),
                            blurRadius: 24,
                            offset: const Offset(0, 12),
                          ),
                        ],
                      ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Positioned(
                            right: -10 + d * 30, // parallax
                            bottom: 18,
                            child: Transform.rotate(
                              angle: 0.08,
                              child: SizedBox(
                                width: 118,
                                height: 176,
                                child: BookCover(
                                  url: b.coverUrl,
                                  title: b.title,
                                  heroTag: 'feat-${b.id}',
                                ),
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(22, 22, 140, 18),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.accent,
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(bvT('FEATURED'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: AppColors.primary,
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  b.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: t.titleLarge?.copyWith(
                                    color: Colors.white,
                                    height: 1.15,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  b.authorLine,
                                  maxLines: 1,
                                  style: const TextStyle(color: Colors.white70),
                                ),
                                const Spacer(),
                                Text(bvT('From PDF ${_short(b)}'),
                                  style: TextStyle(
                                    color: AppColors.accent,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 16,
                                  ),
                                ),
                                if (b.discountPercent > 0) ...[
                                  const SizedBox(height: 6),
                                  DiscountBadge(
                                    percent: b.discountPercent,
                                    compact: true,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  String _short(Book b) =>
      'Rs. ${b.pdf.selling.toDouble().toStringAsFixed(b.pdf.selling.toDouble() % 1 == 0 ? 0 : 2)}';
}

const _iconMap = <String, IconData>{
  'bolt': Icons.bolt_rounded,
  'functions': Icons.calculate_rounded,
  'explore': Icons.sailing_rounded,
  'favorite': Icons.favorite_rounded,
  'rocket_launch': Icons.rocket_rounded,
  'theater_comedy': Icons.theater_comedy_rounded,
  'bolt_alt': Icons.flash_on_rounded,
  'language': Icons.language_rounded,
  'storage': Icons.storage_rounded,
  'phone_android': Icons.phone_android_rounded,
  'auto_stories': Icons.auto_stories_rounded,
  'lightbulb': Icons.lightbulb_rounded,
  'search': Icons.search_rounded,
  'nights_stay': Icons.nights_stay_rounded,
  'account_balance': Icons.account_balance_rounded,
  'science': Icons.science_rounded,
  'memory': Icons.memory_rounded,
  'code': Icons.code_rounded,
  'psychology': Icons.psychology_rounded,
  'business_center': Icons.business_center_rounded,
  'savings': Icons.savings_rounded,
  'self_improvement': Icons.self_improvement_rounded,
  'trending_up': Icons.trending_up_rounded,
  'mosque': Icons.mosque_rounded,
  'school': Icons.school_rounded,
  'child_care': Icons.child_care_rounded,
  'history_edu': Icons.history_edu_rounded,
  'menu_book': Icons.menu_book_rounded,
  'person': Icons.person_rounded,
  'balance': Icons.balance_rounded,
};
IconData categoryIcon(String? name) => _iconMap[name] ?? Icons.category_rounded;

class _Categories extends ConsumerWidget {
  const _Categories();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(categoriesProvider)
        .when(
          loading: () => const Padding(
            padding: EdgeInsets.all(20),
            child: ShimmerBox(height: 92),
          ),
          error: (e, _) => const SizedBox.shrink(),
          data: (cats) => Column(
            children: [
              SectionHeader(
                title: bvT('Browse categories'),
                onSeeAll: () => context.push('/categories'),
              ),
              SizedBox(
                height: 100,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  scrollDirection: Axis.horizontal,
                  itemCount: cats.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 12),
                  itemBuilder: (_, i) {
                    final c = cats[i];
                    final color = AppColors.fromHex(c.colorHex);
                    return PressableScale(
                      onTap: () => context.push('/category/${c.slug}'),
                      child: SizedBox(
                        width: 82,
                        child: Column(
                          children: [
                            Container(
                              width: 62,
                              height: 62,
                              decoration: BoxDecoration(
                                color: color.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Icon(
                                categoryIcon(c.icon),
                                color: color,
                                size: 28,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              c.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        );
  }
}

class _Banners extends ConsumerWidget {
  const _Banners();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final banners = ref.watch(bannersProvider).value ?? const [];
    if (banners.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: SizedBox(
        height: 150,
        child: PageView.builder(
          controller: PageController(viewportFraction: 0.9),
          itemCount: banners.length,
          itemBuilder: (_, i) {
            final b = banners[i];
            final colors = b.gradient.map((h) => AppColors.fromHex(h)).toList();
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: PressableScale(
                onTap: b.ctaRoute == null
                    ? null
                    : () => context.push(b.ctaRoute!),
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(
                      colors: colors.length >= 2
                          ? colors
                          : [AppColors.secondary, AppColors.primary],
                    ),
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        right: -30,
                        top: -30,
                        child: Icon(
                          Icons.auto_stories_rounded,
                          size: 170,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              b.title,
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(color: Colors.white),
                            ),
                            if (b.subtitle != null)
                              Text(
                                b.subtitle!,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            const SizedBox(height: 10),
                            if (b.ctaLabel != null)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.accent,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  b.ctaLabel!,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primary,
                                    fontSize: 12.5,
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
            );
          },
        ),
      ),
    );
  }
}

class _FlashSale extends ConsumerWidget {
  const _FlashSale();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sale = ref.watch(flashSaleProvider).value;
    if (sale == null || sale.books.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SectionHeader(
          title: bvT('⚡ Flash sale'),
          subtitle: bvT('Demo pricing – limited time'),
          trailing: Countdown(endsAt: sale.endsAt),
        ),
        BookShelf(books: sale.books, heroPrefix: 'flash'),
      ],
    );
  }
}

/// Animated HH:MM:SS countdown with flipping digits.
class Countdown extends StatefulWidget {
  const Countdown({super.key, required this.endsAt});
  final DateTime endsAt;

  @override
  State<Countdown> createState() => _CountdownState();
}

class _CountdownState extends State<Countdown> {
  late Timer _t;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(
      const Duration(seconds: 1),
      (_) => mounted ? setState(() {}) : null,
    );
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    var left = widget.endsAt.difference(DateTime.now());
    if (left.isNegative) left = Duration.zero;
    final parts = [left.inHours, left.inMinutes % 60, left.inSeconds % 60];
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++) ...[
          Container(
            width: 32,
            padding: const EdgeInsets.symmetric(vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.discount,
              borderRadius: BorderRadius.circular(8),
            ),
            child: AnimatedSwitcher(
              duration: Motion.of(context, Motion.normal),
              transitionBuilder: (c, a) => SlideTransition(
                position: Tween(
                  begin: const Offset(0, -0.6),
                  end: Offset.zero,
                ).animate(a),
                child: FadeTransition(opacity: a, child: c),
              ),
              child: Text(
                parts[i].toString().padLeft(2, '0'),
                key: ValueKey(parts[i]),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (i < 2)
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 3),
              child: Text(bvT(':'), style: TextStyle(fontWeight: FontWeight.w800)),
            ),
        ],
      ],
    );
  }
}

class _ContinueReading extends ConsumerWidget {
  const _ContinueReading();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = (ref.watch(libraryProvider).value ?? const [])
        .where((e) => !e.completed && e.lastOpened != null)
        .take(5)
        .toList();
    if (entries.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SectionHeader(
          title: bvT('Continue reading'),
          onSeeAll: () => context.go('/library'),
        ),
        SizedBox(
          height: 120,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final e = entries[i];
              return PressableScale(
                onTap: () => context.push('/reader/${e.book.id}'),
                child: Card(
                  child: SizedBox(
                    width: 280,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 62,
                            child: BookCover(
                              url: e.book.coverUrl,
                              title: e.book.title,
                              radius: 8,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  e.book.title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleSmall,
                                ),
                                const SizedBox(height: 8),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(6),
                                  child: LinearProgressIndicator(
                                    value: e.percent / 100,
                                    minHeight: 6,
                                    color: AppColors.secondary,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(bvT('${e.percent.toStringAsFixed(0)}% · page ${e.currentPage}'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _AssistantCard extends StatelessWidget {
  const _AssistantCard();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
    child: PressableScale(
      onTap: () => context.push('/assistant'),
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: AppColors.brandGradient,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          children: [
            Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.auto_awesome_rounded,
                color: AppColors.accent,
                size: 28,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bvT('Ask the BookVerse Assistant'),
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 16,
                    ),
                  ),
                  SizedBox(height: 4),
                  Text(bvT('"A mystery under Rs. 2,000" · "Learn Flutter as a beginner"'),
                    style: TextStyle(color: Colors.white70, fontSize: 12.5),
                  ),
                ],
              ),
            ),
            const Icon(Icons.arrow_forward_rounded, color: Colors.white),
          ],
        ),
      ),
    ),
  );
}

class _PopularAuthors extends ConsumerWidget {
  const _PopularAuthors();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authors = ref.watch(popularAuthorsProvider).value ?? const [];
    if (authors.isEmpty) return const SizedBox.shrink();
    return Column(
      children: [
        SectionHeader(title: bvT('Popular authors')),
        SizedBox(
          height: 104,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            scrollDirection: Axis.horizontal,
            itemCount: authors.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (_, i) {
              final a = authors[i];
              final initials = a.name
                  .split(' ')
                  .where((w) => w.isNotEmpty)
                  .take(2)
                  .map((w) => w[0])
                  .join();
              return PressableScale(
                onTap: () => context.push(
                  '/search?author=${Uri.encodeComponent(a.name)}',
                ),
                child: SizedBox(
                  width: 78,
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: HSLColor.fromAHSL(
                          1,
                          (a.name.hashCode % 360).abs().toDouble(),
                          0.5,
                          0.55,
                        ).toColor(),
                        child: Text(
                          initials,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        a.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 11.5),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _ReadingGoalCard extends ConsumerWidget {
  const _ReadingGoalCard();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(statsProvider).value;
    final goals = ref.watch(goalsProvider).value ?? const [];
    if (stats == null) return const SizedBox.shrink();
    final weekly = goals.where((g) => g['period'] == 'weekly').firstOrNull;
    final target = (weekly?['target'] as int?) ?? 120;
    final done = (stats['minutes_week'] as num?)?.toInt() ?? 0;
    final pct = math.min(1.0, done / target);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 20, 0),
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              SizedBox(
                width: 76,
                height: 76,
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: pct),
                  duration: Motion.of(
                    context,
                    const Duration(milliseconds: 900),
                  ),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: v,
                        strokeWidth: 8,
                        color: AppColors.success,
                        backgroundColor: AppColors.border,
                        constraints: const BoxConstraints.expand(),
                      ),
                      Text(bvT('${(v * 100).round()}%'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(bvT('Weekly reading goal'),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(bvT('$done of $target minutes this week')),
                    const SizedBox(height: 4),
                    Text(
                      '🔥 ${stats['streak']}-day streak · ${stats['points']} points',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => context.push('/profile/goals'),
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Visitor chose the classic card grid instead of the 3D space explorer (this session).
final classicHomeProvider = NotifierProvider<_ClassicHome, bool>(_ClassicHome.new);

/// One app-wide Classic / 3D choice: remembered on this device across visits and refreshes, used by
/// the home page, the navbar and every category page. Until the reader chooses, the admin default
/// (design.default_mode = 'classic' | '3d') applies.
class _ClassicHome extends Notifier<bool> {
  static const _key = 'view_classic_mode';
  @override
  bool build() {
    // Library home (the default): every visit opens straight into the library; "Classic view"
    // lasts for this visit only.
    if ((ref.read(configProvider).design['home_experience'] as String? ?? 'library') == 'library') return false;
    final saved = ref.read(sharedPrefsProvider).getBool(_key);
    if (saved != null) return saved;
    // reduced-motion users start in the calm Classic view (they can still switch to 3D)
    if (WidgetsBinding.instance.platformDispatcher.accessibilityFeatures.disableAnimations) return true;
    return ref.read(configProvider).design['default_mode'] == 'classic';
  }

  void set(bool v) {
    state = v;
    ref.read(sharedPrefsProvider).setBool(_key, v);
  }
}
