import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/animations/space_fx.dart';
import '../../../core/config/site_config.dart';
import '../../../core/theme/themes.dart';
import '../data/catalog_repository.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/auth_prompt.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/fly_to_cart.dart';
import '../../cart/data/cart_repository.dart';
import '../../wishlist/data/wishlist_repository.dart';
import '../../../core/utils/money.dart';
import '../../../core/config/env.dart';
import 'package:share_plus/share_plus.dart';
import '../domain/book.dart';

// ---------------------------------------------------------------- theme card styles
double coverRadius(ThemeSpec s) => switch (s.frame) {
  CardFrame.editorial || CardFrame.gold || CardFrame.neon => 0,
  CardFrame.pastel => 22,
  CardFrame.paper || CardFrame.market || CardFrame.poster => 4,
  CardFrame.flat => 6,
  _ => 14,
};

EdgeInsets frameInset(CardFrame f) => switch (f) {
  CardFrame.gold => const EdgeInsets.all(5),
  CardFrame.market => const EdgeInsets.all(10),
  CardFrame.paper => const EdgeInsets.all(4),
  _ => EdgeInsets.zero,
};

BoxDecoration coverDecoration(ThemeSpec s) => switch (s.frame) {
  CardFrame.flat => BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.border)),
  CardFrame.gold => BoxDecoration(border: Border.all(color: AppColors.secondary.withValues(alpha: 0.8)), boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.18), blurRadius: 20)]),
  CardFrame.glass => BoxDecoration(borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white.withValues(alpha: 0.35)), boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.35), blurRadius: 26, offset: const Offset(0, 10))]),
  CardFrame.paper => BoxDecoration(color: const Color(0xFFFBF5E6), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFC9B48A)), boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 10, offset: Offset(2, 6))]),
  CardFrame.neon => BoxDecoration(border: Border.all(color: AppColors.accent, width: 1.4), boxShadow: [BoxShadow(color: AppColors.accent.withValues(alpha: 0.55), blurRadius: 16), BoxShadow(color: AppColors.secondary.withValues(alpha: 0.25), blurRadius: 30)]),
  CardFrame.pastel => BoxDecoration(borderRadius: BorderRadius.circular(24), boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.3), blurRadius: 22, offset: const Offset(0, 10))]),
  CardFrame.market => BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: AppColors.border)),
  CardFrame.poster => BoxDecoration(borderRadius: BorderRadius.circular(4), boxShadow: const [BoxShadow(color: Color(0x99000000), blurRadius: 18, offset: Offset(0, 10))]),
  CardFrame.editorial => const BoxDecoration(border: Border(bottom: BorderSide(color: Colors.black87, width: 2))),
  _ => BoxDecoration(borderRadius: BorderRadius.circular(14), boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.16), blurRadius: 16, offset: const Offset(0, 8))]),
};

BoxDecoration backDecoration(ThemeSpec s, bool dark) {
  final base = dark ? AppColors.darkSurface : Colors.white;
  return switch (s.frame) {
    CardFrame.glass => BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.white.withValues(alpha: 0.35))),
    CardFrame.paper => BoxDecoration(color: const Color(0xFFFBF5E6), borderRadius: BorderRadius.circular(6), border: Border.all(color: const Color(0xFFC9B48A))),
    CardFrame.neon => BoxDecoration(color: const Color(0xF2080614), border: Border.all(color: AppColors.accent, width: 1.4), boxShadow: [BoxShadow(color: AppColors.accent.withValues(alpha: 0.5), blurRadius: 16)]),
    CardFrame.gold => BoxDecoration(color: base, border: Border.all(color: AppColors.secondary), boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.2), blurRadius: 20)]),
    CardFrame.editorial => BoxDecoration(color: base, border: Border.all(color: Colors.black87)),
    CardFrame.pastel => BoxDecoration(color: base, borderRadius: BorderRadius.circular(26), boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.3), blurRadius: 22)]),
    _ => BoxDecoration(
      color: base,
      borderRadius: BorderRadius.circular(coverRadius(s) + 2),
      border: Border.all(color: AppColors.secondary.withValues(alpha: 0.35)),
      boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.18), blurRadius: 22, offset: const Offset(0, 10))],
    ),
  };
}

/// Interactive product card.
///
/// Front: cover, discount badge, wishlist, title, author, rating and the
/// original + discounted prices. Tapping the card flips it in 3D (in place,
/// the grid does not move) to the back: description, author, category,
/// pages, language, year, ratings & latest review, hard copy and PDF prices,
/// Add to cart, Buy now and wishlist. Tap "flip back" (or the card header) to
/// return. Hover lifts and tilts the card; everything is touch friendly.
class BookCard extends ConsumerStatefulWidget {
  const BookCard({super.key, required this.book, this.width = 168, this.heroPrefix = 'card'});
  final Book book;
  final double width;
  final String heroPrefix;

  @override
  ConsumerState<BookCard> createState() => _BookCardState();
}

class _BookCardState extends ConsumerState<BookCard> with TickerProviderStateMixin {
  final _coverKey = GlobalKey();
  final _cardKey = GlobalKey();
  late final AnimationController _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 720));
  /// Runs only while the pointer is over the card: rotating glow border + holographic sheen.
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  OverlayEntry? _entry;
  Rect _from = Rect.zero, _to = Rect.zero;
  bool _adding = false, _hover = false;
  BookFormat? _format;

  Book get b => widget.book;

  @override
  void dispose() {
    _glow.dispose();
    _entry?.remove();
    _flip.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
    _entry?.markNeedsBuild();
  }

  /// Tap: the card lifts out of the grid, flips over in 3D and grows so the
  /// back is easy to read. The grid underneath never moves. Tap outside, press
  /// "flip back" or Esc to turn it back into place.
  void _open() {
    final box = _cardKey.currentContext?.findRenderObject() as RenderBox?;
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (box == null || overlay == null || _entry != null) return;
    final screen = MediaQuery.sizeOf(context);
    _from = box.localToGlobal(Offset.zero) & box.size;
    final w = math.min(screen.width - 24, math.max(400.0, _from.width * 2.4));
    final h = math.min(screen.height - 32, math.max(_from.height * 1.3, 640.0));
    final cx = _from.center.dx.clamp(w / 2 + 12, screen.width - w / 2 - 12);
    final cy = _from.center.dy.clamp(h / 2 + 16, screen.height - h / 2 - 16);
    _to = Rect.fromCenter(center: Offset(cx, cy), width: w, height: h);
    final speed = ref.read(configProvider).animationSpeed;
    _flip.duration = Duration(milliseconds: (720 / speed).round());
    _entry = OverlayEntry(builder: _overlay);
    overlay.insert(_entry!);
    if (Motion.reduced(context)) {
      _flip.value = 1;
    } else {
      _flip.forward(from: 0);
    }
    _refresh();
  }

  Future<void> _close() async {
    if (_entry == null) return;
    if (Motion.reduced(context)) {
      _flip.value = 0;
    } else {
      await _flip.reverse();
    }
    _entry?.remove();
    _entry = null;
    _refresh();
  }

  BookFormat get _chosen => _format ?? (b.inStock ? BookFormat.hard : BookFormat.pdf);

  Future<bool> _add({bool quick = false}) async {
    if (!await requireSignIn(context, ref, reason: 'add books to your cart')) return false;
    final format = quick ? (b.inStock ? BookFormat.hard : BookFormat.pdf) : _chosen;
    _adding = true;
    _refresh();
    try {
      if (!mounted) return false;
      if (_entry == null) flyToCart(context, _coverKey, coverUrl: b.coverUrl, title: b.title);
      await ref.read(cartProvider.notifier).add(b.id, format);
      if (mounted) showAppSnack(context, '${format.label} added to cart', actionLabel: bvT('View'), onAction: () => context.push('/cart'));
      return true;
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
      return false;
    } finally {
      _adding = false;
      _refresh();
    }
  }

  Future<void> _toggleWish() async {
    if (!await requireSignIn(context, ref, reason: 'save books to your wishlist')) return;
    try {
      await ref.read(wishlistProvider.notifier).toggle(b);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    }
    _entry?.markNeedsBuild();
  }

  Widget _overlay(BuildContext oc) {
    final heroTag = '${widget.heroPrefix}-${b.id}';
    return Consumer(
      builder: (context, ref, _) {
        return AnimatedBuilder(
          animation: _flip,
          builder: (context, _) {
            final v = Curves.easeInOutCubic.transform(_flip.value);
            final grow = Curves.easeOutBack.transform(_flip.value.clamp(0.0, 1.0));
            final r = Rect.lerp(_from, _to, grow)!;
            final showBack = v >= 0.5;
            final lift = math.sin(v * math.pi);
            return Stack(children: [
              // dim + blur the page behind; tap anywhere to flip back
              Positioned.fill(
                child: GestureDetector(
                  onTap: _close,
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 6 * v, sigmaY: 6 * v),
                    child: ColoredBox(color: Colors.black.withValues(alpha: 0.45 * v)),
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: r,
                child: Focus(
                  autofocus: true,
                  onKeyEvent: (_, e) {
                    if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
                      _close();
                      return KeyEventResult.handled;
                    }
                    return KeyEventResult.ignored;
                  },
                  child: Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0011)
                      ..rotateY(v * math.pi)
                      ..rotateX(0.08 * lift),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        boxShadow: [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.25 + 0.25 * lift), blurRadius: 30 + 40 * lift, offset: Offset(0, 14 + 20 * lift))],
                      ),
                      child: Stack(children: [
                        Positioned.fill(
                          child: showBack
                              ? Transform(
                                  alignment: Alignment.center,
                                  transform: Matrix4.identity()..rotateY(math.pi),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    child: _Back(
                                      book: b,
                                      reveal: ((v - 0.5) * 2).clamp(0.0, 1.0),
                                      onFlipBack: _close,
                                      onDetails: () async {
                                        await _close();
                                        if (mounted) this.context.push('/book/${b.id}?hero=$heroTag');
                                      },
                                    ),
                                  ),
                                )
                              : ClipRRect(borderRadius: BorderRadius.circular(16), child: BookCover(url: b.coverUrl, title: b.title, radius: 16)),
                        ),
                        // glare sweeping across while the card turns
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment(-1.5 + 3 * v, -1),
                                    end: Alignment(-0.5 + 3 * v, 1),
                                    colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.28 * lift), Colors.white.withValues(alpha: 0)],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ]);
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final heroTag = '${widget.heroPrefix}-${b.id}';
    final wished = ref.watch(isWishlistedProvider(b.id));
    final open = _entry != null;
    final front = _Front(book: b, coverKey: _coverKey, heroTag: heroTag, wished: wished, onWish: _toggleWish, adding: _adding, onQuickAdd: () => _add(quick: true), hover: _hover, glow: _glow, showWish: ref.watch(configProvider).feature('wishlist'));
    return Semantics(
      button: true,
      label: bvT('${b.title} by ${b.authorLine}. Tap to flip the card for details.'),
      child: MouseRegion(
        onEnter: (_) {
          setState(() => _hover = true);
          if (!Motion.reduced(context)) _glow.repeat();
        },
        onExit: (_) {
          setState(() => _hover = false);
          _glow.stop();
        },
        child: SizedBox(
          key: _cardKey,
          width: widget.width,
          // the card stays in the grid (invisible while it is flipped out) so nothing moves
          child: AnimatedOpacity(
            opacity: open ? 0 : 1,
            duration: const Duration(milliseconds: 120),
            child: Tilt3D(
              maxAngle: 0.2,
              radius: 16,
              lift: 8,
              child: GestureDetector(behavior: HitTestBehavior.opaque, onTap: _open, child: front),
            ),
          ),
        ),
      ),
    );
  }
}

/// Front of the card – a physical-looking book: spine crease, stacked page
/// edges and a ground shadow, the title on a glass panel, a ribbon discount.
/// Hover: the card lifts, a light sweeps across the cover (holographic sheen),
/// a glowing gradient border rotates around it and a "Click for details" chip
/// appears. Click flips it (see [_BookCardState._open]).
class _Front extends StatelessWidget {
  const _Front({required this.book, required this.coverKey, required this.heroTag, required this.wished, required this.onWish, required this.adding, required this.onQuickAdd, required this.glow, this.hover = false, this.showWish = true});
  final bool hover, showWish;
  final Animation<double> glow;
  final Book book;
  final GlobalKey coverKey;
  final String heroTag;
  final bool wished, adding;
  final Future<void> Function() onWish;
  final VoidCallback onQuickAdd;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final b = book;
    final spec = BookVerseStyle.of(context);
    final radius = math.max(coverRadius(spec), 6.0);
    final accent = AppColors.secondary, accent2 = AppColors.accent;
    return AspectRatio(
      aspectRatio: 0.5,
      child: SpaceCardFrame(
        hover: hover,
        glow: glow,
        radius: radius,
        child: AnimatedScale(
        scale: hover ? 1.035 : 1,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
        child: AnimatedBuilder(
          animation: glow,
          builder: (context, child) => Container(
            key: coverKey,
            // rotating gradient ring (visible on hover)
            padding: const EdgeInsets.all(2.2),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius + 2.2),
              gradient: hover
                  ? SweepGradient(
                      transform: GradientRotation(glow.value * math.pi * 2),
                      colors: [accent, accent2, const Color(0xFF22D3EE), accent],
                    )
                  : null,
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: hover ? 0.45 : 0.28), blurRadius: hover ? 30 : 16, offset: Offset(0, hover ? 18 : 10)),
                if (hover) BoxShadow(color: accent.withValues(alpha: 0.45), blurRadius: 26, spreadRadius: -2),
              ],
            ),
            child: child,
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(radius),
            child: Stack(children: [
              Positioned.fill(child: BookCover(url: b.coverUrl, title: b.title, radius: radius, heroTag: heroTag)),
              // spine: dark band + crease highlight
              const Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 16,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0x99000000), Color(0x33FFFFFF), Color(0x22000000), Color(0x00000000)],
                      stops: [0, 0.35, 0.55, 1],
                    ),
                  ),
                ),
              ),
              // stacked page edges on the right
              Positioned(right: 0, top: 6, bottom: 6, width: 5, child: CustomPaint(painter: _PageEdges())),
              // holographic sheen sweeping across on hover
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedBuilder(
                    animation: glow,
                    builder: (_, _) {
                      if (!hover) return const SizedBox();
                      final x = -2.2 + glow.value * 4.4;
                      return DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment(x - 0.6, -1),
                            end: Alignment(x + 0.6, 1),
                            colors: [
                              Colors.white.withValues(alpha: 0),
                              const Color(0xFF22D3EE).withValues(alpha: 0.18),
                              Colors.white.withValues(alpha: 0.38),
                              accent.withValues(alpha: 0.18),
                              Colors.white.withValues(alpha: 0),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
              // bottom fade so the glass panel reads well
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.58, 1],
                      colors: [Colors.transparent, Colors.black.withValues(alpha: 0.55)],
                    ),
                  ),
                ),
              ),
              if (b.discountPercent > 0) Positioned(left: 0, top: 14, child: _Ribbon(percent: b.discountPercent, shine: hover ? glow : null)),
              if (showWish) Positioned(right: 8, top: 8, child: HeartButton(active: wished, onTap: onWish, size: 18)),
              if (!b.inStock)
                Positioned(
                  right: 10,
                  top: 50,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.7), borderRadius: BorderRadius.circular(6)),
                    child: Text(bvT('PDF only'), style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700)),
                  ),
                ),
              // hover hint
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: hover ? 1 : 0,
                    duration: const Duration(milliseconds: 220),
                    child: AnimatedSlide(
                      offset: hover ? Offset.zero : const Offset(0, 0.08),
                      duration: const Duration(milliseconds: 260),
                      child: Align(
                        alignment: const Alignment(0, -0.1),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          decoration: BoxDecoration(
                            gradient: LinearGradient(colors: [accent, accent.withValues(alpha: 0.75)]),
                            borderRadius: BorderRadius.circular(30),
                            boxShadow: [BoxShadow(color: accent.withValues(alpha: 0.6), blurRadius: 18)],
                          ),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.threesixty_rounded, color: Colors.white, size: 16),
                            SizedBox(width: 6),
                            Text(bvT('Click for details'), style: TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // glass title panel
              Positioned(
                left: 8,
                right: 8,
                bottom: 8,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(math.min(radius, 14)),
                  // (no real blur: 50+ backdrop filters per page would cost smoothness)
                  child: AnimatedContainer(
                      duration: const Duration(milliseconds: 260),
                      padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white.withValues(alpha: hover ? 0.22 : 0.14), Colors.black.withValues(alpha: hover ? 0.62 : 0.5)]),
                        borderRadius: BorderRadius.circular(math.min(radius, 14)),
                        border: Border.all(color: Colors.white.withValues(alpha: hover ? 0.35 : 0.18)),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 320),
                          width: hover ? 42 : 20,
                          height: 3,
                          margin: const EdgeInsets.only(bottom: 6),
                          decoration: BoxDecoration(borderRadius: BorderRadius.circular(3), gradient: LinearGradient(colors: [accent, accent2])),
                        ),
                        Text(
                          spec.uppercaseTitles ? b.title.toUpperCase() : b.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.titleSmall?.copyWith(color: Colors.white, height: 1.22, fontSize: 14.5, shadows: const [Shadow(color: Colors.black54, blurRadius: 6)]),
                        ),
                      ]),
                    ),
                ),
              ),
            ]),
          ),
        ),
      ),
      ),
    );
  }
}

/// Thin stacked page lines along the fore-edge of the book.
class _PageEdges extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = const Color(0xFFF4EEE0));
    final p = Paint()
      ..color = const Color(0x33000000)
      ..strokeWidth = 0.6;
    for (var x = 0.8; x < s.width; x += 1.4) {
      canvas.drawLine(Offset(x, 0), Offset(x, s.height), p);
    }
    canvas.drawRect(Offset.zero & s, Paint()..shader = const LinearGradient(colors: [Color(0x55000000), Color(0x00000000)]).createShader(Offset.zero & s));
  }

  @override
  bool shouldRepaint(_PageEdges o) => false;
}

/// Folded corner ribbon for the discount, with a light sweep on hover.
class _Ribbon extends StatelessWidget {
  const _Ribbon({required this.percent, this.shine});
  final int percent;
  final Animation<double>? shine;

  @override
  Widget build(BuildContext context) {
    final body = Container(
      padding: const EdgeInsets.fromLTRB(12, 5, 12, 5),
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [Color(0xFFEF4444), Color(0xFFF97316)]),
        borderRadius: BorderRadius.horizontal(right: Radius.circular(14)),
        boxShadow: [BoxShadow(color: Color(0x66EF4444), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: Text(bvT('$percent% OFF'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 11.5, letterSpacing: 0.4)),
    );
    if (shine == null) return body;
    return AnimatedBuilder(
      animation: shine!,
      builder: (_, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (r) => LinearGradient(
          begin: Alignment(-3 + shine!.value * 6, 0),
          end: Alignment(-2 + shine!.value * 6, 0),
          colors: const [Color(0x00FFFFFF), Color(0x88FFFFFF), Color(0x00FFFFFF)],
        ).createShader(r),
        child: child,
      ),
      child: body,
    );
  }
}

/// Back of the card: full details and reviews, plus the purchase panel (format choice, prices,
/// Add to cart, Buy now, wishlist, share). Admins can hide the panel (design.card_purchase_controls).
class _Back extends ConsumerWidget {
  const _Back({required this.book, required this.onFlipBack, required this.onDetails, this.reveal = 1});
  final Book book;
  final VoidCallback onFlipBack, onDetails;
  final double reveal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final b = book;
    final t = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reviews = ref.watch(reviewsProvider((b.id, 'recent', null))).value ?? const <Review>[];
    final dist = ref.watch(ratingDistributionProvider(b.id)).value ?? const <int, int>{};
    final total = dist.values.fold(0, (a, n) => a + n);
    final avg = total == 0 ? 0.0 : dist.entries.fold(0, (a, e) => a + e.key * e.value) / total;
    final fg = dark ? Colors.white : AppColors.primary;
    final body = t.bodyMedium?.copyWith(height: 1.5, color: fg.withValues(alpha: 0.9));
    Widget stagger(int i, Widget child) {
      final p = ((reveal * 1.6) - i * 0.1).clamp(0.0, 1.0);
      return Opacity(opacity: p, child: Transform.translate(offset: Offset(0, 14 * (1 - p)), child: child));
    }

    Widget fact(IconData i, String label, String value) => Container(
      width: 172,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppColors.secondary.withValues(alpha: 0.25))),
      child: Row(children: [
        Icon(i, size: 18, color: AppColors.secondary),
        const SizedBox(width: 8),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: t.labelSmall?.copyWith(color: AppColors.muted)),
            Text(value, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.labelLarge?.copyWith(color: fg)),
          ]),
        ),
      ]),
    );
    Widget heading(String s) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 8), child: Text(s, style: t.titleSmall?.copyWith(color: fg, letterSpacing: 0.3)));

    return Container(
      // solid enough to read on every theme (glass/neon included)
      decoration: BoxDecoration(
        color: dark ? Color.alphaBlend(AppColors.secondary.withValues(alpha: 0.06), AppColors.darkSurface) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.secondary.withValues(alpha: 0.45)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: onFlipBack,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 12),
            decoration: BoxDecoration(gradient: AppColors.brandGradient),
            child: Row(children: [
              SizedBox(width: 46, height: 66, child: BookCover(url: b.coverUrl, title: b.title, radius: 4)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleMedium?.copyWith(color: Colors.white, height: 1.2)),
                  const SizedBox(height: 2),
                  Text(b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.bodySmall?.copyWith(color: Colors.white70)),
                ]),
              ),
              Tooltip(message: bvT('Flip back'), child: Icon(Icons.flip_to_front_rounded, size: 24, color: Colors.white)),
            ]),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
            children: [
              stagger(0, heading('About this book')),
              stagger(1, Text((b.description ?? '').isEmpty ? 'No description available yet.' : b.description!, style: body)),
              stagger(2, heading('Details')),
              stagger(3, Wrap(spacing: 8, runSpacing: 8, children: [
                fact(Icons.person_rounded, 'Author', b.authorLine),
                fact(Icons.category_rounded, 'Category', b.categories.isEmpty ? '—' : b.categories.join(', ')),
                fact(Icons.description_rounded, 'Pages', b.pages?.toString() ?? '—'),
                fact(Icons.translate_rounded, 'Language', b.language),
                fact(Icons.event_rounded, 'Published', b.publicationYear?.toString() ?? '—'),
                if ((b.publisher ?? '').isNotEmpty) fact(Icons.apartment_rounded, 'Publisher', b.publisher!),
                if ((b.isbn13 ?? '').isNotEmpty) fact(Icons.qr_code_rounded, 'ISBN', b.isbn13!),
                fact(Icons.inventory_2_rounded, 'Formats', [if (b.hardAvailable) 'Hard copy', if (b.pdfAvailable) 'PDF'].join(' · ')),
              ])),
              stagger(4, heading('Ratings & reviews')),
              stagger(5, Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Column(children: [
                  Text(total == 0 ? '–' : avg.toStringAsFixed(1), style: t.displaySmall?.copyWith(color: fg, fontWeight: FontWeight.w800)),
                  RatingStars(rating: avg, size: 14),
                  Text(total == 1 ? '1 rating' : '$total ratings', style: t.bodySmall?.copyWith(color: AppColors.muted)),
                ]),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(children: [
                    for (var star = 5; star >= 1; star--)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Row(children: [
                          Text(bvT('$star'), style: t.labelSmall?.copyWith(color: fg)),
                          const SizedBox(width: 6),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                minHeight: 6,
                                value: total == 0 ? 0 : (dist[star] ?? 0) / total,
                                backgroundColor: fg.withValues(alpha: 0.1),
                                valueColor: AlwaysStoppedAnimation(AppColors.accent),
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          SizedBox(width: 22, child: Text(bvT('${dist[star] ?? 0}'), style: t.labelSmall?.copyWith(color: AppColors.muted))),
                        ]),
                      ),
                  ]),
                ),
              ])),
              const SizedBox(height: 10),
              if (reviews.isEmpty)
                stagger(6, Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), border: Border.all(color: fg.withValues(alpha: 0.12))),
                  child: Row(children: [
                    Icon(Icons.rate_review_outlined, color: AppColors.muted),
                    const SizedBox(width: 10),
                    Expanded(child: Text(bvT('No reviews yet – be the first to review this book on its page.'), style: t.bodySmall?.copyWith(color: AppColors.muted))),
                  ]),
                )),
              for (var i = 0; i < reviews.length && i < 6; i++)
                stagger(6 + i, Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(borderRadius: BorderRadius.circular(12), color: fg.withValues(alpha: 0.04), border: Border.all(color: fg.withValues(alpha: 0.1))),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      CircleAvatar(radius: 13, backgroundColor: AppColors.secondary.withValues(alpha: 0.2), child: Text((reviews[i].authorName ?? 'R')[0].toUpperCase(), style: TextStyle(fontSize: 12, color: AppColors.secondary))),
                      const SizedBox(width: 8),
                      Expanded(child: Text(reviews[i].authorName ?? 'Reader', style: t.labelLarge?.copyWith(color: fg))),
                      if (reviews[i].verified) Icon(Icons.verified_rounded, size: 15, color: AppColors.success),
                      const SizedBox(width: 6),
                      RatingStars(rating: reviews[i].rating.toDouble(), size: 12),
                    ]),
                    if ((reviews[i].title ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(reviews[i].title!, style: t.titleSmall?.copyWith(color: fg))),
                    if ((reviews[i].body ?? '').isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text(reviews[i].body!, style: body)),
                  ]),
                )),
            ],
          ),
        ),
        if (ref.watch(configProvider).design['card_purchase_controls'] != false) _BuyPanel(book: b, onDetails: onDetails),
        InkWell(
          onTap: onDetails,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 11),
            decoration: BoxDecoration(border: Border(top: BorderSide(color: fg.withValues(alpha: 0.1)))),
            child: Text(bvT('Open the full book page →'), textAlign: TextAlign.center, style: t.labelLarge?.copyWith(color: AppColors.secondary)),
          ),
        ),
      ]),
    );
  }
}


/// Horizontal shelf of cards with staggered entrance animation.
class BookShelf extends StatelessWidget {
  const BookShelf({super.key, required this.books, this.heroPrefix = 'shelf'});
  final List<Book> books;
  final String heroPrefix;

  @override
  Widget build(BuildContext context) {
    final reduced = Motion.reduced(context);
    return SizedBox(
      height: 344,
      child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
        scrollDirection: Axis.horizontal,
        itemCount: books.length,
        separatorBuilder: (_, _) => const SizedBox(width: 16),
        itemBuilder: (_, i) {
          final card = Entrance3D(index: i, child: BookCard(book: books[i], heroPrefix: '$heroPrefix-$i'));
          if (reduced || i > 6) return card;
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: Duration(milliseconds: 320 + i * 70),
            curve: Curves.easeOutCubic,
            builder: (_, v, child) => Opacity(
              opacity: v,
              child: Transform.translate(offset: Offset(30 * (1 - v), 0), child: child),
            ),
            child: card,
          );
        },
      ),
    );
  }
}


/// Purchase controls inside the expanded card. The reader must pick a format when both exist –
/// nothing is pre-selected silently – and a second tap while adding is ignored.
class _BuyPanel extends ConsumerStatefulWidget {
  const _BuyPanel({required this.book, required this.onDetails});
  final Book book;
  final VoidCallback onDetails;
  @override
  ConsumerState<_BuyPanel> createState() => _BuyPanelState();
}

class _BuyPanelState extends ConsumerState<_BuyPanel> {
  BookFormat? _format;
  bool _busy = false;

  Book get b => widget.book;
  List<BookFormat> get _formats => [if (b.inStock) BookFormat.hard, if (b.pdfAvailable) BookFormat.pdf];

  @override
  void initState() {
    super.initState();
    if (_formats.length == 1) _format = _formats.first; // only one option: nothing to choose
  }

  Future<void> _add({required bool buyNow}) async {
    if (_busy || _format == null) return;
    if (!await requireSignIn(context, ref, reason: 'add books to your cart')) return;
    setState(() => _busy = true);
    try {
      await ref.read(cartProvider.notifier).add(b.id, _format!);
      if (!mounted) return;
      if (buyNow) {
        context.push('/checkout');
      } else {
        showAppSnack(context, '${_format!.label} added to cart', actionLabel: bvT('View'), onAction: () => context.push('/cart'));
      }
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final wished = ref.watch(isWishlistedProvider(b.id));
    Widget option(BookFormat f) {
      final p = f == BookFormat.hard ? b.hard : b.pdf;
      final sel = _format == f;
      return Expanded(
        child: Semantics(
          button: true,
          selected: sel,
          label: '${f.label}, ${Money.pkr(p.selling)}',
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _format = f),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: sel ? AppColors.secondary : AppColors.border, width: sel ? 2 : 1),
                color: sel ? AppColors.secondary.withValues(alpha: 0.08) : null,
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(f == BookFormat.hard ? Icons.menu_book_rounded : Icons.picture_as_pdf_rounded, size: 16, color: AppColors.secondary),
                  const SizedBox(width: 6),
                  Text(bvT(f.label), style: t.labelLarge),
                  const Spacer(),
                  if (sel) Icon(Icons.check_circle_rounded, size: 16, color: AppColors.secondary),
                ]),
                const SizedBox(height: 4),
                Text(Money.pkr(p.selling), style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                if (p.hasDiscount)
                  Text('${Money.pkr(p.original!)} · ${bvT('save')} ${Money.pkr(p.savings)} (${p.discountPercentRounded}%)',
                      style: t.bodySmall?.copyWith(color: AppColors.success)),
                Text(
                  f == BookFormat.hard ? (b.lowStock ? bvT('Only a few left') : bvT('In stock · delivered')) : bvT('Instant access in My Library'),
                  style: t.bodySmall?.copyWith(color: AppColors.muted),
                ),
              ]),
            ),
          ),
        ),
      );
    }

    // own background + a divider line so the scrolling description above never looks overlapped
    return DecoratedBox(
      decoration: BoxDecoration(color: Colors.black.withValues(alpha: .28), border: Border(top: BorderSide(color: Colors.white.withValues(alpha: .14)))),
      child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(bvT('Choose a format'), style: t.titleSmall),
        const SizedBox(height: 8),
        if (_formats.isEmpty)
          Text(bvT('Currently unavailable – add it to your wishlist to hear when it is back.'), style: t.bodySmall?.copyWith(color: AppColors.muted))
        else
          Row(children: [for (final (i, f) in _formats.indexed) ...[if (i > 0) const SizedBox(width: 10), option(f)]]),
        const SizedBox(height: 10),
        if (b.freeRead)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton.icon(
              onPressed: () => context.push('/read-free/${b.id}'),
              icon: const Icon(Icons.auto_stories_rounded),
              label: Text(bvT('Read for Free – online, no purchase needed')),
            ),
          ),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.icon(
            onPressed: _busy || _format == null ? null : () => _add(buyNow: false),
            icon: _busy ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_shopping_cart_rounded, size: 18),
            label: Text(_format == null && _formats.length > 1 ? bvT('Select a format') : bvT('Add to cart')),
          ),
          FilledButton.tonalIcon(
            onPressed: _busy || _format == null ? null : () => _add(buyNow: true),
            icon: const Icon(Icons.bolt_rounded, size: 18),
            label: Text(bvT('Buy now')),
          ),
          IconButton.outlined(
            tooltip: wished ? bvT('Remove from wishlist') : bvT('Add to wishlist'),
            onPressed: () async {
              if (!await requireSignIn(context, ref, reason: 'save books to your wishlist')) return;
              await ref.read(wishlistProvider.notifier).toggle(b);
            },
            icon: Icon(wished ? Icons.favorite_rounded : Icons.favorite_border_rounded, color: wished ? AppColors.discount : null),
          ),
          IconButton.outlined(
            tooltip: bvT('Share book'),
            onPressed: () => SharePlus.instance.share(ShareParams(text: '${b.title} by ${b.authorLine} – ${Env.liveUrl}/book/${b.id}')),
            icon: const Icon(Icons.share_rounded),
          ),
        ]),
      ]),
    ),
    );
  }
}
