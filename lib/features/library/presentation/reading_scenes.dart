import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/theme/theme_controller.dart' show sharedPrefsProvider;
import 'camera_mood.dart';
import 'reading_companion.dart' show enabledScenes;

/// The ten reading settings. A setting only paints the scene *around* the book – the reader,
/// its document, page, zoom and narration live outside this widget, so switching settings never
/// reloads the book or loses the page. Mood words are optional self-report suggestions only.
enum ReadingScene {
  space('space', 'Space Library', 'Excited', 'Planets turn slowly beyond a glass dome.'),
  rainyCafe('rainy_cafe', 'Rainy Café', 'Relaxed', 'Rain slides down the window by a warm counter.'),
  forest('forest', 'Forest Library', 'Stressed', 'Leaves sway above a shaded reading deck.'),
  beach('beach', 'Beach Library', 'Happy', 'Gentle waves roll toward an open-air deck.'),
  royal('royal', 'Royal Library', 'Neutral', 'Tall palace windows and slowly shifting light.'),
  mountainCabin('mountain_cabin', 'Mountain Cabin', 'Tired', 'Snow falls outside; a fireplace glows.'),
  japaneseGarden('japanese_garden', 'Japanese Garden', 'Sad', 'Cherry blossoms drift past a small waterfall.'),
  cyberpunk('cyberpunk', 'Cyberpunk City', 'Energetic', 'Neon reflections outside a quiet loft.'),
  ancient('ancient', 'Ancient Library', 'Thoughtful', 'Candlelight over stone arches and old shelves.'),
  personalRoom('personal_room', 'Personal Reading Room', 'Focused', 'Your desk and lamp – adjust the warmth.');

  const ReadingScene(this.id, this.label, this.mood, this.caption);
  final String id, label, mood, caption;
  static ReadingScene? byId(String? id) => values.where((s) => s.id == id).firstOrNull;
}

/// Selected reading setting (null = plain reader), remembered on this device.
final readingSceneProvider = NotifierProvider<_SceneCtl, ReadingScene?>(_SceneCtl.new);

class _SceneCtl extends Notifier<ReadingScene?> {
  @override
  ReadingScene? build() => ReadingScene.byId(ref.read(sharedPrefsProvider).getString('reading_scene'));
  void set(ReadingScene? s) {
    state = s;
    final p = ref.read(sharedPrefsProvider);
    s == null ? p.remove('reading_scene') : p.setString('reading_scene', s.id);
  }
}

/// Lamp warmth for the Personal Reading Room (0 cool … 1 warm).
final roomWarmthProvider = NotifierProvider<_Warmth, double>(_Warmth.new);

class _Warmth extends Notifier<double> {
  @override
  double build() => ref.read(sharedPrefsProvider).getDouble('room_warmth') ?? 0.6;
  void set(double v) {
    state = v;
    ref.read(sharedPrefsProvider).setDouble('room_warmth', v);
  }
}

/// Animated scene background. [still] (or reduced motion) paints a single frame.
class ReadingSceneView extends ConsumerStatefulWidget {
  const ReadingSceneView({super.key, required this.scene, this.still = false});
  final ReadingScene scene;
  final bool still;
  @override
  ConsumerState<ReadingSceneView> createState() => _ReadingSceneViewState();
}

class _ReadingSceneViewState extends ConsumerState<ReadingSceneView> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker((d) => _t.value = d.inMicroseconds / 1e6);
  final _t = ValueNotifier<double>(3);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animate = !widget.still && !Motion.reduced(context);
    if (animate && !_ticker.isActive) _ticker.start();
    if (!animate && _ticker.isActive) _ticker.stop();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: CustomPaint(painter: _ScenePainter(widget.scene, _t, ref.watch(roomWarmthProvider)), size: Size.infinite),
  );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.time, this.warmth) : super(repaint: time);
  final ReadingScene scene;
  final ValueNotifier<double> time;
  final double warmth;

  static final _rnd = List.generate(80, (i) {
    final r = math.Random(i * 7349);
    return (r.nextDouble(), r.nextDouble(), r.nextDouble(), r.nextDouble());
  });

  void _bg(Canvas c, Rect r, List<Color> cols) =>
      c.drawRect(r, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: cols).createShader(r));

  void _glow(Canvas c, Offset o, double rad, Color col) =>
      c.drawCircle(o, rad, Paint()..shader = RadialGradient(colors: [col, col.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: o, radius: rad)));

  @override
  void paint(Canvas c, Size s) {
    final t = time.value, r = Offset.zero & s, w = s.width, h = s.height;
    final p = Paint();
    switch (scene) {
      case ReadingScene.space:
        _bg(c, r, const [Color(0xFF020617), Color(0xFF1E1B4B)]);
        for (final e in _rnd) {
          p.color = Colors.white.withValues(alpha: 0.3 + 0.6 * (0.5 + 0.5 * math.sin(t * 2 + e.$3 * 9)));
          c.drawCircle(Offset(e.$1 * w, e.$2 * h), 0.6 + e.$4 * 1.4, p);
        }
        final pl = Offset(w * 0.82, h * 0.22 + math.sin(t * 0.2) * 6);
        _glow(c, pl, h * 0.16, const Color(0x557C3AED));
        c.drawCircle(pl, h * 0.07, Paint()..shader = const RadialGradient(center: Alignment(-0.4, -0.4), colors: [Color(0xFFA78BFA), Color(0xFF312E81)]).createShader(Rect.fromCircle(center: pl, radius: h * 0.07)));
        c.drawArc(Rect.fromCenter(center: Offset(w / 2, h * 1.35), width: w * 1.6, height: h * 1.2), math.pi, math.pi, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0x5538BDF8));
      case ReadingScene.rainyCafe:
        _bg(c, r, const [Color(0xFF1F2937), Color(0xFF3B2A1E)]);
        _glow(c, Offset(w * 0.15, h * 0.85), h * 0.5, const Color(0x55F59E0B));
        p
          ..color = const Color(0x66BFDBFE)
          ..strokeWidth = 1.2;
        for (final e in _rnd) {
          final y = ((e.$2 + t * (0.5 + e.$3)) % 1.1) * h;
          c.drawLine(Offset(e.$1 * w, y), Offset(e.$1 * w - 2, y + 14 + e.$4 * 10), p);
        }
        final frame = Paint()..color = const Color(0xFF2B1D12)..strokeWidth = 10;
        c.drawLine(Offset(w / 2, 0), Offset(w / 2, h), frame);
        c.drawLine(Offset(0, h * 0.45), Offset(w, h * 0.45), frame);
      case ReadingScene.forest:
        _bg(c, r, const [Color(0xFF14532D), Color(0xFF052E16)]);
        for (var i = 0; i < 6; i++) {
          _glow(c, Offset(w * (0.1 + i * 0.17), h * 0.05), h * 0.28, const Color(0x2286EFAC));
        }
        for (final e in _rnd.take(40)) {
          final y = ((e.$2 + t * 0.06 * (0.5 + e.$3)) % 1.1) * h;
          final x = e.$1 * w + math.sin(t + e.$4 * 6) * 20;
          c.save();
          c.translate(x, y);
          c.rotate(t + e.$3 * 6);
          c.drawOval(const Rect.fromLTWH(-5, -2.5, 10, 5), Paint()..color = Color.lerp(const Color(0xFF65A30D), const Color(0xFFCA8A04), e.$4)!);
          c.restore();
        }
      case ReadingScene.beach:
        _bg(c, r, const [Color(0xFF38BDF8), Color(0xFFBAE6FD), Color(0xFFFDE68A)]);
        _glow(c, Offset(w * 0.75, h * 0.18), h * 0.2, const Color(0xAAFFF7CC));
        for (var b = 0; b < 4; b++) {
          final path = Path()..moveTo(0, h);
          for (var x = 0.0; x <= w; x += 12) {
            path.lineTo(x, h * (0.62 + b * 0.08) + math.sin(x / w * 8 + t * (0.8 + b * 0.2) + b) * 8);
          }
          path
            ..lineTo(w, h)
            ..close();
          c.drawPath(path, Paint()..color = Color.lerp(const Color(0xFF0EA5E9), const Color(0xFF0369A1), b / 3)!.withValues(alpha: 0.75));
        }
      case ReadingScene.royal:
        _bg(c, r, const [Color(0xFF450A0A), Color(0xFF1C0A05)]);
        for (var i = 0; i < 4; i++) {
          final x = w * (0.12 + i * 0.25);
          final win = Rect.fromLTWH(x - 28, h * 0.08, 56, h * 0.42);
          c.drawRRect(RRect.fromRectAndCorners(win, topLeft: const Radius.circular(28), topRight: const Radius.circular(28)), Paint()..color = const Color(0x55FDE68A));
          final a = 0.12 + 0.08 * math.sin(t * 0.3 + i);
          c.drawPath(Path()..moveTo(win.left, win.bottom)..lineTo(win.right, win.bottom)..lineTo(win.right + 90, h)..lineTo(win.left + 40, h)..close(), Paint()..color = Color.fromRGBO(253, 230, 138, a));
        }
      case ReadingScene.mountainCabin:
        _bg(c, r, const [Color(0xFF0F172A), Color(0xFF1E293B)]);
        final m = Path()..moveTo(0, h * 0.55);
        for (var x = 0.0; x <= w; x += 30) {
          m.lineTo(x, h * (0.4 + 0.12 * math.sin(x / w * 7).abs()));
        }
        m
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close();
        c.drawPath(m, Paint()..color = const Color(0xFF334155));
        for (final e in _rnd) {
          final y = ((e.$2 + t * 0.05 * (0.5 + e.$3)) % 1.05) * h;
          c.drawCircle(Offset(e.$1 * w + math.sin(t + e.$4 * 9) * 8, y), 1 + e.$4 * 2, Paint()..color = Colors.white.withValues(alpha: 0.8));
        }
        _glow(c, Offset(w * 0.5, h * 1.02), h * (0.35 + 0.03 * math.sin(t * 7)), const Color(0x99F97316));
      case ReadingScene.japaneseGarden:
        _bg(c, r, const [Color(0xFFFCE7F3), Color(0xFFD1FAE5)]);
        final fall = Rect.fromLTWH(w * 0.82, h * 0.2, w * 0.06, h * 0.8);
        c.drawRect(fall, Paint()..color = const Color(0x8893C5FD));
        for (var i = 0; i < 8; i++) {
          final y = fall.top + ((t * 0.4 + i / 8) % 1) * fall.height;
          c.drawLine(Offset(fall.left + 4, y), Offset(fall.right - 4, y + 10), Paint()..color = Colors.white70..strokeWidth = 1.5);
        }
        for (final e in _rnd.take(45)) {
          final y = ((e.$2 + t * 0.05 * (0.5 + e.$3)) % 1.1) * h;
          c.drawCircle(Offset(e.$1 * w + math.sin(t * 0.8 + e.$4 * 6) * 26, y), 3 + e.$4 * 2, Paint()..color = const Color(0xFFF9A8D4));
        }
      case ReadingScene.cyberpunk:
        _bg(c, r, const [Color(0xFF0B0221), Color(0xFF1E1B4B)]);
        for (var i = 0; i < 10; i++) {
          final x = w * i / 10;
          final bh = h * (0.3 + 0.4 * ((i * 37) % 10) / 10);
          c.drawRect(Rect.fromLTWH(x + 4, h - bh, w / 10 - 8, bh), Paint()..color = const Color(0xFF111827));
          for (var k = 0; k < 6; k++) {
            final on = math.sin(t * 2 + i * 3 + k) > 0.2;
            if (on) c.drawRect(Rect.fromLTWH(x + 10, h - bh + 12 + k * 18, 6, 8), Paint()..color = k.isEven ? const Color(0xFFF472B6) : const Color(0xFF22D3EE));
          }
        }
        final yy = h * 0.9 + math.sin(t) * 4;
        c.drawLine(Offset(0, yy), Offset(w, yy), Paint()..color = const Color(0xAA22D3EE)..strokeWidth = 2);
        final car = ((t * 0.15) % 1.2 - 0.1) * w;
        _glow(c, Offset(car, yy - 6), 18, const Color(0xCCF472B6));
      case ReadingScene.ancient:
        _bg(c, r, const [Color(0xFF292524), Color(0xFF1C1917)]);
        for (var i = 0; i < 3; i++) {
          final x = w * (0.2 + i * 0.3);
          c.drawArc(Rect.fromCenter(center: Offset(x, h * 0.35), width: w * 0.22, height: h * 0.5), math.pi, math.pi, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 14..color = const Color(0xFF57534E));
        }
        for (var i = 0; i < 5; i++) {
          final o = Offset(w * (0.1 + i * 0.2), h * 0.75);
          _glow(c, o, 60 + 8 * math.sin(t * 9 + i * 2), const Color(0x88F59E0B));
          c.drawOval(Rect.fromCenter(center: o.translate(0, -6 + math.sin(t * 11 + i)), width: 6, height: 12), Paint()..color = const Color(0xFFFDE68A));
        }
      case ReadingScene.personalRoom:
        final lamp = Color.lerp(const Color(0xFFE0F2FE), const Color(0xFFFFD08A), warmth)!;
        _bg(c, r, [Color.lerp(const Color(0xFF1E293B), const Color(0xFF292018), warmth)!, const Color(0xFF0F172A)]);
        _glow(c, Offset(w * 0.15, h * 0.2), h * 0.6, lamp.withValues(alpha: 0.45));
        c.drawRect(Rect.fromLTWH(0, h * 0.82, w, h * 0.18), Paint()..color = const Color(0xFF3F2A1D));
        for (var i = 0; i < 9; i++) {
          c.drawRect(Rect.fromLTWH(w * 0.7 + i * 12, h * 0.62, 9, h * 0.2), Paint()..color = [const Color(0xFF7C3AED), const Color(0xFF0EA5E9), const Color(0xFFF59E0B)][i % 3]);
        }
    }
  }

  @override
  bool shouldRepaint(_ScenePainter o) => o.scene != scene || o.warmth != warmth;
}

/// Picker with live previews (only the focused/selected preview animates), captions, keyboard
/// navigation and optional mood suggestions. Free for everyone – no points, camera or purchase.
/// Returns null when dismissed, or a record whose `scene` is null for the plain reader.
Future<({ReadingScene? scene})?> pickReadingScene(BuildContext context, {ReadingScene? current, bool allowNone = true}) => showModalBottomSheet<({ReadingScene? scene})>(
  context: context,
  isScrollControlled: true,
  builder: (ctx) => _ScenePicker(current: current, allowNone: allowNone),
);

class _ScenePicker extends ConsumerStatefulWidget {
  const _ScenePicker({this.current, required this.allowNone});
  final ReadingScene? current;
  final bool allowNone;
  @override
  ConsumerState<_ScenePicker> createState() => _ScenePickerState();
}

class _ScenePickerState extends ConsumerState<_ScenePicker> {
  late ReadingScene? _focus = widget.current;
  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final lowPower = Motion.reduced(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      builder: (context, sc) => ListView(controller: sc, padding: const EdgeInsets.all(16), children: [
        Text('Choose a reading setting', style: t.titleLarge),
        Text('The setting changes only the scene around your book – your page stays exactly where it is.', style: t.bodySmall),
        if (ref.watch(cameraMoodAvailableProvider))
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: OutlinedButton.icon(
              onPressed: () async {
                final s = await suggestSceneFromCamera(context);
                if (s != null && context.mounted) Navigator.pop(context, (scene: s));
              },
              icon: const Icon(Icons.face_retouching_natural_rounded),
              label: const Text('Suggest from my expression (camera, on-device)'),
            ),
          ),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, box) {
          final cols = (box.maxWidth / 220).floor().clamp(1, 4);
          final wdt = (box.maxWidth - (cols - 1) * 12) / cols;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final s in enabledScenes(ref))
              SizedBox(
                width: wdt,
                child: Semantics(
                  button: true,
                  selected: widget.current == s,
                  label: '${s.label}. ${s.caption}',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onFocusChange: (f) => f ? setState(() => _focus = s) : null,
                    onHover: (h) => h ? setState(() => _focus = s) : null,
                    onTap: () => Navigator.pop(context, (scene: s)),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: widget.current == s ? Theme.of(context).colorScheme.primary : Colors.black12, width: widget.current == s ? 3 : 1),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        SizedBox(height: 110, child: ReadingSceneView(scene: s, still: lowPower || _focus != s)),
                        Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s.label, style: t.titleSmall),
                            Text(s.caption, style: t.bodySmall),
                            Text('Often chosen when feeling ${s.mood.toLowerCase()}', style: t.labelSmall?.copyWith(color: Theme.of(context).colorScheme.primary)),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
          ]);
        }),
        if (widget.allowNone) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(onPressed: () => Navigator.pop(context, (scene: null)), icon: const Icon(Icons.crop_square_rounded), label: const Text('Plain reader (no scene)')),
        ],
      ]),
    );
  }
}
