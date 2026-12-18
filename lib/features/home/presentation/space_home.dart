import 'dart:math' as math;
import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';

import 'package:flutter/gestures.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/book_cover.dart';
import '../../catalog/domain/book.dart';
import 'home_layouts.dart' show homeGroups;

/// Home "3D space" explorers – the section cards float inside the nebula.
/// The administrator picks one in Admin → Themes → 3D Space home.
enum SpaceMode { galaxy, planets, warp }

SpaceMode? spaceModeFrom(String? v) => switch (spaceStyleFrom(v)) {
  SpaceStyle.galaxy => SpaceMode.galaxy,
  SpaceStyle.planets => SpaceMode.planets,
  SpaceStyle.warp => SpaceMode.warp,
  null => null,
};

const spaceModeNames = {
  'off': 'Off – classic animations',
  'galaxy': 'Galaxy Ring – 3D carousel',
  'planets': 'Planet System – orbiting',
  'warp': 'Warp Corridor – fly from deep space',
};

/// Anything that can float in the 3D space: a section, a book, a footer link…
class SpaceItem {
  const SpaceItem({required this.name, required this.kindLabel, required this.sub, required this.covers, required this.color, required this.open, this.icon, this.book});
  /// Set for book portals (Universe World shows a 3D preview with Add to cart).
  final Book? book;
  final String name, kindLabel, sub;
  final List<String> covers;
  final Color color;
  final IconData? icon;
  final void Function(BuildContext) open;

  factory SpaceItem.category(Category c) => SpaceItem(
    name: c.name,
    kindLabel: c.kind == 'author' ? 'AUTHOR' : c.kind == 'genre' ? 'STORIES' : 'FIELD',
    sub: '${c.bookCount} books',
    covers: c.coverUrls.isNotEmpty ? c.coverUrls : [if (c.coverUrl != null) c.coverUrl!],
    color: AppColors.fromHex(c.colorHex),
    open: (ctx) => ctx.push('/category/${c.slug}'),
  );

  factory SpaceItem.book(Book b, int i) => SpaceItem(
    name: b.title,
    kindLabel: b.authorLine.toUpperCase(),
    sub: b.discountPercent > 0 ? '${b.discountPercent}% OFF' : (b.inStock ? 'Hard copy & PDF' : 'PDF'),
    covers: [if (b.coverUrl != null) b.coverUrl!],
    color: const [Color(0xFF7C3AED), Color(0xFF0EA5E9), Color(0xFFF59E0B), Color(0xFFEC4899), Color(0xFF10B981), Color(0xFF6366F1)][i % 6],
    open: (ctx) => ctx.push('/book/${b.id}'),
    book: b,
  );
}

/// A named set of items (a planet, a ring, a chip).
class SpaceGroup {
  const SpaceGroup(this.id, this.label, this.icon, this.items);
  final String id, label;
  final IconData icon;
  final List<SpaceItem> items;
}

List<SpaceGroup> categoryGroups(List<Category> all) => [
  for (final g in homeGroups) SpaceGroup(g.$1, g.$2, g.$4, [for (final c in all.where((c) => c.kind == g.$1)) SpaceItem.category(c)]),
];

void _openSection(BuildContext context, SpaceItem c) => c.open(context);

Color _catColor(SpaceItem c) => c.color;
String? _cover(SpaceItem c, [int i = 0]) => c.covers.length > i ? c.covers[i] : null;

/// One section card as it floats in space (glow grows with [focus] 0..1).
class SpaceCard extends StatelessWidget {
  const SpaceCard({super.key, required this.c, this.focus = 0, this.width = 190});
  final SpaceItem c;
  final double focus, width;

  @override
  Widget build(BuildContext context) {
    final color = _catColor(c);
    final t = Theme.of(context).textTheme;
    return Container(
      width: width,
      height: width * 1.32,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [color, Color.lerp(color, const Color(0xFF070A16), 0.7)!]),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15 + 0.5 * focus), width: 1 + focus),
        boxShadow: [
          BoxShadow(color: color.withValues(alpha: 0.35 + 0.45 * focus), blurRadius: 20 + 40 * focus, spreadRadius: focus * 2),
          if (focus > 0.5) BoxShadow(color: AppColors.accent.withValues(alpha: 0.4 * focus), blurRadius: 60),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(children: [
        // fanned covers
        Positioned(
          left: 0,
          right: 0,
          top: width * 0.1,
          height: width * 0.78,
          child: Stack(alignment: Alignment.center, children: [
            if (c.covers.isEmpty && c.icon != null) Icon(c.icon, size: width * 0.38, color: Colors.white.withValues(alpha: 0.9)),
            for (var k = 2; k >= 0; k--)
              if (_cover(c, k) != null)
                Transform(
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.identity()
                    ..translateByDouble((k - 1) * width * 0.16 * (1 + focus * 0.4), k == 1 ? -6.0 : 4.0, 0, 1)
                    ..rotateZ((k - 1) * 0.16 * (1 + focus * 0.5)),
                  child: SizedBox(
                    width: width * 0.42,
                    height: width * 0.6,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(boxShadow: [BoxShadow(color: Color(0x88000000), blurRadius: 12, offset: Offset(0, 6))]),
                      child: BookCover(url: _cover(c, k), title: c.name, radius: 6),
                    ),
                  ),
                ),
          ]),
        ),
        // sheen
        Positioned.fill(
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Colors.white.withValues(alpha: 0.18 * focus), Colors.transparent, Colors.transparent],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 14,
          right: 14,
          bottom: 14,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(c.kindLabel, maxLines: 1, overflow: TextOverflow.ellipsis, style: t.labelSmall?.copyWith(color: Colors.white70, letterSpacing: 1.5)),
            Text(c.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: t.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.15)),
            const SizedBox(height: 4),
            Text(c.sub, style: t.bodySmall?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700)),
          ]),
        ),
      ]),
    );
  }
}

/// Group switcher shown above the explorers.
class _GroupChips extends StatelessWidget {
  const _GroupChips({required this.groups, required this.value, required this.onChanged});
  final List<SpaceGroup> groups;
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => groups.length < 2
      ? const SizedBox()
      : Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final g in groups)
              ChoiceChip(
                avatar: Icon(g.icon, size: 18, color: value == g.id ? Colors.white : AppColors.secondary),
                label: Text(g.label),
                selected: value == g.id,
                selectedColor: AppColors.secondary,
                labelStyle: TextStyle(color: value == g.id ? Colors.white : null, fontWeight: FontWeight.w700),
                onSelected: (_) => onChanged(g.id),
              ),
          ],
        );
}

/// Frame-driven controller shared by the explorers.
mixin _Clock<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double time = 0;

  void onFrame(double dt);

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) {
      final dt = ((e - _last).inMicroseconds / 1e6).clamp(0.0, 0.05) * spaceVariant.value.speed;
      _last = e;
      time += dt;
      onFrame(dt);
    })..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

// ============================================================================ 1. Galaxy Ring
class GalaxyRing extends StatefulWidget {
  const GalaxyRing({super.key, required this.groups, required this.height, this.hint = true, this.enterLabel = 'Enter'});
  final List<SpaceGroup> groups;
  final double height;
  final bool hint;
  final String enterLabel;
  @override
  State<GalaxyRing> createState() => _GalaxyRingState();
}

class _GalaxyRingState extends State<GalaxyRing> with SingleTickerProviderStateMixin, _Clock<GalaxyRing> {
  late String _group = widget.groups.first.id;
  double _angle = 0, _vel = 0, _hoverX = 0;
  double? _snapTo;
  bool _dragging = false, _hovering = false;
  final _focus = FocusNode();

  List<SpaceItem> get _cards => widget.groups.firstWhere((g) => g.id == _group, orElse: () => widget.groups.first).items;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  int get _front {
    final n = _cards.length;
    if (n == 0) return 0;
    final step = math.pi * 2 / n;
    return ((-_angle / step).round() % n + n) % n;
  }

  void _goTo(int i) {
    final n = _cards.length;
    if (n == 0) return;
    final step = math.pi * 2 / n;
    var target = -i * step;
    while (target - _angle > math.pi) {
      target -= math.pi * 2;
    }
    while (_angle - target > math.pi) {
      target += math.pi * 2;
    }
    _snapTo = target;
  }

  @override
  void onFrame(double dt) {
    if (_dragging) return;
    if (_snapTo != null) {
      _angle += (_snapTo! - _angle) * math.min(1, dt * 7);
      if ((_snapTo! - _angle).abs() < 0.001) _snapTo = null;
    } else if (_hovering && _hoverX.abs() > 0.12) {
      // cursor toward the edge = spin that way (game-menu feel)
      _vel = _vel * 0.9 + (-_hoverX * 1.6) * 0.1;
      _angle += _vel * dt;
    } else {
      _vel *= math.pow(0.04, dt).toDouble();
      _angle += (_vel + (Motion.reduced(context) ? 0 : -0.12)) * dt;
      if (!_hovering && _vel.abs() < 0.05 && _snapTo == null && time % 6 < dt) _goTo(_front);
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cards = _cards;
    final n = cards.length;
    final w = MediaQuery.sizeOf(context).width;
    final cardW = w < 600 ? 150.0 : 190.0;
    final radius = math.max(cardW * 1.2, math.min(w * 0.42, cardW * n / (math.pi * 2) * 1.35));
    final items = <(double, Widget)>[];
    for (var i = 0; i < n; i++) {
      final a = _angle + i * math.pi * 2 / n;
      final x = math.sin(a) * radius;
      final z = math.cos(a) * radius; // + = toward viewer
      final depth = (z / radius + 1) / 2; // 0 back … 1 front
      final focus = math.pow(depth, 6).toDouble();
      items.add((
        z,
        Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.0011)
            ..translateByDouble(x, -40 + (1 - depth) * -70, radius - z, 1)
            ..rotateY(a * 0.6),
          child: Opacity(
            opacity: (0.25 + 0.75 * depth).clamp(0.0, 1.0),
            child: GestureDetector(
              onTap: () => i == _front ? _openSection(context, cards[i]) : _goTo(i),
              child: MouseRegion(cursor: SystemMouseCursors.click, child: SpaceCard(c: cards[i], focus: focus, width: cardW)),
            ),
          ),
        ),
      ));
    }
    items.sort((a, b) => a.$1.compareTo(b.$1));
    final front = n == 0 ? null : cards[_front];
    return Focus(
      focusNode: _focus,
      onKeyEvent: (_, e) {
        if (e is! KeyDownEvent) return KeyEventResult.ignored;
        if (e.logicalKey == LogicalKeyboardKey.arrowRight) {
          _goTo((_front + 1) % math.max(1, n));
        } else if (e.logicalKey == LogicalKeyboardKey.arrowLeft) {
          _goTo((_front - 1 + n) % math.max(1, n));
        } else if (e.logicalKey == LogicalKeyboardKey.enter && front != null) {
          _openSection(context, front);
        } else {
          return KeyEventResult.ignored;
        }
        return KeyEventResult.handled;
      },
      child: Column(children: [
        _GroupChips(groups: widget.groups, value: _group, onChanged: (g) => setState(() {
          _group = g;
          _angle = 0;
          _snapTo = null;
        })),
        SizedBox(
          height: widget.height,
          child: MouseRegion(
            onEnter: (_) => _hovering = true,
            onExit: (_) => setState(() {
              _hovering = false;
              _goTo(_front);
            }),
            onHover: (e) {
              final box = context.findRenderObject() as RenderBox?;
              if (box != null) _hoverX = (e.localPosition.dx / box.size.width - 0.5) * 2;
            },
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onHorizontalDragStart: (_) {
                _dragging = true;
                _snapTo = null;
              },
              onHorizontalDragUpdate: (d) => setState(() => _angle += d.delta.dx / radius),
              onHorizontalDragEnd: (d) {
                _dragging = false;
                _vel = d.velocity.pixelsPerSecond.dx / radius;
                Future.delayed(const Duration(milliseconds: 600), () {
                  if (mounted) _goTo(_front);
                });
              },
              child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                // glowing orbit ellipse
                Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _RingPainter(radius, _angle)))),
                for (final it in items) it.$2,
              ]),
            ),
          ),
        ),
        if (front != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton.filledTonal(tooltip: bvT('Previous'), onPressed: () => _goTo((_front - 1 + n) % n), icon: const Icon(Icons.chevron_left_rounded)),
              const SizedBox(width: 10),
              FilledButton.icon(onPressed: () => _openSection(context, front), icon: const Icon(Icons.rocket_launch_rounded), label: Text('${widget.enterLabel} ${front.name.length > 26 ? '${front.name.substring(0, 24)}…' : front.name}')),
              const SizedBox(width: 10),
              IconButton.filledTonal(tooltip: bvT('Next'), onPressed: () => _goTo((_front + 1) % n), icon: const Icon(Icons.chevron_right_rounded)),
            ]),
          ),
        if (widget.hint)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(bvT('Move the cursor left/right, drag or use ← → to spin the galaxy'), style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ),
      ]),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter(this.r, this.a);
  final double r, a;
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2 + 30);
    final rect = Rect.fromCenter(center: c, width: r * 2.2, height: r * 0.5);
    canvas.drawOval(rect, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..shader = SweepGradient(transform: GradientRotation(-a), colors: [AppColors.secondary.withValues(alpha: 0.05), AppColors.accent.withValues(alpha: 0.7), AppColors.secondary.withValues(alpha: 0.05)]).createShader(rect));
    canvas.drawOval(rect.inflate(18), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.secondary.withValues(alpha: 0.18));
  }

  @override
  bool shouldRepaint(_RingPainter o) => o.a != a || o.r != r;
}

// ============================================================================ 2. Planet System
class PlanetSystem extends StatefulWidget {
  const PlanetSystem({super.key, required this.groups, required this.height, this.hint = true});
  final List<SpaceGroup> groups;
  final double height;
  final bool hint;
  @override
  State<PlanetSystem> createState() => _PlanetSystemState();
}

class _PlanetSystemState extends State<PlanetSystem> with SingleTickerProviderStateMixin, _Clock<PlanetSystem> {
  int? _target; // focused planet index
  double _zoom = 0; // eased 0..1
  int _focused = 0;
  Offset _cursor = Offset.zero;

  static const _planetColors = [Color(0xFF6366F1), Color(0xFFEC4899), Color(0xFFF59E0B)];

  @override
  void onFrame(double dt) {
    final want = _target == null ? 0.0 : 1.0;
    if (_target != null) _focused = _target!;
    _zoom += (want - _zoom) * math.min(1, dt * 4);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = widget.height;
      final mobile = w < 700;
      // phones: one planet at a time in the centre, switched with the chips
      if (mobile && _target == null) _target = 0;
      final groups = widget.groups;
      final children = <(double, Widget)>[];
      for (var g = 0; g < groups.length; g++) {
        final cards = groups[g].items.take(14).toList();
        // home positions of the three planets; the focused one flies to the centre and grows
        final ng = groups.length;
        final home = mobile ? Offset(w * (0.5 + 1.2 * (g - _focused)), h * 0.5) : Offset(w * (ng == 1 ? 0.5 : 0.18 + 0.64 * g / (ng - 1)), h * 0.46);
        final isF = g == _focused;
        final z = isF ? _zoom : 0.0;
        final away = !isF ? _zoom : 0.0;
        final center = Offset.lerp(home, Offset(w / 2, h * 0.48), z)! + Offset((g - 1) * 160.0 * away, 0) - _cursor * (14 + 20 * z);
        final pr = (mobile ? 34.0 : 48.0) * (1 + 1.1 * z) * (1 - 0.45 * away);
        final orbitX = (mobile ? w * 0.17 : 120.0) * (1 + 1.8 * z) * (1 - 0.4 * away);
        final orbitY = orbitX * 0.32;
        final cardW = (mobile ? 64.0 : 84.0) * (1 + 0.9 * z) * (1 - 0.35 * away);
        final color = _planetColors[g % _planetColors.length];
        // planet
        children.add((
          0.0 + z,
          Positioned(
            left: center.dx - pr,
            top: center.dy - pr,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: mobile ? null : (_) => setState(() => _target = g),
              child: GestureDetector(
                onTap: () => setState(() => _target = _target == g ? null : g),
                child: Opacity(opacity: 1 - 0.5 * away, child: _Planet(radius: pr, color: color, label: groups[g].label, spin: time)),
              ),
            ),
          ),
        ));
        // moons = section cards
        for (var i = 0; i < cards.length; i++) {
          final a = time * (0.25 + 0.05 * g) * (isF ? 0.6 : 1) + i * math.pi * 2 / cards.length + g;
          final sy = math.sin(a);
          final pos = center + Offset(math.cos(a) * orbitX, sy * orbitY);
          final depth = (sy + 1) / 2; // 1 = in front of the planet
          final scale = 0.6 + 0.4 * depth;
          final cw = cardW * scale;
          children.add((
            sy + z * 2 + (sy > 0 ? 0.5 : -0.5),
            Positioned(
              left: pos.dx - cw / 2,
              top: pos.dy - cw * 0.66,
              child: Opacity(
                opacity: ((0.35 + 0.65 * depth) * (1 - 0.6 * away)).clamp(0.0, 1.0),
                child: GestureDetector(
                  onTap: () => _openSection(context, cards[i]),
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Tooltip(message: bvT('${cards[i].name} · ${cards[i].sub}'), child: _Moon(c: cards[i], width: cw, showName: isF && _zoom > 0.6)),
                  ),
                ),
              ),
            ),
          ));
        }
      }
      children.sort((a, b) => a.$1.compareTo(b.$1));
      return SizedBox(
        height: h,
        child: MouseRegion(
          onHover: (e) => _cursor = Offset(e.localPosition.dx / w - 0.5, e.localPosition.dy / h - 0.5),
          onExit: mobile ? null : (_) => setState(() => _target = null),
          child: Stack(clipBehavior: Clip.hardEdge, children: [
            for (final c in children) c.$2,
            if (mobile)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: _GroupChips(groups: groups, value: groups[_focused].id, onChanged: (k) => setState(() => _target = groups.indexWhere((g) => g.id == k))),
              ),
            if (widget.hint) Positioned(
              left: 0,
              right: 0,
              bottom: 6,
              child: Text(
                _target == null ? 'Hover or tap a planet to fly to it – then pick a card' : 'Exploring ${groups[_focused].label} · tap a card to open',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 12),
              ),
            ),
          ]),
        ),
      );
    });
  }
}

class _Planet extends StatelessWidget {
  const _Planet({required this.radius, required this.color, required this.label, required this.spin});
  final double radius, spin;
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: radius * 2,
    height: radius * 2,
    child: Stack(clipBehavior: Clip.none, alignment: Alignment.center, children: [
      // atmosphere glow
      Container(width: radius * 2.6, height: radius * 2.6, decoration: BoxDecoration(shape: BoxShape.circle, gradient: RadialGradient(colors: [color.withValues(alpha: 0.45), Colors.transparent]))),
      // lit sphere with moving surface bands
      Container(
        width: radius * 2,
        height: radius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(center: const Alignment(-0.4, -0.45), radius: 1.0, colors: [Color.lerp(color, Colors.white, 0.55)!, color, Color.lerp(color, Colors.black, 0.75)!], stops: const [0, 0.45, 1]),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: radius * 0.9)],
        ),
        clipBehavior: Clip.antiAlias,
        child: CustomPaint(painter: _Bands(spin, color)),
      ),
      // ring
      Transform(
        alignment: Alignment.center,
        transform: Matrix4.identity()..rotateZ(-0.35),
        child: Container(
          width: radius * 3.1,
          height: radius * 0.8,
          decoration: BoxDecoration(borderRadius: BorderRadius.all(Radius.elliptical(radius * 1.55, radius * 0.4)), border: Border.all(color: Colors.white.withValues(alpha: 0.45), width: 1.5)),
        ),
      ),
      Positioned(
        bottom: -radius * 0.75,
        child: Text(label, style: TextStyle(color: Theme.of(context).brightness == Brightness.dark ? Colors.white : AppColors.primary, fontWeight: FontWeight.w800, fontSize: 12 + radius * 0.06, shadows: const [Shadow(color: Colors.black38, blurRadius: 6)])),
      ),
    ]),
  );
}

class _Bands extends CustomPainter {
  _Bands(this.t, this.color);
  final double t;
  final Color color;
  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint()..color = Colors.white.withValues(alpha: 0.12);
    for (var i = 0; i < 5; i++) {
      final y = s.height * (0.2 + i * 0.15);
      final off = (t * 18 * (i.isEven ? 1 : -1)) % s.width;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(off - s.width, y, s.width * 1.6, s.height * 0.05), const Radius.circular(8)), p);
    }
  }

  @override
  bool shouldRepaint(_Bands o) => true;
}

class _Moon extends StatelessWidget {
  const _Moon({required this.c, required this.width, required this.showName});
  final SpaceItem c;
  final double width;
  final bool showName;
  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
    Container(
      width: width,
      height: width * 1.36,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _catColor(c), width: 2),
        boxShadow: [BoxShadow(color: _catColor(c).withValues(alpha: 0.7), blurRadius: 16)],
      ),
      clipBehavior: Clip.antiAlias,
      child: _cover(c) == null
          ? Container(color: _catColor(c), child: Icon(c.icon ?? Icons.link_rounded, color: Colors.white, size: width * 0.45))
          : BookCover(url: _cover(c), title: c.name, radius: 8),
    ),
    if (showName)
      Container(
        margin: const EdgeInsets.only(top: 4),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        constraints: BoxConstraints(maxWidth: width * 1.6),
        decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(8)),
        child: Text(c.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700)),
      ),
  ]);
}

// ============================================================================ 3. Warp Corridor
class WarpCorridor extends StatefulWidget {
  const WarpCorridor({super.key, required this.items, required this.height, this.hint = true});
  final List<SpaceItem> items;
  final double height;
  final bool hint;
  @override
  State<WarpCorridor> createState() => _WarpCorridorState();
}

class _WarpCorridorState extends State<WarpCorridor> with SingleTickerProviderStateMixin, _Clock<WarpCorridor> {
  double _travel = 0, _speed = 0, _boost = 0;
  bool _hover = false;
  double _hoverY = 0;
  static const _spacing = 0.9; // world units between cards along the tunnel

  @override
  void onFrame(double dt) {
    // cursor near the top = fly forward faster, near the bottom = fly back
    final steer = _hover ? -_hoverY * 2.4 : 0.0;
    final cruise = Motion.reduced(context) ? 0.0 : 0.35;
    _speed += ((cruise + steer + _boost) - _speed) * math.min(1, dt * 3);
    _boost *= math.pow(0.15, dt).toDouble();
    _travel += _speed * dt;
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final cards = widget.items;
    final n = cards.length;
    if (n == 0) return SizedBox(height: widget.height);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = widget.height;
      final f = math.min(w, h) * 0.9;
      final c = Offset(w / 2, h / 2);
      final total = n * _spacing;
      final items = <(double, Widget)>[];
      for (var i = 0; i < n; i++) {
        // distance ahead of the camera, wrapping so the tunnel never ends
        var z = (i * _spacing - _travel) % total;
        if (z < 0) z += total;
        z += 0.6;
        if (z > 9) continue;
        final ang = i * 2.39996; // golden angle → spiral along the tunnel walls
        final x = math.cos(ang) * 1.3, y = math.sin(ang) * 0.75;
        final pos = c + Offset(x * f / z, y * f / z);
        final fog = (1 - (z - 0.6) / 8.4).clamp(0.0, 1.0);
        final near = z < 1.2 ? ((z - 0.6) / 0.6).clamp(0.0, 1.0) : 1.0;
        final cardW = math.min(320.0, 190 * 1.6 / z);
        if (cardW < 14) continue;
        items.add((
          -z,
          Positioned(
            left: pos.dx - cardW / 2,
            top: pos.dy - cardW * 0.66,
            child: Opacity(
              opacity: (fog * near).clamp(0.0, 1.0),
              child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.001)
                  ..rotateY(-x * 0.35)
                  ..rotateX(y * 0.35),
                child: GestureDetector(
                  onTap: () => _openSection(context, cards[i]),
                  child: MouseRegion(cursor: SystemMouseCursors.click, child: SpaceCard(c: cards[i], focus: (1 - (z - 0.6) / 3).clamp(0.0, 1.0), width: cardW)),
                ),
              ),
            ),
          ),
        ));
      }
      items.sort((a, b) => a.$1.compareTo(b.$1));
      return SizedBox(
        height: h,
        child: Listener(
          onPointerSignal: (e) {
            if (e is PointerScrollEvent) {
              GestureBinding.instance.pointerSignalResolver.register(e, (ev) => _boost += (ev as PointerScrollEvent).scrollDelta.dy / 120);
            }
          },
          child: MouseRegion(
            onEnter: (_) => _hover = true,
            onExit: (_) => _hover = false,
            onHover: (e) => _hoverY = (e.localPosition.dy / h - 0.5) * 2,
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onVerticalDragUpdate: (d) => _travel -= d.delta.dy / 90,
              child: ClipRect(
                child: Stack(clipBehavior: Clip.hardEdge, children: [
                  Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: _TunnelPainter(_travel, f)))),
                  for (final it in items) it.$2,
                  if (widget.hint) Positioned(
                    left: 0,
                    right: 0,
                    bottom: 8,
                    child: Text(bvT('Point up to fly faster, down to reverse · scroll or drag to warp · tap a card to land'), textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
    });
  }
}

class _TunnelPainter extends CustomPainter {
  _TunnelPainter(this.travel, this.f);
  final double travel, f;
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    // receding rings
    for (var k = 0; k < 14; k++) {
      final z = 0.6 + ((k * 0.7 - travel) % 9.8 + 9.8) % 9.8;
      final rx = 1.6 * f / z, ry = 0.95 * f / z;
      final a = (1 - z / 10.4).clamp(0.0, 1.0);
      canvas.drawOval(Rect.fromCenter(center: c, width: rx * 2, height: ry * 2), Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 + 2 * a
        ..color = Color.lerp(AppColors.secondary, AppColors.accent, a)!.withValues(alpha: 0.45 * a));
    }
    // speed lines
    for (var i = 0; i < 24; i++) {
      final ang = i * math.pi * 2 / 24;
      final z1 = 0.6 + ((i * 0.37 - travel * 1.5) % 6 + 6) % 6, z2 = z1 + 0.5;
      final p1 = c + Offset(math.cos(ang) * 1.6 * f / z1, math.sin(ang) * 0.95 * f / z1);
      final p2 = c + Offset(math.cos(ang) * 1.6 * f / z2, math.sin(ang) * 0.95 * f / z2);
      canvas.drawLine(p1, p2, Paint()
        ..strokeWidth = 1.5
        ..color = Colors.white.withValues(alpha: 0.25 * (1 - z1 / 6.6)));
    }
    // vanishing-point glow
    canvas.drawCircle(c, 60, Paint()
      ..color = AppColors.accent.withValues(alpha: 0.18)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 40));
  }

  @override
  bool shouldRepaint(_TunnelPainter o) => true;
}

/// Home section explorer for the chosen mode, with a title.
class SpaceHome extends StatelessWidget {
  const SpaceHome({super.key, required this.all, required this.mode});
  final List<Category> all;
  final SpaceMode mode;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.sizeOf(context);
    final h = (mq.height * 0.62).clamp(380.0, 620.0);
    return SpaceExplorer(groups: categoryGroups(all), mode: mode, height: h);
  }
}

/// The chosen 3D explorer for any set of groups (sections, books, footer links).
class SpaceExplorer extends StatelessWidget {
  const SpaceExplorer({super.key, required this.groups, required this.mode, required this.height, this.hint = true, this.enterLabel = 'Enter'});
  final List<SpaceGroup> groups;
  final SpaceMode mode;
  final double height;
  final bool hint;
  final String enterLabel;

  @override
  Widget build(BuildContext context) {
    final gs = groups.where((g) => g.items.isNotEmpty).toList();
    if (gs.isEmpty) return const SizedBox();
    return switch (mode) {
      SpaceMode.galaxy => GalaxyRing(groups: gs, height: height, hint: hint, enterLabel: enterLabel),
      SpaceMode.planets => PlanetSystem(groups: gs, height: height + 40, hint: hint),
      SpaceMode.warp => WarpCorridor(items: [for (final g in gs) ...g.items].take(36).toList(), height: height + 40, hint: hint),
    };
  }
}

/// Books split into three equal price bands (budget / mid-range / premium).
List<SpaceGroup> priceGroups(List<Book> books) {
  final sorted = [...books.take(48)]..sort((a, b) => a.pricing.hard.selling.toDouble().compareTo(b.pricing.hard.selling.toDouble()));
  if (sorted.isEmpty) return const [];
  final k = (sorted.length / 3).ceil();
  String rs(Book b) => 'Rs. ${b.pricing.hard.selling.toDouble().round()}';
  final parts = [for (var i = 0; i < sorted.length; i += k) sorted.sublist(i, math.min(sorted.length, i + k))];
  const names = [('budget', 'Budget', Icons.savings_rounded), ('mid', 'Mid-range', Icons.payments_rounded), ('premium', 'Premium', Icons.diamond_rounded)];
  var n = 0;
  return [
    for (var g = 0; g < parts.length && g < 3; g++)
      SpaceGroup(names[g].$1, '${names[g].$2} · ${rs(parts[g].first)}–${rs(parts[g].last)}'.replaceAll('Rs. ', ''), names[g].$3, [for (final b in parts[g]) SpaceItem.book(b, n++)]),
  ];
}
