import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'ambient_3d.dart';
import 'motion.dart';

/// Game-style feedback around the whole app (website + mobile app):
/// * pointer / finger position steers the 3D background camera;
/// * every tap sends out a glowing 3D shock-wave ring with sparks;
/// * fast scrolling tilts the page in 3D (rotateX by scroll velocity) and it
///   springs back when the scroll settles.
class GameFxLayer extends StatefulWidget {
  const GameFxLayer({super.key, required this.child});
  final Widget child;
  @override
  State<GameFxLayer> createState() => _GameFxLayerState();
}

class _Wave {
  _Wave(this.pos, this.start);
  final Offset pos;
  final double start;
}

class _GameFxLayerState extends State<GameFxLayer> with TickerProviderStateMixin {
  late final AnimationController _clock = AnimationController(vsync: this, duration: const Duration(days: 1));
  late final AnimationController _tiltBack = AnimationController(vsync: this, duration: const Duration(milliseconds: 700));
  final _waves = <_Wave>[];
  final _trail = <(Offset, double)>[]; // pointer comet trail (desktop)
  double _tilt = 0, _tiltFrom = 0;

  double get _now => _clock.lastElapsedDuration == null ? 0 : _clock.lastElapsedDuration!.inMicroseconds / 1e6;

  @override
  void initState() {
    super.initState();
    _clock.addListener(() {
      if (_waves.isEmpty && _trail.isEmpty) return;
      _waves.removeWhere((w) => _now - w.start > 0.9);
      _trail.removeWhere((p) => _now - p.$2 > 0.45);
      setState(() {});
      if (_waves.isEmpty && _trail.isEmpty) _clock.stop();
    });
    _tiltBack.addListener(() => setState(() => _tilt = _tiltFrom * (1 - Curves.elasticOut.transform(_tiltBack.value))));
  }

  @override
  void dispose() {
    _clock.dispose();
    _tiltBack.dispose();
    super.dispose();
  }

  void _pointer(Offset global) {
    final s = MediaQuery.sizeOf(context);
    ambientPointer.value = Offset(global.dx / s.width - 0.5, global.dy / s.height - 0.5);
  }

  void _tap(Offset p) {
    if (Motion.reduced(context)) return;
    if (!_clock.isAnimating) _clock.forward(from: 0);
    _waves.add(_Wave(p, _now));
    if (_waves.length > 6) _waves.removeAt(0);
  }

  bool _onScroll(ScrollNotification n) {
    if (Motion.reduced(context) || n.metrics.axis != Axis.vertical) return false;
    if (n is ScrollUpdateNotification) {
      final d = n.scrollDelta ?? 0;
      final target = (d / 40).clamp(-1.0, 1.0) * 0.07;
      setState(() => _tilt = _tilt * 0.7 + target * 0.3);
      _tiltBack.stop();
    } else if (n is ScrollEndNotification && _tilt != 0) {
      _tiltFrom = _tilt;
      _tiltBack.forward(from: 0);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerHover: (e) {
        _pointer(e.position);
        if (Motion.reduced(context)) return;
        if (!_clock.isAnimating) _clock.forward(from: 0);
        _trail.add((e.localPosition, _now));
        if (_trail.length > 28) _trail.removeAt(0);
      },
      onPointerMove: (e) => _pointer(e.position),
      onPointerDown: (e) {
        _pointer(e.position);
        _tap(e.localPosition);
      },
      child: NotificationListener<ScrollNotification>(
        onNotification: _onScroll,
        child: Stack(
          children: [
            Positioned.fill(
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0008)
                  ..rotateX(_tilt),
                child: widget.child,
              ),
            ),
            if (_waves.isNotEmpty || _trail.isNotEmpty) Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _WavesPainter(_waves, _now, _trail)))),
          ],
        ),
      ),
    );
  }
}

class _WavesPainter extends CustomPainter {
  _WavesPainter(this.waves, this.now, this.trail);
  final List<_Wave> waves;
  final double now;
  final List<(Offset, double)> trail;

  @override
  void paint(Canvas canvas, Size size) {
    // comet trail: glowing beads shrinking and fading behind the pointer
    for (var i = 0; i < trail.length; i++) {
      final (p, at) = trail[i];
      final age = ((now - at) / 0.45).clamp(0.0, 1.0);
      final k = (i + 1) / trail.length;
      final a = (1 - age) * k;
      if (a <= 0.02) continue;
      canvas.drawCircle(p, 1.5 + 5 * a, Paint()
        ..color = Color.lerp(AppColors.secondary, AppColors.accent, k)!.withValues(alpha: 0.55 * a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, 2 + 6 * a));
    }
    for (final w in waves) {
      final t = ((now - w.start) / 0.9).clamp(0.0, 1.0);
      final e = Curves.easeOutCubic.transform(t);
      final a = 1 - t;
      // ring seen in perspective (flattened ellipse) + an upright ring = 3D shock wave
      final r = 10 + 70 * e;
      canvas.drawOval(Rect.fromCenter(center: w.pos, width: r * 2, height: r * 0.8), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * a + 0.5
        ..color = AppColors.accent.withValues(alpha: 0.8 * a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
      canvas.drawCircle(w.pos, r * 0.7, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * a + 0.5
        ..color = AppColors.secondary.withValues(alpha: 0.6 * a));
      canvas.drawCircle(w.pos, 16 * (1 - e) + 2, Paint()
        ..color = Colors.white.withValues(alpha: 0.5 * a)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
      // sparks
      for (var i = 0; i < 10; i++) {
        final ang = i * math.pi * 2 / 10 + w.start;
        final d = 12 + 60 * e;
        final p = w.pos + Offset(math.cos(ang) * d, math.sin(ang) * d * 0.55 - 20 * e * e);
        canvas.drawCircle(p, 2.4 * a + 0.4, Paint()..color = (i.isEven ? AppColors.accent : AppColors.secondary).withValues(alpha: a));
      }
    }
  }

  @override
  bool shouldRepaint(_WavesPainter o) => true;
}
