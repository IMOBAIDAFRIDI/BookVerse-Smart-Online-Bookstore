import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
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
import '../../../core/config/site_config.dart';
import '../../../core/services/firebase_providers.dart';
import '../../catalog/domain/book.dart';

import '../../../core/animations/space_fx.dart';
import 'space_home.dart';
import 'librarian_flow.dart';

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
  const RobotWorld({super.key, required this.zones, required this.height, this.title = 'BookVerse World', this.avatar = 'robot', this.scene = 'home'});
  /// Identifies this world for multiplayer presence and section quests.
  final String scene;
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
  // jump / hover
  double _y = 0, _vy = 0, _hover = 0;
  int _jumps = 0;
  // mood
  double _happyT = 0, _sadT = 0;
  String get mood => _happyT > 0 ? 'happy' : _sadT > 0 ? 'sad' : _idle > 20 ? 'sleep' : 'normal';
  // performance
  /// Graphics preset: 0 Low, 1 Medium, 2 High, 3 Ultra (auto-detected, user can override).
  int _gfx = 2;
  bool _battery = false, _qualityLocked = false;
  bool get _lowQ => _gfx <= 1;
  double _sampleT = 0, _paintAcc = 0;
  int _sampleN = 0;
  // camera: 0 chase, 1 overhead, 2 cinematic
  int _camMode = 0;
  double _yaw = 0;
  // looks
  int _armour = 0;
  int _cartCount = 0;
  // game (server)
  Map<String, dynamic>? _profile;
  final Set<String> _visitedZones = {};
  final Set<String> _claiming = {};
  // multiplayer
  final Map<String, _Ghost> _ghosts = {};
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _presenceSub;
  double _presenceT = 99, _lastPX = 1e9, _lastPZ = 1e9;
  int _emoji = 0;
  double _emojiT = 0;
  Map<String, dynamic> _uni = const {};
  /// one presence doc per device, so the same account on phone + laptop shows twice
  static final String _device = (math.Random().nextInt(1 << 30) + (1 << 30)).toRadixString(36);
  bool _gameStarted = false;
  String? _presenceError;
  String get _presenceId => '${ref.read(currentUserProvider)!.uid}_$_device';
  String _event = 'auto';
  /// planets floating above every district: (label, x, z, colour, ringed)
  final List<(String, double, double, Color, bool)> _planets = [];

  @override
  void initState() {
    super.initState();
    _layout();
    _ticker.start();
    SharedPreferences.getInstance().then((p) {
      if (!mounted) return;
      setState(() {
        _armour = p.getInt('world_armour') ?? 0;
        _battery = p.getBool('world_battery') ?? false;
        if (p.containsKey('world_gfx')) {
          _gfx = p.getInt('world_gfx')!.clamp(0, 3);
          _qualityLocked = true;
        }
        _urdu = p.getBool('world_urdu') ?? false;
        _talk = p.getBool('world_talk') ?? true;
      });
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _startGame();
      // the robot librarian greets first-time visitors on the home world (skippable, once)
      if (widget.scene == 'home' && mounted) Future<void>.delayed(const Duration(milliseconds: 1200), () => mounted ? showLibrarian(context, ref, firstVisit: true) : null);
    });
  }

  // ------------------------------------------------------------ game & multiplayer
  bool get _signedIn => ref.read(currentUserProvider) != null;

  Future<void> _startGame() async {
    if (!mounted || !_signedIn || _gameStarted) return;
    _gameStarted = true;
    _listenPresence();
    final fns = ref.read(functionsProvider);
    try {
      if (_uni['quests'] != false) {
        await callFn(fns, 'worldEvent', {'type': 'daily'});
        final r = await callFn(fns, 'worldEvent', {'type': 'check'}) as Map;
        if (mounted) setState(() => _profile = Map<String, dynamic>.from(r));
      } else {
        final r = await callFn(fns, 'worldProfile') as Map;
        if (mounted) setState(() => _profile = Map<String, dynamic>.from(r));
      }
    } catch (_) {}
    _listenPresence();
  }

  Future<void> _event2(String type, [Map<String, dynamic>? extra]) async {
    if (!_signedIn || _uni['quests'] == false) return;
    try {
      final r = Map<String, dynamic>.from(await callFn(ref.read(functionsProvider), 'worldEvent', {'type': type, ...?extra}) as Map);
      if (!mounted) return;
      final gained = (r['gained'] as num?)?.toInt() ?? 0;
      setState(() => _profile = r);
      if (gained > 0) {
        _happyT = 3;
        showAppSnack(context, '+$gained ⭐  (${r['points']} points)');
      }
    } catch (_) {}
  }

  void _listenPresence() {
    if (!_signedIn || _uni['multiplayer'] == false || _presenceSub != null) return;
    final me = _presenceId;
    _presenceSub = ref.read(firestoreProvider).collection('worldPresence').where('scene', isEqualTo: widget.scene).limit(25).snapshots().listen((snap) {
      final now = DateTime.now().millisecondsSinceEpoch;
      final seen = <String>{};
      for (final d in snap.docs) {
        if (d.id == me) continue;
        final m = d.data();
        if ((now - ((m['t'] as num?)?.toInt() ?? 0)).abs() > 600000) continue;
        seen.add(d.id);
        final g = _ghosts.putIfAbsent(d.id, () => _Ghost((m['x'] as num).toDouble(), (m['z'] as num).toDouble()));
        g
          ..tx = (m['x'] as num).toDouble()
          ..tz = (m['z'] as num).toDouble()
          ..name = '${m['name'] ?? ''}'
          ..color = (m['color'] as num?)?.toInt() ?? 0
          ..emoji = (m['emoji'] as num?)?.toInt() ?? 0
          ..t = now;
      }
      _ghosts.removeWhere((k, _) => !seen.contains(k));
      if (mounted) setState(() {});
    }, onError: (Object e) {
      if (mounted) setState(() => _presenceError = '$e'.split(']').last.trim());
    });
  }

  void _writePresence(double dt) {
    if (_presenceSub == null) return;
    _presenceT += dt;
    _emojiT = math.max(0, _emojiT - dt);
    if (_emojiT == 0 && _emoji != 0) _emoji = 0;
    final moved = (_x - _lastPX).abs() + (_z - _lastPZ).abs() > 0.6;
    if (_presenceT < (moved ? 2.5 : 25)) return;
    _presenceT = 0;
    _lastPX = _x;
    _lastPZ = _z;
    final u = ref.read(currentUserProvider);
    if (u == null) return;
    final name = (u.displayName ?? 'Reader').split(' ').first.replaceAll(RegExp(r'[^A-Za-z0-9 ]'), '');
    ref.read(firestoreProvider).doc('worldPresence/$_presenceId').set({
      'x': double.parse(_x.clamp(-59.0, 59.0).toStringAsFixed(1)),
      'z': double.parse(_z.clamp(-59.0, 59.0).toStringAsFixed(1)),
      'scene': widget.scene.length > 60 ? widget.scene.substring(0, 60) : widget.scene,
      'color': _armour % 8,
      'emoji': _emoji,
      't': DateTime.now().millisecondsSinceEpoch,
      'name': (name.isEmpty ? 'Reader' : name).substring(0, math.min(14, name.isEmpty ? 6 : name.length)),
    }).then((_) {
      if (_presenceError != null && mounted) setState(() => _presenceError = null);
    }).catchError((Object e) {
      if (mounted) setState(() => _presenceError = '$e'.split(']').last.trim());
    });
  }

  void _sendEmoji(int i) {
    setState(() {
      _emoji = i;
      _emojiT = 6;
      _presenceT = 99; // send now
    });
  }

  void _jump() {
    if (_jumps == 0) {
      _vy = 9;
      _jumps = 1;
      HapticFeedback.selectionClick();
    } else if (_jumps == 1) {
      _hover = 1.6; // double jump = hover with the jetpack
      _vy = 2;
      _jumps = 2;
    }
  }

  Future<void> _savePref(String k, Object v) async {
    final p = await SharedPreferences.getInstance();
    if (v is bool) await p.setBool(k, v);
    if (v is int) await p.setInt(k, v);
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
    final raw = (now - _last).inMicroseconds / 1e6;
    final dt = raw.clamp(0.0, 0.05);
    _last = now;
    _time += dt;
    // measure the first seconds: slow device → fewer effects + 30 FPS saver
    if (!_qualityLocked && raw > 0 && raw < 0.5) {
      _sampleT += raw;
      _sampleN++;
      if (_sampleT > 4) {
        _qualityLocked = true;
        final fps = _sampleN / _sampleT;
        final auto = fps < 30 ? 0 : fps < 45 ? 1 : fps >= 58 ? 3 : 2;
        if (auto != _gfx) {
          setState(() {
            _gfx = auto;
            _battery = auto == 0;
          });
        }
      }
    }
    _happyT = math.max(0, _happyT - dt);
    _sadT = math.max(0, _sadT - dt);
    // jump physics
    if (_y > 0 || _vy != 0) {
      if (_hover > 0) {
        _hover -= dt;
        _vy = math.sin(_time * 6) * 0.4;
      } else {
        _vy -= 24 * dt;
      }
      _y += _vy * dt;
      if (_y <= 0) {
        _y = 0;
        _vy = 0;
        _jumps = 0;
        _hover = 0;
      }
    }
    if (_camMode == 2) _yaw += dt * 0.12;
    if (_keys.contains(LogicalKeyboardKey.keyQ)) _yaw -= dt * 1.4;
    if (_keys.contains(LogicalKeyboardKey.keyE)) _yaw += dt * 1.4;
    // other readers glide to their reported positions
    for (final g in _ghosts.values) {
      g.x += (g.tx - g.x) * math.min(1, dt * 3);
      g.z += (g.tz - g.z) * math.min(1, dt * 3);
    }
    _writePresence(dt);
    // hidden treasures
    final tr = (_profile?['treasures'] as List?) ?? const [];
    for (final t in tr) {
      final m = t as Map;
      if (m['found'] == true || _claiming.contains(m['id'])) continue;
      final dx0 = (m['x'] as num) - _x, dz0 = (m['z'] as num) - _z;
      if (dx0 * dx0 + dz0 * dz0 < 2.2) {
        _claiming.add('${m['id']}');
        m['found'] = true;
        _say = _urdu ? 'چھپا ستارہ مل گیا!' : 'I found a hidden star!';
        _speak(_say!);
        _event2('treasure', {'id': m['id']});
      }
    }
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
    if (_yaw != 0 && (dx != 0 || dz != 0)) {
      final c = math.cos(_yaw), sn = math.sin(_yaw);
      final wx = dx * c + dz * sn, wz = -dx * sn + dz * c;
      dx = wx;
      dz = wz;
    }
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
      if (near != null && !_visitedZones.contains(near.zone)) {
        _visitedZones.add(near.zone);
        _event2('section', {'id': '${widget.scene}/${near.zone}'});
      }
      if (near != null && near != _spokenNear) {
        _spokenNear = near;
        final b = near.item.book;
        _speak(b != null
            ? (_urdu ? '${b.title}. کارٹ میں ڈالنے کے لیے بٹن دبائیں' : '${b.title}, by ${b.authorLine}. Add it to your cart or press Enter to open it.')
            : (_urdu ? '${near.item.name}۔ کھولنے کے لیے انٹر دبائیں' : '${near.item.name}. ${near.item.sub}. Press Enter to open.'));
      }
    }
    _paintAcc += raw;
    if (!_battery || _paintAcc >= 1 / 31) {
      _paintAcc = 0;
      _repaint.value++;
    }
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

  /// AI guide: asks the bookstore assistant and walks to the book it suggests.
  Future<void> _guide(String words) async {
    setState(() => _say = _urdu ? 'سوچ رہا ہوں…' : 'Let me think…');
    try {
      final r = Map<String, dynamic>.from(await callFn(ref.read(functionsProvider), 'assistant', {'message': words}) as Map);
      final ids = ((r['book_ids'] as List?) ?? const []).map((e) => '$e').toList();
      _Station? hit;
      for (final id in ids) {
        for (final st in _stations) {
          if (st.item.book?.id == id) {
            hit = st;
            break;
          }
        }
        if (hit != null) break;
      }
      if (!mounted) return;
      if (hit != null) {
        setState(() => _say = _urdu ? '${hit!.item.name} دیکھیں!' : 'Try ${hit!.item.name}!');
        _speak(_say!);
        _goTo(hit);
      } else {
        final reply = '${r['reply'] ?? ''}';
        setState(() => _say = reply.length > 60 ? '${reply.substring(0, 60)}…' : reply);
        _speak(reply);
        if (ids.isNotEmpty) showAppSnack(context, reply, actionLabel: 'Open', onAction: () => context.push('/book/${ids.first}'));
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _say = AppException.from(e).message;
          _sadT = 3;
        });
      }
    }
  }

  Future<void> _addToCart(Book b) async {
    if (_adding) return;
    if (!await requireSignIn(context, ref, reason: 'add books to your cart')) return;
    setState(() => _adding = true);
    final format = b.inStock ? BookFormat.hard : BookFormat.pdf;
    try {
      await ref.read(cartProvider.notifier).add(b.id, format);
      if (!mounted) return;
      setState(() {
        _say = _urdu ? 'کارٹ میں ڈال دی!' : 'Added to your cart!';
        _happyT = 4;
      });
      _speak(_say!);
      HapticFeedback.mediumImpact();
      showAppSnack(context, '${format.label} added to cart', actionLabel: 'View', onAction: () => context.push('/cart'));
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  // ------------------------------------------------------------ game menu
  Future<void> _openMenu() async {
    if (!_signedIn) {
      if (!await requireSignIn(context, ref, reason: 'play quests and collect points')) return;
      await _startGame();
    }
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xF20B1022),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => _GameMenu(state: this),
    );
    if (mounted) setState(() {});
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
    if (RegExp(r' (suggest|recommend|batao|bataao|chahiye|kaunsi|konsi|بتاؤ|چاہیے|تجویز) ').hasMatch(q)) {
      _guide(words);
      return;
    }
    if (RegExp(r' (jump|kudo|koodo|chhalang|اچھلو|چھلانگ) ').hasMatch(q)) {
      _jump();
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
      _sadT = 3;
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
    if (key == LogicalKeyboardKey.keyQ || key == LogicalKeyboardKey.keyE) {
      if (e is KeyUpEvent) {
        _keys.remove(key);
      } else {
        _keys.add(key);
      }
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent && key == LogicalKeyboardKey.space) {
      _jump();
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent && key == LogicalKeyboardKey.keyC) {
      setState(() => _camMode = (_camMode + 1) % 3);
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent && key == LogicalKeyboardKey.keyG) {
      _openMenu();
      return KeyEventResult.handled;
    }
    if (e is KeyDownEvent && (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter)) {
      if (_near != null) _open(_near!);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  // saved while mounted so dispose() never touches ref
  String? _disposeUid;
  dynamic _disposeFs;

  @override
  void dispose() {
    _ticker.dispose();
    _speech.stop();
    _tts.stop();
    _presenceSub?.cancel();
    if (_disposeUid != null && _presenceSub != null) _disposeFs?.doc('worldPresence/${_disposeUid}_$_device').delete().catchError((_) {});
    _focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _disposeUid = ref.read(currentUserProvider)?.uid;
    _disposeFs ??= ref.read(firestoreProvider);
    final touch = MediaQuery.sizeOf(context).width < 900;
    final cfg = ref.watch(configProvider);
    _uni = cfg.universe;
    _event = '${_uni['event'] ?? 'auto'}';
    _cartCount = ref.watch(cartCountProvider);
    if (ref.watch(currentUserProvider) != null && !_gameStarted) WidgetsBinding.instance.addPostFrameCallback((_) => _startGame());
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
                  if (_profile != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('⭐ ${_profile!['points']}  ·  🔥 ${(_profile!['quests'] as List).where((q) => (q as Map)['done'] == true).length}/${(_profile!['quests'] as List).length} quests', style: const TextStyle(color: Color(0xFFFDE68A), fontWeight: FontWeight.w800, fontSize: 12, shadows: [Shadow(color: Colors.black, blurRadius: 4)])),
                    ),
                  if (_uni['multiplayer'] != false)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        _presenceError != null ? '⚠ Multiplayer: $_presenceError' : _presenceSub == null ? '👥 Sign in to see other readers' : '👥 ${_ghosts.length + 1} online on this page',
                        style: const TextStyle(color: Color(0xFF7DD3FC), fontWeight: FontWeight.w800, fontSize: 12, shadows: [Shadow(color: Colors.black, blurRadius: 4)]),
                      ),
                    ),
                  Text(widget.title, style: TextStyle(color: Colors.white, fontSize: touch ? 16 : 22, fontWeight: FontWeight.w900, shadows: const [Shadow(color: Color(0xAA000000), blurRadius: 8)])),
                  Text(touch ? 'Joystick to move · tap a portal · 🎤 say "go to search"' : 'WASD walk · Shift run · Space jump (×2 hover) · Enter open · V talk · C camera · Q/E turn · G game menu',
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
                if (_ghosts.isNotEmpty || _presenceSub != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      for (var i = 1; i < _emojis.length; i++)
                        Padding(padding: const EdgeInsets.only(left: 4), child: _HudChip(label: _emojis[i], tooltip: 'Wave to other readers', onTap: () => _sendEmoji(i))),
                    ]),
                  ),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  if (touch) ...[
                    _HudChip(icon: Icons.keyboard_double_arrow_up_rounded, tooltip: 'Jump (twice = hover)', onTap: _jump),
                    const SizedBox(width: 6),
                  ],
                  _HudChip(icon: Icons.videocam_rounded, tooltip: 'Camera: ${const ['Chase', 'Overhead', 'Cinematic'][_camMode]}', onTap: () => setState(() => _camMode = (_camMode + 1) % 3)),
                  const SizedBox(width: 6),
                  _HudChip(label: _urdu ? 'اردو' : 'EN', tooltip: 'Voice language', onTap: () {
                    setState(() => _urdu = !_urdu);
                    _savePref('world_urdu', _urdu);
                  }),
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
            Positioned(left: 16, top: touch ? 64 : 78, child: Row(children: [
              _HudChip(icon: Icons.sports_esports_rounded, tooltip: 'Game menu (G)', label: null, onTap: _openMenu),
              const SizedBox(width: 6),
              _HudChip(icon: Icons.smart_toy_rounded, tooltip: 'Librarian – help me read a book', label: null, onTap: () => showLibrarian(context, ref)),
            ])),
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
  _Cam(this.cx, this.cz, this.size, {int mode = 0, double yaw = 0})
      : h = const [7.5, 20.0, 4.2][mode],
        back = const [11.0, 7.0, 9.5][mode],
        pitch = const [0.5, 1.12, 0.3][mode],
        _yc = math.cos(yaw),
        _ys = math.sin(yaw) {
    _sp = math.sin(pitch);
    _cp = math.cos(pitch);
  }
  final double cx, cz;
  final Size size;
  final double h, back, pitch, _yc, _ys;
  late final double _sp, _cp;

  /// Returns (screen offset, depth) or null when behind the camera.
  (Offset, double)? p(double x, double y, double z) {
    final x0 = x - cx, z0 = z - cz;
    final dx = x0 * _yc - z0 * _ys, dy = y - h, dz = x0 * _ys + z0 * _yc - back;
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
    final cam = _Cam(w._camX, w._camZ, size, mode: w._camMode, yaw: w._yaw);
    final lowQ = w._lowQ;
    final hour = DateTime.now().hour;
    final night = hour >= 19 || hour < 6;
    final ev = w._event == 'auto' ? (night ? 'aurora' : ((w._time ~/ 90) % 3 == 0 && w._time % 90 < 14 ? 'meteor' : 'none')) : w._event;
    final t = w._time;
    // ---- Universe: deep space, nebula clouds, a turning spiral galaxy,
    // parallax star layers, a ringed planet, shooting stars, and a glass
    // star-bridge floor the walker moves on.
    final horizon = cam.p(w._camX, 0, w._camZ - 400)?.$1.dy ?? size.height * 0.3;
    final all = Offset.zero & size;
    canvas.drawRect(all, Paint()..color = night ? const Color(0xFF02030A) : const Color(0xFF070B22));
    if (ev == 'gold') canvas.drawRect(all, Paint()..shader = RadialGradient(center: const Alignment(0, -0.6), radius: 1.2, colors: [const Color(0x55F59E0B), const Color(0x00F59E0B)]).createShader(all));
    // nebula blobs (radial gradients – cheap, no blur)
    for (final n in lowQ ? const <(double, double, double, Color)>[] : _nebulae) {
      final c = Offset(((n.$1 - w._camX * 0.002) % 1.2 - 0.1) * size.width, n.$2 * size.height);
      final r = size.height * n.$3 * (1 + 0.04 * math.sin(t * 0.3 + n.$1 * 9));
      canvas.drawCircle(c, r, Paint()..shader = RadialGradient(colors: [n.$4.withValues(alpha: 0.42), n.$4.withValues(alpha: 0.12), n.$4.withValues(alpha: 0)], stops: const [0, 0.5, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
    }
    // spiral galaxy
    final gc = Offset(size.width * 0.28 - w._camX * 0.8, horizon * 0.42);
    final gr = size.height * 0.22;
    final dot = Paint();
    for (final st in w._gfx == 0 ? _galaxy.take(50) : w._gfx == 1 ? _galaxy.take(120) : _galaxy) {
      final ang = st.$1 + t * 0.05;
      final rr = st.$2 * gr;
      final pp = gc + Offset(math.cos(ang) * rr, math.sin(ang) * rr * 0.38);
      dot.color = Color.lerp(const Color(0xFFFFE9C4), colors[1], st.$2)!.withValues(alpha: 0.9 - st.$2 * 0.6);
      canvas.drawCircle(pp, 0.6 + (1 - st.$2) * 1.3, dot);
    }
    canvas.drawCircle(gc, gr * 0.09, Paint()..shader = RadialGradient(colors: [const Color(0xFFFFF7E0), const Color(0x00FFF7E0)]).createShader(Rect.fromCircle(center: gc, radius: gr * 0.2)));
    // stars – three parallax layers, twinkling
    final star = Paint();
    for (final s0 in w._gfx == 0 ? _stars.take(40) : w._gfx == 1 ? _stars.take(80) : w._gfx == 3 ? [..._stars, ..._stars.map((e) => ((e.$1 + 0.5) % 1, (e.$2 + 0.37) % 1, e.$3 * 0.6, e.$4 + 1, e.$5))] : _stars) {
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
    // cosmic events
    if (ev == 'meteor' || ev == 'gold') {
      for (var i = 0; i < (lowQ ? 4 : 9); i++) {
        final ph = ((t * 0.7 + i * 0.37) % 1);
        final sx = size.width * ((i * 0.23 + 0.05) % 1), sy = horizon * (0.05 + (i % 3) * 0.08);
        final head = Offset(sx + ph * size.width * 0.3, sy + ph * horizon * 0.5);
        final tail = head - Offset(size.width * 0.05, horizon * 0.08);
        canvas.drawLine(head, tail, Paint()..strokeWidth = 2..shader = LinearGradient(colors: [ev == 'gold' ? const Color(0xFFFDE68A) : Colors.white, Colors.transparent]).createShader(Rect.fromPoints(head, tail)));
      }
    }
    if (ev == 'aurora') {
      for (var b = 0; b < (lowQ ? 1 : 3); b++) {
        final path = Path()..moveTo(0, horizon * 0.55);
        for (var x = 0.0; x <= size.width; x += 24) {
          path.lineTo(x, horizon * (0.35 + b * 0.08) + math.sin(x / size.width * 7 + t * 0.6 + b) * horizon * 0.06);
        }
        path
          ..lineTo(size.width, horizon * 0.75)
          ..lineTo(0, horizon * 0.75)
          ..close();
        final c = [const Color(0xFF34D399), const Color(0xFF22D3EE), const Color(0xFFA78BFA)][b];
        canvas.drawPath(path, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [c.withValues(alpha: 0.32), c.withValues(alpha: 0)]).createShader(Rect.fromLTWH(0, horizon * 0.25, size.width, horizon * 0.5)));
      }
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
    for (final d in lowQ ? const <(double, double, double)>[] : w._dust) {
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
    for (final tr in lowQ ? w._trees.where((e) => e.$3 < 0.5 || e.$1.round().isEven) : w._trees) {
      final p = cam.p(tr.$1, 0, tr.$2);
      if (p == null || p.$1.dx < -200 || p.$1.dx > size.width + 200) continue;
      drawables.add((p.$2, () => _tree(canvas, cam, tr.$1, tr.$2, tr.$3, t)));
    }
    for (final tr0 in (w._profile?['treasures'] as List?) ?? const []) {
      final tr = tr0 as Map;
      if (tr['found'] == true) continue;
      final tx = (tr['x'] as num).toDouble(), tz = (tr['z'] as num).toDouble();
      final p = cam.p(tx, 1.3, tz);
      if (p == null) continue;
      drawables.add((p.$2, () => _treasure(canvas, cam, tx, tz, t)));
    }
    for (final g in w._ghosts.values) {
      final p = cam.p(g.x, 0, g.z);
      if (p == null) continue;
      drawables.add((p.$2, () => _ghost(canvas, cam, g, t)));
    }
    final rp = cam.p(w._x, 0, w._z);
    if (rp != null && (w._warp < 0.35 || w._warp > 0.65) && w._cartCount > 0) drawables.add((rp.$2 + 0.4, () => _cartBooks(canvas, cam, t)));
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
    // discount meteor: a falling star above books on sale (20 % or more)
    final b = s.item.book;
    if (b != null && b.discountPercent >= 20 && base != null) {
      final ph = ((t * 0.45 + s.x * 0.13) % 1);
      final p = cam.p(s.x + 0.6 - ph * 1.2, 6 - ph * 2.4, s.z);
      if (p != null) {
        final k = cam.scale(p.$2);
        final tail = cam.p(s.x + 1.2 - ph * 1.2, 7.2 - ph * 2.4, s.z);
        if (tail != null) canvas.drawLine(p.$1, tail.$1, Paint()..strokeWidth = math.max(1.5, k * 0.06)..shader = LinearGradient(colors: [const Color(0xFFFDE68A), const Color(0x00FDE68A)]).createShader(Rect.fromPoints(p.$1, tail.$1)));
        canvas.drawCircle(p.$1, math.max(2.5, k * 0.1) * (1 - ph * 0.5), Paint()..color = const Color(0xFFFFF7CC).withValues(alpha: 1 - ph * 0.6));
      }
    }
  }

  void _treasure(Canvas canvas, _Cam cam, double x, double z, double t) {
    final p = cam.p(x, 1.3 + math.sin(t * 2 + x) * 0.25, z)!;
    final k = cam.scale(p.$2);
    final r = math.max(5.0, k * 0.45);
    canvas.drawCircle(p.$1, r * 2.2, Paint()..shader = RadialGradient(colors: [const Color(0x88FDE047), const Color(0x00FDE047)]).createShader(Rect.fromCircle(center: p.$1, radius: r * 2.2)));
    final path = Path();
    for (var i = 0; i < 10; i++) {
      final a = -math.pi / 2 + i * math.pi / 5 + t * 1.5;
      final rr = i.isEven ? r : r * 0.45;
      final pt = p.$1 + Offset(math.cos(a) * rr, math.sin(a) * rr);
      i == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = const Color(0xFFFACC15));
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = Colors.white);
  }

  /// Books in the cart float in a ring behind the walker.
  void _cartBooks(Canvas canvas, _Cam cam, double t) {
    final n = math.min(8, w._cartCount);
    for (var i = 0; i < n; i++) {
      final a = t * 1.2 + i * math.pi * 2 / n;
      final p = cam.p(w._x + math.cos(a) * 0.9, w._y + 1.9 + math.sin(t * 2 + i) * 0.12, w._z + 0.5 + math.sin(a) * 0.35);
      if (p == null) continue;
      final k = cam.scale(p.$2);
      final r = Rect.fromCenter(center: p.$1, width: k * 0.22, height: k * 0.3);
      canvas.save();
      canvas.translate(p.$1.dx, p.$1.dy);
      canvas.rotate(math.sin(a) * 0.4);
      canvas.translate(-p.$1.dx, -p.$1.dy);
      canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(k * 0.03)), Paint()..color = colors[i % 3]);
      canvas.drawRect(Rect.fromLTWH(r.left, r.top, k * 0.035, r.height), Paint()..color = Colors.black26);
      canvas.restore();
    }
  }

  /// Another reader in the universe: a small hologram robot with a name tag.
  void _ghost(Canvas canvas, _Cam cam, _Ghost g, double t) {
    final base = cam.p(g.x, 0, g.z)!;
    final k = cam.scale(base.$2);
    if (k < 4) return;
    final col = _armourColors[g.color % _armourColors.length];
    final body = cam.p(g.x, 1.0 + math.sin(t * 3 + g.x) * 0.08, g.z)!.$1;
    canvas.drawOval(Rect.fromCenter(center: base.$1, width: k * 0.7, height: k * 0.18), Paint()..color = const Color(0x55000000));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: body, width: k * 0.42, height: k * 0.62), Radius.circular(k * 0.15)), Paint()..color = col.withValues(alpha: 0.85));
    final head = body.translate(0, -k * 0.5);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: head, width: k * 0.38, height: k * 0.3), Radius.circular(k * 0.12)), Paint()..color = const Color(0xFFE2E8F0));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: head, width: k * 0.28, height: k * 0.1), Radius.circular(k * 0.05)), Paint()..color = const Color(0xFF0B1120));
    canvas.drawCircle(head, k * 0.03, Paint()..color = col);
    final tp = TextPainter(text: TextSpan(text: g.name, style: TextStyle(color: Colors.white, fontSize: (k * 0.2).clamp(9.0, 13.0), fontWeight: FontWeight.w700, shadows: const [Shadow(color: Colors.black, blurRadius: 3)])), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset(head.dx - tp.width / 2, head.dy - k * 0.42 - tp.height));
    if (g.emoji > 0 && g.emoji < _emojis.length) {
      final ep = TextPainter(text: TextSpan(text: _emojis[g.emoji], style: TextStyle(fontSize: (k * 0.4).clamp(14.0, 28.0))), textDirection: TextDirection.ltr)..layout();
      ep.paint(canvas, Offset(head.dx + k * 0.2, head.dy - k * 0.6 - ep.height));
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
    final g0 = cam.p(w._x, 0, w._z)!;
    final g = cam.p(w._x, w._y, w._z) ?? g0;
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
    final lift = (1 - w._y / 6).clamp(0.4, 1.0);
    canvas.drawOval(Rect.fromCenter(center: g0.$1, width: u * 0.75 * lift, height: u * 0.2 * lift), Paint()..color = Color.fromRGBO(0, 0, 0, 0.33 * lift));
    canvas.save();
    canvas.translate(g.$1.dx, g.$1.dy - bounce);
    if (side) canvas.scale(w._face < 0 ? -1 : 1, 1);

    // mech: brushed-steel armour, dark joints, glowing accents
    final skin = mech ? const Color(0xFFCBD5E1) : const Color(0xFFE0A87E), skinDark = mech ? const Color(0xFF94A3B8) : const Color(0xFFC68A62);
    final armour = _armourColors[w._armour % _armourColors.length];
    final shirt = mech ? armour : const Color(0xFF2563EB), shirtDark = mech ? Color.lerp(armour, Colors.black, 0.35)! : const Color(0xFF1E40AF);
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
    if (mech) _mechParts(canvas, g.$1.translate(0, -bounce), u, t, side, back, run || w._hover > 0 || w._vy > 1);
    // sleeping: Zzz rising above the head
    if (w.mood == 'sleep') {
      for (var i = 0; i < 3; i++) {
        final ph = ((t * 0.5 + i / 3) % 1);
        final zp = TextPainter(text: TextSpan(text: 'z', style: TextStyle(color: Colors.white.withValues(alpha: 1 - ph), fontSize: u * (0.18 + ph * 0.2), fontWeight: FontWeight.w900)), textDirection: TextDirection.ltr)..layout();
        zp.paint(canvas, g.$1.translate(u * (0.25 + ph * 0.35), -u * (2.0 + ph * 0.6)));
      }
    }
    if (w.mood == 'happy') {
      for (var i = 0; i < 5; i++) {
        final a = t * 3 + i * 1.26;
        canvas.drawCircle(g.$1.translate(math.cos(a) * u * 0.55, -u * 1.9 + math.sin(a) * u * 0.18), u * 0.03, Paint()..color = colors[i % 3]);
      }
    }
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
      final m = w.mood;
      if (m == 'normal' || side) {
        final scan = (math.sin(t * 3) * 0.5 + 0.5) * visor.width;
        canvas.drawRect(Rect.fromLTWH(visor.left + scan - u * 0.02, visor.top + u * 0.015, u * 0.04, visor.height - u * 0.03), Paint()..color = glow);
      } else {
        // mood eyes on the visor
        final eye = Paint()..style = PaintingStyle.stroke..strokeWidth = u * 0.022..strokeCap = StrokeCap.round..color = m == 'sad' ? const Color(0xFF93C5FD) : glow;
        for (final ex in [-0.06, 0.06]) {
          final c = visor.center.translate(ex * u, 0);
          final r = Rect.fromCenter(center: c, width: u * 0.07, height: u * 0.05);
          if (m == 'happy') canvas.drawArc(r.translate(0, u * 0.012), math.pi, math.pi, false, eye);
          if (m == 'sad') canvas.drawArc(r.translate(0, -u * 0.012), 0, math.pi, false, eye);
          if (m == 'sleep') canvas.drawLine(c.translate(-u * 0.03, 0), c.translate(u * 0.03, 0), eye);
        }
        if (m == 'sad') canvas.drawCircle(visor.center.translate(u * 0.08, visor.height * 0.7), u * 0.018, Paint()..color = const Color(0xFF93C5FD));
      }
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


const _emojis = ['', '👋', '😀', '❤️', '👍', '📚', '🎉'];
const _armourColors = [Color(0xFFE2E8F0), Color(0xFF60A5FA), Color(0xFFF472B6), Color(0xFF34D399), Color(0xFFFBBF24), Color(0xFFF87171), Color(0xFFA78BFA), Color(0xFF1F2937)];
/// Lifetime points needed for each armour colour (first four are free).
const _armourCost = [0, 0, 0, 0, 100, 250, 500, 1000];

class _Ghost {
  _Ghost(this.x, this.z) : tx = x, tz = z;
  double x, z, tx, tz;
  String name = '';
  int color = 0, emoji = 0, t = 0;
}

/// Game menu: quests, points & rewards, leaderboard, robot colours and settings.
class _GameMenu extends ConsumerStatefulWidget {
  const _GameMenu({required this.state});
  final _RobotWorldState state;
  @override
  ConsumerState<_GameMenu> createState() => _GameMenuState();
}

class _GameMenuState extends ConsumerState<_GameMenu> {
  bool _busy = false;
  String? _msg;
  _RobotWorldState get w => widget.state;

  Future<void> _redeem() async {
    setState(() => _busy = true);
    try {
      final r = Map<String, dynamic>.from(await callFn(ref.read(functionsProvider), 'redeemPoints') as Map);
      w._profile = r;
      setState(() => _msg = 'Your coupon: ${r['code']} – use it in the cart');
      await Clipboard.setData(ClipboardData(text: '${r['code']}'));
    } catch (e) {
      setState(() => _msg = AppException.from(e).message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = w._profile;
    const white = TextStyle(color: Colors.white);
    final t = Theme.of(context).textTheme;
    final lifetime = (p?['lifetime'] as num?)?.toInt() ?? 0;
    Widget h(String s) => Padding(padding: const EdgeInsets.only(top: 16, bottom: 6), child: Text(s, style: t.titleMedium?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)));
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      builder: (context, sc) => ListView(controller: sc, padding: const EdgeInsets.fromLTRB(20, 12, 20, 32), children: [
        Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(2)))),
        const SizedBox(height: 10),
        Text('⭐ ${p?['points'] ?? 0} points', style: t.headlineSmall?.copyWith(color: const Color(0xFFFDE68A), fontWeight: FontWeight.w900)),
        if (p == null) const Text('Sign in to collect points.', style: white),
        if (p != null && p['quests_enabled'] == true) ...[
          h('Quests'),
          for (final q0 in (p['quests'] as List))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon((q0 as Map)['done'] == true ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded, color: q0['done'] == true ? const Color(0xFF34D399) : Colors.white54),
              title: Text('${q0['title']}${q0['progress'] != null ? '  (${q0['progress']}/3)' : ''}', style: white),
            ),
          Text('Hidden stars today: ${(p['treasures'] as List).where((x) => (x as Map)['found'] == true).length}/3 – look for golden stars in the universe.', style: const TextStyle(color: Colors.white70)),
          h('Rewards'),
          Text('${p['reward_cost']} points → ${p['reward_percent']}% off coupon (only for you, 30 days).', style: white),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _busy || ((p['points'] as num?) ?? 0) < ((p['reward_cost'] as num?) ?? 1) ? null : _redeem,
            icon: const Icon(Icons.redeem_rounded),
            label: const Text('Get coupon'),
          ),
          if (_msg != null) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(_msg!, style: const TextStyle(color: Color(0xFFFDE68A), fontWeight: FontWeight.w700))),
          for (final c in ((p['coupons'] as List?) ?? const [])) Text('• ${(c as Map)['code']} – ${c['percent']}% off', style: const TextStyle(color: Colors.white70)),
        ],
        if (p != null && p['leaderboard_enabled'] == true) ...[
          h('Leaderboard'),
          StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
            stream: ref.read(firestoreProvider).collection('leaderboard').orderBy('lifetime', descending: true).limit(10).snapshots(),
            builder: (context, snap) {
              final docs = snap.data?.docs ?? const [];
              if (docs.isEmpty) return const Text('No readers yet – be the first!', style: TextStyle(color: Colors.white70));
              return Column(children: [
                for (final (i, d) in docs.indexed)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Text(['🥇', '🥈', '🥉'].elementAtOrNull(i) ?? '${i + 1}.', style: const TextStyle(fontSize: 18, color: Colors.white)),
                    title: Text('${d.data()['name']}', style: white),
                    trailing: Text('${d.data()['lifetime']} ⭐', style: const TextStyle(color: Color(0xFFFDE68A))),
                  ),
              ]);
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: p['on_leaderboard'] == true,
            title: const Text('Show my first name on the leaderboard', style: white),
            onChanged: (v) async {
              await callFn(ref.read(functionsProvider), 'worldSetLeaderboard', {'show': v});
              setState(() => p['on_leaderboard'] = v);
            },
          ),
        ],
        h('Robot colour'),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (var i = 0; i < _armourColors.length; i++)
            Tooltip(
              message: lifetime >= _armourCost[i] ? 'Use this colour' : 'Unlocks at ${_armourCost[i]} lifetime points',
              child: InkWell(
                onTap: lifetime >= _armourCost[i]
                    ? () {
                        w.setState(() => w._armour = i);
                        w._savePref('world_armour', i);
                        setState(() {});
                      }
                    : null,
                child: CircleAvatar(
                  radius: 20,
                  backgroundColor: _armourColors[i],
                  child: w._armour == i
                      ? const Icon(Icons.check_rounded, color: Colors.black)
                      : lifetime < _armourCost[i]
                          ? const Icon(Icons.lock_rounded, size: 16, color: Colors.black54)
                          : null,
                ),
              ),
            ),
        ]),
        h('Settings'),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: w._battery,
          title: const Text('Battery saver (30 FPS)', style: white),
          onChanged: (v) {
            w.setState(() => w._battery = v);
            w._savePref('world_battery', v);
            setState(() {});
          },
        ),
        const Padding(padding: EdgeInsets.only(top: 6, bottom: 6), child: Text('Graphics quality (set automatically – change any time)', style: TextStyle(color: Colors.white70))),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Low')),
            ButtonSegment(value: 1, label: Text('Medium')),
            ButtonSegment(value: 2, label: Text('High')),
            ButtonSegment(value: 3, label: Text('Ultra')),
          ],
          selected: {w._gfx},
          onSelectionChanged: (v) {
            w.setState(() {
              w._gfx = v.first;
              w._qualityLocked = true;
              if (w._gfx == 0) w._battery = true;
            });
            w._savePref('world_gfx', v.first);
            setState(() {});
          },
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: w._talk,
          title: const Text('Robot voice', style: white),
          onChanged: (v) {
            w.setState(() => w._talk = v);
            w._savePref('world_talk', v);
            setState(() {});
          },
        ),
        const SizedBox(height: 6),
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('Chase'), icon: Icon(Icons.directions_run_rounded)),
            ButtonSegment(value: 1, label: Text('Overhead'), icon: Icon(Icons.map_rounded)),
            ButtonSegment(value: 2, label: Text('Cinematic'), icon: Icon(Icons.movie_rounded)),
          ],
          selected: {w._camMode},
          onSelectionChanged: (v) {
            w.setState(() => w._camMode = v.first);
            setState(() {});
          },
        ),
      ]),
    );
  }
}
