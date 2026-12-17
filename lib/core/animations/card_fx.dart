import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'motion.dart';
import 'space_fx.dart';

/// Premium interaction layer for any card (sections, categories, library,
/// lists…):
/// * entrance – rises, un-tilts and fades in, staggered by [index];
/// * hover – lifts, tilts in 3D toward the pointer, a spotlight follows the
///   cursor, a gradient ring rotates around the edge and a light sheen sweeps;
/// * press – springs down and back.
/// Everything respects "reduce motion" and costs nothing while idle.
class CardFx extends StatefulWidget {
  const CardFx({super.key, required this.child, this.radius = 18, this.index = 0, this.tilt = 0.14, this.glow, this.ring = true, this.entrance = true});
  final Widget child;
  final double radius;
  final int index;
  final double tilt;
  final Color? glow;
  final bool ring, entrance;

  @override
  State<CardFx> createState() => _CardFxState();
}

class _CardFxState extends State<CardFx> with TickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 850));
  late final AnimationController _spin = AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));
  late final AnimationController _hover = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  Offset _p = const Offset(0.5, 0.5);
  bool _down = false;

  @override
  void initState() {
    super.initState();
    if (!widget.entrance) {
      _in.value = 1;
    } else {
      Future.delayed(Duration(milliseconds: 60 * math.min(widget.index, 12)), () {
        if (mounted) _in.forward();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) _in.value = 1;
  }

  @override
  void dispose() {
    _in.dispose();
    _spin.dispose();
    _hover.dispose();
    super.dispose();
  }

  void _enter() {
    if (Motion.reduced(context)) return;
    _hover.forward();
    _spin.repeat();
  }

  void _exit() {
    _hover.reverse();
    _spin.stop();
    setState(() => _p = const Offset(0.5, 0.5));
  }

  @override
  Widget build(BuildContext context) {
    final glow = widget.glow ?? AppColors.secondary;
    final r = BorderRadius.circular(widget.radius);
    return MouseRegion(
      onEnter: (_) => _enter(),
      onExit: (_) => _exit(),
      onHover: (e) {
        final box = context.findRenderObject() as RenderBox?;
        if (box == null || !box.hasSize) return;
        setState(() => _p = Offset((e.localPosition.dx / box.size.width).clamp(0, 1), (e.localPosition.dy / box.size.height).clamp(0, 1)));
      },
      child: Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedBuilder(
          animation: Listenable.merge([_in, _hover, _spin]),
          builder: (context, child) {
            const e = 1.0; // entrance handled by spaceEntrance below
            final h = Curves.easeOut.transform(_hover.value);
            final dx = (_p.dx - 0.5) * 2, dy = (_p.dy - 0.5) * 2;
            final scale = (_down ? 0.97 : 1 + 0.03 * h) * (0.94 + 0.06 * e);
            final idle = spaceIdle(spaceStyle.value, _spin.lastElapsedDuration == null ? 0 : DateTime.now().millisecondsSinceEpoch / 1000, widget.index);
            return spaceEntrance(spaceStyle.value, _in.value, index: widget.index, Opacity(
              opacity: e,
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..translateByDouble(idle.dx, 26 * (1 - e) - 6 * h + idle.dy, 0, 1)
                  ..rotateX(0.35 * (1 - e) - dy * widget.tilt * h)
                  ..rotateY(dx * widget.tilt * h)
                  ..scaleByDouble(scale, scale, 1, 1),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: r,
                    boxShadow: h > 0
                        ? [
                            BoxShadow(color: Colors.black.withValues(alpha: 0.28 * h), blurRadius: 28 * h, offset: Offset(-dx * 10 * h, 16 * h)),
                            BoxShadow(color: glow.withValues(alpha: 0.35 * h), blurRadius: 30 * h, spreadRadius: -4),
                          ]
                        : const [],
                  ),
                  child: Stack(
                    children: [
                      child!,
                      if (h > 0)
                        Positioned.fill(
                          child: IgnorePointer(
                            child: ClipRRect(
                              borderRadius: r,
                              child: Stack(children: [
                                // spotlight that follows the pointer
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(
                                        center: Alignment(dx, dy),
                                        radius: 0.9,
                                        colors: [Colors.white.withValues(alpha: 0.22 * h), Colors.white.withValues(alpha: 0)],
                                      ),
                                    ),
                                  ),
                                ),
                                // sheen sweep
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment(-2.5 + _spin.value * 5, -1),
                                        end: Alignment(-1.5 + _spin.value * 5, 1),
                                        colors: [Colors.white.withValues(alpha: 0), Colors.white.withValues(alpha: 0.16 * h), Colors.white.withValues(alpha: 0)],
                                      ),
                                    ),
                                  ),
                                ),
                              ]),
                            ),
                          ),
                        ),
                      if (widget.ring && h > 0)
                        Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _Ring(widget.radius, _spin.value, h, glow)))),
                    ],
                  ),
                ),
              ),
            ));
          },
          child: widget.child,
        ),
      ),
    );
  }
}

/// Rotating gradient outline.
class _Ring extends CustomPainter {
  _Ring(this.radius, this.t, this.alpha, this.color);
  final double radius, t, alpha;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(0.8), Radius.circular(radius)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..shader = SweepGradient(
          transform: GradientRotation(t * math.pi * 2),
          colors: [color.withValues(alpha: alpha), AppColors.accent.withValues(alpha: alpha), const Color(0xFF22D3EE).withValues(alpha: alpha), color.withValues(alpha: alpha)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(_Ring o) => o.t != t || o.alpha != alpha;
}
