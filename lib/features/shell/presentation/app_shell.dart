import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';

import 'dart:ui';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/immersive.dart';
import '../../../core/widgets/over_library.dart';
import '../../auth/data/auth_repository.dart';
import '../../../core/animations/motion.dart';
import '../../../core/animations/space_fx.dart';
import 'space_dock.dart';
import '../../home/presentation/home_screen.dart' show classicHomeProvider;
import '../../profile/data/profile_repository.dart' show unreadCountProvider;
import '../../home/presentation/space_home.dart' show SpaceItem, SpaceGroup, SpaceExplorer, SpaceMode;
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fly_to_cart.dart';
import '../../../core/config/site_config.dart';
import '../../../core/theme/themes.dart';
import '../../cart/data/cart_repository.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.active);
  final String label;
  final IconData icon;
  final IconData active;
}

const _dests = [
  _Dest('Home', Icons.home_outlined, Icons.home_rounded),
  _Dest('Search', Icons.search_rounded, Icons.manage_search_rounded),
  _Dest('Library', Icons.auto_stories_outlined, Icons.auto_stories_rounded),
  _Dest('Wishlist', Icons.favorite_border_rounded, Icons.favorite_rounded),
  _Dest('Profile', Icons.person_outline_rounded, Icons.person_rounded),
];

final _contentKey = GlobalKey(); // the pages keep their state when the menu around them changes

/// Floating glass bottom bar on phones; top navigation on desktop/tablet.
/// Inside the library there is no bar at all, only the small [LibraryMenu] in the corner.
class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final cartCount = ref.watch(cartCountProvider);
    final cfg = ref.watch(configProvider); // rebuild when the admin switches the space / nav style
    final ns0 = cfg.navStyle;
    // classic_<style>: force one of the six classic navigation bars on every theme
    final forcedNav = ns0.startsWith('classic_') ? NavStyle.values.where((n) => n.name == ns0.substring(8)).firstOrNull : null;
    final nav = forcedNav ?? BookVerseStyle.of(context).nav;
    final navVariant = spaceVariantById(ns0);
    final content = TabSwing3D(key: _contentKey, index: shell.currentIndex, child: shell);
    // The library fills the whole screen: the way out is a small menu and the cart.
    final inLibrary = shell.currentIndex == 0 && (cfg.design['home_experience'] as String? ?? 'library') == 'library' && !ref.watch(classicHomeProvider);
    if (inLibrary) {
      return Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Positioned.fill(child: content),
          Positioned(top: 10, right: 10, child: ValueListenableBuilder(valueListenable: libraryPcOpen, builder: (_, pc, child) => pc ? const SizedBox.shrink() : child!, child: SafeArea(child: OverLibrary(child: LibraryMenu(onTap: _go, cartCount: cartCount))))),
        ]),
      );
    }
    // Admin → Themes → Navbar style: auto follows the 3D space style, simple keeps
    // the theme's classic bar, dock is the slim space dock, galaxy / planets / warp
    // force that space navbar.
    // Robot World: the menu lives inside the 3D world, so there is no navbar –
    // other pages get a floating "back to the world" button instead.
    final robot = (Uri.base.queryParameters['spaceHome'] ?? cfg.spaceHome) == 'robot_world' && !ref.watch(classicHomeProvider);
    if (robot) {
      return Scaffold(
        body: Stack(fit: StackFit.expand, children: [
          Positioned.fill(child: content),
          if (shell.currentIndex != 0)
            Positioned(
              left: 12,
              bottom: 16,
              child: SafeArea(
                child: FloatingActionButton.extended(
                  heroTag: 'robot-world',
                  onPressed: () => _go(0),
                  icon: const Icon(Icons.smart_toy_rounded),
                  label: Text(bvT('Back to the world')),
                ),
              ),
            ),
          Positioned(right: 24, top: 8, child: SizedBox(key: cartIconKey, width: 1, height: 1)),
        ]),
      );
    }
    final ns = cfg.navStyle;
    final dockOnly = ns == 'dock';
    final space = switch (ns) {
      'simple' => null,
      _ when ns.startsWith('classic_') => null,
      'auto' => spaceStyle.value,
      'dock' => spaceStyle.value ?? SpaceStyle.galaxy,
      _ => spaceStyleFrom(ns) ?? spaceStyle.value,
    };
    if (space != null) {
      final items = [for (final d in _dests) DockItem(d.label, d.icon, d.active)];
      final unread = ref.watch(unreadCountProvider);
      SpaceItem dest(String name, String sub, IconData icon, Color color, void Function(BuildContext) go) =>
          SpaceItem(name: bvT(name), kindLabel: cfg.appName.toUpperCase(), sub: bvT(sub), covers: const [], color: color, icon: icon, open: (ctx) => go(context));
      final navGroups = [
        SpaceGroup('main', 'Browse', Icons.explore_rounded, [
          dest('Home', 'Sections', Icons.home_rounded, const Color(0xFF7C3AED), (_) => _go(0)),
          dest('Search', 'Find any book', Icons.search_rounded, const Color(0xFF0EA5E9), (_) => _go(1)),
          dest('Library', 'Your PDFs', Icons.auto_stories_rounded, const Color(0xFFF59E0B), (_) => _go(2)),
          dest('Wishlist', 'Saved books', Icons.favorite_rounded, const Color(0xFFEC4899), (_) => _go(3)),
          dest('Profile', 'Account', Icons.person_rounded, const Color(0xFF10B981), (_) => _go(4)),
          dest(cartCount > 0 ? 'Cart ($cartCount)' : 'Cart', '$cartCount item(s)', Icons.shopping_bag_rounded, const Color(0xFF6366F1), (c) => c.push('/cart')),
          dest(unread > 0 ? 'Notifications ($unread)' : 'Notifications', unread > 0 ? '$unread new' : 'Updates', Icons.notifications_rounded, const Color(0xFF8B5CF6), (c) => c.push('/notifications')),
        ]),
        SpaceGroup('shop', 'Shopping', Icons.shopping_bag_rounded, [
          dest('My orders', 'Track & invoices', Icons.receipt_long_rounded, const Color(0xFF14B8A6), (c) => c.push('/orders')),
          dest('My refunds', 'Requests & status', Icons.currency_exchange_rounded, const Color(0xFFEF4444), (c) => c.push('/refunds')),
        ]),
        SpaceGroup('help', 'Help', Icons.support_agent_rounded, [
          if (ref.read(configProvider).feature('assistant')) dest('AI assistant', 'Ask for a book', Icons.auto_awesome_rounded, const Color(0xFFF97316), (c) => c.push('/assistant')),
          dest('Support', 'Complaints', Icons.support_agent_rounded, const Color(0xFF0EA5E9), (c) => c.push('/support')),
          dest('FAQ', 'Quick answers', Icons.help_rounded, const Color(0xFF22C55E), (c) => c.push('/faq')),
        ]),
      ];
      void explore() => dockOnly ? showSpaceNavigator(context, space, groups: navGroups) : spaceNavOpen.value = true;
      // The navbar itself lives inside the 3D space (like the footer): every
      // destination is a card in the admin-chosen galaxy / planets / warp.
      Widget panel({required bool wide, List<Widget> trailing = const []}) => _SpaceNavPanel(
        mode: SpaceMode.values[space.index],
        style: space,
        variant: navVariant,
        // one group → no Browse / Shopping / Help chips above the nav
        groups: [SpaceGroup('nav', 'Menu', Icons.explore_rounded, [for (final g in navGroups) ...g.items])],
        height: wide ? 100 : 92,
        leading: wide ? const BrandLogo() : null,
        trailing: trailing,
      );
      if (wide) {
        final isAdmin = ref.watch(isAdminProvider);
        // Cart & notifications are cards inside the space too (Shopping / Help);
        // a tiny invisible anchor keeps the fly-to-cart animation landing here.
        final trailing = <Widget>[
          if (isAdmin) TextButton.icon(onPressed: () => context.go('/admin'), icon: const Icon(Icons.dashboard_customize_rounded, size: 18), label: Text(bvT('Admin'))),
          SizedBox(key: cartIconKey, width: 1, height: 1),
        ];
        return Scaffold(
          body: Column(children: [
            ValueListenableBuilder<bool>(
              valueListenable: spaceNavOpen,
              builder: (context, open0, dock) {
                final open = open0 && !dockOnly;
                return AnimatedSwitcher(
                  duration: const Duration(milliseconds: 500),
                  transitionBuilder: (c, a) => SizeTransition(sizeFactor: a, child: FadeTransition(opacity: a, child: c)),
                  child: open ? KeyedSubtree(key: const ValueKey('panel'), child: SafeArea(bottom: false, child: panel(wide: true, trailing: trailing))) : KeyedSubtree(key: const ValueKey('dock'), child: dock!),
                );
              },
              child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 6),
                child: SpaceDock(
                  style: space,
                  wide: true,
                  onExplore: explore,
                  items: items,
                  index: shell.currentIndex,
                  onTap: _go,
                  leading: const BrandLogo(),
                  trailing: [
                    if (isAdmin) TextButton.icon(onPressed: () => context.go('/admin'), icon: const Icon(Icons.dashboard_customize_rounded, size: 18), label: Text(bvT('Admin'))),
                    if (ref.watch(configProvider).feature('assistant')) IconButton(tooltip: bvT('AI assistant'), onPressed: () => context.push('/assistant'), icon: const Icon(Icons.auto_awesome_rounded)),
                    IconButton(tooltip: bvT('Notifications'), onPressed: () => context.push('/notifications'), icon: const Icon(Icons.notifications_none_rounded)),
                    const SizedBox(width: 6),
                    FilledButton.icon(
                      onPressed: () => context.push('/cart'),
                      icon: CountBadge(count: cartCount, child: Icon(Icons.shopping_bag_rounded, key: cartIconKey, size: 20)),
                      label: Text(bvT('Cart')),
                    ),
                  ],
                ),
              ),
            ),
            ),
            Expanded(child: content),
          ]),
        );
      }
      return ValueListenableBuilder<bool>(
        valueListenable: spaceNavOpen,
        builder: (context, open0, _) {
          final open = open0 && !dockOnly;
          return Scaffold(
        extendBody: !open,
        body: open ? Column(children: [SafeArea(bottom: false, child: panel(wide: false, trailing: [SizedBox(key: cartIconKey, width: 1, height: 1)])), Expanded(child: content)]) : content,
        floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
        floatingActionButton: shell.currentIndex == 0 && !open
            ? Padding(
                padding: EdgeInsets.only(bottom: open ? 0 : 90),
                child: OverLibrary(child: FloatingActionButton(
                  heroTag: 'cart-fab',
                  backgroundColor: AppColors.secondary,
                  foregroundColor: Colors.white,
                  tooltip: bvT('Cart'),
                  onPressed: () => context.push('/cart'),
                  child: CountBadge(count: cartCount, child: Icon(Icons.shopping_bag_rounded, key: cartIconKey)),
                )),
              )
            : null,
        bottomNavigationBar: open
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                  child: OverLibrary(child: SpaceDock(style: space, items: items, index: shell.currentIndex, onTap: _go, onExplore: explore)),
                ),
              ),
          );
        },
      );
    }
    if (wide) {
      final i = shell.currentIndex;
      return switch (nav) {
        NavStyle.sideRail => Scaffold(body: Row(children: [SpaceNavBar(vertical: true, child: _SideRail(index: i, onTap: _go, cartCount: cartCount)), Expanded(child: content)])),
        NavStyle.overlay when i != 0 => Scaffold(body: Column(children: [Container(color: AppColors.darkBackground, child: SpaceNavBar(child: _DesktopNav(index: i, onTap: _go, cartCount: cartCount, variant: nav))), Expanded(child: content)])),
        NavStyle.overlay => Scaffold(body: Stack(children: [Positioned.fill(child: content), Positioned(left: 0, right: 0, top: 0, child: OverLibrary(child: SpaceNavBar(child: _DesktopNav(index: i, onTap: _go, cartCount: cartCount, variant: nav))))])),
        NavStyle.floatingPill => Scaffold(
          body: Stack(children: [
            Positioned.fill(child: Padding(padding: const EdgeInsets.only(top: 84), child: content)),
            Positioned(left: 0, right: 0, top: 12, child: Center(child: SpaceNavBar(child: _DesktopNav(index: i, onTap: _go, cartCount: cartCount, variant: nav)))),
          ]),
        ),
        _ => Scaffold(body: Column(children: [SpaceNavBar(child: _DesktopNav(index: i, onTap: _go, cartCount: cartCount, variant: nav)), Expanded(child: content)])),
      };
    }
    final flatBar = nav == NavStyle.masthead || nav == NavStyle.marketplace || nav == NavStyle.sideRail || nav == NavStyle.overlay;
    return Scaffold(
      extendBody: !flatBar,
      body: content,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: shell.currentIndex == 0
          ? Padding(
              padding: EdgeInsets.only(bottom: flatBar ? 0 : 74),
              child: OverLibrary(child: FloatingActionButton(
                heroTag: 'cart-fab',
                backgroundColor: AppColors.secondary,
                foregroundColor: AppColors.secondary.computeLuminance() > 0.45 ? Colors.black : Colors.white,
                tooltip: bvT('Cart'),
                onPressed: () => context.push('/cart'),
                child: CountBadge(
                  count: cartCount,
                  child: Icon(Icons.shopping_bag_rounded, key: cartIconKey),
                ),
              )),
            )
          : null,
      bottomNavigationBar: flatBar ? OverLibrary(child: SpaceNavBar(child: _FlatBar(index: shell.currentIndex, onTap: _go, nav: nav))) : OverLibrary(child: SpaceNavBar(child: _FloatingBar(index: shell.currentIndex, onTap: _go))),
    );
  }
}

/// Menu and cart in the corner of the library, instead of a navigation bar.
class LibraryMenu extends ConsumerWidget {
  const LibraryMenu({super.key, required this.onTap, required this.cartCount});
  final ValueChanged<int> onTap;
  final int cartCount;

  /// The 3D page opens the menu with the M key.
  static final menuKey = GlobalKey<PopupMenuButtonState<VoidCallback>>();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unread = ref.watch(unreadCountProvider);
    PopupMenuItem<VoidCallback> item(String label, IconData icon, VoidCallback go, {bool on = false}) => PopupMenuItem(
          value: go,
          child: Row(children: [
            Icon(icon, size: 20, color: on ? AppColors.secondary : null),
            const SizedBox(width: 14),
            Text(label, style: on ? const TextStyle(fontWeight: FontWeight.w700) : null),
          ]),
        );
    const shape = StadiumBorder(side: BorderSide(color: Color(0x40FFFFFF)));
    Widget pill(Widget child) => DecoratedBox(
          decoration: const ShapeDecoration(color: Color(0xE60B1022), shape: shape, shadows: [BoxShadow(color: Color(0x55000000), blurRadius: 12, offset: Offset(0, 3))]),
          child: child,
        );
    Widget inside(Widget icon, String label) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            icon,
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 14)),
          ]),
        );
    return Row(mainAxisSize: MainAxisSize.min, children: [
      pill(PopupMenuButton<VoidCallback>(
        key: menuKey,
        tooltip: bvT('Menu'),
        useRootNavigator: true,
        position: PopupMenuPosition.under,
        offset: const Offset(0, 8),
        borderRadius: BorderRadius.circular(30),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        onSelected: (go) => go(),
        itemBuilder: (_) => [
          for (var i = 0; i < _dests.length; i++) item(bvT(_dests[i].label), i == 0 ? _dests[i].active : _dests[i].icon, () => onTap(i), on: i == 0),
          const PopupMenuDivider(),
          item(unread > 0 ? '${bvT('Notifications')} ($unread)' : bvT('Notifications'), Icons.notifications_none_rounded, () => context.push('/notifications')),
          if (ref.read(configProvider).feature('assistant')) item(bvT('AI assistant'), Icons.auto_awesome_rounded, () => context.push('/assistant')),
          if (ref.read(isAdminProvider)) item(bvT('Admin'), Icons.dashboard_customize_rounded, () => context.go('/admin')),
        ],
        child: inside(CountBadge(count: unread, child: const Icon(Icons.menu_rounded, size: 20, color: Colors.white)), bvT('Menu')),
      )),
      const SizedBox(width: 8),
      Tooltip(
        message: bvT('Cart'),
        child: pill(Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: () => context.push('/cart'),
            child: inside(CountBadge(count: cartCount, child: Icon(Icons.shopping_bag_rounded, key: cartIconKey, size: 20, color: Colors.white)), bvT('Cart')),
          ),
        )),
      ),
    ]);
  }
}

/// Classic full-width bottom bar (masthead, marketplace, neon and cinematic themes on phones).
class _FlatBar extends StatelessWidget {
  const _FlatBar({required this.index, required this.onTap, required this.nav});
  final int index;
  final ValueChanged<int> onTap;
  final NavStyle nav;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final neon = nav == NavStyle.sideRail;
    return Container(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: neon ? AppColors.accent.withValues(alpha: 0.7) : (dark ? AppColors.borderDark : AppColors.border), width: neon ? 1.5 : 1)),
        boxShadow: neon ? [BoxShadow(color: AppColors.accent.withValues(alpha: 0.35), blurRadius: 16)] : null,
      ),
      child: NavigationBar(
        height: 64,
        selectedIndex: index,
        onDestinationSelected: onTap,
        backgroundColor: dark ? AppColors.darkSurface : Colors.white,
        indicatorColor: AppColors.secondary.withValues(alpha: 0.18),
        destinations: [for (final d in _dests) NavigationDestination(icon: SpaceNavMark(active: false, child: Icon(d.icon)), selectedIcon: SpaceNavMark(active: true, child: Icon(d.active, color: AppColors.secondary)), label: bvT(d.label))],
      ),
    );
  }
}

/// Vertical neon rail (Neon Cyberpunk on desktop).
class _SideRail extends ConsumerWidget {
  const _SideRail({required this.index, required this.onTap, required this.cartCount});
  final int index;
  final ValueChanged<int> onTap;
  final int cartCount;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    return Container(
      width: 104,
      decoration: BoxDecoration(
        color: AppColors.darkSurface.withValues(alpha: 0.85),
        border: Border(right: BorderSide(color: AppColors.accent.withValues(alpha: 0.6), width: 1.5)),
        boxShadow: [BoxShadow(color: AppColors.accent.withValues(alpha: 0.25), blurRadius: 24)],
      ),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 18),
            const BrandLogo(size: 15, iconOnly: true),
            const SizedBox(height: 24),
            for (var i = 0; i < _dests.length; i++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: InkWell(
                  onTap: () => onTap(i),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: 84,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      border: Border.all(color: i == index ? AppColors.secondary : Colors.transparent),
                      boxShadow: i == index ? [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.5), blurRadius: 14)] : null,
                    ),
                    child: Column(children: [
                      SpaceNavMark(active: i == index, child: Icon(i == index ? _dests[i].active : _dests[i].icon, color: i == index ? AppColors.secondary : AppColors.accent)),
                      const SizedBox(height: 4),
                      Text(_dests[i].label.toUpperCase(), style: TextStyle(fontSize: 10, letterSpacing: 1.2, color: i == index ? AppColors.secondary : Colors.white70)),
                    ]),
                  ),
                ),
              ),
            const Spacer(),
            if (isAdmin) IconButton(tooltip: bvT('Admin'), onPressed: () => context.go('/admin'), icon: const Icon(Icons.dashboard_customize_rounded)),
            if (ref.watch(configProvider).feature('assistant')) IconButton(tooltip: bvT('AI assistant'), onPressed: () => context.push('/assistant'), icon: const Icon(Icons.auto_awesome_rounded)),
            IconButton(tooltip: bvT('Notifications'), onPressed: () => context.push('/notifications'), icon: const Icon(Icons.notifications_none_rounded)),
            IconButton(
              tooltip: bvT('Cart'),
              onPressed: () => context.push('/cart'),
              icon: CountBadge(count: cartCount, child: Icon(Icons.shopping_bag_rounded, key: cartIconKey, color: AppColors.secondary)),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }
}

class _FloatingBar extends StatelessWidget {
  const _FloatingBar({required this.index, required this.onTap});
  final int index;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, bottom > 0 ? bottom : 14),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            height: 68,
            decoration: BoxDecoration(
              color: (dark ? AppColors.darkSurface : Colors.white).withValues(alpha: 0.86),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: (dark ? Colors.white : AppColors.primary).withValues(alpha: 0.07)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 30, offset: const Offset(0, 10))],
            ),
            child: LayoutBuilder(
              builder: (context, c) {
                final w = c.maxWidth / _dests.length;
                return Stack(
                  children: [
                    // sliding pill indicator
                    AnimatedPositioned(
                      duration: Motion.of(context, Motion.slow),
                      curve: Curves.easeOutBack,
                      left: index * w + w * 0.18,
                      top: 10,
                      width: w * 0.64,
                      height: 48,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.secondary.withValues(alpha: dark ? 0.3 : 0.12),
                          borderRadius: BorderRadius.circular(18),
                        ),
                      ),
                    ),
                    Row(
                      children: [
                        for (var i = 0; i < _dests.length; i++)
                          Expanded(
                            child: Semantics(
                              selected: i == index,
                              button: true,
                              label: _dests[i].label,
                              child: InkResponse(
                                onTap: () => onTap(i),
                                radius: 36,
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    SpaceNavMark(
                                      active: i == index,
                                      child: AnimatedScale(
                                        scale: i == index ? 1.12 : 1,
                                        duration: Motion.of(context, Motion.normal),
                                        child: Icon(
                                          i == index ? _dests[i].active : _dests[i].icon,
                                          color: i == index ? AppColors.secondary : (dark ? AppColors.mutedDark : AppColors.muted),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _dests[i].label,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        fontWeight: i == index ? FontWeight.w700 : FontWeight.w500,
                                        color: i == index ? AppColors.secondary : (dark ? AppColors.mutedDark : AppColors.muted),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopNav extends ConsumerWidget {
  const _DesktopNav({required this.index, required this.onTap, required this.cartCount, this.variant = NavStyle.topBar});
  final int index;
  final ValueChanged<int> onTap;
  final int cartCount;
  final NavStyle variant;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(isAdminProvider);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final utilities = <Widget>[
      if (isAdmin)
        Padding(
          padding: const EdgeInsets.only(right: 4),
          child: OutlinedButton.icon(onPressed: () => context.go('/admin'), icon: const Icon(Icons.dashboard_customize_rounded, size: 18), label: Text(bvT('Admin'))),
        ),
      if (ref.watch(configProvider).feature('assistant')) IconButton(tooltip: bvT('AI assistant'), onPressed: () => context.push('/assistant'), icon: const Icon(Icons.auto_awesome_rounded)),
      IconButton(tooltip: bvT('Notifications'), onPressed: () => context.push('/notifications'), icon: const Icon(Icons.notifications_none_rounded)),
      const SizedBox(width: 6),
      FilledButton.icon(
        onPressed: () => context.push('/cart'),
        icon: CountBadge(count: cartCount, child: Icon(Icons.shopping_bag_rounded, key: cartIconKey, size: 20)),
        label: Text(bvT('Cart')),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
      ),
    ];
    Widget link(int i, {bool underline = false, bool upper = false}) {
      final sel = i == index;
      final label = upper ? _dests[i].label.toUpperCase() : _dests[i].label;
      if (underline) {
        return InkWell(
          onTap: () => onTap(i),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: sel ? AppColors.secondary : Colors.transparent, width: 2))),
            child: SpaceNavMark(active: sel, size: 44, child: Text(label, style: TextStyle(letterSpacing: upper ? 1.6 : 0.2, fontWeight: sel ? FontWeight.w700 : FontWeight.w500, color: sel ? AppColors.secondary : (dark ? Colors.white70 : AppColors.primary)))),
          ),
        );
      }
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: TextButton.icon(
          onPressed: () => onTap(i),
          icon: SpaceNavMark(active: sel, size: 26, child: Icon(sel ? _dests[i].active : _dests[i].icon, size: 20)),
          label: Text(label),
          style: TextButton.styleFrom(
            foregroundColor: sel ? AppColors.secondary : (dark ? Colors.white70 : AppColors.primary),
            backgroundColor: sel ? AppColors.secondary.withValues(alpha: 0.1) : null,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          ),
        ),
      );
    }

    switch (variant) {
      case NavStyle.masthead:
        // Centered masthead: brand on top, underlined section links below (Luxury, Vintage, Editorial).
        final upper = BookVerseStyle.of(context).uppercaseTitles || BookVerseStyle.of(context).id == 'editorial';
        return Material(
          color: dark ? AppColors.darkSurface : AppColors.background,
          child: SafeArea(
            bottom: false,
            child: Container(
              decoration: BoxDecoration(border: Border(bottom: BorderSide(color: dark ? AppColors.borderDark : AppColors.primary.withValues(alpha: 0.85), width: dark ? 1 : 2))),
              padding: const EdgeInsets.fromLTRB(32, 14, 32, 0),
              child: Column(children: [
                Row(children: [
                  const SizedBox(width: 220),
                  const Expanded(child: Center(child: BrandLogo(size: 30, wordmarkOnly: true))),
                  SizedBox(width: 220, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: utilities.where((w) => w is! SizedBox).take(4).toList())),
                ]),
                const SizedBox(height: 6),
                Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (var i = 0; i < _dests.length; i++) link(i, underline: true, upper: upper)]),
              ]),
            ),
          ),
        );
      case NavStyle.marketplace:
        // Two-row store header: logo, big search, account + cart; then quick links.
        return Material(
          color: AppColors.primary,
          child: SafeArea(
            bottom: false,
            child: Column(children: [
              Container(
                height: 68,
                padding: const EdgeInsets.symmetric(horizontal: 28),
                child: Row(children: [
                  const BrandLogo(light: true),
                  const SizedBox(width: 28),
                  Expanded(
                    child: InkWell(
                      onTap: () => context.push('/search'),
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)),
                        child: Row(children: [
                          const SizedBox(width: 14),
                          const Icon(Icons.search_rounded, color: Colors.black54),
                          const SizedBox(width: 10),
                          Expanded(child: Text(bvT('Search books, authors, ISBN…'), style: TextStyle(color: Colors.black54))),
                          Container(
                            width: 56,
                            height: 44,
                            decoration: BoxDecoration(color: AppColors.accent, borderRadius: const BorderRadius.horizontal(right: Radius.circular(8))),
                            child: const Icon(Icons.search_rounded, color: Colors.white),
                          ),
                        ]),
                      ),
                    ),
                  ),
                  const SizedBox(width: 20),
                  IconTheme(data: const IconThemeData(color: Colors.white), child: Row(children: utilities.whereType<IconButton>().toList())),
                  if (isAdmin) TextButton(onPressed: () => context.go('/admin'), child: Text(bvT('Admin'), style: TextStyle(color: Colors.white))),
                  const SizedBox(width: 6),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.accent, foregroundColor: Colors.white, minimumSize: const Size(0, 44)),
                    onPressed: () => context.push('/cart'),
                    icon: CountBadge(count: cartCount, child: Icon(Icons.shopping_cart_rounded, key: cartIconKey, size: 20)),
                    label: Text(bvT('Cart')),
                  ),
                ]),
              ),
              Container(
                height: 42,
                color: AppColors.secondary,
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(children: [
                  for (var i = 0; i < _dests.length; i++)
                    TextButton.icon(
                      onPressed: () => onTap(i),
                      icon: Icon(_dests[i].icon, size: 16, color: Colors.white),
                      label: Text(_dests[i].label, style: TextStyle(color: Colors.white, fontWeight: i == index ? FontWeight.w800 : FontWeight.w500, decoration: i == index ? TextDecoration.underline : null, decorationColor: Colors.white)),
                    ),
                  const Spacer(),
                  Text(bvT('Free delivery over Rs. 5,000  ·  PDFs always 50% of the hard copy'), style: TextStyle(color: Colors.white, fontSize: 12.5)),
                ]),
              ),
            ]),
          ),
        );
      case NavStyle.overlay:
        // Transparent bar over the full-bleed cinematic banners.
        return Container(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xE6000000), Color(0x00000000)])),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 72,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 36),
                child: Row(children: [
                  const BrandLogo(light: true, wordmarkOnly: true, size: 26),
                  const SizedBox(width: 32),
                  for (var i = 0; i < _dests.length; i++)
                    TextButton(
                      onPressed: () => onTap(i),
                      child: Text(_dests[i].label, style: TextStyle(color: i == index ? Colors.white : Colors.white60, fontWeight: i == index ? FontWeight.w700 : FontWeight.w500)),
                    ),
                  const Spacer(),
                  IconTheme(data: const IconThemeData(color: Colors.white), child: Row(children: utilities)),
                ]),
              ),
            ),
          ),
        );
      case NavStyle.floatingPill:
        return ClipRRect(
          borderRadius: BorderRadius.circular(40),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
            child: Container(
              height: 62,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                color: (dark ? Colors.white : Colors.white).withValues(alpha: dark ? 0.1 : 0.75),
                borderRadius: BorderRadius.circular(40),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
                boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.25), blurRadius: 30)],
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const BrandLogo(size: 18),
                const SizedBox(width: 20),
                for (var i = 0; i < _dests.length; i++) link(i),
                const SizedBox(width: 12),
                ...utilities,
              ]),
            ),
          ),
        );
      case NavStyle.topBar:
      case NavStyle.sideRail:
        break;
    }
    return Material(
      color: dark ? AppColors.darkSurface : Colors.white,
      elevation: 0,
      child: SafeArea(
        bottom: false,
        child: Container(
          height: 72,
          padding: const EdgeInsets.symmetric(horizontal: 32),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: dark ? AppColors.borderDark : AppColors.border)),
          ),
          child: Row(
            children: [
              const BrandLogo(),
              const SizedBox(width: 40),
              for (var i = 0; i < _dests.length; i++) link(i),
              const Spacer(),
              ...utilities,
            ],
          ),
        ),
      ),
    );
  }
}

class BrandLogo extends ConsumerWidget {
  const BrandLogo({super.key, this.size = 22, this.light = false, this.iconOnly = false, this.wordmarkOnly = false});
  final double size;
  final bool light, iconOnly, wordmarkOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dark = light || Theme.of(context).brightness == Brightness.dark;
    final cfg = ref.watch(configProvider);
    final name = cfg.appName;
    final half = name.length > 4 ? name.length ~/ 2 : name.length;
    final logo = cfg.logoUrl;
    final icon = logo != null
        ? ClipRRect(borderRadius: BorderRadius.circular(size * 0.45), child: Image.network(logo, width: size * 1.6, height: size * 1.6, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox()))
        : Container(
            width: size * 1.6,
            height: size * 1.6,
            decoration: BoxDecoration(gradient: AppColors.brandGradient, borderRadius: BorderRadius.circular(size * 0.45)),
            child: Icon(Icons.auto_stories_rounded, color: AppColors.accent, size: size),
          );
    if (iconOnly) return icon;
    final display = Theme.of(context).textTheme.headlineSmall?.fontFamily;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!wordmarkOnly) ...[icon, const SizedBox(width: 10)],
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: name.substring(0, half), style: TextStyle(fontFamily: wordmarkOnly ? display : null, fontWeight: FontWeight.w800, fontSize: size, color: dark ? Colors.white : AppColors.primary)),
              TextSpan(text: name.substring(half), style: TextStyle(fontFamily: wordmarkOnly ? display : null, fontWeight: FontWeight.w800, fontSize: size, color: AppColors.secondary)),
            ],
          ),
        ),
      ],
    );
  }
}

/// Switching tabs turns like the faces of a 3D cube (game-menu style);
/// the shell keeps every tab's state – only a transform is animated.
class TabSwing3D extends StatefulWidget {
  const TabSwing3D({super.key, required this.index, required this.child});
  final int index;
  final Widget child;
  @override
  State<TabSwing3D> createState() => _TabSwing3DState();
}

class _TabSwing3DState extends State<TabSwing3D> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 680), value: 1);
  int _dir = 1;

  @override
  void didUpdateWidget(TabSwing3D old) {
    super.didUpdateWidget(old);
    if (old.index != widget.index && !Motion.reduced(context)) {
      _dir = widget.index > old.index ? 1 : -1;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    child: widget.child,
    builder: (context, child) {
      if (_c.value >= 1) return child!;
      final v = Curves.easeOutCubic.transform(_c.value);
      final w = MediaQuery.sizeOf(context).width;
      return Opacity(
        opacity: (0.15 + 0.85 * v).clamp(0.0, 1.0),
        child: Transform(
          alignment: _dir > 0 ? Alignment.centerLeft : Alignment.centerRight,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..translateByDouble(_dir * w * 0.45 * (1 - v), 0, -w * 0.2 * math.sin(math.pi * (1 - v)), 1)
            ..rotateY(_dir * -1.1 * (1 - v)),
          child: child,
        ),
      );
    },
  );
}

/// Whether the space navbar is expanded (true) or folded into the slim dock.
final spaceNavOpen = ValueNotifier<bool>(true);

class _SpaceNavPanel extends StatelessWidget {
  const _SpaceNavPanel({required this.mode, required this.style, this.variant, required this.groups, required this.height, this.leading, this.trailing = const []});
  final SpaceMode mode;
  final SpaceStyle style;
  final SpaceVariant? variant;
  final List<SpaceGroup> groups;
  final double height;
  final Widget? leading;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final fold = IconButton(
      tooltip: bvT('Fold the space navbar'),
      onPressed: () => spaceNavOpen.value = false,
      icon: const Icon(Icons.keyboard_double_arrow_up_rounded, color: Colors.white70),
    );
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xF2070A16), Color(0xCC070A16), Color(0x00070A16)], stops: [0, 0.8, 1]),
      ),
      padding: const EdgeInsets.fromLTRB(10, 2, 10, 2),
      child: Stack(children: [
        Positioned.fill(child: Opacity(opacity: 0.55, child: SpaceBackdrop(style: style, variant: variant))),
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (leading != null) Padding(padding: const EdgeInsets.only(top: 6, right: 8), child: Theme(data: ThemeData.dark(), child: leading!)),
        // Laid out at a comfortable size, then scaled down to the slim height so
        // the cards, planets and rings shrink together instead of being clipped.
        Expanded(
          child: LayoutBuilder(builder: (context, c) {
            const base = 220.0;
            final k = height / base;
            return SizedBox(
              height: height,
              child: FittedBox(
                fit: BoxFit.contain,
                child: SizedBox(width: c.maxWidth / k, height: base, child: SpaceExplorer(groups: groups, mode: mode, height: base, hint: false, enterLabel: 'Go to')),
              ),
            );
          }),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [...trailing, fold]),
        ),
      ]),
      ]),
    );
  }
}
