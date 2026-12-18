import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';

import 'package:material_ui/material_ui.dart';

import '../../../core/animations/space_fx.dart';
import '../../../core/theme/app_colors.dart';
import '../../home/presentation/space_home.dart';

/// One navigation entry for the dock.
class DockItem {
  const DockItem(this.label, this.icon, this.active);
  final String label;
  final IconData icon, active;
}

/// The navigation bar when the administrator has chosen a 3D space style
/// (replaces every theme's normal nav on the customer site):
/// * galaxy – tabs sit on a curved orbit; the selected tab comes to the front,
///   neighbours tilt back in 3D like a carousel; a light ring orbits the dock;
/// * planets – every tab is a glowing planet; the selected planet grows, wears
///   a ring and a circling moon; a satellite travels along the dotted orbit;
/// * warp – a dark hyperspace strip with streaks rushing through it, neon tabs,
///   chevrons boosting the selected one.
class SpaceDock extends StatefulWidget {
  const SpaceDock({super.key, required this.style, required this.items, required this.index, required this.onTap, this.leading, this.trailing = const [], this.wide = false, this.onExplore});
  /// Opens the full-screen space navigator.
  final VoidCallback? onExplore;
  final SpaceStyle style;
  final List<DockItem> items;
  final int index;
  final ValueChanged<int> onTap;
  final Widget? leading;
  final List<Widget> trailing;
  final bool wide;

  @override
  State<SpaceDock> createState() => _SpaceDockState();
}

class _SpaceDockState extends State<SpaceDock> with TickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat();
  late final AnimationController _sel = AnimationController(vsync: this, duration: const Duration(milliseconds: 550), value: 1);
  late double _from = widget.index.toDouble();
  int? _hover;
  double get _pos => _from + (widget.index - _from) * Curves.easeOutBack.transform(_sel.value);

  @override
  void didUpdateWidget(SpaceDock o) {
    super.didUpdateWidget(o);
    if (o.index != widget.index) {
      _from = _pos;
      _sel.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _t.dispose();
    _sel.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.style;
    final h = widget.wide ? 78.0 : 86.0;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final bg = switch (s) {
      SpaceStyle.warp => const Color(0xF2050611),
      _ => dark ? const Color(0xE60B1022) : const Color(0xEEFFFFFF),
    };
    return AnimatedBuilder(
      animation: Listenable.merge([_t, _sel]),
      builder: (context, _) {
        final items = widget.items;
        final n = items.length;
        Widget item(int i) {
          final d = (i - _pos).abs(); // distance from the selected slot (animated)
          final sel = i == widget.index;
          final near = (1 - d).clamp(0.0, 1.0);
          final fg = s == SpaceStyle.warp ? (sel ? sc(const Color(0xFF22D3EE)) : Colors.white70) : (sel ? AppColors.secondary : (dark ? Colors.white70 : AppColors.muted));
          Widget icon = Icon(sel ? items[i].active : items[i].icon, color: fg, size: 22 + 6 * near);
          const cardCols = [Color(0xFF7C3AED), Color(0xFF0EA5E9), Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF10B981)];
          final cc = cardCols[i % cardCols.length];
          switch (s) {
            case SpaceStyle.galaxy:
              // a mini space card – same family as the home category cards
              icon = Container(
                width: 44 + 10 * near,
                height: 36 + 8 * near,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [cc, Color.lerp(cc, const Color(0xFF070A16), 0.65)!]),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.2 + 0.6 * near)),
                  boxShadow: [BoxShadow(color: cc.withValues(alpha: 0.35 + 0.45 * near), blurRadius: 10 + 16 * near), if (near > 0.5) BoxShadow(color: AppColors.accent.withValues(alpha: 0.5 * near), blurRadius: 24)],
                ),
                child: Icon(sel ? items[i].active : items[i].icon, color: Colors.white, size: 20 + 5 * near),
              );
            case SpaceStyle.planets:
              final col = [const Color(0xFF6366F1), const Color(0xFF0EA5E9), const Color(0xFFF59E0B), const Color(0xFFEC4899), const Color(0xFF10B981)][i % 5];
              final r = 17.0 + 7 * near;
              icon = SizedBox(
                width: r * 3,
                height: r * 2.4,
                child: CustomPaint(
                  painter: _PlanetTab(col, r, near, _t.value + i * 0.2),
                  child: Center(child: Icon(sel ? items[i].active : items[i].icon, color: Colors.white, size: r * 0.95)),
                ),
              );
            case SpaceStyle.warp:
              icon = Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: LinearGradient(colors: [cc.withValues(alpha: 0.25 + 0.5 * near), const Color(0xFF050611)]),
                  border: Border.all(color: sc(const Color(0xFF22D3EE)).withValues(alpha: 0.25 + 0.75 * near)),
                  boxShadow: [BoxShadow(color: sc(const Color(0xFF22D3EE)).withValues(alpha: 0.6 * near), blurRadius: 16 * near)],
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (sel) Text(bvT('»'), style: TextStyle(color: sc(const Color(0xFFFF2BD6)), fontWeight: FontWeight.w900, fontSize: 16 + 2 * math.sin(_t.value * math.pi * 8))),
                  if (sel) const SizedBox(width: 4),
                  icon,
                ]),
              );
          }
          // galaxy: carousel depth – neighbours tilt back around the selected tab
          final side = (i - _pos).sign;
          final m = Matrix4.identity()..setEntry(3, 2, 0.0025);
          if (s == SpaceStyle.galaxy) {
            m
              ..translateByDouble(0, -10 * near + 4 * d.clamp(0, 2), 0, 1)
              ..rotateY(-side * math.min(d, 2) * 0.35)
              ..scaleByDouble(1 - 0.08 * math.min(d, 2), 1 - 0.08 * math.min(d, 2), 1, 1);
          } else if (s == SpaceStyle.warp) {
            m.translateByDouble(0, -3 * near, 0, 1);
          } else {
            m.translateByDouble(0, -6 * near + math.sin((_t.value + i * 0.3) * math.pi * 2) * 2, 0, 1);
          }
          final hov = _hover == i;
          return Semantics(
              selected: sel,
              button: true,
              label: items[i].label,
              child: MouseRegion(
                onEnter: (_) => setState(() => _hover = i),
                onExit: (_) => setState(() => _hover = null),
                child: InkResponse(
                onTap: () => widget.onTap(i),
                radius: 40,
                child: AnimatedScale(
                  scale: hov ? 1.14 : 1,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: Transform(
                  alignment: Alignment.center,
                  transform: (s == SpaceStyle.planets) ? m : Matrix4.identity(),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min, children: [
                    icon,
                    const SizedBox(height: 2),
                    Text(
                      s == SpaceStyle.warp ? items[i].label.toUpperCase() : items[i].label,
                      style: TextStyle(fontSize: s == SpaceStyle.warp ? 9.5 : 10.5, letterSpacing: s == SpaceStyle.warp ? 1.4 : 0, fontWeight: sel ? FontWeight.w800 : FontWeight.w500, color: fg),
                    ),
                  ]),
                ),
                ),
              ),
            ),
          );
        }

        // Galaxy: the tabs ride a 3D ring – the selected one turns to the front.
        // Warp: tabs line a corridor – the selected one is closest, the others recede.
        // Planets: planets sit in a row on their orbit track.
        final Widget tabs = s == SpaceStyle.planets
            ? Row(children: [for (var i = 0; i < n; i++) Expanded(child: item(i))])
            : LayoutBuilder(builder: (context, box) {
                final w = box.maxWidth, hh = box.maxHeight;
                final slot = w / n;
                final placed = <(double, Widget)>[];
                for (var i = 0; i < n; i++) {
                  final d = i - _pos;
                  late double x, scale, op, depth;
                  final m = Matrix4.identity()..setEntry(3, 2, 0.002);
                  if (s == SpaceStyle.galaxy) {
                    final a = d * (math.pi * 0.85 / math.max(1, n - 1)) * 1.6;
                    final rr = w * 0.44;
                    x = w / 2 + math.sin(a) * rr;
                    depth = math.cos(a);
                    scale = 0.72 + 0.28 * depth;
                    op = (0.35 + 0.65 * depth).clamp(0.0, 1.0);
                    m.rotateY(-a * 0.9);
                  } else {
                    final ad = d.abs();
                    x = w / 2 + d.sign * (slot * 0.95) * math.pow(ad, 0.85);
                    depth = 1 / (1 + 0.45 * ad);
                    scale = 0.6 + 0.4 * depth;
                    op = (0.35 + 0.65 * depth).clamp(0.0, 1.0);
                    m.rotateY(-d.sign * math.min(ad, 2) * 0.3);
                  }
                  placed.add((
                    depth,
                    Positioned(
                      left: x - slot / 2,
                      top: 0,
                      width: slot,
                      height: hh,
                      child: Opacity(
                        opacity: op,
                        child: Transform(alignment: Alignment.center, transform: m..scaleByDouble(scale, scale, 1, 1), child: item(i)),
                      ),
                    ),
                  ));
                }
                placed.sort((a, b) => a.$1.compareTo(b.$1));
                return Stack(clipBehavior: Clip.none, children: [
                  if (s == SpaceStyle.galaxy) Positioned.fill(child: CustomPaint(painter: _TabRing(_t.value))),
                  for (final p in placed) p.$2,
                ]);
              });
        final dock = Container(
          height: h,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(widget.wide ? 26 : 30),
            border: Border.all(color: (s == SpaceStyle.warp ? sc(const Color(0xFF22D3EE)) : AppColors.secondary).withValues(alpha: 0.35)),
            boxShadow: [BoxShadow(color: (s == SpaceStyle.warp ? sc(const Color(0xFF22D3EE)) : AppColors.secondary).withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 10))],
          ),
          child: CustomPaint(
            painter: _DockBackdrop(s, _t.value, _pos / math.max(1, n - 1), widget.wide),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Row(children: [
                if (widget.wide && widget.leading != null) ...[widget.leading!, const SizedBox(width: 16)],
                if (widget.onExplore != null) _ExploreOrb(style: s, t: _t.value, onTap: widget.onExplore!),
                Expanded(child: tabs),
                if (widget.wide) ...widget.trailing,
              ]),
            ),
          ),
        );
        return dock;
      },
    );
  }
}

class _PlanetTab extends CustomPainter {
  _PlanetTab(this.col, this.r, this.near, this.t);
  final Color col;
  final double r, near, t;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final ring = Rect.fromCenter(center: c, width: r * 2.9, height: r * 0.8);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = Colors.white.withValues(alpha: 0.25 + 0.5 * near);
    // back half of the ring
    canvas.drawArc(ring, math.pi, math.pi, false, ringPaint);
    canvas.drawCircle(c, r * 1.25, Paint()..color = col.withValues(alpha: 0.25 + 0.3 * near)..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.5));
    canvas.drawCircle(c, r, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.45), colors: [Color.lerp(col, Colors.white, 0.5)!, col, Color.lerp(col, Colors.black, 0.6)!], stops: const [0, 0.5, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
    // front half of the ring
    canvas.drawArc(ring, 0, math.pi, false, ringPaint);
    if (near > 0.3) {
      final a = t * math.pi * 2 * 2;
      final m = c + Offset(math.cos(a) * r * 1.45, math.sin(a) * r * 0.42);
      canvas.drawCircle(m, 3.2, Paint()..color = AppColors.accent..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5));
    }
  }

  @override
  bool shouldRepaint(_PlanetTab o) => true;
}

class _DockBackdrop extends CustomPainter {
  _DockBackdrop(this.s, this.t, this.sel, this.wide, [this.v]);
  final SpaceStyle s;
  final SpaceVariant? v;
  final double t, sel;
  final bool wide;

  @override
  void paint(Canvas canvas, Size sz) {
    final rect = Offset.zero & sz;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(rect, const Radius.circular(30)));
    switch (s) {
      case SpaceStyle.galaxy:
        // curved orbit through the tabs + a comet riding it
        final path = Path()..moveTo(0, sz.height * 0.75);
        path.quadraticBezierTo(sz.width / 2, sz.height * 0.05, sz.width, sz.height * 0.75);
        canvas.drawPath(path, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = AppColors.secondary.withValues(alpha: 0.35));
        final metric = path.computeMetrics().first;
        final tan = metric.getTangentForOffset(metric.length * (t % 1));
        if (tan != null) {
          canvas.drawCircle(tan.position, 4, Paint()..color = AppColors.accent..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
        }
        canvas.drawRRect(RRect.fromRectAndRadius(rect.deflate(1), const Radius.circular(30)), Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..shader = SweepGradient(transform: GradientRotation(t * math.pi * 2), colors: [Colors.transparent, AppColors.accent, AppColors.secondary, Colors.transparent], stops: const [0, 0.08, 0.18, 0.3]).createShader(rect));
      case SpaceStyle.planets:
        final rnd = math.Random(3);
        for (var i = 0; i < 30; i++) {
          final p = Offset(rnd.nextDouble() * sz.width, rnd.nextDouble() * sz.height);
          canvas.drawCircle(p, rnd.nextDouble() * 1.3 + 0.3, Paint()..color = Colors.white.withValues(alpha: 0.25 + 0.35 * (0.5 + 0.5 * math.sin((t * 4 + i) * math.pi))));
        }
        final y = sz.height * 0.5;
        final dash = Paint()
          ..color = AppColors.secondary.withValues(alpha: 0.3)
          ..strokeWidth = 1;
        for (var d = 0.0; d < sz.width; d += 9) {
          canvas.drawLine(Offset(d, y), Offset(d + 4, y), dash);
        }
      case SpaceStyle.warp:
        for (var i = 0; i < 26; i++) {
          final lane = (i * 0.618) % 1;
          final k = (t * (1.6 + (i % 5) * 0.4) + i * 0.137) % 1;
          final x = k * sz.width * 1.3 - sz.width * 0.15;
          final len = 30 + (i % 4) * 25.0;
          canvas.drawLine(Offset(x - len, lane * sz.height), Offset(x, lane * sz.height), Paint()
            ..strokeWidth = 1.2
            ..strokeCap = StrokeCap.round
            ..shader = LinearGradient(colors: [Colors.transparent, (i.isEven ? sc(const Color(0xFF22D3EE), v) : sc(const Color(0xFFFF2BD6), v)).withValues(alpha: 0.7)]).createShader(Rect.fromLTWH(x - len, 0, len, 1)));
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_DockBackdrop o) => true;
}

/// Glowing ring the galaxy tabs ride on.
class _TabRing extends CustomPainter {
  _TabRing(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Rect.fromCenter(center: Offset(s.width / 2, s.height * 0.42), width: s.width * 0.9, height: s.height * 0.5);
    canvas.drawOval(r, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..shader = SweepGradient(transform: GradientRotation(t * math.pi * 2), colors: [AppColors.secondary.withValues(alpha: 0.1), AppColors.accent.withValues(alpha: 0.8), AppColors.secondary.withValues(alpha: 0.1)]).createShader(r));
  }

  @override
  bool shouldRepaint(_TabRing o) => o.t != t;
}

/// Small spinning planet button that opens the space navigator.
class _ExploreOrb extends StatelessWidget {
  const _ExploreOrb({required this.style, required this.t, required this.onTap});
  final SpaceStyle style;
  final double t;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: bvT('Explore everything in 3D space'),
    child: InkResponse(
      onTap: onTap,
      radius: 30,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: SizedBox(
          width: 44,
          height: 44,
          child: CustomPaint(
            painter: _PlanetTab(style == SpaceStyle.warp ? sc(const Color(0xFF22D3EE)) : AppColors.secondary, 15, 1, t),
            child: const Center(child: Icon(Icons.travel_explore_rounded, color: Colors.white, size: 16)),
          ),
        ),
      ),
    ),
  );
}

/// Full-screen "where to?" navigator: every destination of the store floats
/// as a card in the admin-chosen explorer (galaxy ring / planets / warp).
Future<void> showSpaceNavigator(BuildContext context, SpaceStyle style, {required List<SpaceGroup> groups}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: Colors.black.withValues(alpha: 0.7),
    transitionDuration: const Duration(milliseconds: 650),
    pageBuilder: (ctx, _, _) => _SpaceNavigator(style: style, groups: groups),
    transitionBuilder: (ctx, a, _, child) {
      final v = Curves.easeOutCubic.transform(a.value);
      return Opacity(
        opacity: v,
        child: Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.001)
            ..translateByDouble(0, 0, -700 * (1 - v), 1)
            ..rotateX(0.4 * (1 - v)),
          child: child,
        ),
      );
    },
  );
}

class _SpaceNavigator extends StatelessWidget {
  const _SpaceNavigator({required this.style, required this.groups});
  final SpaceStyle style;
  final List<SpaceGroup> groups;

  @override
  Widget build(BuildContext context) {
    final h = MediaQuery.sizeOf(context).height;
    return Material(
      type: MaterialType.transparency,
      child: SafeArea(
        child: Stack(children: [
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _DockBackdrop(SpaceStyle.planets, 0.3, 0, true)))),
          Column(children: [
            Row(children: [
              const SizedBox(width: 16),
              Expanded(child: SpaceText(bvT('Where to, explorer?'), style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800))),
              IconButton(tooltip: bvT('Close'), onPressed: () => Navigator.pop(context), icon: const Icon(Icons.close_rounded, color: Colors.white)),
            ]),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: SpaceExplorer(groups: groups, mode: SpaceMode.values[style.index], height: (h * 0.6).clamp(320.0, 560.0), enterLabel: 'Go to'),
                ),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Animated per-style background (galaxy nebula / planet orbits / warp streaks)
/// used behind the space navbar and footer so each mode has its own look.
class SpaceBackdrop extends StatefulWidget {
  const SpaceBackdrop({super.key, required this.style, this.variant});
  final SpaceStyle style;
  final SpaceVariant? variant;
  @override
  State<SpaceBackdrop> createState() => _SpaceBackdropState();
}

class _SpaceBackdropState extends State<SpaceBackdrop> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 24))..repeat();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: AnimatedBuilder(animation: _c, builder: (_, _) => CustomPaint(painter: _DockBackdrop(widget.style, _c.value, 0.5, true, widget.variant), size: Size.infinite)),
    ),
  );
}
