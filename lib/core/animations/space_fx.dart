import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'motion.dart';

/// The site-wide 3D space style chosen by the administrator
/// (Admin → Themes → 3D Space): galaxy | planets | warp, or null = classic.
/// Set from the live configuration in app.dart; the admin console never uses it.
enum SpaceStyle { galaxy, planets, warp }

final spaceStyle = ValueNotifier<SpaceStyle?>(SpaceStyle.galaxy);

/// One of the 15 admin-selectable 3D space styles. Each runs on one of the
/// three 3D engines (galaxy ring, planet orbits, warp tunnel) with its own
/// colour palette and motion speed, so every style looks and moves differently.
class SpaceVariant {
  const SpaceVariant(this.id, this.name, this.blurb, this.base, this.colors, {this.speed = 1});
  final String id, name, blurb;
  final SpaceStyle base;
  /// glow colours: [main, second, third]
  final List<Color> colors;
  final double speed;
}

const spaceVariants = <SpaceVariant>[
  SpaceVariant('galaxy', 'Galaxy Ring', 'Cards on a glowing violet carousel ring you spin with the cursor.', SpaceStyle.galaxy, [Color(0xFFA78BFA), Color(0xFFF472B6), Color(0xFFFBBF24)]),
  SpaceVariant('planets', 'Planet System', 'Sections are planets with cards orbiting as moons.', SpaceStyle.planets, [Color(0xFFFBBF24), Color(0xFF34D399), Color(0xFFA78BFA)]),
  SpaceVariant('warp', 'Warp Corridor', 'Fly through a neon tunnel of cards from deep space.', SpaceStyle.warp, [Color(0xFF22D3EE), Color(0xFFFF2BD6), Color(0xFFFBBF24)]),
  SpaceVariant('nebula', 'Pink Nebula', 'A slow carousel inside a rose-and-violet nebula cloud.', SpaceStyle.galaxy, [Color(0xFFFF6FB5), Color(0xFFC084FC), Color(0xFFFDE68A)], speed: 0.7),
  SpaceVariant('blackhole', 'Black Hole', 'A fast ring swirling around a burning orange event horizon.', SpaceStyle.galaxy, [Color(0xFFFF7A18), Color(0xFFFF2E63), Color(0xFFFFD166)], speed: 1.8),
  SpaceVariant('aurora_ring', 'Aurora Ring', 'Green-teal northern-lights glow around a gentle carousel.', SpaceStyle.galaxy, [Color(0xFF34D399), Color(0xFF22D3EE), Color(0xFFA3E635)], speed: 0.85),
  SpaceVariant('royal_orbit', 'Royal Orbit', 'Gold and sapphire ring with a luxurious slow spin.', SpaceStyle.galaxy, [Color(0xFFFFD700), Color(0xFF3B82F6), Color(0xFFF8FAFC)], speed: 0.6),
  SpaceVariant('asteroid', 'Asteroid Belt', 'Rocky amber planets with moons tumbling through a belt.', SpaceStyle.planets, [Color(0xFFD97706), Color(0xFFA8A29E), Color(0xFFFCD34D)], speed: 1.3),
  SpaceVariant('ice_moons', 'Ice Moons', 'Frozen blue planets with crystal moons.', SpaceStyle.planets, [Color(0xFF93C5FD), Color(0xFFE0F2FE), Color(0xFF67E8F9)], speed: 0.8),
  SpaceVariant('solar', 'Solar Flare', 'Blazing sun-red planets with flaring orbits.', SpaceStyle.planets, [Color(0xFFEF4444), Color(0xFFF97316), Color(0xFFFDE047)], speed: 1.5),
  SpaceVariant('emerald', 'Emerald Worlds', 'Lush green planets with jade moons.', SpaceStyle.planets, [Color(0xFF10B981), Color(0xFF84CC16), Color(0xFF5EEAD4)]),
  SpaceVariant('hyperspace', 'Hyperspace', 'Blue-white light-speed streaks rushing past.', SpaceStyle.warp, [Color(0xFF60A5FA), Color(0xFFE0E7FF), Color(0xFF818CF8)], speed: 1.7),
  SpaceVariant('wormhole', 'Wormhole', 'A purple-magenta tunnel that bends space.', SpaceStyle.warp, [Color(0xFFA855F7), Color(0xFFEC4899), Color(0xFF6366F1)], speed: 0.9),
  SpaceVariant('time_tunnel', 'Time Tunnel', 'A golden retro tunnel drifting through time.', SpaceStyle.warp, [Color(0xFFF59E0B), Color(0xFFFB7185), Color(0xFFFEF3C7)], speed: 0.65),
  SpaceVariant('robot_world', 'Earth World – 3D game', 'The whole store becomes one 3D world on Earth: walk a person (or robot) with the arrow keys / WASD (joystick on phones) to any portal – menu, sections, footer pages – and press Enter or tap to open it.', SpaceStyle.galaxy, [Color(0xFF38BDF8), Color(0xFFF472B6), Color(0xFFFACC15)], speed: 1.1),
  SpaceVariant('matrix', 'Matrix Grid', 'Green code-rain tunnel straight out of cyberspace.', SpaceStyle.warp, [Color(0xFF22C55E), Color(0xFF16A34A), Color(0xFFBBF7D0)], speed: 1.25),
];

SpaceVariant? spaceVariantById(String? id) {
  for (final v in spaceVariants) {
    if (v.id == id) return v;
  }
  return null;
}

/// The variant in force (colours + speed of every space effect).
final spaceVariant = ValueNotifier<SpaceVariant>(spaceVariants.first);

/// Remaps one of the built-in glow colours to the active variant's palette.
Color sc(Color c, [SpaceVariant? variant]) {
  final v = variant ?? spaceVariant.value;
  final base = spaceVariants[v.base.index].colors;
  final a = c.toARGB32() & 0xFFFFFF;
  for (var i = 0; i < 3; i++) {
    if ((base[i].toARGB32() & 0xFFFFFF) == a) return v.colors[i].withValues(alpha: c.a);
  }
  const extra = {0x22D3EE: 0, 0xFF2BD6: 1, 0xA78BFA: 0, 0xF472B6: 1, 0xFBBF24: 2, 0x34D399: 1};
  final k = extra[a];
  return k == null ? c : v.colors[k].withValues(alpha: c.a);
}

SpaceStyle? spaceStyleFrom(String? v) => spaceVariantById(v)?.base;

/// Entrance transform for any card, by style. [v] 0 → 1.
/// * galaxy – swings in on an arc around the Y axis, like a carousel slot;
/// * planets – spirals in along an orbit and settles;
/// * warp – flies in from deep space (tiny, far) with a motion blur.
Widget spaceEntrance(SpaceStyle? s, double v, Widget child, {int index = 0}) {
  if (v >= 1) return child;
  final e = Curves.easeOutCubic.transform(v);
  final r = 1 - e;
  switch (s) {
    case SpaceStyle.galaxy:
      final side = index.isEven ? 1.0 : -1.0;
      return Opacity(
        opacity: e,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..translateByDouble(side * 220 * math.sin(r * math.pi / 2), 0, 0, 1)
            ..rotateY(side * -1.3 * r)
            ..scaleByDouble(0.7 + 0.3 * e, 0.7 + 0.3 * e, 1, 1),
          child: child,
        ),
      );
    case SpaceStyle.planets:
      final a = r * math.pi * 1.5 + index;
      return Opacity(
        opacity: e,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..translateByDouble(math.cos(a) * 160 * r, math.sin(a) * 70 * r, 0, 1)
            ..rotateZ(r * 0.6)
            ..scaleByDouble(0.4 + 0.6 * e, 0.4 + 0.6 * e, 1, 1),
          child: child,
        ),
      );
    case SpaceStyle.warp:
      return Opacity(
        opacity: e,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..translateByDouble(0, 0, -900 * r, 1)
            ..scaleByDouble(1 + 0.3 * r, 1 + 0.3 * r, 1, 1),
          // (no per-card blur: dozens of blur layers at once would stutter on phones)
          child: child,
        ),
      );
    case null:
      return Opacity(opacity: e, child: Transform.translate(offset: Offset(0, 26 * r), child: child));
  }
}

/// Plays [spaceEntrance] once when the widget first appears.
class SpaceEntrance extends StatefulWidget {
  const SpaceEntrance({super.key, required this.child, this.index = 0});
  final Widget child;
  final int index;
  @override
  State<SpaceEntrance> createState() => _SpaceEntranceState();
}

class _SpaceEntranceState extends State<SpaceEntrance> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 850));

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 45 * math.min(widget.index, 14)), () {
      if (mounted) _c.forward();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) _c.value = 1;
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
    builder: (_, child) => spaceEntrance(spaceStyle.value, _c.value, child!, index: widget.index),
  );
}

/// Idle motion while a card rests: planets keep a gentle orbit-bob.
Offset spaceIdle(SpaceStyle? s, double t, int index) => s == SpaceStyle.planets ? Offset(math.cos(t * 1.2 + index) * 2.5, math.sin(t * 1.2 + index) * 3.5) : Offset.zero;

/// Decoration around the selected navigation item, by style:
/// galaxy – a tilted ring orbiting the icon; planets – a little moon circling
/// it; warp – speed streaks flowing behind it.
class SpaceNavMark extends StatefulWidget {
  const SpaceNavMark({super.key, required this.child, required this.active, this.size = 34});
  final Widget child;
  final bool active;
  final double size;
  @override
  State<SpaceNavMark> createState() => _SpaceNavMarkState();
}

class _SpaceNavMarkState extends State<SpaceNavMark> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(SpaceNavMark o) {
    super.didUpdateWidget(o);
    _sync();
  }

  bool get _on => spaceStyle.value != null && (widget.active || spaceStyle.value == SpaceStyle.planets);

  void _sync() {
    if (_on) {
      if (!_c.isAnimating) _c.repeat();
    } else {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = spaceStyle.value;
    if (!_on || s == null || Motion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) => CustomPaint(
        painter: widget.active ? _NavMarkPainter(s, _c.value, widget.size) : null,
        foregroundPainter: s == SpaceStyle.planets ? _MoonPainter(widget.active ? _c.value : (_c.value * 0.7 + widget.size * 0.013) % 1, widget.size * (widget.active ? 1 : 0.8)) : null,
        child: child,
      ),
    );
  }
}

class _NavMarkPainter extends CustomPainter {
  _NavMarkPainter(this.s, this.t, this.size);
  final SpaceStyle s;
  final double t, size;
  @override
  void paint(Canvas canvas, Size sz) {
    final c = sz.center(Offset.zero);
    switch (s) {
      case SpaceStyle.galaxy:
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate(-0.35);
        final rect = Rect.fromCenter(center: Offset.zero, width: size * 1.6, height: size * 0.55);
        canvas.drawOval(rect, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..shader = SweepGradient(transform: GradientRotation(t * math.pi * 2), colors: [AppColors.secondary.withValues(alpha: 0), AppColors.accent, AppColors.secondary.withValues(alpha: 0)]).createShader(rect));
        canvas.restore();
      case SpaceStyle.planets:
        canvas.drawOval(Rect.fromCenter(center: c, width: size * 1.5, height: size * 0.6), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = AppColors.secondary.withValues(alpha: 0.35));
      case SpaceStyle.warp:
        for (var i = 0; i < 5; i++) {
          final y = c.dy - size * 0.3 + i * size * 0.15;
          final x = c.dx - size * 0.4 - ((t * 3 + i * 0.37) % 1) * size * 0.9;
          canvas.drawLine(Offset(x, y), Offset(x + size * 0.35, y), Paint()
            ..strokeWidth = 1.5
            ..strokeCap = StrokeCap.round
            ..color = AppColors.accent.withValues(alpha: 0.6));
        }
    }
  }

  @override
  bool shouldRepaint(_NavMarkPainter o) => true;
}

class _MoonPainter extends CustomPainter {
  _MoonPainter(this.t, this.size);
  final double t, size;
  @override
  void paint(Canvas canvas, Size sz) {
    final c = sz.center(Offset.zero);
    final a = t * math.pi * 2;
    final p = c + Offset(math.cos(a) * size * 0.75, math.sin(a) * size * 0.3);
    if (math.sin(a) < 0) return; // behind the icon
    canvas.drawCircle(p, 3.5, Paint()
      ..color = AppColors.accent
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
  }

  @override
  bool shouldRepaint(_MoonPainter o) => true;
}

/// Heading text whose letters arrive in the space style:
/// galaxy – each letter swings in on a ring; planets – letters spiral in from
/// orbit; warp – letters zoom in from far away.
class SpaceText extends StatefulWidget {
  const SpaceText(this.text, {super.key, this.style, this.maxLines = 1, this.textAlign, this.overflow, this.softWrap});
  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextAlign? textAlign;
  final TextOverflow? overflow;
  final bool? softWrap;
  @override
  State<SpaceText> createState() => _SpaceTextState();
}

class _SpaceTextState extends State<SpaceText> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: Duration(milliseconds: 500 + 28 * math.min(widget.text.length, 40)));

  @override
  void initState() {
    super.initState();
    _c.forward();
  }

  @override
  void didUpdateWidget(SpaceText o) {
    super.didUpdateWidget(o);
    if (o.text != widget.text) _c.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) _c.value = 1;
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = spaceStyle.value;
    final plain = Text(widget.text, style: widget.style, maxLines: widget.maxLines, overflow: widget.overflow ?? TextOverflow.ellipsis, textAlign: widget.textAlign, softWrap: widget.softWrap);
    if (s == null || widget.text.length > 60) return plain;
    return AnimatedBuilder(
      animation: _c,
      builder: (context, _) {
        if (_c.value >= 1) return plain;
        final n = widget.text.length;
        return ClipRect(
          clipBehavior: Clip.none,
          child: Wrap(
            children: [
              for (var i = 0; i < n; i++)
                Builder(builder: (_) {
                  final start = i / (n + 6) * 0.7;
                  final v = ((_c.value - start) / 0.35).clamp(0.0, 1.0);
                  final e = Curves.easeOutBack.transform(v);
                  final r = 1 - Curves.easeOutCubic.transform(v);
                  final ch = Text(widget.text[i] == ' ' ? '\u00a0' : widget.text[i], style: widget.style);
                  return Opacity(
                    opacity: v,
                    child: switch (s) {
                      // letters start spread around a spinning 3D ring, then the ring
                      // closes into the word (like the home galaxy of cards)
                      SpaceStyle.galaxy => Builder(builder: (_) {
                        final th = (i - n / 2) * 0.42 + r * math.pi * 1.2;
                        return Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.identity()
                            ..setEntry(3, 2, 0.003)
                            ..translateByDouble(math.sin(th) * 70 * r, -math.cos(th) * 14 * r, (1 - math.cos(th)) * 90 * r, 1)
                            ..rotateY(-th * r),
                          child: ch,
                        );
                      }),
                      SpaceStyle.planets => Builder(builder: (_) {
                        final a = i * math.pi * 2 / n + r * math.pi * 3;
                        return Transform.translate(
                          offset: Offset(math.cos(a) * 44 * r, math.sin(a) * 16 * r),
                          child: Transform.scale(scale: 0.4 + 0.6 * e, child: ch),
                        );
                      }),
                      SpaceStyle.warp => Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.002)
                          ..translateByDouble((i - n / 2) * 6 * r, 0, -600 * r, 1),
                        child: ch,
                      ),
                    },
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

/// Whole navigation bar in the space style (customer site only):
/// galaxy – a band of light orbits around the bar's edge;
/// planets – a dotted orbit track with a satellite travelling along the bar;
/// warp – speed streaks flow through the bar.
class SpaceNavBar extends StatefulWidget {
  const SpaceNavBar({super.key, required this.child, this.vertical = false});
  final Widget child;
  final bool vertical;
  @override
  State<SpaceNavBar> createState() => _SpaceNavBarState();
}

class _SpaceNavBarState extends State<SpaceNavBar> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 6));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (spaceStyle.value == null || Motion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = spaceStyle.value;
    if (s == null || Motion.reduced(context)) return widget.child;
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (_, child) => CustomPaint(foregroundPainter: _NavBarPainter(s, _c.value, widget.vertical), child: child),
    );
  }
}

class _NavBarPainter extends CustomPainter {
  _NavBarPainter(this.s, this.t, this.vertical);
  final SpaceStyle s;
  final double t;
  final bool vertical;

  @override
  void paint(Canvas canvas, Size sz) {
    final rect = Offset.zero & sz;
    switch (s) {
      case SpaceStyle.galaxy:
        final r = RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(22));
        canvas.drawRRect(r, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.8
          ..shader = SweepGradient(
            transform: GradientRotation(t * math.pi * 2),
            colors: [Colors.transparent, AppColors.accent.withValues(alpha: 0.9), AppColors.secondary.withValues(alpha: 0.6), Colors.transparent, Colors.transparent],
            stops: const [0, 0.08, 0.16, 0.25, 1],
          ).createShader(rect));
      case SpaceStyle.planets:
        final y = vertical ? 0.0 : sz.height - 3;
        final dash = Paint()
          ..color = AppColors.secondary.withValues(alpha: 0.35)
          ..strokeWidth = 1.2;
        final len = vertical ? sz.height : sz.width;
        for (var d = 0.0; d < len; d += 10) {
          vertical ? canvas.drawLine(Offset(sz.width - 2, d), Offset(sz.width - 2, d + 4), dash) : canvas.drawLine(Offset(d, y), Offset(d + 4, y), dash);
        }
        final p = t * len;
        final pos = vertical ? Offset(sz.width - 2, p) : Offset(p, y);
        canvas.drawCircle(pos, 4, Paint()
          ..color = AppColors.accent
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
      case SpaceStyle.warp:
        canvas.save();
        canvas.clipRect(rect);
        for (var i = 0; i < 9; i++) {
          final k = ((t * 2.2 + i * 0.137) % 1);
          final lane = (i * 0.618) % 1;
          final paint = Paint()
            ..strokeWidth = 1.4
            ..strokeCap = StrokeCap.round
            ..shader = LinearGradient(colors: [Colors.transparent, AppColors.accent.withValues(alpha: 0.55)]).createShader(rect);
          if (vertical) {
            final y = k * sz.height * 1.4 - sz.height * 0.2;
            canvas.drawLine(Offset(lane * sz.width, y - 40), Offset(lane * sz.width, y), paint);
          } else {
            final x = k * sz.width * 1.4 - sz.width * 0.2;
            canvas.drawLine(Offset(x - 60, lane * sz.height), Offset(x, lane * sz.height), paint);
          }
        }
        canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_NavBarPainter o) => true;
}

/// Book-card frame for the chosen space style (always visible, animated on hover):
/// galaxy – holographic rainbow edge + star glints + an orbit line;
/// planets – a planetary ring passing behind and in front of the card, with a moon;
/// warp – neon frame, red/blue chromatic edges and speed lines across the cover.
class SpaceCardFrame extends StatelessWidget {
  const SpaceCardFrame({super.key, required this.child, required this.hover, required this.glow, this.radius = 14});
  final Widget child;
  final bool hover;
  final Animation<double> glow;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final s = spaceStyle.value;
    if (s == null) return child;
    return AnimatedBuilder(
      animation: glow,
      child: child,
      builder: (_, child) {
        final t = hover ? glow.value : 0.12;
        switch (s) {
          case SpaceStyle.galaxy:
            return CustomPaint(foregroundPainter: _GalaxyFrame(t, radius, hover), child: child);
          case SpaceStyle.planets:
            return Transform.rotate(
              angle: -0.025,
              child: CustomPaint(painter: _RingBack(t), foregroundPainter: _RingFront(t, hover), child: child),
            );
          case SpaceStyle.warp:
            return DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(radius),
                boxShadow: [
                  BoxShadow(color: sc(const Color(0xAAFF2BD6)), offset: Offset(hover ? -4 : -2, 0), blurRadius: 2),
                  BoxShadow(color: sc(const Color(0xAA22D3EE)), offset: Offset(hover ? 4 : 2, 0), blurRadius: 2),
                  BoxShadow(color: sc(const Color(0xFF22D3EE)).withValues(alpha: hover ? 0.6 : 0.25), blurRadius: hover ? 26 : 12),
                ],
              ),
              child: CustomPaint(foregroundPainter: _WarpFrame(t, radius, hover), child: child),
            );
        }
      },
    );
  }
}

class _GalaxyFrame extends CustomPainter {
  _GalaxyFrame(this.t, this.r, this.hover);
  final double t, r;
  final bool hover;
  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(1.2), Radius.circular(r)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = hover ? 3 : 2.2
      ..shader = SweepGradient(transform: GradientRotation(t * math.pi * 2), colors: [sc(const Color(0xFFA78BFA)), sc(const Color(0xFF22D3EE)), sc(const Color(0xFF34D399)), sc(const Color(0xFFFBBF24)), sc(const Color(0xFFF472B6)), sc(const Color(0xFFA78BFA))]).createShader(rect));
    // star glints
    final rnd = math.Random(s.width.toInt());
    for (var i = 0; i < 5; i++) {
      final p = Offset(rnd.nextDouble() * s.width, rnd.nextDouble() * s.height * 0.55);
      final tw = 0.4 + 0.6 * (0.5 + 0.5 * math.sin((t * 6 + i) * math.pi));
      final len = 4.0 + 3 * tw;
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: 0.85 * tw)
        ..strokeWidth = 1.2;
      canvas.drawLine(p - Offset(len, 0), p + Offset(len, 0), paint);
      canvas.drawLine(p - Offset(0, len), p + Offset(0, len), paint);
    }
    // orbit line across the lower cover with a comet
    final orbit = Rect.fromCenter(center: Offset(s.width / 2, s.height * 0.62), width: s.width * 1.1, height: s.height * 0.14);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
    canvas.drawOval(orbit, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.35));
    final a = t * math.pi * 2;
    canvas.drawCircle(orbit.center + Offset(math.cos(a) * orbit.width / 2, math.sin(a) * orbit.height / 2), 3, Paint()..color = sc(const Color(0xFFFBBF24))..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GalaxyFrame o) => o.t != t || o.hover != hover;
}

Rect _ringRect(Size s) => Rect.fromCenter(center: Offset(s.width / 2, s.height * 0.55), width: s.width * 1.45, height: s.height * 0.22);

class _RingBack extends CustomPainter {
  _RingBack(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawArc(_ringRect(s), math.pi, math.pi, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = sc(const Color(0xFFFBBF24)).withValues(alpha: 0.55));
  }

  @override
  bool shouldRepaint(_RingBack o) => false;
}

class _RingFront extends CustomPainter {
  _RingFront(this.t, this.hover);
  final double t;
  final bool hover;
  @override
  void paint(Canvas canvas, Size s) {
    final rr = _ringRect(s);
    canvas.drawArc(rr, 0, math.pi, false, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..shader = LinearGradient(colors: [sc(const Color(0xFFFBBF24)).withValues(alpha: 0.3), sc(const Color(0xFFFBBF24)), sc(const Color(0xFFFBBF24)).withValues(alpha: 0.3)]).createShader(rr));
    final a = t * math.pi * 2 * (hover ? 1 : 0) + 0.6;
    if (math.sin(a) > 0) {
      final m = rr.center + Offset(math.cos(a) * rr.width / 2, math.sin(a) * rr.height / 2);
      canvas.drawCircle(m, 6, Paint()..shader = RadialGradient(colors: [Colors.white, const Color(0xFF94A3B8)]).createShader(Rect.fromCircle(center: m, radius: 6)));
    }
  }

  @override
  bool shouldRepaint(_RingFront o) => o.t != t || o.hover != hover;
}

class _WarpFrame extends CustomPainter {
  _WarpFrame(this.t, this.r, this.hover);
  final double t, r;
  final bool hover;
  @override
  void paint(Canvas canvas, Size s) {
    final rect = Offset.zero & s;
    canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(1), Radius.circular(r)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..color = sc(const Color(0xFF22D3EE)));
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, Radius.circular(r)));
    for (var i = 0; i < 7; i++) {
      final lane = 0.08 + ((i * 0.618) % 1) * 0.5;
      final k = ((hover ? t * 3 : 0.3) + i * 0.21) % 1;
      final x = k * s.width * 1.6 - s.width * 0.3;
      canvas.drawLine(Offset(x - 40, lane * s.height), Offset(x, lane * s.height), Paint()
        ..strokeWidth = 1.3
        ..strokeCap = StrokeCap.round
        ..shader = LinearGradient(colors: [Colors.transparent, Colors.white.withValues(alpha: 0.8)]).createShader(Rect.fromLTWH(x - 40, 0, 40, 1)));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_WarpFrame o) => o.t != t || o.hover != hover;
}
