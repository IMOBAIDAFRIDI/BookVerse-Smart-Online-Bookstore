import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:go_router/go_router.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/auth_prompt.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/common.dart';
import '../../cart/data/cart_repository.dart';
import '../../catalog/domain/book.dart';

import '../../../core/animations/space_fx.dart';
import 'space_home.dart';

/// "Robot World": the whole store as one 3D universe you play through.
///
/// Every part of the website – menu, footer pages, sections and books – is a
/// glowing portal standing on a star-lit floor. A little robot walks between
/// them: arrow keys / WASD move it, Enter or Space opens the portal it stands
/// at, a tap on any portal makes it walk there and open it, and on phones a
/// joystick + action button appear.
///
/// Built for speed on phones and laptops: one CustomPainter, no blurs or
/// image decoding, cached text, at most ~60 portals, and painting stops while
/// the tab is in the background.
class RobotWorld extends ConsumerStatefulWidget {
  const RobotWorld({super.key, required this.zones, required this.height, this.title = 'BookVerse World', this.avatar = 'robot'});
  final List<SpaceGroup> zones;
  /// 'robot' (advanced walking mech, default) or 'human'.
  final String avatar;
  final double height;
  final String title;

  @override
  ConsumerState<RobotWorld> createState() => _RobotWorldState();
}

class _Station {
  _Station(this.item, this.x, this.z, this.zone, this.color);
  final SpaceItem item;
  final double x, z;
  final String zone;
  final Color color;
  TextPainter? label, sub, icon;
  Rect hit = Rect.zero;
}

class _RobotWorldState extends ConsumerState<RobotWorld> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick);
  final _focus = FocusNode(debugLabel: 'robot-world');
  final _keys = <LogicalKeyboardKey>{};
  final List<_Station> _stations = [];
  final List<(String, double, double, Color)> _zoneSigns = [];
  final List<(double, double, double)> _trees = [];
  /// (x, z, life 0→1) dust puffs
  final List<(double, double, double)> _dust = [];
  double _dustT = 0, _idle = 0;
  bool _sprint = false;
  final _repaint = ValueNotifier<int>(0);

  double _x = 0, _z = 3, _vx = 0, _vz = 0, _face = 1, _walk = 0, _time = 0;
  double _camX = 0, _camZ = 3;
  Offset _stick = Offset.zero;
  _Station? _target, _near;
  Duration _last = Duration.zero;
  bool _opening = false;
  final _speech = SpeechToText();
  bool _listening = false;
  String? _heard;
  String? _say;
  // speech output
  final _tts = FlutterTts();
  bool _talk = true;
  bool _urdu = false;
  _Station? _spokenNear;
  // wormhole travel: 0 = idle, 0→1 while travelling
  double _warp = 0;
  _Station? _warpTo;
  bool _adding = false;
  /// planets floating above every district: (label, x, z, colour, ringed)
  final List<(String, double, double, Color, bool)> _planets = [];

  @override
  void initState() {
    super.initState();
    _layout();
    _ticker.start();
  }

  @override
  void didUpdateWidget(RobotWorld old) {
    super.didUpdateWidget(old);
    if (old.zones != widget.zones) _layout();
  }

  /// Districts sit on a ring around the spawn plaza; each district's portals
  /// stand in rows facing the camera.
  void _layout() {
    _stations.clear();
    _zoneSigns.clear();
    _trees.clear();
    _planets.clear();
    final zones = widget.zones.where((z) => z.items.isNotEmpty).toList();
    final n = zones.length;
    for (var i = 0; i < n; i++) {
      final z = zones[i];
      final a = -math.pi / 2 + (i - (n - 1) / 2) * (math.pi * 1.5 / math.max(1, n - 1)) * (n > 1 ? 1 : 0);
      final r = 15.0 + (i.isOdd ? 4 : 0);
      final cx = math.cos(a) * r, cz = math.sin(a) * r;
      final items = z.items.take(16).toList();
      final cols = math.min(4, items.length);
      final color = spaceVariant.value.colors[i % 3];
      _zoneSigns.add((z.label, cx, cz + 2.6, color));
      _planets.add((z.label, cx, cz - 12, items.first.color, i.isEven));
      for (var k = 0; k < items.length; k++) {
        final col = k % cols, row = k ~/ cols;
        _stations.add(_Station(items[k], cx + (col - (cols - 1) / 2) * 3.4, cz - row * 3.6, z.label, items[k].color));
      }
    }
    final rnd = math.Random(7);
    var guard = 0;
    while (_trees.length < 70 && guard++ < 2000) {
      final x = -40 + rnd.nextDouble() * 80, z = -42 + rnd.nextDouble() * 52;
      if (x.abs() < 5 && z.abs() < 6) continue;
      if (_stations.any((st) => (st.x - x).abs() < 2.6 && (st.z - z).abs() < 3.4)) continue;
      final onRoad = _zoneSigns.any((zs) {
        final dx = zs.$2, dz = zs.$3 - 2.6, len2 = dx * dx + dz * dz;
        final f = ((x * dx + z * dz) / len2).clamp(0.0, 1.0);
        final px = dx * f - x, pz = dz * f - z;
        return px * px + pz * pz < 6;
      });
      if (onRoad) continue;
      _trees.add((x, z, rnd.nextDouble()));
    }
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    _time += dt;
    if (_warp > 0) {
      final before = _warp;
      _warp += dt / 1.4;
      if (before < 0.5 && _warp >= 0.5 && _warpTo != null) {
        // jump through the wormhole
        _x = _warpTo!.x;
        _z = _warpTo!.z + 3.2;
        _camX = _x;
        _camZ = _z;
        _vx = _vz = 0;
      }
      if (_warp >= 1) {
        _warp = 0;
        _target = _warpTo;
        _warpTo = null;
      }
      _repaint.value++;
      return;
    }
    // input → desired direction
    var dx = 0.0, dz = 0.0;
    bool k(LogicalKeyboardKey a, [LogicalKeyboardKey? b]) => _keys.contains(a) || (b != null && _keys.contains(b));
    if (k(LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.keyA)) dx -= 1;
    if (k(LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.keyD)) dx += 1;
    if (k(LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.keyW)) dz -= 1;
    if (k(LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.keyS)) dz += 1;
    dx += _stick.dx;
    dz += _stick.dy;
    if (dx != 0 || dz != 0) {
      _target = null;
      if (!_listening) _say = null;
    }
    if (_target != null) {
      final tx = _target!.x - _x, tz = _target!.z + 1.4 - _z;
      final d = math.sqrt(tx * tx + tz * tz);
      if (d < 0.35) {
        final t = _target!;
        _target = null;
        _say = null;
        // books: stop at the portal so the 3D preview (with Add to cart) shows; others open
        if (t.item.book == null) _open(t);
      } else {
        dx = tx / d;
        dz = tz / d;
      }
    }
    final len = math.sqrt(dx * dx + dz * dz);
    if (len > 1) {
      dx /= len;
      dz /= len;
    }
    final speed = _sprint ? 15.0 : 9.0;
    _vx += (dx * speed - _vx) * math.min(1, dt * 8);
    _vz += (dz * speed - _vz) * math.min(1, dt * 8);
    _x = (_x + _vx * dt).clamp(-34.0, 34.0);
    _z = (_z + _vz * dt).clamp(-34.0, 12.0);
    final moving = _vx.abs() + _vz.abs() > 0.4;
    if (_vx.abs() > 0.3) _face = _vx.sign;
    _walk += moving ? dt * (_sprint ? 16 : 11) : 0;
    _idle = moving ? 0 : _idle + dt;
    _dustT += dt;
    if (moving && _dustT > (_sprint ? 0.04 : 0.08)) {
      _dustT = 0;
      _dust.add((_x + (math.Random().nextDouble() - 0.5) * 0.5, _z + 0.2, 0));
    }
    for (var i = _dust.length - 1; i >= 0; i--) {
      final d = _dust[i];
      final life = d.$3 + dt * 1.6;
      if (life >= 1) {
        _dust.removeAt(i);
      } else {
        _dust[i] = (d.$1, d.$2, life);
      }
    }
    _camX += (_x - _camX) * math.min(1, dt * 4);
    _camZ += (_z - _camZ) * math.min(1, dt * 4);
    // nearest portal
    _Station? near;
    var best = 2.3;
    for (final s in _stations) {
      final d = math.sqrt((s.x - _x) * (s.x - _x) + (s.z + 1.4 - _z) * (s.z + 1.4 - _z));
      if (d < best) {
        best = d;
        near = s;
      }
    }
    if (near != _near) {
      setState(() => _near = near);
      if (near != null && near != _spokenNear) {
        _spokenNear = near;
        final b = near.item.book;
        _speak(b != null
            ? (_urdu ? '${b.title}. کارٹ میں ڈالنے کے لیے بٹن دبائیں' : '${b.title}, by ${b.authorLine}. Add it to your cart or press Enter to open it.')
            : (_urdu ? '${near.item.name}۔ کھولنے کے لیے انٹر دبائیں' : '${near.item.name}. ${near.item.sub}. Press Enter to open.'));
      }
    }
    _repaint.value++;
  }

  Future<void> _open(_Station s) async {
    if (_opening || !mounted) return;
    _opening = true;
    HapticFeedback.lightImpact();
    s.item.open(context);
    await Future<void>.delayed(const Duration(milliseconds: 600));
    _opening = false;
  }



  // ------------------------------------------------------------ travel & speech
  /// Walks to a portal – or, when it is far away, travels there through a wormhole.
  void _goTo(_Station s, {bool announce = false}) {
    final d = math.sqrt((s.x - _x) * (s.x - _x) + (s.z - _z) * (s.z - _z));
    setState(() {
      if (d > 14) {
        _warp = 0.0001;
        _warpTo = s;
        _target = null;
        _say = _urdu ? 'ورم ہول سے ${s.item.name} جا رہا ہوں!' : 'Wormhole to ${s.item.name}!';
      } else {
        _target = s;
        if (announce) _say = _urdu ? '${s.item.name} جا رہا ہوں!' : 'On my way to ${s.item.name}!';
      }
    });
    if (_say != null) _speak(_say!);
  }

  Future<void> _speak(String text) async {
    if (!_talk) return;
    try {
      await _tts.stop();
      await _tts.setLanguage(_urdu ? 'ur-PK' : 'en-US');
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.15);
      await _tts.speak(text);
    } catch (_) {}
  }

  Future<void> _addToCart(Book b) async {
    if (_adding) return;
    if (!await requireSignIn(context, ref, reason: 'add books to your cart')) return;
    setState(() => _adding = true);
    final format = b.inStock ? BookFormat.hard : BookFormat.pdf;
    try {
      await ref.read(cartProvider.notifier).add(b.id, format);
      if (!mounted) return;
      setState(() => _say = _urdu ? 'کارٹ میں ڈال دی!' : 'Added to your cart!');
      _speak(_say!);
      HapticFeedback.mediumImpact();
      showAppSnack(context, '${format.label} added to cart', actionLabel: 'View', onAction: () => context.push('/cart'));
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  // ------------------------------------------------------------ voice control
  /// Words people use for each destination (English + Roman Urdu).
  static const _synonyms = {
    'search': ['search', 'dhundo', 'dhoondo', 'talash', 'khoj', 'find', 'تلاش', 'سرچ', 'ڈھونڈو'],
    'cart': ['cart', 'kart', 'basket', 'tokri', 'trolley', 'checkout', 'کارٹ', 'ٹوکری'],
    'library': ['library', 'pdf', 'kitab khana', 'my books', 'لائبریری', 'کتاب خانہ'],
    'wishlist': ['wishlist', 'wish list', 'pasand', 'favourite', 'favorite', 'saved', 'پسند', 'وش لسٹ'],
    'profile': ['profile', 'account', 'khata', 'settings', 'پروفائل', 'اکاؤنٹ'],
    'orders': ['order', 'orders', 'track', 'آرڈر'],
    'notifications': ['notification', 'notifications', 'alert', 'alerts', 'updates', 'اطلاع', 'اطلاعات'],
    'refunds': ['refund', 'refunds', 'paise wapas', 'return', 'ریفنڈ', 'رقم واپسی'],
    'support': ['support', 'help', 'madad', 'complaint', 'shikayat', 'مدد', 'شکایت'],
    'faq': ['faq', 'question', 'sawal', 'سوال', 'سوالات'],
    'about': ['about', 'hamare bare', 'who we are', 'ہمارے بارے'],
    'contact': ['contact', 'rabta', 'email', 'رابطہ'],
    'privacy': ['privacy'],
    'terms': ['terms', 'conditions', 'rules'],
    'assistant': ['assistant', 'ai', 'chatbot', 'bot'],
  };
  static const _filler = ['پر', 'پہ', 'کو', 'جاؤ', 'جاو', 'چلو', 'کھولو', 'دکھاؤ', 'لے چلو', 'میں', 'go to', 'take me to', 'open', 'show', 'please', 'le chalo', 'le jao', 'chalo', 'jao', 'kholo', 'khol do', 'dikhao', 'mujhe', 'pe', 'par', 'per', 'ko', 'mein', 'me', 'the', 'page', 'section', 'wala', 'wali', 'robot', 'karo', 'kar do'];

  Future<void> _voice() async {
    if (_listening) {
      await _speech.stop();
      setState(() => _listening = false);
      return;
    }
    final ok = await _speech.initialize(onError: (_) {
      if (mounted) setState(() => _listening = false);
    });
    if (!ok) {
      if (mounted) setState(() => _say = 'Voice is not available on this device');
      return;
    }
    setState(() {
      _listening = true;
      _heard = null;
      _say = _urdu ? 'سن رہا ہوں… کہیں "سرچ پر جاؤ"' : 'Listening… say e.g. "go to search"';
    });
    await _speech.listen(
      listenOptions: SpeechListenOptions(partialResults: true, localeId: _urdu ? 'ur_PK' : 'en_US'),
      onResult: (r) {
        if (!mounted) return;
        setState(() => _heard = r.recognizedWords);
        if (r.finalResult) {
          setState(() => _listening = false);
          _command(r.recognizedWords);
        }
      },
    );
  }

  /// Finds the portal the spoken words mean and walks there.
  void _command(String words) {
    var q = ' ${words.toLowerCase().replaceAll(RegExp(r'[^\p{L}\p{N} ]', unicode: true), ' ')} ';
    if (RegExp(r' (run|daur|daurao|dauro|دوڑو|تیز) ').hasMatch(q)) {
      setState(() {
        _sprint = true;
        _say = _urdu ? 'تیز دوڑ رہا ہوں!' : 'Running!';
      });
      _speak(_say!);
      return;
    }
    if (RegExp(r' (walk|slow|ahista|آہستہ) ').hasMatch(q)) {
      setState(() => _sprint = false);
      return;
    }
    if (RegExp(r' (back|wapas|home|واپس|گھر) ').hasMatch(q)) {
      setState(() {
        _target = null;
        _warp = 0.0001;
        _warpTo = null;
        _say = _urdu ? 'واپس مرکز پر' : 'Back to the centre';
      });
      _speak(_say!);
      Future<void>.delayed(const Duration(milliseconds: 700), () {
        if (!mounted) return;
        _x = 0;
        _z = 3;
      });
      return;
    }
    if (RegExp(r' (hello|hi|salam|salaam|سلام|ہیلو) ').hasMatch(q)) {
      setState(() => _say = _urdu ? 'السلام علیکم! مجھے بتائیں کہاں جانا ہے' : 'Hello! Tell me where to go.');
      _speak(_say!);
      return;
    }
    if (q.contains(' stop ') || q.contains(' ruk ') || q.contains(' رکو ')) {
      setState(() {
        _target = null;
        _say = 'Stopped';
      });
      return;
    }
    for (final f in _filler) {
      q = q.replaceAll(' $f ', ' ');
    }
    q = q.trim();
    if (q.isEmpty) return;
    // canonical keyword from synonyms
    String? canon;
    for (final e in _synonyms.entries) {
      if (e.value.any((w) => ' $q '.contains(' $w '))) {
        canon = e.key;
        break;
      }
    }
    _Station? best;
    var bestScore = 0.0;
    final qWords = q.split(' ').where((w) => w.length > 1).toSet();
    for (final st in _stations) {
      final name = st.item.name.toLowerCase();
      var score = 0.0;
      if (canon != null && name.contains(canon.substring(0, math.min(5, canon.length)))) score += 12;
      if (name == q) score += 10;
      if (name.contains(q)) score += 6;
      if (q.contains(name)) score += 6;
      final nWords = name.replaceAll(RegExp(r'[^a-z0-9 ]'), ' ').split(' ').where((w) => w.length > 2).toSet();
      score += qWords.intersection(nWords).length * 2;
      if (score > bestScore) {
        bestScore = score;
        best = st;
      }
    }
    setState(() {
      if (best == null || bestScore < 2) _say = _urdu ? 'معاف کیجیے، "$words" نہیں ملا' : 'Sorry, I didn\'t find "$words"';
    });
    if (best != null && bestScore >= 2) {
      _goTo(best, announce: true);
    } else {
      _speak(_say!);
    }
  }

  KeyEventResult _onKey(FocusNode _, KeyEvent e) {
    final key = e.logicalKey;
    final moves = {
      LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.keyA, LogicalKeyboardKey.keyD, LogicalKeyboardKey.keyW, LogicalKeyboardKey.keyS,
    };
    if (moves.contains(key)) {
      if (e is KeyDownEvent || e is KeyRepeatEvent) {
        _keys.add(key);
      } else if (e is KeyUpEvent) {
        _keys.remove(key);
      }
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent && key == LogicalKeyboardKey.keyV) {
      _voice();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.shiftLeft || key == LogicalKeyboardKey.shiftRight) {
      _sprint = e is! KeyUpEvent;
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent && (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.space || key == LogicalKeyboardKey.numpadEnter)) {
      if (_near != null) _open(_near!);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _speech.stop();
    _tts.stop();
    _focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final touch = MediaQuery.sizeOf(context).width < 900;
    final colors = spaceVariant.value.colors;
    return TickerMode(
      enabled: true,
      child: Focus(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: _onKey,
        child: SizedBox(
          height: widget.height,
          child: Stack(children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) {
                  _focus.requestFocus();
                  for (final s in _stations.reversed) {
                    if (s.hit.contains(d.localPosition)) {
                      _goTo(s);
                      return;
                    }
                  }
                },
                child: RepaintBoundary(
                  child: CustomPaint(painter: _WorldPainter(this, colors, _repaint), size: Size.infinite),
                ),
              ),
            ),
            // HUD
            Positioned(
              left: 16,
              top: 12,
              right: touch ? 60 : null,
              child: IgnorePointer(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(widget.title, style: TextStyle(color: Colors.white, fontSize: touch ? 16 : 22, fontWeight: FontWeight.w900, shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 8)])),
                  Text(touch ? 'Joystick to move · tap a portal · 🎤 say "go to search"' : 'Arrow keys / WASD to walk · Shift to run · Enter to open · V or 🎤 to talk · or click any portal',
                      style: const TextStyle(color: Colors.white, fontSize: 12, shadows: [Shadow(color: Color(0xAA000000), blurRadius: 6)])),
                ]),
              ),
            ),
            if (_near?.item.book != null)
              Positioned(
                left: touch ? 12 : null,
                right: touch ? 12 : 150,
                top: touch ? 70 : 70,
                child: Center(child: _BookPreview(book: _near!.item.book!, adding: _adding, onAdd: () => _addToCart(_near!.item.book!), onOpen: () => _open(_near!), color: colors[0], t: _time)),
              ),
            if (_near != null && _near!.item.book == null)
              Positioned(
                left: 0,
                right: 0,
                bottom: touch ? 150 : 28,
                child: Center(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: colors[0], foregroundColor: Colors.black, padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14)),
                    onPressed: () => _open(_near!),
                    icon: Icon(_near!.item.icon ?? Icons.login_rounded),
                    label: Text('${touch ? 'Open' : 'Enter ⏎'} · ${_near!.item.name}', overflow: TextOverflow.ellipsis),
                  ),
                ),
              ),
            Positioned(
              right: 146,
              bottom: touch ? 180 : 48,
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (_heard != null && _heard!.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.55), borderRadius: BorderRadius.circular(14)),
                    child: Text('“$_heard”', style: const TextStyle(color: Colors.white, fontStyle: FontStyle.italic)),
                  ),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  _HudChip(label: _urdu ? 'اردو' : 'EN', tooltip: 'Voice language', onTap: () => setState(() => _urdu = !_urdu)),
                  const SizedBox(width: 6),
                  _HudChip(icon: _talk ? Icons.volume_up_rounded : Icons.volume_off_rounded, tooltip: _talk ? 'Robot voice on' : 'Robot voice off', onTap: () {
                    setState(() => _talk = !_talk);
                    if (!_talk) _tts.stop();
                  }),
                ]),
                const SizedBox(height: 8),
                FloatingActionButton(
                  heroTag: 'world-voice',
                  tooltip: 'Voice command (V)',
                  backgroundColor: _listening ? const Color(0xFFEF4444) : colors[0],
                  foregroundColor: Colors.black,
                  onPressed: _voice,
                  child: Icon(_listening ? Icons.graphic_eq_rounded : Icons.mic_rounded),
                ),
              ]),
            ),
            Positioned(right: 14, bottom: touch ? 150 : 18, child: IgnorePointer(child: _MiniMap(state: this, repaint: _repaint, color: colors[0]))),
            if (touch)
              Positioned(
                left: 24,
                bottom: 40,
                child: _Joystick(onChange: (o) => _stick = o, color: colors[0]),
              ),
          ]),
        ),
      ),
    );
  }
}

/// Fixed-angle chase camera (north is always "up"), perspective projection.
class _Cam {
  _Cam(this.cx, this.cz, this.size);
  final double cx, cz;
  final Size size;
  static const h = 7.5, back = 11.0, pitch = 0.5;
  static final _sp = math.sin(pitch), _cp = math.cos(pitch);

  /// Returns (screen offset, depth) or null when behind the camera.
  (Offset, double)? p(double x, double y, double z) {
    final dx = x - cx, dy = y - h, dz = z - (cz + back);
    final depth = -dy * _sp - dz * _cp;
    if (depth < 0.6) return null;
    final up = dy * _cp - dz * _sp;
    final f = size.height * 1.05;
    return (Offset(size.width / 2 + dx / depth * f, size.height * 0.42 - up / depth * f), depth);
  }

  double scale(double depth) => size.height * 1.05 / depth;
}

class _WorldPainter extends CustomPainter {
  _WorldPainter(this.w, this.colors, Listenable repaint) : super(repaint: repaint);
  final _RobotWorldState w;
  final List<Color> colors;



  @override
  void paint(Canvas canvas, Size size) {
    final cam = _Cam(w._camX, w._camZ, size);
    final t = w._time;
    // ---- Universe: deep space, nebula clouds, a turning spiral galaxy,
    // parallax star layers, a ringed planet, shooting stars, and a glass
    // star-bridge floor the walker moves on.
    final horizon = cam.p(w._camX, 0, w._camZ - 400)?.$1.dy ?? size.height * 0.3;
    final all = Offset.zero & size;
    canvas.drawRect(all, Paint()..color = const Color(0xFF02030A));
    // nebula blobs (radial gradients – cheap, no blur)
    for (final n in _nebulae) {
      final c = Offset(((n.$1 - w._camX * 0.002) % 1.2 - 0.1) * size.width, n.$2 * size.height);
      final r = size.height * n.$3 * (1 + 0.04 * math.sin(t * 0.3 + n.$1 * 9));
      canvas.drawCircle(c, r, Paint()..shader = RadialGradient(colors: [n.$4.withValues(alpha: 0.42), n.$4.withValues(alpha: 0.12), n.$4.withValues(alpha: 0)], stops: const [0, 0.5, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
    }
    // spiral galaxy
    final gc = Offset(size.width * 0.28 - w._camX * 0.8, horizon * 0.42);
    final gr = size.height * 0.22;
    final dot = Paint();
    for (final st in _galaxy) {
      final ang = st.$1 + t * 0.05;
      final rr = st.$2 * gr;
      final pp = gc + Offset(math.cos(ang) * rr, math.sin(ang) * rr * 0.38);
      dot.color = Color.lerp(const Color(0xFFFFE9C4), colors[1], st.$2)!.withValues(alpha: 0.9 - st.$2 * 0.6);
      canvas.drawCircle(pp, 0.6 + (1 - st.$2) * 1.3, dot);
    }
    canvas.drawCircle(gc, gr * 0.09, Paint()..shader = RadialGradient(colors: [const Color(0xFFFFF7E0), const Color(0x00FFF7E0)]).createShader(Rect.fromCircle(center: gc, radius: gr * 0.2)));
    // stars – three parallax layers, twinkling
    final star = Paint();
    for (final s0 in _stars) {
      final par = s0.$5;
      final x = ((s0.$1 - w._camX * 0.004 * par) % 1) * size.width;
      final y = ((s0.$2 + w._camZ * 0.002 * par) % 1) * size.height;
      star.color = Colors.white.withValues(alpha: (0.35 + 0.5 * (0.5 + 0.5 * math.sin(t * 2 + s0.$4))) * (0.4 + par * 0.3));
      canvas.drawCircle(Offset(x, y), s0.$3 * par * 0.8, star);
    }
    // ringed planet + moon
    final pl = Offset(size.width * 0.8 - w._camX * 1.4, horizon * 0.55);
    final pr = size.height * 0.1;
    final ringR = Rect.fromCenter(center: pl, width: pr * 3.6, height: pr * 0.9);
    canvas.save();
    canvas.translate(pl.dx, pl.dy);
    canvas.rotate(-0.25);
    canvas.translate(-pl.dx, -pl.dy);
    canvas.drawArc(ringR, math.pi, math.pi, false, Paint()..style = PaintingStyle.stroke..strokeWidth = pr * 0.16..color = colors[2].withValues(alpha: 0.55));
    canvas.drawCircle(pl, pr, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.4), colors: [colors[0], Color.lerp(colors[0], Colors.black, 0.85)!]).createShader(Rect.fromCircle(center: pl, radius: pr)));
    canvas.drawArc(ringR, 0, math.pi, false, Paint()..style = PaintingStyle.stroke..strokeWidth = pr * 0.16..color = colors[2].withValues(alpha: 0.75));
    canvas.restore();
    final moon = pl + Offset(math.cos(t * 0.4) * pr * 2.4, math.sin(t * 0.4) * pr * 0.7);
    canvas.drawCircle(moon, pr * 0.18, Paint()..color = const Color(0xFFCBD5E1));
    // shooting star every few seconds
    final sp = (t % 5) / 0.9;
    if (sp < 1) {
      final sx = size.width * (0.15 + 0.6 * ((t ~/ 5) * 0.37 % 1)), sy = horizon * 0.2;
      final head = Offset(sx + sp * size.width * 0.25, sy + sp * horizon * 0.25);
      canvas.drawLine(head, head - Offset(size.width * 0.06, horizon * 0.06), Paint()..strokeWidth = 2..shader = LinearGradient(colors: [Colors.white, Colors.white.withValues(alpha: 0)]).createShader(Rect.fromPoints(head, head - Offset(size.width * 0.06, horizon * 0.06))));
    }
    // a planet for every section, floating above its district
    for (final pz in w._planets) {
      final p = cam.p(pz.$2, 5.5 + math.sin(t * 0.5 + pz.$2) * 0.4, pz.$3);
      if (p == null) continue;
      final r = (cam.scale(p.$2) * 2.2).clamp(8.0, 90.0);
      final rect = Rect.fromCircle(center: p.$1, radius: r);
      if (pz.$5) {
        canvas.drawOval(Rect.fromCenter(center: p.$1, width: r * 3.4, height: r * 0.8), Paint()..style = PaintingStyle.stroke..strokeWidth = r * 0.12..color = pz.$4.withValues(alpha: 0.45));
      }
      canvas.drawCircle(p.$1, r, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.45), colors: [Color.lerp(pz.$4, Colors.white, 0.35)!, pz.$4, Color.lerp(pz.$4, Colors.black, 0.85)!], stops: const [0, 0.45, 1]).createShader(rect));
      canvas.drawCircle(p.$1, r * 1.25, Paint()..shader = RadialGradient(colors: [pz.$4.withValues(alpha: 0.25), pz.$4.withValues(alpha: 0)]).createShader(Rect.fromCircle(center: p.$1, radius: r * 1.25)));
      if (r > 14) {
        final tp = TextPainter(text: TextSpan(text: pz.$1, style: TextStyle(color: Colors.white.withValues(alpha: 0.85), fontSize: (r * 0.32).clamp(9.0, 16.0), fontWeight: FontWeight.w800, shadows: const [Shadow(color: Colors.black, blurRadius: 4)])), textDirection: TextDirection.ltr)..layout(maxWidth: r * 3);
        tp.paint(canvas, Offset(p.$1.dx - tp.width / 2, p.$1.dy + r * 1.15));
      }
    }
    // glass floor: fading grid of light
    final grid = Paint()..strokeWidth = 1;
    final gx0 = (w._camX / 2).floor() * 2.0, gz0 = (w._camZ / 2).floor() * 2.0;
    for (var i = -18; i <= 18; i++) {
      final x = gx0 + i * 2;
      final a1 = cam.p(x, 0, gz0 - 46), b1 = cam.p(x, 0, gz0 + 10);
      if (a1 != null && b1 != null) {
        grid.shader = LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [colors[0].withValues(alpha: 0.35), colors[0].withValues(alpha: 0)]).createShader(Rect.fromPoints(a1.$1, b1.$1).inflate(1));
        canvas.drawLine(a1.$1, b1.$1, grid);
      }
    }
    grid.shader = null;
    for (var j = -23; j <= 5; j++) {
      final z = gz0 + j * 2;
      final a1 = cam.p(gx0 - 36, 0, z), b1 = cam.p(gx0 + 36, 0, z);
      if (a1 != null && b1 != null) {
        grid.color = colors[0].withValues(alpha: (0.3 * (1 - a1.$2 / 55)).clamp(0.0, 0.3));
        canvas.drawLine(a1.$1, b1.$1, grid);
      }
    }
    // light bridges from the central platform to every district (moving pulses)
    for (final z in w._zoneSigns) {
      final dx = z.$2, dz = z.$3 - 2.6;
      final len = math.sqrt(dx * dx + dz * dz);
      if (len < 1) continue;
      final nx = -dz / len * 0.9, nz = dx / len * 0.9;
      const steps = 12;
      final left = <Offset>[], right = <Offset>[];
      for (var i = 0; i <= steps; i++) {
        final f = i / steps;
        final l = cam.p(dx * f + nx, 0.01, dz * f + nz), r = cam.p(dx * f - nx, 0.01, dz * f - nz);
        if (l == null || r == null) continue;
        left.add(l.$1);
        right.add(r.$1);
      }
      if (left.length < 2) continue;
      final path = Path()..addPolygon([...left, ...right.reversed], true);
      canvas.drawPath(path, Paint()..color = z.$4.withValues(alpha: 0.16));
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = z.$4.withValues(alpha: 0.7));
      for (var q = 0; q < 3; q++) {
        final f = ((t * 0.35 + q / 3) % 1);
        final pp = cam.p(dx * f, 0.02, dz * f);
        if (pp != null) canvas.drawCircle(pp.$1, math.min(7.0, cam.scale(pp.$2) * 0.12), Paint()..color = Colors.white.withValues(alpha: 0.8));
      }
    }
    // central platform
    _ring(canvas, cam, 0, 0, 3.2, colors[2], t);
    _ring(canvas, cam, 0, 0, 2.2, colors[0], t + 1.5);
    // sparkle trail behind the walker
    for (final d in w._dust) {
      final p = cam.p(d.$1, 0.05 + d.$3 * 0.6, d.$2);
      if (p == null) continue;
      final k = cam.scale(p.$2);
      canvas.drawCircle(p.$1, k * 0.07 * (1 - d.$3), Paint()..color = colors[d.$1.round().abs() % 3].withValues(alpha: 0.9 * (1 - d.$3)));
    }

    // zone signs + stations + robot, far → near
    final drawables = <(double, void Function())>[];
    for (final z in w._zoneSigns) {
      final p = cam.p(z.$2, 0, z.$3);
      if (p == null) continue;
      drawables.add((p.$2, () => _sign(canvas, cam, z.$1, z.$2, z.$3, z.$4)));
    }
    for (final s in w._stations) {
      final p = cam.p(s.x, 0, s.z);
      if (p == null || p.$1.dx < -300 || p.$1.dx > size.width + 300) {
        s.hit = Rect.zero;
        continue;
      }
      drawables.add((p.$2, () => _station(canvas, cam, s, t)));
    }
    for (final tr in w._trees) {
      final p = cam.p(tr.$1, 0, tr.$2);
      if (p == null || p.$1.dx < -200 || p.$1.dx > size.width + 200) continue;
      drawables.add((p.$2, () => _tree(canvas, cam, tr.$1, tr.$2, tr.$3, t)));
    }
    final rp = cam.p(w._x, 0, w._z);
    if (rp != null && (w._warp < 0.35 || w._warp > 0.65)) drawables.add((rp.$2, () => w.widget.avatar == 'human' ? _human(canvas, cam, t) : _human(canvas, cam, t, mech: true)));
    drawables.sort((a, b) => b.$1.compareTo(a.$1));
    for (final d in drawables) {
      d.$2();
    }
    // wormhole: swirling rings swallow the robot, then spit it out at the destination
    if (w._warp > 0) {
      final g = cam.p(w._x, 0.9, w._z);
      if (g != null) {
        final k = cam.scale(g.$2);
        final ph = w._warp;
        final open = ph < 0.5 ? ph * 2 : (1 - ph) * 2; // 0→1→0
        for (var i = 0; i < 7; i++) {
          final rr = k * (0.4 + i * 0.35) * open * 2.2;
          if (rr < 1) continue;
          canvas.save();
          canvas.translate(g.$1.dx, g.$1.dy);
          canvas.rotate(t * (3 + i) * (i.isEven ? 1 : -1));
          canvas.drawArc(Rect.fromCenter(center: Offset.zero, width: rr * 2, height: rr * 1.2), 0, math.pi * 1.5, false, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = colors[i % 3].withValues(alpha: 0.8 * open));
          canvas.restore();
        }
        canvas.drawCircle(g.$1, k * 0.9 * open, Paint()..shader = RadialGradient(colors: [Colors.white, colors[0].withValues(alpha: 0.6), Colors.transparent]).createShader(Rect.fromCircle(center: g.$1, radius: k * 0.9 * open + 0.1)));
        // white flash at the jump
        final flash = (1 - (ph - 0.5).abs() * 8).clamp(0.0, 1.0);
        if (flash > 0) canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: 0.7 * flash));
      }
    }
  }

  void _tree(Canvas canvas, _Cam cam, double x, double z, double kind, double t) {
    final bob = math.sin(t * 1.3 + x * 0.7) * 0.25;
    final g = cam.p(x, 0, z)!;
    final c = cam.p(x, 1.4 + bob + kind, z)!;
    final k = cam.scale(c.$2);
    if (k < 3) return;
    canvas.drawOval(Rect.fromCenter(center: g.$1, width: k * 1.1, height: k * 0.25), Paint()..color = colors[0].withValues(alpha: 0.18));
    if (kind < 0.5) {
      // glowing crystal
      final h = k * (0.9 + kind), wd = k * 0.38;
      final spin = math.sin(t * 0.8 + x) * 0.25;
      final col = colors[(x.abs() * 3).round() % 3];
      final path = Path()
        ..moveTo(c.$1.dx, c.$1.dy - h)
        ..lineTo(c.$1.dx + wd * (1 + spin), c.$1.dy)
        ..lineTo(c.$1.dx, c.$1.dy + h * 0.6)
        ..lineTo(c.$1.dx - wd * (1 - spin), c.$1.dy)
        ..close();
      canvas.drawPath(path, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Colors.white, col, Color.lerp(col, Colors.black, 0.5)!]).createShader(path.getBounds()));
      canvas.drawLine(Offset(c.$1.dx, c.$1.dy - h), Offset(c.$1.dx, c.$1.dy + h * 0.6), Paint()..color = Colors.white.withValues(alpha: 0.5)..strokeWidth = 1);
    } else {
      // tumbling asteroid
      final r = k * 0.55;
      final rot = t * 0.4 + x;
      final path = Path();
      for (var i = 0; i < 9; i++) {
        final a = rot + i / 9 * math.pi * 2;
        final rr = r * (0.75 + 0.25 * math.sin(i * 2.7 + x));
        final pt = c.$1 + Offset(math.cos(a) * rr, math.sin(a) * rr * 0.85);
        i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
      }
      path.close();
      canvas.drawPath(path, Paint()..shader = RadialGradient(center: const Alignment(-0.4, -0.5), colors: const [Color(0xFF9CA3AF), Color(0xFF374151)]).createShader(path.getBounds()));
      canvas.drawCircle(c.$1.translate(r * 0.2, r * 0.1), r * 0.16, Paint()..color = const Color(0xFF4B5563));
    }
  }

  static final _nebulae = [
    (0.15, 0.18, 0.45, const Color(0xFF7C3AED)),
    (0.55, 0.1, 0.38, const Color(0xFFEC4899)),
    (0.85, 0.3, 0.42, const Color(0xFF0EA5E9)),
    (0.35, 0.42, 0.3, const Color(0xFF14B8A6)),
  ];
  static final _galaxy = List.generate(220, (i) {
    final r = math.Random(i * 31337);
    final arm = (i % 3) * math.pi * 2 / 3;
    final d = math.pow(r.nextDouble(), 0.7).toDouble();
    return (arm + d * 4.2 + (r.nextDouble() - 0.5) * 0.5, d);
  });
  static final _stars = List.generate(140, (i) {
    final r = math.Random(i * 7919);
    return (r.nextDouble(), r.nextDouble(), 0.6 + r.nextDouble() * 1.4, r.nextDouble() * 6, 1.0 + (i % 3).toDouble());
  });



  void _ring(Canvas canvas, _Cam cam, double x, double z, double r, Color c, double t) {
    final path = Path();
    for (var i = 0; i <= 28; i++) {
      final a = i / 28 * math.pi * 2;
      final p = cam.p(x + math.cos(a) * r, 0.02, z + math.sin(a) * r);
      if (p == null) return;
      i == 0 ? path.moveTo(p.$1.dx, p.$1.dy) : path.lineTo(p.$1.dx, p.$1.dy);
    }
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = c.withValues(alpha: c.a * (0.6 + 0.4 * math.sin(t * 2))));
  }

  void _sign(Canvas canvas, _Cam cam, String label, double x, double z, Color c) {
    final p = cam.p(x, 0.05, z);
    if (p == null) return;
    final k = cam.scale(p.$2);
    final tp = TextPainter(
      text: TextSpan(text: label.toUpperCase(), style: TextStyle(color: Colors.white, shadows: [Shadow(color: c, blurRadius: 4)], fontSize: (k * 0.55).clamp(8, 40), fontWeight: FontWeight.w900, letterSpacing: 2)),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(p.$1.dx, p.$1.dy);
    canvas.scale(1, 0.55); // lying on the floor
    tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
    canvas.restore();
  }

  /// Portals in front of the walker turn see-through so the character never
  /// disappears behind a card.
  void _station(Canvas canvas, _Cam cam, _Station s, double t) {
    final base = cam.p(s.x, 0, s.z);
    final me = cam.p(w._x, 0.9, w._z);
    if (base != null && me != null && me.$2 > base.$2 && s.hit.inflate(20).contains(me.$1)) {
      canvas.saveLayer(s.hit.inflate(40), Paint()..color = const Color(0x66FFFFFF));
      _stationInner(canvas, cam, s, t);
      canvas.restore();
    } else {
      _stationInner(canvas, cam, s, t);
    }
  }

  void _stationInner(Canvas canvas, _Cam cam, _Station s, double t) {
    final base = cam.p(s.x, 0, s.z)!;
    final k = cam.scale(base.$2);
    if (k < 4) return;
    final near = identical(w._near, s);
    final target = identical(w._target, s);
    final glow = near || target ? 1.0 : 0.0;
    final bob = math.sin(t * 2 + s.x) * 0.12;
    // floor pad
    final pad = Rect.fromCenter(center: base.$1, width: k * 2.6, height: k * 0.75);
    canvas.drawOval(pad, Paint()..color = s.color.withValues(alpha: 0.22 + 0.3 * glow));
    canvas.drawOval(pad, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = s.color.withValues(alpha: 0.7));
    // light beam
    final top = cam.p(s.x, 3.4 + bob, s.z)!;
    final beam = Rect.fromLTRB(base.$1.dx - k * 0.9, top.$1.dy, base.$1.dx + k * 0.9, base.$1.dy);
    canvas.drawRect(beam, Paint()..shader = LinearGradient(begin: Alignment.bottomCenter, end: Alignment.topCenter, colors: [s.color.withValues(alpha: 0.28 + 0.25 * glow), s.color.withValues(alpha: 0)]).createShader(beam));
    // floating card
    final cardC = cam.p(s.x, 2.0 + bob, s.z)!;
    final cw = k * 2.3, ch = k * 1.55;
    final card = RRect.fromRectAndRadius(Rect.fromCenter(center: cardC.$1, width: cw, height: ch), Radius.circular(k * 0.22));
    s.hit = Rect.fromLTRB(card.left, card.top, card.right, base.$1.dy + k * 0.3);
    canvas.drawRRect(card, Paint()..shader = LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [s.color, Color.lerp(s.color, const Color(0xFF05060F), 0.7)!]).createShader(card.outerRect));
    canvas.drawRRect(card, Paint()..style = PaintingStyle.stroke..strokeWidth = near ? 3 : 1.2..color = Colors.white.withValues(alpha: near ? 0.95 : 0.35));
    if (near) canvas.drawRRect(card.inflate(k * 0.12), Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = colors[0].withValues(alpha: 0.5 + 0.5 * math.sin(t * 6)));
    // icon + texts (cached per size bucket)
    final fs = (k * 0.32).clamp(6.0, 26.0);
    if (s.label == null || (s.label!.text!.style!.fontSize! - fs).abs() > 1) {
      s.label = TextPainter(
        text: TextSpan(text: s.item.name, style: TextStyle(color: Colors.white, fontSize: fs, fontWeight: FontWeight.w800, height: 1.1)),
        textDirection: TextDirection.ltr,
        maxLines: 2,
        ellipsis: '…',
        textAlign: TextAlign.center,
      )..layout(maxWidth: cw * 0.9);
      s.sub = TextPainter(
        text: TextSpan(text: s.item.sub, style: TextStyle(color: Colors.white70, fontSize: fs * 0.7)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: cw * 0.9);
      final icon = s.item.icon ?? Icons.auto_stories_rounded;
      s.icon = TextPainter(
        text: TextSpan(text: String.fromCharCode(icon.codePoint), style: TextStyle(fontSize: fs * 1.3, fontFamily: icon.fontFamily, package: icon.fontPackage, color: Colors.white)),
        textDirection: TextDirection.ltr,
      )..layout();
    }
    final ip = s.icon!;
    ip.paint(canvas, Offset(card.center.dx - ip.width / 2, card.top + ch * 0.1));
    s.label!.paint(canvas, Offset(card.center.dx - s.label!.width / 2, card.top + ch * 0.1 + ip.height + 2));
    s.sub!.paint(canvas, Offset(card.center.dx - s.sub!.width / 2, card.bottom - s.sub!.height - ch * 0.07));
  }


  /// A walking person: proper proportions, walk / run cycle with bending knees
  /// and swinging arms, side view when walking sideways, back view when
  /// walking away, idle breathing and a wave.
  void _human(Canvas canvas, _Cam cam, double t, {bool mech = false}) {
    final g = cam.p(w._x, 0, w._z)!;
    final k = cam.scale(g.$2);
    final u = k * 1.05; // ~1.8 m tall person = 1.9 units
    final moving = w._vx.abs() + w._vz.abs() > 0.4;
    final side = moving && w._vx.abs() > w._vz.abs() * 0.8;
    final back = moving && !side && w._vz < 0;
    final ph = w._walk * (w._sprint ? 0.9 : 0.75);
    final run = w._sprint && moving;
    final breathe = moving ? 0.0 : math.sin(t * 2.2) * 0.008;
    final bounce = moving ? (math.sin(ph * 2).abs()) * u * (run ? 0.06 : 0.03) : 0.0;
    // shadow
    canvas.drawOval(Rect.fromCenter(center: g.$1, width: u * 0.75, height: u * 0.2), Paint()..color = const Color(0x55000000));
    canvas.save();
    canvas.translate(g.$1.dx, g.$1.dy - bounce);
    if (side) canvas.scale(w._face < 0 ? -1 : 1, 1);

    // mech: brushed-steel armour, dark joints, glowing accents
    final skin = mech ? const Color(0xFFCBD5E1) : const Color(0xFFE0A87E), skinDark = mech ? const Color(0xFF94A3B8) : const Color(0xFFC68A62);
    final shirt = mech ? const Color(0xFFE2E8F0) : const Color(0xFF2563EB), shirtDark = mech ? const Color(0xFF94A3B8) : const Color(0xFF1E40AF);
    final jeans = mech ? const Color(0xFF475569) : const Color(0xFF1F2A44), jeansDark = mech ? const Color(0xFF334155) : const Color(0xFF151C2E);
    final shoe = mech ? const Color(0xFF1E293B) : const Color(0xFFF8FAFC), sole = mech ? colors[0] : const Color(0xFF334155);
    final hair = mech ? const Color(0xFF0F172A) : const Color(0xFF2B1B12);
    Paint fill(Color a, Color b, Rect r) => Paint()..shader = LinearGradient(begin: Alignment.centerLeft, end: Alignment.centerRight, colors: [a, b]).createShader(r);

    // limb: from (x,y) with length l and angle a (0 = straight down)
    Offset limb(Canvas c, Offset from, double l, double a, double wdt, Paint p) {
      final to = from + Offset(math.sin(a) * l, math.cos(a) * l);
      c.drawLine(from, to, p..strokeWidth = wdt..strokeCap = StrokeCap.round);
      return to;
    }

    final hip = Offset(0, -u * 0.95);
    final shoulderY = -u * (1.45 + breathe);
    if (side) {
      // legs: far leg darker, behind
      final swing = math.sin(ph) * (run ? 0.75 : 0.5);
      for (final (sgn, dark) in [(-1.0, true), (1.0, false)]) {
        final th = swing * sgn;
        final knee = limb(canvas, hip, u * 0.47, th, u * 0.15, Paint()..color = dark ? jeansDark : jeans);
        final bend = math.max(0.0, -math.cos(ph + (sgn > 0 ? 0 : math.pi))) * (run ? 1.1 : 0.7);
        final ankle = limb(canvas, knee, u * 0.46, th - bend, u * 0.13, Paint()..color = dark ? jeansDark : jeans);
        final foot = RRect.fromRectAndRadius(Rect.fromLTWH(ankle.dx - u * 0.05, ankle.dy - u * 0.04, u * 0.2, u * 0.08), Radius.circular(u * 0.04));
        canvas.drawRRect(foot, Paint()..color = dark ? const Color(0xFFCBD5E1) : shoe);
        canvas.drawRect(Rect.fromLTWH(foot.left, foot.bottom - u * 0.02, foot.width, u * 0.02), Paint()..color = sole);
      }
      // far arm
      final armSwing = -math.sin(ph) * (run ? 0.9 : 0.55);
      final sh = Offset(0, shoulderY + u * 0.05);
      final el = limb(canvas, sh, u * 0.3, -armSwing, u * 0.11, Paint()..color = shirtDark);
      limb(canvas, el, u * 0.28, -armSwing + (run ? -1.2 : -0.3), u * 0.09, Paint()..color = skinDark);
      // torso (leaning forward when running)
      canvas.save();
      canvas.translate(0, -u * 0.95);
      canvas.rotate(run ? 0.18 : 0.05);
      final torso = RRect.fromRectAndCorners(Rect.fromLTWH(-u * 0.13, -u * 0.55, u * 0.27, u * 0.6), topLeft: Radius.circular(u * 0.1), topRight: Radius.circular(u * 0.1), bottomLeft: Radius.circular(u * 0.04), bottomRight: Radius.circular(u * 0.04));
      canvas.drawRRect(torso, fill(shirtDark, shirt, torso.outerRect));
      canvas.drawRect(Rect.fromLTWH(-u * 0.13, -u * 0.02, u * 0.27, u * 0.07), Paint()..color = const Color(0xFF111827)); // belt
      // neck + head
      canvas.drawRect(Rect.fromLTWH(-u * 0.04, -u * 0.64, u * 0.09, u * 0.1), Paint()..color = skinDark);
      final head = Offset(u * 0.02, -u * 0.76);
      canvas.drawOval(Rect.fromCenter(center: head, width: u * 0.24, height: u * 0.28), Paint()..color = skin);
      canvas.drawPath(Path()..addArc(Rect.fromCenter(center: head.translate(-u * 0.01, -u * 0.02), width: u * 0.27, height: u * 0.29), math.pi * 0.85, math.pi * 1.3)..close(), Paint()..color = hair);
      canvas.drawCircle(head.translate(u * 0.07, -u * 0.01), u * 0.018, Paint()..color = const Color(0xFF1F2937)); // eye
      canvas.drawOval(Rect.fromCenter(center: head.translate(-u * 0.02, u * 0.01), width: u * 0.05, height: u * 0.07), Paint()..color = skinDark); // ear
      canvas.restore();
      // near arm
      final el2 = limb(canvas, sh, u * 0.3, armSwing, u * 0.12, Paint()..color = shirt);
      final hand = limb(canvas, el2, u * 0.28, armSwing + (run ? -1.2 : -0.3), u * 0.1, Paint()..color = skin);
      canvas.drawCircle(hand, u * 0.055, Paint()..color = skin);
    } else {
      // front / back view
      final step = moving ? math.sin(ph) : 0.0;
      for (final sx in [-1.0, 1.0]) {
        final lift = moving ? math.max(0.0, step * sx) * u * 0.12 : 0.0;
        final top = Offset(sx * u * 0.08, hip.dy);
        final bottom = Offset(sx * u * 0.09, -lift - u * 0.06);
        canvas.drawLine(top, bottom, Paint()..color = sx < 0 ? jeansDark : jeans..strokeWidth = u * 0.15..strokeCap = StrokeCap.round);
        final foot = RRect.fromRectAndRadius(Rect.fromCenter(center: bottom.translate(0, u * 0.04), width: u * 0.13, height: u * 0.09), Radius.circular(u * 0.04));
        canvas.drawRRect(foot, Paint()..color = shoe);
      }
      final wave = w._idle > 1.5 && !back;
      // arms
      for (final sx in [-1.0, 1.0]) {
        final sh = Offset(sx * u * 0.17, shoulderY + u * 0.06);
        final sw = moving ? -step * sx * 0.25 : 0.0;
        if (wave && sx > 0) {
          final el = limb(canvas, sh, u * 0.3, math.pi * 0.75, u * 0.11, Paint()..color = shirt);
          final hand = limb(canvas, el, u * 0.26, math.pi + math.sin(t * 8) * 0.4, u * 0.09, Paint()..color = skin);
          canvas.drawCircle(hand, u * 0.055, Paint()..color = skin);
        } else {
          final el = limb(canvas, sh, u * 0.3, sx * 0.12 + sw, u * 0.11, Paint()..color = sx < 0 ? shirtDark : shirt);
          final hand = limb(canvas, el, u * 0.27, sx * 0.06 + sw, u * 0.09, Paint()..color = skin);
          canvas.drawCircle(hand, u * 0.05, Paint()..color = skin);
        }
      }
      // torso
      final torso = RRect.fromRectAndCorners(Rect.fromLTWH(-u * 0.19, shoulderY, u * 0.38, u * 0.55), topLeft: Radius.circular(u * 0.12), topRight: Radius.circular(u * 0.12), bottomLeft: Radius.circular(u * 0.05), bottomRight: Radius.circular(u * 0.05));
      canvas.drawRRect(torso, fill(shirt, shirtDark, torso.outerRect));
      canvas.drawRect(Rect.fromLTWH(-u * 0.19, hip.dy - u * 0.05, u * 0.38, u * 0.06), Paint()..color = const Color(0xFF111827));
      if (!back) {
        // collar + logo
        canvas.drawPath(Path()..moveTo(-u * 0.06, shoulderY)..lineTo(0, shoulderY + u * 0.08)..lineTo(u * 0.06, shoulderY)..close(), Paint()..color = skinDark);
        canvas.drawCircle(Offset(u * 0.08, shoulderY + u * 0.16), u * 0.03, Paint()..color = colors[2]);
      }
      // neck + head
      canvas.drawRect(Rect.fromLTWH(-u * 0.045, shoulderY - u * 0.08, u * 0.09, u * 0.09), Paint()..color = skinDark);
      final head = Offset(0, shoulderY - u * 0.2);
      canvas.drawOval(Rect.fromCenter(center: head, width: u * 0.25, height: u * 0.29), Paint()..color = skin);
      if (back) {
        canvas.drawOval(Rect.fromCenter(center: head.translate(0, -u * 0.01), width: u * 0.27, height: u * 0.3), Paint()..color = hair);
      } else {
        canvas.drawPath(Path()..addArc(Rect.fromCenter(center: head.translate(0, -u * 0.03), width: u * 0.27, height: u * 0.26), math.pi, math.pi)..close(), Paint()..color = hair);
        final blink = (t % 4) < 0.12 ? 0.2 : 1.0;
        for (final ex in [-0.05, 0.05]) {
          canvas.drawOval(Rect.fromCenter(center: head.translate(ex * u, u * 0.01), width: u * 0.035, height: u * 0.035 * blink), Paint()..color = const Color(0xFF1F2937));
        }
        canvas.drawArc(Rect.fromCenter(center: head.translate(0, u * 0.07), width: u * 0.08, height: u * 0.04), 0.2, math.pi - 0.4, false, Paint()..style = PaintingStyle.stroke..strokeWidth = u * 0.012..color = const Color(0xFF7C2D12));
      }
    }
    canvas.restore();
    if (mech) _mechParts(canvas, g.$1.translate(0, -bounce), u, t, side, back, run);
    _bubble(canvas, g.$1.translate(0, -u * 1.7), k);
  }

  /// Armour details drawn over the skeleton: helmet with scanning visor,
  /// chest reactor, shoulder plates, knee lights, jetpack with flames.
  void _mechParts(Canvas canvas, Offset feet, double u, double t, bool side, bool back, bool run) {
    final glow = colors[0];
    canvas.save();
    canvas.translate(feet.dx, feet.dy);
    if (side) canvas.scale(w._face < 0 ? -1 : 1, 1);
    final shoulderY = -u * 1.45;
    final headC = side ? Offset(u * 0.02 + (run ? u * 0.1 : u * 0.03), -u * 1.71) : Offset(0, shoulderY - u * 0.2);
    // helmet
    final helmet = Rect.fromCenter(center: headC, width: u * 0.32, height: u * 0.3);
    canvas.drawRRect(RRect.fromRectAndRadius(helmet, Radius.circular(u * 0.13)), Paint()..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFFF8FAFC), Color(0xFF64748B)]).createShader(helmet));
    if (!back) {
      final visor = side
          ? Rect.fromLTWH(headC.dx + u * 0.02, headC.dy - u * 0.06, u * 0.15, u * 0.1)
          : Rect.fromCenter(center: headC.translate(0, u * 0.01), width: u * 0.26, height: u * 0.1);
      canvas.drawRRect(RRect.fromRectAndRadius(visor, Radius.circular(u * 0.05)), Paint()..color = const Color(0xFF0B1120));
      final scan = (math.sin(t * 3) * 0.5 + 0.5) * visor.width;
      canvas.drawRect(Rect.fromLTWH(visor.left + scan - u * 0.02, visor.top + u * 0.015, u * 0.04, visor.height - u * 0.03), Paint()..color = glow);
      canvas.drawRRect(RRect.fromRectAndRadius(visor, Radius.circular(u * 0.05)), Paint()..style = PaintingStyle.stroke..strokeWidth = u * 0.012..color = glow.withValues(alpha: 0.7));
    } else {
      canvas.drawRect(Rect.fromCenter(center: headC.translate(0, u * 0.03), width: u * 0.14, height: u * 0.03), Paint()..color = glow.withValues(alpha: 0.6));
    }
    // antenna
    canvas.drawLine(headC.translate(u * 0.1, -u * 0.12), headC.translate(u * 0.14, -u * 0.3), Paint()..color = const Color(0xFF64748B)..strokeWidth = u * 0.02);
    canvas.drawCircle(headC.translate(u * 0.14, -u * 0.31), u * 0.03, Paint()..color = math.sin(t * 5) > 0 ? colors[2] : colors[1]);
    if (!side) {
      // shoulder plates
      for (final sx in [-1.0, 1.0]) {
        final r = Rect.fromCenter(center: Offset(sx * u * 0.2, shoulderY + u * 0.05), width: u * 0.16, height: u * 0.12);
        canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(u * 0.06)), Paint()..color = const Color(0xFF94A3B8));
        canvas.drawRect(Rect.fromLTWH(r.left + u * 0.02, r.bottom - u * 0.03, r.width - u * 0.04, u * 0.015), Paint()..color = glow);
      }
      if (!back) {
        // chest reactor
        final c = Offset(0, shoulderY + u * 0.2);
        canvas.drawCircle(c, u * 0.07, Paint()..color = const Color(0xFF0B1120));
        canvas.drawCircle(c, u * (0.04 + 0.01 * math.sin(t * 6)), Paint()..color = glow);
        canvas.drawCircle(c, u * 0.07, Paint()..style = PaintingStyle.stroke..strokeWidth = u * 0.012..color = glow.withValues(alpha: 0.6));
        // abdomen plates
        for (var i = 0; i < 3; i++) {
          canvas.drawRect(Rect.fromLTWH(-u * 0.1, shoulderY + u * (0.32 + i * 0.06), u * 0.2, u * 0.035), Paint()..color = const Color(0xFF94A3B8));
        }
      } else {
        // jetpack on the back
        final jp = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(0, shoulderY + u * 0.25), width: u * 0.3, height: u * 0.32), Radius.circular(u * 0.06));
        canvas.drawRRect(jp, Paint()..color = const Color(0xFF334155));
        for (final jx in [-0.08, 0.08]) {
          canvas.drawCircle(Offset(jx * u, jp.bottom), u * 0.045, Paint()..color = const Color(0xFF0F172A));
        }
      }
      // knee lights
      for (final sx in [-1.0, 1.0]) {
        canvas.drawCircle(Offset(sx * u * 0.085, -u * 0.5), u * 0.025, Paint()..color = glow.withValues(alpha: 0.9));
      }
    } else {
      // side: jetpack behind the back + knee light
      final jp = RRect.fromRectAndRadius(Rect.fromLTWH(-u * 0.3, shoulderY + u * 0.08, u * 0.15, u * 0.32), Radius.circular(u * 0.05));
      canvas.drawRRect(jp, Paint()..color = const Color(0xFF334155));
      canvas.drawCircle(Offset(-u * 0.22, shoulderY + u * 0.2), u * 0.025, Paint()..color = glow);
    }
    // jet flames while running
    if (run) {
      final fx = side ? -u * 0.225 : 0.0;
      final fy = side ? shoulderY + u * 0.4 : shoulderY + u * 0.41;
      final fl = u * (0.3 + 0.12 * math.sin(t * 40));
      for (final dx in side ? [0.0] : [-0.08 * u, 0.08 * u]) {
        canvas.drawPath(Path()..moveTo(fx + dx - u * 0.04, fy)..lineTo(fx + dx + u * 0.04, fy)..lineTo(fx + dx, fy + fl)..close(), Paint()..color = const Color(0xFFFFA43B));
        canvas.drawPath(Path()..moveTo(fx + dx - u * 0.02, fy)..lineTo(fx + dx + u * 0.02, fy)..lineTo(fx + dx, fy + fl * 0.6)..close(), Paint()..color = const Color(0xFFFFF3B0));
      }
    }
    canvas.restore();
  }

  void _bubble(Canvas canvas, Offset at, double k) {
    final say = w._say ?? (w._near != null ? 'Open ${w._near!.item.name}?' : (w._idle > 1.5 ? 'Hi! Walk me – or tell me where to go' : null));
    if (say == null) return;
    final tp = TextPainter(
      text: TextSpan(text: say, style: TextStyle(color: const Color(0xFF0F172A), fontSize: (k * 0.26).clamp(10.0, 16.0), fontWeight: FontWeight.w700)),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '…',
    )..layout(maxWidth: 220);
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(at.dx + k * 0.3, at.dy - tp.height - 12, tp.width + 18, tp.height + 12), const Radius.circular(12));
    canvas.drawRRect(r.shift(const Offset(0, 2)), Paint()..color = const Color(0x33000000));
    canvas.drawRRect(r, Paint()..color = Colors.white);
    canvas.drawPath(Path()..moveTo(r.left + 10, r.bottom)..lineTo(r.left + 4, r.bottom + 8)..lineTo(r.left + 20, r.bottom), Paint()..color = Colors.white);
    tp.paint(canvas, Offset(r.left + 9, r.top + 6));
  }

  @override
  bool shouldRepaint(_WorldPainter o) => true;
}

class _MiniMap extends StatelessWidget {
  const _MiniMap({required this.state, required this.repaint, required this.color});
  final _RobotWorldState state;
  final Listenable repaint;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
    width: 120,
    height: 120,
    decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle, border: Border.all(color: color.withValues(alpha: 0.6))),
    child: CustomPaint(painter: _MapPainter(state, repaint, color)),
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.s, Listenable repaint, this.color) : super(repaint: repaint);
  final _RobotWorldState s;
  final Color color;
  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    const k = 1.45;
    final dot = Paint();
    for (final st in s._stations) {
      dot.color = st.color;
      canvas.drawCircle(c + Offset(st.x, st.z) * k, identical(st, s._near) ? 3.5 : 2, dot);
    }
    canvas.drawCircle(c + Offset(s._x, s._z) * k, 4, Paint()..color = Colors.white);
    canvas.drawCircle(c + Offset(s._x, s._z) * k, 6, Paint()..style = PaintingStyle.stroke..color = color);
  }

  @override
  bool shouldRepaint(_MapPainter o) => true;
}

class _Joystick extends StatefulWidget {
  const _Joystick({required this.onChange, required this.color});
  final ValueChanged<Offset> onChange;
  final Color color;
  @override
  State<_Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<_Joystick> {
  Offset _o = Offset.zero;
  void _set(Offset local) {
    var o = (local - const Offset(55, 55)) / 45;
    if (o.distance > 1) o = o / o.distance;
    setState(() => _o = o);
    widget.onChange(o);
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onPanStart: (d) => _set(d.localPosition),
    onPanUpdate: (d) => _set(d.localPosition),
    onPanEnd: (_) {
      setState(() => _o = Offset.zero);
      widget.onChange(Offset.zero);
    },
    child: Container(
      width: 110,
      height: 110,
      decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.08), border: Border.all(color: widget.color.withValues(alpha: 0.6), width: 2)),
      child: Center(
        child: Transform.translate(
          offset: _o * 38,
          child: Container(width: 44, height: 44, decoration: BoxDecoration(shape: BoxShape.circle, color: widget.color.withValues(alpha: 0.85))),
        ),
      ),
    ),
  );
}


class _HudChip extends StatelessWidget {
  const _HudChip({this.label, this.icon, required this.tooltip, required this.onTap});
  final String? label;
  final IconData? icon;
  final String tooltip;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Material(
      color: Colors.black.withValues(alpha: 0.55),
      shape: const StadiumBorder(side: BorderSide(color: Colors.white24)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: label != null ? Text(label!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)) : Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    ),
  );
}

/// Floating 3D preview of the book the walker stands at: the cover spins in
/// space, with title, author, price and Add to cart right there.
class _BookPreview extends StatelessWidget {
  const _BookPreview({required this.book, required this.adding, required this.onAdd, required this.onOpen, required this.color, required this.t});
  final Book book;
  final bool adding;
  final VoidCallback onAdd, onOpen;
  final Color color;
  final double t;
  @override
  Widget build(BuildContext context) {
    final pr = book.pricing;
    final format = book.inStock ? BookFormat.hard : BookFormat.pdf;
    final price = format == BookFormat.hard ? pr.hardSelling : pr.pdfSelling;
    return TweenAnimationBuilder<double>(
      key: ValueKey(book.id),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutBack,
      builder: (context, v, child) => Opacity(opacity: v.clamp(0, 1), child: Transform.scale(scale: 0.6 + 0.4 * v, child: child)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 440),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xE6070A1A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.7)),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 30)],
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          // spinning cover
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0015)
              ..rotateY(math.sin(t * 1.2) * 0.55)
              ..rotateX(math.sin(t * 0.8) * 0.08),
            child: Container(
              decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), boxShadow: [BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 18, offset: const Offset(6, 8))]),
              child: BookCover(url: book.coverUrl, title: book.title, width: 86, height: 128, radius: 8),
            ),
          ),
          const SizedBox(width: 14),
          Flexible(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(book.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 12)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text(Money.pkr(price), style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w900)),
                if (book.discountPercent > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFFEF4444), borderRadius: BorderRadius.circular(6)),
                    child: Text('${book.discountPercent}% OFF', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
                Text(format.label, style: const TextStyle(color: Colors.white54, fontSize: 11)),
              ]),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 6, children: [
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.black, visualDensity: VisualDensity.compact),
                  onPressed: adding ? null : onAdd,
                  icon: adding ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.add_shopping_cart_rounded, size: 18),
                  label: const Text('Add to cart'),
                ),
                OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white38), visualDensity: VisualDensity.compact),
                  onPressed: onOpen,
                  child: const Text('Details ⏎'),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
