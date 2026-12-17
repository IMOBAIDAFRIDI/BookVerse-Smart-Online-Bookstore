import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'motion.dart';

/// Game-style reward burst: rockets fly up and explode into sparkling,
/// gravity-pulled particles with trails. [at] = burst centre (global); null =
/// full-screen fireworks show (several rockets).
void celebrate(BuildContext context, {Offset? at, int rockets = 5}) {
  if (Motion.reduced(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  if (overlay == null) return;
  final ticker = AnimationController(vsync: Navigator.of(context), duration: Duration(milliseconds: at == null ? 2600 : 1100));
  final size = MediaQuery.sizeOf(context);
  final rnd = math.Random();
  const colors = [Color(0xFFFBBF24), Color(0xFFA78BFA), Color(0xFF22D3EE), Color(0xFFF472B6), Color(0xFF34D399), Color(0xFFFFFFFF)];
  // each burst: origin, start time (0..1), particles (angle, speed, color)
  final bursts = <(Offset, Offset, double, List<(double, double, Color)>)>[];
  final n = at == null ? rockets : 1;
  for (var i = 0; i < n; i++) {
    final target = at ?? Offset(size.width * (0.15 + 0.7 * rnd.nextDouble()), size.height * (0.18 + 0.3 * rnd.nextDouble()));
    final launch = at ?? Offset(target.dx + (rnd.nextDouble() - 0.5) * 120, size.height + 20);
    final color = colors[rnd.nextInt(colors.length)];
    bursts.add((launch, target, at == null ? i * 0.12 : 0, [for (var k = 0; k < (at == null ? 46 : 28); k++) (rnd.nextDouble() * math.pi * 2, 0.4 + rnd.nextDouble() * 0.6, rnd.nextDouble() < 0.7 ? color : colors[rnd.nextInt(colors.length)])]));
  }
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => IgnorePointer(
      child: AnimatedBuilder(animation: ticker, builder: (_, _) => CustomPaint(size: Size.infinite, painter: _FireworksPainter(ticker.value, bursts, at == null))),
    ),
  );
  overlay.insert(entry);
  ticker.forward().whenComplete(() {
    entry.remove();
    ticker.dispose();
  });
}

class _FireworksPainter extends CustomPainter {
  _FireworksPainter(this.t, this.bursts, this.show);
  final double t;
  final List<(Offset, Offset, double, List<(double, double, Color)>)> bursts;
  final bool show;

  @override
  void paint(Canvas canvas, Size size) {
    final glow = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    for (final (launch, target, start, parts) in bursts) {
      final local = ((t - start) / (1 - start)).clamp(0.0, 1.0);
      if (local <= 0) continue;
      final flyEnd = show ? 0.3 : 0.0;
      if (local < flyEnd) {
        // rocket climbing with a sparkling tail
        final k = Curves.easeOutCubic.transform(local / flyEnd);
        final p = Offset.lerp(launch, target, k)!;
        for (var j = 0; j < 6; j++) {
          final tp = Offset.lerp(launch, target, (k - j * 0.03).clamp(0.0, 1.0))!;
          canvas.drawCircle(tp, 3 - j * 0.4, glow..color = AppColors.accent.withValues(alpha: 1 - j / 6));
        }
        canvas.drawCircle(p, 3.5, Paint()..color = Colors.white);
        continue;
      }
      final e = ((local - flyEnd) / (1 - flyEnd)).clamp(0.0, 1.0);
      final ease = Curves.easeOutCubic.transform(e);
      final fade = (1 - e) * (1 - e);
      if (e < 0.15) {
        canvas.drawCircle(target, 40 * (1 - e / 0.15), Paint()
          ..color = Colors.white.withValues(alpha: 0.7 * (1 - e / 0.15))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18));
      }
      final radius = show ? 170.0 : 90.0;
      for (final (ang, sp, col) in parts) {
        Offset at(double ee) => target + Offset(math.cos(ang), math.sin(ang)) * radius * sp * Curves.easeOutCubic.transform(ee) + Offset(0, 90 * ee * ee);
        final p = at(e);
        final tail = at((e - 0.06).clamp(0.0, 1.0));
        canvas.drawLine(tail, p, Paint()
          ..strokeWidth = 2.2 * (1 - ease * 0.6)
          ..strokeCap = StrokeCap.round
          ..color = col.withValues(alpha: fade * 0.9));
        final twinkle = 0.6 + 0.4 * math.sin((e * 40 + ang * 7));
        canvas.drawCircle(p, 2.4, glow..color = col.withValues(alpha: fade * twinkle));
      }
    }
  }

  @override
  bool shouldRepaint(_FireworksPainter o) => true;
}
