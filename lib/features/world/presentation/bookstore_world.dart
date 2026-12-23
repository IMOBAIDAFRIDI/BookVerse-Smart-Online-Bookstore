import '../../../core/config/texts.dart';
import '../../../core/web/splash.dart';
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/widgets/book_cover.dart';
import '../../catalog/data/catalog_repository.dart';
import '../../catalog/domain/book.dart';
import '../../home/presentation/librarian_flow.dart';
import '../../library/data/library_repository.dart';
import '../../library/presentation/reading_scenes.dart';
import '../../social/avatar.dart';
import '../../social/social_screens.dart' show myProfileProvider;
import '../domain/bookstores.dart';
import '../../auth/data/auth_repository.dart' show isAdminProvider;
import '../../library/presentation/reading_companion.dart' show AmbienceScope;
import 'library_counter.dart';
import 'library_target.dart';
import 'real_library.dart';

// =====================================================================================
// Gallery of the ten bookstores  (/stores)
// =====================================================================================
class BookstoresScreen extends ConsumerWidget {
  const BookstoresScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(isAdminProvider)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted) context.replace(libraryRoute(ref));
      });
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _gallery(context);
  }

  Widget _gallery(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('3D Bookstores'),
      actions: [
        TextButton.icon(onPressed: () => context.push('/universe/station'), icon: const Icon(Icons.rocket_launch_rounded), label: const Text('Orbital (3D)')),
        TextButton.icon(onPressed: () => context.push('/universe/dome'), icon: const Icon(Icons.public_rounded), label: const Text('Glass Dome (3D)')),
        TextButton.icon(onPressed: () => context.push('/universe/station?view=360'), icon: const Icon(Icons.panorama_photosphere_rounded), label: const Text('360°')),
      ],
    ),
    body: LayoutBuilder(
      builder: (context, box) {
        final cols = (box.maxWidth / 320).floor().clamp(1, 4);
        return GridView.builder(
          padding: const EdgeInsets.all(16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: cols, mainAxisSpacing: 16, crossAxisSpacing: 16, childAspectRatio: 1.05),
          itemCount: bookstores.length,
          itemBuilder: (context, i) {
            final s = bookstores[i];
            return Semantics(
              button: true,
              label: '${s.name}. ${s.tagline}',
              child: Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => context.push('/stores/${s.id}'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: RealLibraryPainter(
                              scene: LibraryScene(s),
                              cam: () => (x: s.start.$1 + .5, y: s.start.$2 + .5, yaw: -math.pi / 2, eye: 1.62),
                              stock: const {},
                              highlight: () => null,
                              detail: 1,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(s.name, style: Theme.of(context).textTheme.titleMedium),
                            Text(s.tagline, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}

// =====================================================================================
// One walkable bookstore  (/stores/:id)
// =====================================================================================
class BookstoreScreen extends ConsumerStatefulWidget {
  const BookstoreScreen({super.key, required this.id, this.guided = false, this.asHome = false});
  final String id;
  /// Shown as the home page (no back button).
  final bool asHome;

  /// Arrived with the librarian: walk to a chair, sit and ask what to read.
  final bool guided;
  @override
  ConsumerState<BookstoreScreen> createState() => _BookstoreState();
}

enum _Near { none, shelf, chair, desk, exit }

class _BookstoreState extends ConsumerState<BookstoreScreen> with SingleTickerProviderStateMixin {
  late final Bookstore s = bookstoreById(widget.id) ?? bookstores.first;
  late final Ticker _ticker = createTicker(_tick);
  final _focus = FocusNode(debugLabel: 'bookstore');
  final _keys = <LogicalKeyboardKey>{};
  final _repaint = ValueNotifier<int>(0);
  late double _x = s.start.$1 + .5, _y = s.start.$2 + .5;
  double _face = 1, _walk = 0, _time = 0;
  List<(int, int)> _path = const [];
  Duration _last = Duration.zero;
  bool _seated = false;
  _Near _near = _Near.none;
  (int, int)? _nearTile;
  int _gfx = 2;
  Size _size = Size.zero;

  /// First-person "real library" view (default) or the isometric overview.
  bool _fp = true;

  /// facing north (towards the shelves) at the entrance
  double _yaw = -math.pi / 2;
  late final LibraryScene _scene = LibraryScene(s);
  ({double x, double y, double yaw, double eye}) _cam() {
    // behind and above the reader's own robot, pulled in if a wall is in the way
    var back = _seated ? 1.9 : 3.0;
    var cx = _x - math.cos(_yaw) * back, cy = _y - math.sin(_yaw) * back;
    while (back > .3 && s.at(cx.floor(), cy.floor()) == '#') {
      back -= .2;
      cx = _x - math.cos(_yaw) * back;
      cy = _y - math.sin(_yaw) * back;
    }
    return (x: cx, y: cy, yaw: _yaw, eye: _seated ? 1.9 : 2.3);
  }

  double? _dragX;

  /// shelf tile -> (category label, books)
  Map<(int, int), (String, List<Book>)> _stock = const {};

  @override
  void initState() {
    super.initState();
    _ticker.start();
    SharedPreferences.getInstance().then((p) {
      if (mounted) {
        setState(() {
          _gfx = (p.getInt('world_gfx') ?? 2).clamp(0, 3);
          _fp = ref.read(isAdminProvider) ? (p.getBool('library_fp') ?? libraryWalkView(ref)) : libraryWalkView(ref);
        });
      }
    });
    if (widget.guided) {
      // the librarian leads the reader to the nearest reading chair
      final from = (_x.floor(), _y.floor());
      List<(int, int)>? best;
      for (final c in s.tilesOf('C')) {
        final p = findPath(s, from, c);
        if (p != null && (best == null || p.length < best.length)) best = p;
      }
      if (best != null) _path = best;
    }
  }

  // ---- the librarian robot: stands behind the desk, walks to shelves and brings books
  late double _lx = _libHome.$1 + .5, _ly = _libHome.$2 + .5, _lwalk = 0;
  List<(int, int)> _lpath = const [];
  bool _lcarry = false;
  VoidCallback? _lafter;
  (int, int) get _libHome {
    final d = s.tilesOf('D');
    if (d.isEmpty) return s.start;
    for (final (dx, dy) in const [(-1, 0), (0, -1), (1, 0), (0, 1)]) {
      if (s.walkable(d.first.$1 + dx, d.first.$2 + dy)) return (d.first.$1 + dx, d.first.$2 + dy);
    }
    return d.first;
  }

  void _libGo((int, int) target, VoidCallback after) {
    final p = findPath(s, (_lx.floor(), _ly.floor()), target);
    _lpath = p ?? const [];
    _lafter = after;
    if (p == null || p.isEmpty) {
      _lafter = null;
      after();
    }
  }

  /// Librarian fetches [b] from its shelf and brings it to the reader, then [then] runs.
  void _fetchThen(Book b, VoidCallback then) {
    final shelf = _stock.entries.where((e) => e.value.$2.any((x) => x.id == b.id)).map((e) => e.key).firstOrNull ?? s.shelves.firstOrNull;
    if (shelf == null) return then();
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The librarian is fetching your book…'), duration: Duration(seconds: 3)));
    _libGo(shelf, () {
      _lcarry = true;
      _libGo(_besideReader(), () {
        _lcarry = false;
        if (mounted) then();
        _libGo(_libHome, () {});
      });
    });
  }

  /// The five steps with the librarian. When the reader is seated the robot first walks to
  /// their table; at the desk it is already there.
  bool _serving = false;
  Future<void> _serve({bool come = false}) async {
    if (_serving) return;
    _serving = true;
    try {
      if (come) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(bvT('Please make yourself comfortable – the librarian is coming to your table.')), duration: const Duration(seconds: 3)));
        final arrived = Completer<void>();
        _libGo(_besideReader(), arrived.complete);
        await arrived.future.timeout(const Duration(seconds: 25), onTimeout: () {});
        if (!mounted || !_seated) {
          if (mounted) _libGo(_libHome, () {});
          return;
        }
      }
      final v = await runLibraryService(context, ref, storeName: s.name, onScene: (sc) => _env = sc);
      if (!mounted) return;
      if (v == null) {
        _libGo(_libHome, () {});
        return;
      }
      _fetchThen(v.book, () => openLibraryBook(context, ref, (book: v.book, scene: v.scene ?? ReadingScene.byId(s.scene), buy: v.buy), storeName: s.name));
    } finally {
      _serving = false;
    }
  }

  ReadingScene? _env;
  void _guideAsk() => _serve(come: _seated);

  /// A free tile next to the reader (never on top of them).
  (int, int) _besideReader() {
    final x = _x.floor(), y = _y.floor();
    for (final (dx, dy) in const [(-1, 0), (1, 0), (0, 1), (0, -1), (-1, 1), (1, 1), (-1, -1), (1, -1)]) {
      final t = (x + dx, y + dy);
      if (s.walkable(t.$1, t.$2) && s.at(t.$1, t.$2) != 'C') return t;
    }
    return (x, y);
  }

  @override
  void dispose() {
    _ticker.dispose();
    _focus.dispose();
    _repaint.dispose();
    super.dispose();
  }

  void _stockShelves(List<Book> books) {
    if (_stock.isNotEmpty || books.isEmpty) return;
    final byCat = <String, List<Book>>{};
    for (final b in books) {
      byCat.putIfAbsent(b.categories.isEmpty ? 'More books' : b.categories.first, () => []).add(b);
    }
    final cats = byCat.entries.toList()..sort((a, b) => b.value.length.compareTo(a.value.length));
    // group shelf tiles into runs (8-connected) so a whole wall shows one subject
    final left = s.shelves.toSet();
    final runs = <List<(int, int)>>[];
    while (left.isNotEmpty) {
      final run = <(int, int)>[];
      final q = [left.first];
      left.remove(q.first);
      while (q.isNotEmpty) {
        final t = q.removeLast();
        run.add(t);
        for (var dx = -1; dx <= 1; dx++) {
          for (var dy = -1; dy <= 1; dy++) {
            final n = (t.$1 + dx, t.$2 + dy);
            if (left.remove(n)) q.add(n);
          }
        }
      }
      runs.add(run..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2));
    }
    final out = <(int, int), (String, List<Book>)>{};
    for (var r = 0; r < runs.length; r++) {
      final c = cats[r % cats.length];
      final per = math.max(4, (c.value.length / runs[r].length).ceil());
      for (var i = 0; i < runs[r].length; i++) {
        final from = (i * per) % c.value.length;
        out[runs[r][i]] = (c.key, [for (var k = 0; k < per && k < c.value.length; k++) c.value[(from + k) % c.value.length]]);
      }
    }
    _stock = out;
  }

  bool _free(double x, double y) {
    const r = .22;
    for (final (dx, dy) in const [(-r, -r), (r, -r), (-r, r), (r, r)]) {
      if (!s.walkable((x + dx).floor(), (y + dy).floor())) return false;
    }
    return true;
  }

  void _tick(Duration now) {
    final dt = ((now - _last).inMicroseconds / 1e6).clamp(0.0, 0.05);
    _last = now;
    _time += dt;
    var mx = 0.0, my = 0.0;
    if (_fp && !_seated) {
      final fwd =
          (_keys.contains(LogicalKeyboardKey.arrowUp) || _keys.contains(LogicalKeyboardKey.keyW) ? 1 : 0) -
          (_keys.contains(LogicalKeyboardKey.arrowDown) || _keys.contains(LogicalKeyboardKey.keyS) ? 1 : 0);
      final strafe = (_keys.contains(LogicalKeyboardKey.keyD) ? 1 : 0) - (_keys.contains(LogicalKeyboardKey.keyA) ? 1 : 0);
      final turn = (_keys.contains(LogicalKeyboardKey.arrowRight) ? 1 : 0) - (_keys.contains(LogicalKeyboardKey.arrowLeft) ? 1 : 0);
      _yaw += turn * 2.2 * dt;
      if (fwd != 0 || strafe != 0) {
        _path = const [];
        mx = math.cos(_yaw) * fwd - math.sin(_yaw) * strafe;
        my = math.sin(_yaw) * fwd + math.cos(_yaw) * strafe;
      } else if (_path.isNotEmpty) {
        final t = _path.first;
        final dx = t.$1 + .5 - _x, dy = t.$2 + .5 - _y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < .08) {
          _path = _path.sublist(1);
          if (_path.isEmpty && s.at(t.$1, t.$2) == 'C') _sitDown();
        } else {
          // turn smoothly towards the next waypoint, then walk
          final want = math.atan2(dy, dx);
          var diff = (want - _yaw + math.pi) % (2 * math.pi) - math.pi;
          if (diff < -math.pi) diff += 2 * math.pi;
          _yaw += diff.clamp(-4 * dt, 4 * dt);
          if (diff.abs() < .6) {
            mx = dx / d;
            my = dy / d;
          }
        }
      }
    } else if (!_seated) {
      if (_keys.contains(LogicalKeyboardKey.arrowUp) || _keys.contains(LogicalKeyboardKey.keyW)) my -= 1;
      if (_keys.contains(LogicalKeyboardKey.arrowDown) || _keys.contains(LogicalKeyboardKey.keyS)) my += 1;
      if (_keys.contains(LogicalKeyboardKey.arrowLeft) || _keys.contains(LogicalKeyboardKey.keyA)) mx -= 1;
      if (_keys.contains(LogicalKeyboardKey.arrowRight) || _keys.contains(LogicalKeyboardKey.keyD)) mx += 1;
      if (mx != 0 || my != 0) {
        _path = const [];
      } else if (_path.isNotEmpty) {
        final t = _path.first;
        final dx = t.$1 + .5 - _x, dy = t.$2 + .5 - _y;
        final d = math.sqrt(dx * dx + dy * dy);
        if (d < .08) {
          _path = _path.sublist(1);
          if (_path.isEmpty && s.at(t.$1, t.$2) == 'C') _sitDown();
        } else {
          mx = dx / d;
          my = dy / d;
        }
      }
    }
    // librarian movement
    if (_lpath.isNotEmpty) {
      final t = _lpath.first;
      final dx = t.$1 + .5 - _lx, dy = t.$2 + .5 - _ly, d = math.sqrt(dx * dx + dy * dy);
      final near = _lpath.length == 1 && (_x - (t.$1 + .5)).abs() + (_y - (t.$2 + .5)).abs() < .9; // stop beside the reader
      if (d < .08 || near) {
        _lpath = _lpath.sublist(1);
        if (_lpath.isEmpty) {
          final a = _lafter;
          _lafter = null;
          a?.call();
        }
      } else {
        _lx += dx / d * 2.2 * dt;
        _ly += dy / d * 2.2 * dt;
        _lwalk += dt * 9;
      }
    }
    final moving = mx != 0 || my != 0;
    if (moving) {
      final l = math.sqrt(mx * mx + my * my);
      final sp = 3.4 * dt / l;
      final nx = _x + mx * sp, ny = _y + my * sp;
      if (_free(nx, _y)) _x = nx;
      if (_free(_x, ny)) _y = ny;
      _walk += dt * 9;
      if ((mx - my).abs() > .01) _face = (mx - my) > 0 ? 1 : -1;
    }
    _updateNear();
    _repaint.value++;
  }

  void _updateNear() {
    final tx = _x.floor(), ty = _y.floor();
    var near = _Near.none;
    (int, int)? tile;
    if (s.at(tx, ty) == 'C') {
      near = _Near.chair;
      tile = (tx, ty);
    } else if (s.at(tx, ty) == 'E') {
      near = _Near.exit;
      tile = (tx, ty);
    } else {
      for (final (dx, dy) in const [(0, -1), (-1, 0), (1, 0), (0, 1)]) {
        final c = s.at(tx + dx, ty + dy);
        if (c == 'S') {
          near = _Near.shelf;
          tile = (tx + dx, ty + dy);
          break;
        }
        if (c == 'D') {
          near = _Near.desk;
          tile = (tx + dx, ty + dy);
        }
      }
    }
    if (near != _near || tile != _nearTile) {
      setState(() {
        _near = near;
        _nearTile = tile;
        if (near != _Near.chair) _seated = false;
      });
    }
  }

  void _sitDown() {
    final tx = _x.floor(), ty = _y.floor();
    if (s.at(tx, ty) != 'C') return;
    setState(() {
      _x = tx + .5;
      _y = ty + .5;
      _seated = true;
      _path = const [];
      _yaw = -math.pi / 2;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _guideAsk() : null);
  }

  void _interact() {
    switch (_near) {
      case _Near.shelf:
        _openShelf(_nearTile!);
      case _Near.chair:
        _seated ? setState(() => _seated = false) : _sitDown();
      case _Near.desk:
        _librarianDesk();
      case _Near.exit:
        if (!widget.asHome) context.pop();
      case _Near.none:
        break;
    }
  }

  // ----------------------------------------------------------------- iso projection
  double get _zoom => (_size.shortestSide / 520).clamp(0.7, 1.6);
  double get _tw => 64 * _zoom;
  double get _th => 32 * _zoom;
  Offset get _origin => Offset(_size.width / 2 - (_x - _y) * _tw / 2, _size.height * .55 - (_x + _y) * _th / 2);
  (int, int) _screenToTile(Offset p) {
    final o = p - _origin;
    final a = o.dx / (_tw / 2), b = o.dy / (_th / 2);
    return (((a + b) / 2).floor(), ((b - a) / 2).floor());
  }

  void _tapAt(Offset p) {
    _focus.requestFocus();
    final t = _fp ? (pickTile(p, _size, _cam(), s) ?? (-1, -1)) : _screenToTile(p);
    final c = s.at(t.$1, t.$2);
    final from = (_x.floor(), _y.floor());
    final path = findPath(s, from, t);
    if (path == null) return;
    setState(() {
      _seated = false;
      _path = path;
    });
    // tapping a shelf / desk walks there and then opens it
    if (c == 'S' || c == 'D' || c == 'C') {
      Future.doWhile(() async {
        await Future<void>.delayed(const Duration(milliseconds: 120));
        if (!mounted) return false;
        if (_path.isNotEmpty) return true;
        if (c == 'S' && (_x.floor() - t.$1).abs() <= 1 && (_y.floor() - t.$2).abs() <= 1) _openShelf(t);
        if (c == 'D') _librarianDesk();
        if (c == 'C' && _x.floor() == t.$1 && _y.floor() == t.$2) _sitDown();
        return false;
      });
    }
  }

  // ----------------------------------------------------------------- reading & shelves
  Future<void> _read(Book b) => openLibraryBook(context, ref, (book: b, scene: _env ?? ReadingScene.byId(s.scene), buy: false), storeName: s.name);

  /// Desk: with books in hand → counter; otherwise the librarian helps find one (read free or buy).
  Future<void> _librarianDesk() async {
    if (ref.read(libraryBasketProvider).isNotEmpty) {
      await showLibrarianCounter(context, ref, storeName: s.name);
      return;
    }
    await _serve();
  }

  void _walkToDesk() {
    final d = s.tilesOf('D');
    if (d.isEmpty) return;
    final path = findPath(s, (_x.floor(), _y.floor()), d.first);
    if (path == null) return;
    setState(() {
      _seated = false;
      _path = path;
    });
    Future.doWhile(() async {
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (!mounted) return false;
      if (_path.isNotEmpty) return true;
      _librarianDesk();
      return false;
    });
  }

  void _openShelf((int, int) t) {
    final st = _stock[t];
    if (st == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('The shelves are still being stocked – try again in a moment.')));
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .6,
        builder: (ctx, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.all(16),
          children: [
            Text('${st.$1} shelf', style: Theme.of(ctx).textTheme.titleLarge),
            Text('${s.name} · ${st.$2.length} books', style: Theme.of(ctx).textTheme.bodySmall),
            const SizedBox(height: 8),
            for (final b in st.$2) _bookTile(ctx, b),
          ],
        ),
      ),
    );
  }

  Widget _bookTile(BuildContext ctx, Book b) {
    final owns = ref.read(ownsPdfProvider(b.id));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: SizedBox(
        width: 40,
        height: 58,
        child: BookCover(url: b.coverUrl, title: b.title, radius: 4),
      ),
      title: Text(b.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text(b.authorLine, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Wrap(
        spacing: 4,
        children: [
          if (owns || b.freeRead)
            FilledButton.tonal(
              onPressed: () {
                Navigator.pop(ctx);
                _read(b);
              },
              child: Text(owns ? 'Read here' : 'Read free'),
            ),
          if (!owns)
            TextButton.icon(
              onPressed: () {
                ref.read(libraryBasketProvider.notifier).pick(b);
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('You picked up "${b.title}". Take it to the librarian to buy.'),
                    action: SnackBarAction(label: 'Go', onPressed: _walkToDesk),
                  ),
                );
              },
              icon: const Icon(Icons.back_hand_rounded),
              label: const Text('Pick up'),
            ),
          IconButton(
            tooltip: 'Details',
            onPressed: () {
              Navigator.pop(ctx);
              context.push('/book/${b.id}');
            },
            icon: const Icon(Icons.info_outline_rounded),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => releaseSplash());
    final books = ref.watch(allBooksProvider).value ?? const <Book>[];
    _stockShelves(books);
    final avatar = AvatarSpec.fromMap(ref.watch(myProfileProvider).value?['avatar'] as Map?);
    final reduce = MediaQuery.of(context).disableAnimations;
    final label = switch (_near) {
      _Near.shelf => 'Browse ${_stock[_nearTile]?.$1 ?? 'this'} shelf',
      _Near.chair => _seated ? 'Stand up' : 'Sit & read',
      _Near.desk => 'Ask the librarian',
      _Near.exit => 'Leave the store',
      _Near.none => null,
    };
    return AmbienceScope(
      scene: ReadingScene.byId(s.scene),
      child: Scaffold(
        body: Focus(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: (_, e) {
            if (e is KeyDownEvent && (e.logicalKey == LogicalKeyboardKey.keyE || e.logicalKey == LogicalKeyboardKey.enter || e.logicalKey == LogicalKeyboardKey.space)) {
              _interact();
              return KeyEventResult.handled;
            }
            if (e.logicalKey == LogicalKeyboardKey.escape && e is KeyDownEvent) {
              context.pop();
              return KeyEventResult.handled;
            }
            if (e is KeyDownEvent) _keys.add(e.logicalKey);
            if (e is KeyUpEvent) _keys.remove(e.logicalKey);
            return KeyEventResult.ignored;
          },
          child: LayoutBuilder(
            builder: (context, box) {
              _size = box.biggest;
              return Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: Semantics(
                      label: '${s.name}. ${s.tagline} Use the arrow keys or tap the floor to walk. Press E near a shelf, chair or the desk.',
                      child: GestureDetector(
                        onTapUp: (d) => _tapAt(d.localPosition),
                        onHorizontalDragStart: _fp ? (d) => _dragX = d.localPosition.dx : null,
                        onHorizontalDragUpdate: _fp
                            ? (d) {
                                _yaw += (d.localPosition.dx - (_dragX ?? d.localPosition.dx)) * .006;
                                _dragX = d.localPosition.dx;
                              }
                            : null,
                        child: RepaintBoundary(
                          child: CustomPaint(
                            painter: _fp
                                ? RealLibraryPainter(
                                    scene: _scene,
                                    cam: _cam,
                                    stock: _stock,
                                    highlight: () => _near == _Near.shelf ? _nearTile : null,
                                    detail: _gfx.clamp(0, 2),
                                    robot: () => [
                                      (x: _lx, y: _ly, walk: _lwalk, carry: _lcarry, t: _time, color: const Color(0xFFC9D1DA), yaw: 0.0),
                                      (x: _x, y: _y, walk: _walk, carry: false, t: _time, color: hexColor(avatar.color), yaw: _yaw),
                                    ],
                                    repaint: _repaint,
                                  )
                                : _StorePainter(s, this, avatar, _repaint, particles: reduce ? 0 : const [0, 18, 40, 70][_gfx]),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: SafeArea(
                      child: Padding(
                        // on the home page the Menu and Cart buttons are above this row
                        padding: EdgeInsets.fromLTRB(12, widget.asHome ? 64 : 12, 12, 12),
                        child: Row(
                          children: [
                            if (!widget.asHome) IconButton.filledTonal(tooltip: 'Leave', onPressed: () => context.pop(), icon: const Icon(Icons.arrow_back_rounded)),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                                child: Text(
                                  s.name,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                                ),
                              ),
                            ),
                            const Spacer(),
                            if (ref.watch(isAdminProvider))
                              IconButton.filledTonal(
                                tooltip: _fp ? 'Top view' : 'Walk-in view',
                                onPressed: () {
                                  setState(() => _fp = !_fp);
                                  SharedPreferences.getInstance().then((p) => p.setBool('library_fp', _fp));
                                },
                                icon: Icon(_fp ? Icons.map_rounded : Icons.visibility_rounded),
                              ),
                            const SizedBox(width: 8),
                            if (ref.watch(isAdminProvider))
                              IconButton.filledTonal(tooltip: 'Other bookstores', onPressed: () => context.pushReplacement('/stores'), icon: const Icon(Icons.storefront_rounded)),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (ref.watch(libraryBasketProvider).isNotEmpty)
                    Positioned(
                      top: widget.asHome ? 122 : 70,
                      right: 12,
                      child: SafeArea(
                        child: FilledButton.icon(
                          onPressed: _walkToDesk,
                          icon: const Icon(Icons.menu_book_rounded),
                          label: Text('${ref.watch(libraryBasketProvider).length} in hand · take to librarian'),
                        ),
                      ),
                    ),
                  if (label != null || _seated)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 24,
                      child: SafeArea(
                        child: Center(
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.center,
                            children: [
                              if (label != null) FilledButton.icon(onPressed: _interact, icon: const Icon(Icons.touch_app_rounded), label: Text('$label  (E)')),
                              if (_seated) FilledButton.tonalIcon(onPressed: _guideAsk, icon: const Icon(Icons.auto_stories_rounded), label: const Text('Choose a book to read')),
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 24,
                      child: IgnorePointer(child: Center(child: _Hint())),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _Hint extends StatelessWidget {
  const _Hint();
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(color: Colors.black45, borderRadius: BorderRadius.circular(20)),
    child: const Text('Tap the floor to walk · drag or ←/→ to look · ↑/↓ to move · go to a shelf, chair or the desk', style: TextStyle(color: Colors.white)),
  );
}

// =====================================================================================
// Isometric painter (shared by the gallery previews and the live store)
// =====================================================================================
class _StorePainter extends CustomPainter {
  _StorePainter(this.s, this.st, this.avatar, Listenable repaint, {this.particles = 30}) : preview = false, super(repaint: repaint);

  final Bookstore s;
  final _BookstoreState? st;
  final AvatarSpec? avatar;
  final bool preview;
  final int particles;

  static Color _spine(String t) {
    var h = 0;
    for (final c in t.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return HSLColor.fromAHSL(1, (h % 360).toDouble(), .45 + (h % 7) / 30, .35 + (h % 5) / 25).toColor();
  }

  @override
  void paint(Canvas c, Size size) {
    final t = st?._time ?? 0;
    // background
    c.drawRect(
      Offset.zero & size,
      Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [s.sky, Color.lerp(s.sky, Colors.black, .5)!]).createShader(Offset.zero & size),
    );
    late double tw, th;
    late Offset o;
    double px = 0, py = 0;
    if (preview) {
      tw = math.min(size.width / (s.cols + s.rows) * 2, size.height / (s.cols + s.rows) * 2 * 1.6);
      th = tw / 2;
      o = Offset(size.width / 2 - (s.cols - s.rows) * tw / 4, size.height / 2 - (s.cols + s.rows) * th / 4 + th * 1.2);
    } else {
      tw = st!._tw;
      th = st!._th;
      o = st!._origin;
      px = st!._x;
      py = st!._y;
    }
    Offset iso(double x, double y) => o + Offset((x - y) * tw / 2, (x + y) * th / 2);
    final paint = Paint()..isAntiAlias = true;

    // ---- floor
    for (var y = 0; y < s.rows; y++) {
      for (var x = 0; x < s.cols; x++) {
        final ch = s.at(x, y);
        if (ch == '#') continue;
        final p = Path()..addPolygon([iso(x.toDouble(), y.toDouble()), iso(x + 1.0, y.toDouble()), iso(x + 1.0, y + 1.0), iso(x.toDouble(), y + 1.0)], true);
        paint.color = ch == 'E' ? Color.lerp(s.floorA, s.accent, .45 + .2 * math.sin(t * 3))! : ((x + y).isEven ? s.floorA : s.floorB);
        c.drawPath(p, paint);
      }
    }
    // path preview dots
    if (st != null) {
      for (final p in st!._path) {
        c.drawCircle(iso(p.$1 + .5, p.$2 + .5), 3 * tw / 64, paint..color = s.accent.withValues(alpha: .7));
      }
    }

    // ---- objects, back to front (painter's algorithm on x+y), avatar inserted at its depth
    var avatarDrawn = preview;
    void drawAvatar() {
      if (avatarDrawn) return;
      avatarDrawn = true;
      final a = avatar ?? const AvatarSpec();
      final seated = st!._seated;
      final base = iso(px, py);
      final h = 60 * tw / 64;
      final bob = seated ? 0.0 : math.sin(st!._walk) * 2.5 * tw / 64;
      // shadow
      c.drawOval(Rect.fromCenter(center: base, width: tw * .45, height: th * .45), Paint()..color = Colors.black26);
      if (!seated) {
        // legs
        final legW = tw * .07, legH = h * .28;
        final sw = math.sin(st!._walk) * legH * .25;
        final legPaint = Paint()..color = const Color(0xFF263238);
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(base.dx - legW * 1.6, base.dy - legH + sw.abs() * .2, legW, legH - sw * .3), Radius.circular(legW / 2)), legPaint);
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(base.dx + legW * .6, base.dy - legH - sw * .2, legW, legH + sw * .3), Radius.circular(legW / 2)), legPaint);
      }
      final top = base - Offset(h * .5, (seated ? h * .78 : h * 1.18) - bob);
      c.save();
      c.translate(top.dx + (st!._face < 0 ? h : 0), top.dy);
      c.scale(st!._face < 0 ? -1 : 1, 1);
      AvatarPainter(a).paint(c, Size(h, h));
      c.restore();
      if (seated) {
        // open book in the lap
        final b = base - Offset(0, h * .22);
        c.drawPath(
          Path()
            ..moveTo(b.dx - h * .22, b.dy)
            ..lineTo(b.dx, b.dy + h * .06)
            ..lineTo(b.dx + h * .22, b.dy)
            ..lineTo(b.dx + h * .22, b.dy - h * .12)
            ..lineTo(b.dx, b.dy - h * .06)
            ..lineTo(b.dx - h * .22, b.dy - h * .12)
            ..close(),
          Paint()..color = const Color(0xFFFFF8E1),
        );
        c.drawLine(
          b + Offset(0, h * .06),
          b - Offset(0, h * .06),
          Paint()
            ..color = Colors.brown
            ..strokeWidth = 1.2,
        );
      }
    }

    final aDepth = px + py;
    for (var sum = 0; sum <= s.rows + s.cols; sum++) {
      for (var x = 0; x <= sum; x++) {
        final y = sum - x;
        if (x >= s.cols || y >= s.rows) continue;
        if (!avatarDrawn && sum + 1.0 > aDepth + .5) drawAvatar();
        final ch = s.at(x, y);
        // fade walls/shelves that stand in front of the reader
        final inFront = !preview && (x + y) > aDepth && ((x + .5 - px).abs() + (y + .5 - py).abs()) < 3.2 && (x + .5 - px) > -1.5 && (y + .5 - py) > -1.5;
        final alpha = inFront ? .32 : 1.0;
        switch (ch) {
          case '#':
            _prism(c, iso, x, y, 82 * tw / 64, s.wall.withValues(alpha: alpha), s.wallTop.withValues(alpha: alpha));
          case 'S':
            _shelf(c, iso, x, y, tw, alpha, st?._stock[(x, y)]?.$2, highlight: st?._nearTile == (x, y));
          case 'T':
            _prism(c, iso, x, y, 22 * tw / 64, s.wood.withValues(alpha: alpha), Color.lerp(s.wood, Colors.white, .25)!.withValues(alpha: alpha), inset: .14);
            final ctr = iso(x + .5, y + .5) - Offset(0, 22 * tw / 64);
            c.drawRect(Rect.fromCenter(center: ctr - Offset(4 * tw / 64, 2), width: 12 * tw / 64, height: 4 * tw / 64), paint..color = _spine('$x$y'));
          case 'C':
            final seatedHere = st?._seated == true && st!._x.floor() == x && st!._y.floor() == y;
            _prism(c, iso, x, y, 14 * tw / 64, s.accent.withValues(alpha: alpha), Color.lerp(s.accent, Colors.white, .3)!.withValues(alpha: alpha), inset: .2);
            if (!seatedHere) {
              // chair back
              final a = iso(x + .2, y + .2), b = iso(x + .8, y + .2);
              final hgt = 30 * tw / 64;
              c.drawPath(Path()..addPolygon([a, b, b - Offset(0, hgt), a - Offset(0, hgt)], true), paint..color = Color.lerp(s.accent, Colors.black, .25)!.withValues(alpha: alpha));
            }
          case 'P':
            final ctr = iso(x + .5, y + .5);
            _prism(c, iso, x, y, 16 * tw / 64, const Color(0xFF8D6E63), const Color(0xFFA1887F), inset: .3);
            for (var k = 0; k < 4; k++) {
              final a = t * .8 + k * 1.57;
              c.drawCircle(
                ctr - Offset(math.cos(a) * 7 * tw / 64, 30 * tw / 64 + math.sin(a) * 4 * tw / 64),
                9 * tw / 64,
                paint..color = Color.lerp(const Color(0xFF2E7D32), const Color(0xFF66BB6A), k / 4)!,
              );
            }
          case 'D':
            _prism(c, iso, x, y, 30 * tw / 64, Color.lerp(s.wood, s.accent, .3)!, s.accent);
            // robot librarian behind the desk
            final ctr = iso(x + .5, y + .2) - Offset(0, 54 * tw / 64);
            c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: ctr, width: 22 * tw / 64, height: 18 * tw / 64), Radius.circular(5 * tw / 64)), paint..color = const Color(0xFFB0BEC5));
            for (final dx in [-5.0, 5.0]) {
              c.drawCircle(ctr + Offset(dx * tw / 64, 0), 2.6 * tw / 64, paint..color = Colors.cyanAccent.withValues(alpha: .6 + .4 * math.sin(t * 2)));
            }
          case 'F':
            _feature(c, iso, x, y, tw, t);
        }
      }
    }
    if (!avatarDrawn) drawAvatar();

    // ---- ambient particles (screen space, cheap)
    if (particles > 0) _ambient(c, size, t);
    // ---- vignette
    if (!preview) {
      c.drawRect(Offset.zero & size, Paint()..shader = RadialGradient(colors: [Colors.transparent, Colors.black.withValues(alpha: .35)], stops: const [.6, 1]).createShader(Offset.zero & size));
    }
  }

  void _prism(Canvas c, Offset Function(double, double) iso, int x, int y, double h, Color side, Color top, {double inset = 0}) {
    final a = iso(x + inset, y + inset), b = iso(x + 1 - inset, y + inset), cc = iso(x + 1 - inset, y + 1 - inset), d = iso(x + inset, y + 1 - inset);
    final up = Offset(0, h);
    final p = Paint()..isAntiAlias = true;
    c.drawPath(Path()..addPolygon([d, cc, cc - up, d - up], true), p..color = Color.lerp(side, Colors.black, .18)!.withValues(alpha: side.a));
    c.drawPath(Path()..addPolygon([cc, b, b - up, cc - up], true), p..color = side);
    c.drawPath(Path()..addPolygon([a - up, b - up, cc - up, d - up], true), p..color = top);
  }

  void _shelf(Canvas c, Offset Function(double, double) iso, int x, int y, double tw, double alpha, List<Book>? books, {bool highlight = false}) {
    final h = 74 * tw / 64;
    _prism(c, iso, x, y, h, s.wood.withValues(alpha: alpha), Color.lerp(s.wood, Colors.white, .2)!.withValues(alpha: alpha));
    // book spines on both visible faces, 3 rows
    final p = Paint()..isAntiAlias = true;
    for (final face in [0, 1]) {
      final a = face == 0 ? iso(x + 0.0, y + 1.0) : iso(x + 1.0, y + 1.0);
      final b = face == 0 ? iso(x + 1.0, y + 1.0) : iso(x + 1.0, y + 0.0);
      for (var row = 0; row < 3; row++) {
        final base = h * (row + 1) / 3.4;
        const n = 7;
        for (var k = 0; k < n; k++) {
          final f0 = (k + .12) / n, f1 = (k + .86) / n;
          final p0 = Offset.lerp(a, b, f0)! - Offset(0, base), p1 = Offset.lerp(a, b, f1)! - Offset(0, base);
          final bh = h / 4.6 * (.8 + ((k * 7 + row * 3 + x) % 5) / 12);
          final title = (books != null && books.isNotEmpty) ? books[(k + row * n + face * 3) % books.length].title : '$x$y$row$k';
          p.color = _spine(title).withValues(alpha: alpha);
          c.drawPath(Path()..addPolygon([p0, p1, p1 - Offset(0, bh), p0 - Offset(0, bh)], true), p);
        }
      }
    }
    if (highlight) {
      final top = [iso(x + 0.0, y + 0.0), iso(x + 1.0, y + 0.0), iso(x + 1.0, y + 1.0), iso(x + 0.0, y + 1.0)].map((e) => e - Offset(0, h)).toList();
      c.drawPath(
        Path()..addPolygon(top, true),
        Paint()
          ..color = s.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3,
      );
    }
  }

  void _feature(Canvas c, Offset Function(double, double) iso, int x, int y, double tw, double t) {
    final h = 46 * tw / 64;
    final glow = Color.lerp(s.accent, s.sky, .3)!;
    _prism(c, iso, x, y, h, Color.lerp(s.wall, Colors.black, .2)!, glow);
    final ctr = iso(x + .5, y + .5) - Offset(0, h * .55);
    final p = Paint()..isAntiAlias = true;
    switch (s.feature) {
      case 'fireplace':
        for (var k = 0; k < 5; k++) {
          final f = math.sin(t * 7 + k * 1.3);
          c.drawOval(
            Rect.fromCenter(center: ctr + Offset((k - 2) * 4 * tw / 64, f * 2), width: 7 * tw / 64, height: (16 + f * 5) * tw / 64),
            p..color = Color.lerp(Colors.orange, Colors.yellow, (f + 1) / 2)!.withValues(alpha: .9),
          );
        }
      case 'earth window':
        c.drawCircle(ctr, 13 * tw / 64, p..color = const Color(0xFF1E88E5));
        c.drawArc(Rect.fromCircle(center: ctr, radius: 13 * tw / 64), t * .5, 2.2, true, p..color = const Color(0xFF43A047));
      case 'aquarium' || 'koi pond' || 'fountain':
        for (var k = 0; k < 3; k++) {
          final a = t * (1 + k * .3) + k * 2;
          c.drawOval(
            Rect.fromCenter(center: ctr + Offset(math.cos(a) * 12 * tw / 64, math.sin(a * 1.3) * 5 * tw / 64), width: 9 * tw / 64, height: 4 * tw / 64),
            p..color = [Colors.orange, Colors.white, Colors.redAccent][k],
          );
        }
      case 'hologram':
        c.drawCircle(ctr - Offset(0, 6 * math.sin(t * 2)), 10 * tw / 64, p..color = s.accent.withValues(alpha: .5 + .3 * math.sin(t * 5)));
      case 'great clock':
        c.drawCircle(ctr, 13 * tw / 64, p..color = const Color(0xFFF5E6C8));
        c.drawLine(
          ctr,
          ctr + Offset(math.cos(t) * 10, math.sin(t) * 10) * tw / 64,
          p
            ..color = Colors.black87
            ..strokeWidth = 2,
        );
        c.drawLine(ctr, ctr + Offset(math.cos(t / 12) * 6, math.sin(t / 12) * 6) * tw / 64, p..strokeWidth = 3);
      default:
        c.drawCircle(ctr, 10 * tw / 64, p..color = Colors.white.withValues(alpha: .6 + .3 * math.sin(t * 2)));
    }
  }

  void _ambient(Canvas c, Size size, double t) {
    final p = Paint()..isAntiAlias = true;
    for (var i = 0; i < particles; i++) {
      final r = math.Random(i * 7919);
      final sx = r.nextDouble() * size.width, sp = .3 + r.nextDouble();
      final ph = r.nextDouble();
      double fall(double speed) => ((ph + t * speed * sp) % 1.0) * size.height;
      switch (s.ambient) {
        case Ambient.snow:
          c.drawCircle(Offset(sx + math.sin(t + i) * 12, fall(.08)), 2.2, p..color = Colors.white70);
        case Ambient.stars:
          c.drawCircle(Offset(sx, ph * size.height), .8 + r.nextDouble() * 1.4, p..color = Colors.white.withValues(alpha: .4 + .5 * (.5 + .5 * math.sin(t * 2 + i))));
        case Ambient.bubbles:
          c.drawCircle(
            Offset(sx + math.sin(t * 2 + i) * 6, size.height - fall(.07)),
            2 + r.nextDouble() * 3,
            p
              ..color = Colors.white38
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
          p.style = PaintingStyle.fill;
        case Ambient.leaves || Ambient.petals:
          final col = s.ambient == Ambient.petals ? const Color(0xFFF9A8D4) : const Color(0xFF9CCC65);
          c.save();
          c.translate(sx + math.sin(t + i) * 30, fall(.05));
          c.rotate(t + i);
          c.drawOval(const Rect.fromLTWH(-4, -2, 8, 4), p..color = col);
          c.restore();
        case Ambient.sand || Ambient.motes:
          c.drawCircle(
            Offset((sx + t * 20 * sp) % size.width, ph * size.height + math.sin(t + i) * 8),
            1.4,
            p..color = (s.ambient == Ambient.sand ? const Color(0xFFFFE0B2) : const Color(0xFFFFF59D)).withValues(alpha: .55),
          );
        case Ambient.embers || Ambient.sparks:
          c.drawCircle(Offset(sx + math.sin(t * 3 + i) * 8, size.height - fall(.06)), 1.6, p..color = (s.ambient == Ambient.embers ? Colors.orangeAccent : Colors.amberAccent).withValues(alpha: .8));
        case Ambient.neonRain:
          final y0 = fall(.5);
          c.drawLine(
            Offset(sx, y0),
            Offset(sx - 3, y0 + 14),
            p
              ..color = (i.isEven ? const Color(0xFF22D3EE) : const Color(0xFFE879F9)).withValues(alpha: .5)
              ..strokeWidth = 1.2,
          );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _StorePainter old) => old.s != s || old.avatar?.toMap().toString() != avatar?.toMap().toString() || old.particles != particles;
}
