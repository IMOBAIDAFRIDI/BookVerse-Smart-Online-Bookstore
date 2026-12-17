import 'package:flutter/foundation.dart' show kIsWeb;
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config/site_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/theme_controller.dart';
import '../../catalog/data/catalog_repository.dart';

/// Old `/splash` route target: the router now sends `/splash` straight on, and the
/// splash itself is the [LaunchSplash] overlay shown over the first page.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});
  @override
  Widget build(BuildContext context) => ColoredBox(color: AppColors.darkBackground);
}

/// Premium launch splash shown on every start of the website / app for the
/// configured time (default exactly 5 s, CMS → Branding → Splash).
/// It sits on top of the router, so the home page (or a deep-linked page)
/// loads underneath while it plays, then it fades away by itself.
class LaunchSplash extends ConsumerStatefulWidget {
  const LaunchSplash({super.key, required this.child});
  final Widget child;
  @override
  ConsumerState<LaunchSplash> createState() => _LaunchSplashState();
}

class _LaunchSplashState extends ConsumerState<LaunchSplash> with TickerProviderStateMixin {
  late final SiteConfig _cfg = savedSiteConfig(ref.read(sharedPrefsProvider));
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: _cfg.splashMs));
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  bool _done = false;

  @override
  void initState() {
    super.initState();
    // On the web the instant HTML/CSS splash in index.html already covers the first 5 s.
    if (kIsWeb || !_cfg.splashEnabled || Uri.base.queryParameters['nosplash'] == '1') {
      _done = true;
      return;
    }
    ref.read(categoriesProvider.future).ignore();
    _c.forward().whenComplete(() {
      if (mounted) setState(() => _done = true);
      _loop.stop();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _loop.dispose();
    super.dispose();
  }

  double _seg(double a, double b, [Curve c = Curves.easeInOutCubic]) => c.transform(((_c.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) {
    if (_done) return widget.child;
    final cfg = ref.watch(siteConfigProvider).value ?? _cfg;
    final name = cfg.appName;
    final tagline = cfg.tagline;
    final minimal = cfg.splashStyle == 'minimal';
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: AnimatedBuilder(
            animation: Listenable.merge([_c, _loop]),
            builder: (context, _) {
              final fadeIn = _seg(0, 0.08);
              final fadeOut = 1 - _seg(0.9, 1.0, Curves.easeIn);
              final open = _seg(0.44, 0.7);
              final pages = _seg(0.55, 0.9);
              final logo = _seg(0.48, 0.62, Curves.easeOutBack);
              final chars = (_seg(0.66, 0.86, Curves.linear) * tagline.length).round();
              final zoomOut = 1 + 0.08 * _seg(0.9, 1.0);
              final glow = 0.6 + 0.4 * math.sin(_loop.value * math.pi * 2 * 2);
              final half = name.length > 4 ? name.length ~/ 2 : name.length;
              final entry = _seg(0, 0.42, Curves.easeOutCubic);
              return IgnorePointer(
                ignoring: _c.value > 0.9,
                child: Opacity(
                  opacity: (fadeIn * fadeOut).clamp(0.0, 1.0),
                  child: Material(
                    color: AppColors.darkBackground,
                    child: Transform.scale(
                      scale: zoomOut,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  radius: 0.8 + open * 0.5,
                                  colors: [AppColors.secondary.withValues(alpha: 0.5 * open * glow), AppColors.darkBackground],
                                ),
                              ),
                            ),
                          ),
                          if (!minimal) Positioned.fill(child: CustomPaint(painter: _Particles(_loop.value, fadeIn))),
                          if (!minimal) Positioned.fill(child: CustomPaint(painter: _FloatingPages(pages))),
                          Center(
                            child: SingleChildScrollView(
                              physics: const NeverScrollableScrollPhysics(),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!minimal) SizedBox(
                                    width: 240,
                                    height: 170,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        boxShadow: [BoxShadow(color: AppColors.accent.withValues(alpha: 0.25 * open * glow), blurRadius: 80, spreadRadius: 10)],
                                      ),
                                      child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
                                        // light rays behind the book once it opens
                                        Positioned(
                                          left: -260, right: -260, top: -280, bottom: -280,
                                          child: Opacity(
                                            opacity: open,
                                            child: Transform.rotate(angle: _loop.value * math.pi * 2 / 4, child: CustomPaint(painter: _Rays())),
                                          ),
                                        ),
                                        // the book flies in from far away while spinning in 3D
                                        Transform(
                                          alignment: Alignment.center,
                                          transform: Matrix4.identity()
                                            ..setEntry(3, 2, 0.0014)
                                            ..rotateY(-math.pi * 3 * (1 - entry) - 0.35 * entry + math.sin(_loop.value * math.pi * 2) * 0.08 * entry)
                                            ..rotateX(0.18 * (1 - entry) + 0.1)
                                            ..scaleByDouble(0.2 + 0.8 * entry, 0.2 + 0.8 * entry, 1, 1)
                                            ..translateByDouble(0, -8 * math.sin(_loop.value * math.pi * 2) * entry, 0, 1),
                                          child: _OpeningBook(open: open),
                                        ),
                                        // two glowing orbits
                                        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Orbits(_loop.value, entry)))),
                                      ]),
                                    ),
                                  ),
                                  const SizedBox(height: 36),
                                  Opacity(
                                    opacity: logo.clamp(0.0, 1.0),
                                    child: Transform.scale(
                                      scale: 0.7 + 0.3 * logo,
                                      child: Column(
                                        children: [
                                          if (cfg.splashLogoUrl != null)
                                            Padding(
                                              padding: const EdgeInsets.only(bottom: 12),
                                              child: Image.network(cfg.splashLogoUrl!, height: 64, errorBuilder: (_, _, _) => const SizedBox()),
                                            ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              for (var i = 0; i < name.length; i++)
                                                Builder(builder: (context) {
                                                  final p = _seg(0.5 + i * 0.018, 0.6 + i * 0.018, Curves.easeOutBack);
                                                  return Opacity(
                                                    opacity: p.clamp(0.0, 1.0),
                                                    child: Transform(
                                                      alignment: Alignment.topCenter,
                                                      transform: Matrix4.identity()
                                                        ..setEntry(3, 2, 0.004)
                                                        ..rotateX(-math.pi / 2 * (1 - p))
                                                        ..translateByDouble(0, -20 * (1 - p), 0, 1),
                                                      child: Text(
                                                        name[i],
                                                        style: Theme.of(context).textTheme.displaySmall?.copyWith(
                                                          letterSpacing: 1.2,
                                                          fontWeight: FontWeight.w800,
                                                          color: i < half ? Colors.white : AppColors.accent,
                                                          shadows: [Shadow(color: (i < half ? AppColors.secondary : AppColors.accent).withValues(alpha: 0.8), blurRadius: 18)],
                                                        ),
                                                      ),
                                                    ),
                                                  );
                                                }),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  SizedBox(
                                    height: 28,
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 24),
                                      child: Text(
                                        tagline.substring(0, chars.clamp(0, tagline.length)),
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Colors.white70, letterSpacing: 0.8),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 28),
                                  SizedBox(
                                    width: 160,
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(4),
                                      child: LinearProgressIndicator(
                                        value: _c.value,
                                        minHeight: 3,
                                        backgroundColor: Colors.white12,
                                        valueColor: AlwaysStoppedAnimation(AppColors.accent),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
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

/// Glowing dust drifting upwards.
class _Particles extends CustomPainter {
  _Particles(this.t, this.alpha);
  final double t, alpha;
  static final _seeds = [for (var i = 0; i < 40; i++) (math.Random(i * 13 + 1).nextDouble(), math.Random(i * 31 + 7).nextDouble(), math.Random(i * 5 + 11).nextDouble())];

  @override
  void paint(Canvas canvas, Size s) {
    for (final (x, y, r) in _seeds) {
      final p = (y + t * (0.3 + r * 0.5)) % 1.0;
      final cx = s.width * x + math.sin((t + r) * math.pi * 2) * 18;
      final cy = s.height * (1 - p);
      final a = (math.sin(p * math.pi) * 0.8 * alpha).clamp(0.0, 1.0);
      final paint = Paint()
        ..color = (r > 0.6 ? AppColors.accent : const Color(0xFFC4B5FD)).withValues(alpha: a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
      canvas.drawCircle(Offset(cx, cy), 1.2 + r * 2.4, paint);
    }
  }

  @override
  bool shouldRepaint(_Particles o) => true;
}

class _OpeningBook extends StatelessWidget {
  const _OpeningBook({required this.open});
  final double open;

  @override
  Widget build(BuildContext context) {
    const w = 110.0, h = 150.0;
    Widget page(double angle, Color color) => Transform(
      alignment: Alignment.centerLeft,
      transform: Matrix4.identity()
        ..setEntry(3, 2, 0.0015)
        ..rotateY(-angle),
      child: Container(
        width: w - 4,
        height: h - 6,
        decoration: BoxDecoration(
          color: color,
          borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
        ),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < 9; i++) Container(margin: const EdgeInsets.only(bottom: 7), height: 3, width: i.isEven ? 70 : 56, color: Colors.black12),
          ],
        ),
      ),
    );
    return Stack(
      clipBehavior: Clip.none,
      children: [
        // back cover + page block
        Positioned(
          left: 120,
          top: 10,
          child: Container(
            width: w,
            height: h,
            decoration: BoxDecoration(color: AppColors.primary, borderRadius: BorderRadius.circular(4)),
          ),
        ),
        Positioned(left: 120, top: 13, child: page(0, const Color(0xFFF5F0E6))),
        // pages fanning
        for (var i = 0; i < 4; i++) Positioned(left: 120, top: 13, child: page(math.pi * open * (0.55 + i * 0.12), const Color(0xFFFFFBF2))),
        // front cover swinging open around the spine
        Positioned(
          left: 120,
          top: 10,
          child: Transform(
            alignment: Alignment.centerLeft,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0015)
              ..rotateY(-math.pi * open * 0.97),
            child: Container(
              width: w,
              height: h,
              decoration: BoxDecoration(
                gradient: AppColors.brandGradient,
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(6)),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 20, offset: const Offset(8, 10))],
              ),
              child: open < 0.5 ? Icon(Icons.auto_stories_rounded, color: AppColors.accent, size: 44) : null,
            ),
          ),
        ),
      ],
    );
  }
}

class _FloatingPages extends CustomPainter {
  _FloatingPages(this.t);
  final double t;
  static final _rnd = List.generate(14, (i) => math.Random(i * 7 + 3));
  static final _seeds = [for (final r in _rnd) (r.nextDouble(), r.nextDouble(), r.nextDouble())];

  @override
  void paint(Canvas canvas, Size s) {
    if (t <= 0) return;
    for (final (x, y, r) in _seeds) {
      final cx = s.width * (0.2 + x * 0.6);
      final cy = s.height * 0.5 - t * s.height * (0.25 + y * 0.3);
      canvas.save();
      canvas.translate(cx, cy);
      canvas.rotate((r - 0.5) * 2 + t * 2 * (r - 0.5));
      canvas.drawRRect(
        RRect.fromRectAndRadius(const Rect.fromLTWH(-9, -12, 18, 24), const Radius.circular(2)),
        Paint()..color = Colors.white.withValues(alpha: (1 - t) * 0.7 * (0.4 + r * 0.6)),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_FloatingPages o) => o.t != t;
}

/// Soft golden light rays behind the opened book.
class _Rays extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final r = s.shortestSide / 2;
    final p = Paint()
      ..shader = RadialGradient(colors: [AppColors.accent.withValues(alpha: 0.28), AppColors.accent.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: c, radius: r));
    for (var i = 0; i < 20; i++) {
      final a = i * math.pi * 2 / 20;
      final path = Path()
        ..moveTo(c.dx, c.dy)
        ..lineTo(c.dx + math.cos(a - 0.05) * r, c.dy + math.sin(a - 0.05) * r)
        ..lineTo(c.dx + math.cos(a + 0.05) * r, c.dy + math.sin(a + 0.05) * r)
        ..close();
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(_Rays o) => false;
}

/// Two tilted rings with glowing beads circling the book.
class _Orbits extends CustomPainter {
  _Orbits(this.t, this.alpha);
  final double t, alpha;

  @override
  void paint(Canvas canvas, Size s) {
    if (alpha <= 0) return;
    final c = s.center(Offset.zero);
    for (final (rx, speed, color) in [(150.0, 1.0, AppColors.accent), (190.0, -0.65, const Color(0xFFA78BFA))]) {
      final ry = rx * 0.28;
      canvas.drawOval(Rect.fromCenter(center: c, width: rx * 2, height: ry * 2), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = color.withValues(alpha: 0.25 * alpha));
      final a = t * math.pi * 2 * speed * 1.5;
      final pos = c + Offset(math.cos(a) * rx, math.sin(a) * ry);
      canvas.drawCircle(pos, 9, Paint()
        ..color = color.withValues(alpha: 0.5 * alpha)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 10));
      canvas.drawCircle(pos, 4.5, Paint()..color = color.withValues(alpha: alpha));
    }
  }

  @override
  bool shouldRepaint(_Orbits o) => true;
}
