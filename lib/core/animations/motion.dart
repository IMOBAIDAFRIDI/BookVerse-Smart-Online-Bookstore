import 'dart:ui' as ui;
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'space_fx.dart';

import 'immersive.dart';

/// Motion tokens. Every animation in the app reads its duration from here
/// so "reduce motion" (OS accessibility setting) disables them globally.
abstract final class Motion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const slow = Duration(milliseconds: 400);
  static const emphasized = Curves.easeOutCubic;
  static const spring = Curves.elasticOut;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;

  static Duration of(BuildContext context, [Duration d = normal]) =>
      reduced(context) ? Duration.zero : d;
}

/// Scales down slightly while pressed and springs back – used on buttons
/// and cards for tactile feedback.
class PressableScale extends StatefulWidget {
  const PressableScale({
    super.key,
    required this.child,
    this.onTap,
    this.scale = 0.96,
  });
  final Widget child;
  final VoidCallback? onTap;
  final double scale;

  @override
  State<PressableScale> createState() => _PressableScaleState();
}

class _PressableScaleState extends State<PressableScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null
          ? null
          : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1,
        duration: Motion.of(context, _down ? Motion.fast : Motion.slow),
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

/// Lifts a card on desktop hover.
class HoverLift extends StatefulWidget {
  const HoverLift({super.key, required this.child});
  final Widget child;

  @override
  State<HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<HoverLift> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: Motion.of(context, Motion.normal),
        curve: Motion.emphasized,
        transform: Matrix4.translationValues(0, _hover ? -6 : 0, 0),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          boxShadow: _hover
              ? [
                  BoxShadow(
                    color: const Color(0xFF7C3AED).withValues(alpha: 0.18),
                    blurRadius: 28,
                    offset: const Offset(0, 14),
                  ),
                ]
              : const [],
        ),
        child: widget.child,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// 3D motion system
// ---------------------------------------------------------------------------

/// Perspective tilt that follows the mouse (desktop/web) or finger (mobile),
/// with a moving light sheen. Uses only transforms, so it stays at 60 fps.
class Tilt3D extends StatefulWidget {
  const Tilt3D({
    super.key,
    required this.child,
    this.maxAngle = 0.16,
    this.radius = 20,
    this.sheen = true,
    this.lift = 10,
  });
  final Widget child;
  final double maxAngle; // radians
  final double radius;
  final bool sheen;
  final double lift;

  @override
  State<Tilt3D> createState() => _Tilt3DState();
}

class _Tilt3DState extends State<Tilt3D> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  Offset _target = Offset.zero, _from = Offset.zero, _cur = Offset.zero;
  bool _active = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(
      () => setState(
        () => _cur = Offset.lerp(
          _from,
          _target,
          Curves.easeOutCubic.transform(_c.value),
        )!,
      ),
    );
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _go(Offset t, {bool active = true}) {
    if (Motion.reduced(context)) return;
    _from = _cur;
    _target = t;
    _active = active;
    _c.forward(from: 0);
  }

  void _track(Offset local, Size size) {
    final dx = (local.dx / size.width).clamp(0.0, 1.0) * 2 - 1;
    final dy = (local.dy / size.height).clamp(0.0, 1.0) * 2 - 1;
    _go(Offset(dx, dy));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(
          box.maxWidth.isFinite ? box.maxWidth : 200,
          box.maxHeight.isFinite ? box.maxHeight : 300,
        );
        final m = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..translateByDouble(
            0.0,
            -widget.lift * (_active ? 1 : _cur.distance.clamp(0, 1)),
            0.0,
            1.0,
          )
          ..rotateX(-_cur.dy * widget.maxAngle)
          ..rotateY(_cur.dx * widget.maxAngle);
        return MouseRegion(
          onHover: (e) => _track(e.localPosition, size),
          onExit: (_) => _go(Offset.zero, active: false),
          child: Listener(
            onPointerDown: (e) => _track(e.localPosition, size),
            onPointerMove: (e) => _track(e.localPosition, size),
            onPointerUp: (_) => _go(Offset.zero, active: false),
            onPointerCancel: (_) => _go(Offset.zero, active: false),
            child: RepaintBoundary(
              child: Transform(
                alignment: Alignment.center,
                transform: m,
                child: Stack(
                  children: [
                    widget.child,
                    if (widget.sheen && _cur != Offset.zero)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(widget.radius),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: Alignment(_cur.dx, _cur.dy),
                                  radius: 1.1,
                                  colors: [
                                    Colors.white.withValues(
                                      alpha: 0.20 * _cur.distance.clamp(0, 1),
                                    ),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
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
    );
  }
}

/// Staggered 3D entrance: the item flips up from a slight backward tilt
/// while fading and rising. Disabled when the OS asks for reduced motion.
class Entrance3D extends StatefulWidget {
  const Entrance3D({
    super.key,
    required this.child,
    this.index = 0,
    this.axis = Axis.horizontal,
    this.space = true,
  });
  final Widget child;
  final int index;
  final Axis axis;
  /// false = classic flip-up (admin console); true = admin-chosen space style.
  final bool space;

  @override
  State<Entrance3D> createState() => _Entrance3DState();
}

class _Entrance3DState extends State<Entrance3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.space && spaceStyle.value != null ? 850 : 380),
  );
  late final Animation<double> _t = CurvedAnimation(
    parent: _c,
    curve: Curves.easeOutCubic,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (Motion.reduced(context)) {
        _c.value = 1;
      } else {
        Future<void>.delayed(
          Duration(milliseconds: 25 * (widget.index % 12)),
          () {
            if (mounted) _c.forward();
          },
        );
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _t,
    child: widget.child,
    builder: (context, child) {
      if (widget.space && spaceStyle.value != null) return spaceEntrance(spaceStyle.value, _c.value, child!, index: widget.index);
      final v = _t.value;
      final m = Matrix4.identity()
        ..setEntry(3, 2, 0.0014)
        ..translateByDouble(0.0, (1 - v) * 40, 0.0, 1.0);
      if (widget.axis == Axis.horizontal) {
        m.rotateX((1 - v) * 0.75);
      } else {
        m.rotateY((1 - v) * 0.6);
      }
      return Opacity(
        opacity: v.clamp(0, 1),
        child: Transform(
          alignment: Alignment.bottomCenter,
          transform: m,
          child: child,
        ),
      );
    },
  );
}

/// 3D page transition used for every route: the new page swings in around
/// the vertical axis with depth, the old page recedes into the background.
class Perspective3DTransitionsBuilder extends PageTransitionsBuilder {
  const Perspective3DTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (Motion.reduced(context)) return child;
    final inT = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    final outT = CurvedAnimation(
      parent: secondaryAnimation,
      curve: Curves.easeOutCubic,
    );
    final style = spaceStyle.value;
    // Every customer page arrives in the admin-chosen 3D space style, so all of
    // its text and cards move together (admin pages use no transition).
    return AnimatedBuilder(
      animation: Listenable.merge([inT, outT]),
      child: child,
      builder: (context, child) {
        final a = inT.value, b = outT.value, r = 1 - a;
        final w = MediaQuery.sizeOf(context).width;
        final m = Matrix4.identity()..setEntry(3, 2, 0.0012);
        Alignment origin = Alignment.center;
        double blur = 0;
        switch (style) {
          case SpaceStyle.galaxy:
            // pages are slots on a huge carousel: rotate around a pivot behind the screen
            origin = Alignment.center;
            m
              ..translateByDouble(0, 0, -w * 0.6, 1)
              ..rotateY(r * 0.9 - b * 0.5)
              ..translateByDouble(0, 0, w * 0.6, 1)
              ..scaleByDouble(1 - 0.08 * b, 1 - 0.08 * b, 1, 1);
          case SpaceStyle.planets:
            // spiral in along an orbit, settle; the old page drifts out of orbit
            final ang = r * math.pi * 0.9;
            m
              ..translateByDouble(math.cos(ang + math.pi / 2) * w * 0.35 * r, math.sin(ang) * 120 * r, 0, 1)
              ..rotateZ(-0.5 * r + 0.08 * b)
              ..scaleByDouble(0.35 + 0.65 * a - 0.1 * b, 0.35 + 0.65 * a - 0.1 * b, 1, 1);
          case SpaceStyle.warp:
            // fly out of hyperspace: from deep and blurred, the old page rushes past the camera
            m
              ..translateByDouble(0, 0, -1400 * r + 500 * b, 1)
              ..scaleByDouble(1 + 0.15 * b, 1 + 0.15 * b, 1, 1);
            blur = 12 * r + 8 * b;
          case null:
            origin = Alignment.centerLeft;
            m
              ..translateByDouble(r * 140, r * 18, 0.0, 1.0)
              ..rotateY(r * -0.75)
              ..rotateX(r * 0.06)
              ..scaleByDouble(0.86 + 0.14 * a - 0.1 * b, 0.86 + 0.14 * a - 0.1 * b, 1.0, 1.0)
              ..rotateY(b * 0.22)
              ..translateByDouble(-b * 40, 0.0, 0.0, 1.0);
        }
        Widget page = Stack(children: [
          child!,
          if (a < 1 || b > 0)
            Positioned.fill(
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: style == SpaceStyle.warp
                        ? RadialGradient(colors: [Colors.white.withValues(alpha: 0.25 * r), Colors.transparent])
                        : LinearGradient(colors: [Colors.black.withValues(alpha: 0.4 * r + 0.3 * b), Colors.black.withValues(alpha: 0.08 * r)]),
                  ),
                ),
              ),
            ),
        ]);
        if (blur > 0.4) page = ImageFiltered(imageFilter: ui.ImageFilter.blur(sigmaX: blur * 0.4, sigmaY: blur * 0.4), child: page);
        return Opacity(
          opacity: (a.clamp(0.0, 1.0) * (1 - 0.3 * b)).toDouble(),
          child: Transform(alignment: origin, transform: m, child: page),
        );
      },
    );
  }
}

/// Slowly drifting aurora light blobs behind the whole app.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, required this.child});
  final Widget child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 24),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  void _sync() {
    if (Motion.reduced(context) || immersive3d.value > 0) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void initState() {
    super.initState();
    immersive3d.addListener(_sync);
  }

  @override
  void dispose() {
    immersive3d.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _AuroraPainter(_c, dark)),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.a, this.dark) : super(repaint: a);
  final Animation<double> a;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final t = a.value * 2 * math.pi;
    final blobs = [
      (
        const Color(0xFF7C3AED),
        0.18 + 0.10 * _s(t),
        0.12 + 0.06 * _c(t * 1.3),
        0.55,
      ),
      (
        const Color(0xFF2563EB),
        0.82 + 0.08 * _c(t * 0.8),
        0.25 + 0.10 * _s(t * 1.1),
        0.50,
      ),
      (
        const Color(0xFFDB2777),
        0.55 + 0.15 * _s(t * 0.6),
        0.85 + 0.06 * _c(t),
        0.45,
      ),
    ];
    for (final (color, x, y, r) in blobs) {
      final center = Offset(size.width * x, size.height * y);
      final radius = size.shortestSide * r + 120;
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: dark ? 0.16 : 0.10),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }
  }

  static double _s(double v) => math.sin(v);
  static double _c(double v) => math.cos(v);

  @override
  bool shouldRepaint(covariant _AuroraPainter old) => old.dark != dark;
}
