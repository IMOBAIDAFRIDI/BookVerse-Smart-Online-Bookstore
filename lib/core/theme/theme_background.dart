import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../animations/immersive.dart';
import '../animations/motion.dart';
import 'themes.dart';

/// Paints the page background of the active theme behind every screen.
class ThemeBackground extends StatefulWidget {
  const ThemeBackground({super.key, required this.spec, required this.child});
  final ThemeSpec spec;
  final Widget child;

  @override
  State<ThemeBackground> createState() => _ThemeBackgroundState();
}

class _ThemeBackgroundState extends State<ThemeBackground> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 30));

  bool get _animated => const {BackgroundStyle.glassMesh, BackgroundStyle.neonGrid, BackgroundStyle.pastelBlobs, BackgroundStyle.vignetteGold}.contains(widget.spec.background);

  @override
  void initState() {
    super.initState();
    immersive3d.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ThemeBackground old) {
    super.didUpdateWidget(old);
    _sync();
  }

  void _sync() {
    if (!_animated || Motion.reduced(context) || immersive3d.value > 0) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    immersive3d.removeListener(_sync);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.spec;
    if (s.background == BackgroundStyle.aurora) return AuroraBackground(child: widget.child);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Stack(
      children: [
        Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _BgPainter(s, dark, _c)))),
        widget.child,
      ],
    );
  }
}

class _BgPainter extends CustomPainter {
  _BgPainter(this.s, this.dark, this.anim) : super(repaint: anim);
  final ThemeSpec s;
  final bool dark;
  final Animation<double> anim;

  static final _rnd = [for (var i = 0; i < 260; i++) (math.Random(i * 17 + 5).nextDouble(), math.Random(i * 29 + 3).nextDouble(), math.Random(i * 7 + 13).nextDouble())];

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final bg = dark ? s.darkBackground : s.lightBackground;
    canvas.drawRect(r, Paint()..color = bg);
    final t = anim.value;
    switch (s.background) {
      case BackgroundStyle.vignetteGold:
        canvas.drawRect(r, Paint()..shader = RadialGradient(center: const Alignment(0, -0.6), radius: 1.1, colors: [s.secondary.withValues(alpha: 0.14), Colors.transparent]).createShader(r));
        final p = Paint()..strokeWidth = 1;
        for (final (x, y, z) in _rnd.take(60)) {
          final a = (math.sin((t * 2 + z) * math.pi * 2) * 0.5 + 0.5) * 0.5;
          p.color = s.accent.withValues(alpha: a * 0.6);
          canvas.drawCircle(Offset(x * size.width, y * size.height), 0.8 + z, p);
        }
      case BackgroundStyle.glassMesh:
        void blob(Color c, double cx, double cy, double rad) => canvas.drawCircle(
          Offset(size.width * cx, size.height * cy),
          rad,
          Paint()
            ..color = c.withValues(alpha: 0.45)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, rad * 0.6),
        );
        final w = math.max(size.width, size.height);
        blob(s.secondary, 0.2 + 0.1 * math.sin(t * math.pi * 2), 0.25, w * 0.28);
        blob(s.primary, 0.8, 0.3 + 0.1 * math.cos(t * math.pi * 2), w * 0.24);
        blob(const Color(0xFFEC4899), 0.55 + 0.12 * math.cos(t * math.pi * 2), 0.85, w * 0.26);
      case BackgroundStyle.paper:
        final p = Paint();
        for (final (x, y, z) in _rnd) {
          p.color = (dark ? Colors.white : const Color(0xFF6B4423)).withValues(alpha: 0.035 + z * 0.04);
          canvas.drawCircle(Offset(x * size.width, y * size.height), 0.6 + z * 1.6, p);
        }
        final line = Paint()
          ..color = const Color(0xFF6B4423).withValues(alpha: 0.05)
          ..strokeWidth = 1;
        for (var y = 0.0; y < size.height; y += 28) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), line);
        }
        canvas.drawRect(r, Paint()..shader = RadialGradient(radius: 1.2, colors: [Colors.transparent, const Color(0xFF6B4423).withValues(alpha: 0.12)]).createShader(r));
      case BackgroundStyle.neonGrid:
        final horizon = size.height * 0.45;
        final g = Paint()
          ..strokeWidth = 1
          ..color = s.primary.withValues(alpha: 0.18);
        final off = (t * 40) % 1;
        for (var i = 0; i < 24; i++) {
          final k = (i + off) / 24;
          final y = horizon + (size.height - horizon) * k * k;
          canvas.drawLine(Offset(0, y), Offset(size.width, y), g);
        }
        g.color = s.secondary.withValues(alpha: 0.16);
        for (var i = -20; i <= 20; i++) {
          canvas.drawLine(Offset(size.width / 2 + i * 8, horizon), Offset(size.width / 2 + i * size.width / 14, size.height), g);
        }
        canvas.drawRect(Rect.fromLTWH(0, 0, size.width, horizon), Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, s.secondary.withValues(alpha: 0.12)]).createShader(Rect.fromLTWH(0, 0, size.width, horizon)));
      case BackgroundStyle.pastelBlobs:
        const cols = [Color(0xFFFBCFE8), Color(0xFFBBF7D0), Color(0xFFDDD6FE), Color(0xFFFDE68A), Color(0xFFBAE6FD)];
        for (var i = 0; i < 7; i++) {
          final (x, y, z) = _rnd[i];
          final dx = math.sin((t + z) * math.pi * 2) * 30;
          final dy = math.cos((t + x) * math.pi * 2) * 30;
          canvas.drawCircle(
            Offset(x * size.width + dx, y * size.height + dy),
            90 + z * 140,
            Paint()
              ..color = cols[i % cols.length].withValues(alpha: dark ? 0.12 : 0.55)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 60),
          );
        }
      case BackgroundStyle.cinematic:
        canvas.drawRect(r, Paint()..shader = RadialGradient(center: const Alignment(0, -1.2), radius: 1.3, colors: [s.secondary.withValues(alpha: 0.22), Colors.transparent]).createShader(r));
      case BackgroundStyle.editorial:
        final p = Paint()
          ..color = (dark ? Colors.white : Colors.black).withValues(alpha: 0.04)
          ..strokeWidth = 1;
        final col = size.width / 12;
        for (var i = 1; i < 12; i++) {
          canvas.drawLine(Offset(col * i, 0), Offset(col * i, size.height), p);
        }
      case BackgroundStyle.marketplace:
      case BackgroundStyle.plain:
      case BackgroundStyle.aurora:
        break;
    }
  }

  @override
  bool shouldRepaint(_BgPainter o) => o.s != s || o.dark != dark;
}
