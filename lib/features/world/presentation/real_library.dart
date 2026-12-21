import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../catalog/domain/book.dart';
import '../domain/bookstores.dart';

/// First-person, photo-style library interior: white ceiling with light panels and vents,
/// light floor tiles, tall wooden shelves full of books, reading tables with chairs.
/// Real perspective projection of boxes (painter's algorithm + near-plane clipping) on a
/// CustomPainter – no game engine, so it runs on phones and the web.

/// Realistic material palette per library (still recognisably different from each other).
class LibraryLook {
  const LibraryLook({required this.wall, required this.floor, required this.floorLine, required this.ceiling, required this.wood, required this.woodDark, required this.chair, required this.table, required this.light, required this.fog});
  final Color wall, floor, floorLine, ceiling, wood, woodDark, chair, table, light, fog;

  static LibraryLook of(String id) => switch (id) {
        'orbital' => const LibraryLook(wall: Color(0xFFD9DEE6), floor: Color(0xFFB9C0CB), floorLine: Color(0xFF9AA2AE), ceiling: Color(0xFFE9EDF2), wood: Color(0xFF8C96A6), woodDark: Color(0xFF5E6878), chair: Color(0xFF2F4A6B), table: Color(0xFFCBD2DC), light: Color(0xFFE8FBFF), fog: Color(0xFFCFD8E4)),
        'coral_dome' => const LibraryLook(wall: Color(0xFFE7F1F3), floor: Color(0xFFE8DFCB), floorLine: Color(0xFFCFC4AC), ceiling: Color(0xFFF2F7F8), wood: Color(0xFFC9A877), woodDark: Color(0xFF9C7D52), chair: Color(0xFF2B7A8C), table: Color(0xFFD8BD8F), light: Color(0xFFF4FFFF), fog: Color(0xFFDDEEF1)),
        'treetop' => const LibraryLook(wall: Color(0xFFE6DCC8), floor: Color(0xFFB98F63), floorLine: Color(0xFF9C774F), ceiling: Color(0xFFEDE5D6), wood: Color(0xFF9A6B3F), woodDark: Color(0xFF6E4A28), chair: Color(0xFF3E6B34), table: Color(0xFFA8794A), light: Color(0xFFFFF6DE), fog: Color(0xFFE3DACA)),
        'frost' => const LibraryLook(wall: Color(0xFFF2F6F9), floor: Color(0xFFE6ECF1), floorLine: Color(0xFFCAD4DC), ceiling: Color(0xFFF7FAFC), wood: Color(0xFFDCD3C4), woodDark: Color(0xFFB4A994), chair: Color(0xFF5B7C99), table: Color(0xFFE8E1D3), light: Color(0xFFFFFFFF), fog: Color(0xFFE9F0F5)),
        'oasis' => const LibraryLook(wall: Color(0xFFEFE2CB), floor: Color(0xFFDCC7A2), floorLine: Color(0xFFC2AC86), ceiling: Color(0xFFF3EADA), wood: Color(0xFFB27B45), woodDark: Color(0xFF7F542B), chair: Color(0xFF8A3B2A), table: Color(0xFFC08B54), light: Color(0xFFFFF1D6), fog: Color(0xFFEADCC4)),
        'clockwork' => const LibraryLook(wall: Color(0xFFDCD2C2), floor: Color(0xFF9E8B74), floorLine: Color(0xFF85735E), ceiling: Color(0xFFE6DED1), wood: Color(0xFF6E4A2E), woodDark: Color(0xFF4A301C), chair: Color(0xFF5A2E25), table: Color(0xFF7A5333), light: Color(0xFFFFE7B8), fog: Color(0xFFD8CDBB)),
        'sakura' => const LibraryLook(wall: Color(0xFFF6F0E6), floor: Color(0xFFD9C9A0), floorLine: Color(0xFFC1B086), ceiling: Color(0xFFF8F4EC), wood: Color(0xFFB98B5E), woodDark: Color(0xFF8A6240), chair: Color(0xFF7A3E4E), table: Color(0xFFC79B6C), light: Color(0xFFFFF4F4), fog: Color(0xFFF0E8DD)),
        'neon' => const LibraryLook(wall: Color(0xFF3A3A44), floor: Color(0xFF2E2E36), floorLine: Color(0xFF45454F), ceiling: Color(0xFF2A2A31), wood: Color(0xFF4B4B55), woodDark: Color(0xFF2F2F37), chair: Color(0xFF6B2C7A), table: Color(0xFF55555F), light: Color(0xFFB8F6FF), fog: Color(0xFF26262D)),
        'royal' => const LibraryLook(wall: Color(0xFFEFE6D6), floor: Color(0xFFE9E2D6), floorLine: Color(0xFFCFC6B6), ceiling: Color(0xFFF5EFE4), wood: Color(0xFF7A3F2A), woodDark: Color(0xFF52281A), chair: Color(0xFF8C2F39), table: Color(0xFF8A4A30), light: Color(0xFFFFF4D8), fog: Color(0xFFEDE4D3)),
        // 'oak_ember' and default: the classic university library from the reference photo
        _ => const LibraryLook(wall: Color(0xFFEDEBE6), floor: Color(0xFFE4E4E2), floorLine: Color(0xFFCDCDCB), ceiling: Color(0xFFF1F1EF), wood: Color(0xFFC8955A), woodDark: Color(0xFF9A6C3A), chair: Color(0xFF2F5D45), table: Color(0xFFD6A766), light: Color(0xFFFFFFFF), fog: Color(0xFFE8E6E1)),
      };
}

class LibPoint {
  const LibPoint(this.x, this.y, this.z);
  final double x, y, z;
}

/// One polygon (3–4 world points) with a colour; kind 1 marks a shelf face to fill with spines.
class LibFace {
  LibFace(this.pts, this.color, {this.tile, this.kind = 0});
  final List<LibPoint> pts;
  final Color color;
  final (int, int)? tile;
  /// 0 plain, 1 shelf front with books, 2 ceiling light, 3 floor tile, 4 vent
  final int kind;
  late double depth;
}

class LibraryScene {
  LibraryScene(this.store) : look = LibraryLook.of(store.id) {
    _build();
  }
  final Bookstore store;
  final LibraryLook look;
  static const ceilingH = 3.0, shelfH = 2.3;
  final List<LibFace> _static = [];
  final List<LibFace> _floorCeil = [];

  bool _solid(int x, int y) => store.at(x, y) == '#';

  void _box(double x0, double y0, double x1, double y1, double z0, double z1, Color c, {Color? top, (int, int)? tile, bool shelf = false, Set<int> skip = const {}}) {
    final shade = [1.0, .86, .78, .92]; // N, E, S, W face light
    // side faces: 0 north (y0), 1 east (x1), 2 south (y1), 3 west (x0)
    final sides = [
      [LibPoint(x1, y0, z0), LibPoint(x0, y0, z0), LibPoint(x0, y0, z1), LibPoint(x1, y0, z1)],
      [LibPoint(x1, y1, z0), LibPoint(x1, y0, z0), LibPoint(x1, y0, z1), LibPoint(x1, y1, z1)],
      [LibPoint(x0, y1, z0), LibPoint(x1, y1, z0), LibPoint(x1, y1, z1), LibPoint(x0, y1, z1)],
      [LibPoint(x0, y0, z0), LibPoint(x0, y1, z0), LibPoint(x0, y1, z1), LibPoint(x0, y0, z1)],
    ];
    for (var i = 0; i < 4; i++) {
      if (skip.contains(i)) continue;
      _static.add(LibFace(sides[i], Color.lerp(Colors.black, c, shade[i])!, tile: tile, kind: shelf ? 1 : 0));
    }
    _static.add(LibFace([LibPoint(x0, y0, z1), LibPoint(x1, y0, z1), LibPoint(x1, y1, z1), LibPoint(x0, y1, z1)], top ?? Color.lerp(c, Colors.white, .12)!));
  }

  void _build() {
    final l = look;
    for (var y = 0; y < store.rows; y++) {
      for (var x = 0; x < store.cols; x++) {
        final ch = store.at(x, y);
        final fx = x.toDouble(), fy = y.toDouble();
        if (ch == '#') {
          // only faces that border open space
          final skip = <int>{if (_solid(x, y - 1)) 0, if (_solid(x + 1, y)) 1, if (_solid(x, y + 1)) 2, if (_solid(x - 1, y)) 3};
          if (skip.length < 4) _box(fx, fy, fx + 1, fy + 1, 0, ceilingH, l.wall, skip: skip, top: l.ceiling);
          continue;
        }
        // floor tile (with grout lines drawn by the renderer) and ceiling panel
        _floorCeil.add(LibFace([LibPoint(fx, fy, 0), LibPoint(fx + 1, fy, 0), LibPoint(fx + 1, fy + 1, 0), LibPoint(fx, fy + 1, 0)], (x + y).isEven ? l.floor : Color.lerp(l.floor, l.floorLine, .25)!, kind: 3));
        final lightTile = x % 3 == 1 && y % 2 == 1;
        final vent = !lightTile && x % 5 == 3 && y % 4 == 2;
        _floorCeil.add(LibFace([LibPoint(fx, fy + 1, ceilingH), LibPoint(fx + 1, fy + 1, ceilingH), LibPoint(fx + 1, fy, ceilingH), LibPoint(fx, fy, ceilingH)], l.ceiling, kind: 0));
        if (lightTile) {
          _floorCeil.add(LibFace([LibPoint(fx + .25, fy + .78, ceilingH - .01), LibPoint(fx + .75, fy + .78, ceilingH - .01), LibPoint(fx + .75, fy + .22, ceilingH - .01), LibPoint(fx + .25, fy + .22, ceilingH - .01)], l.light, kind: 2));
        } else if (vent) {
          _floorCeil.add(LibFace([LibPoint(fx + .3, fy + .7, ceilingH - .01), LibPoint(fx + .7, fy + .7, ceilingH - .01), LibPoint(fx + .7, fy + .3, ceilingH - .01), LibPoint(fx + .3, fy + .3, ceilingH - .01)], Color.lerp(l.ceiling, Colors.black, .12)!, kind: 4));
        }
        switch (ch) {
          case 'S':
            // book faces only where a reader can stand
            final skip = <int>{if (!store.walkable(x, y - 1)) 0, if (!store.walkable(x + 1, y)) 1, if (!store.walkable(x, y + 1)) 2, if (!store.walkable(x - 1, y)) 3};
            _box(fx + .02, fy + .02, fx + .98, fy + .98, 0, shelfH, l.wood, tile: (x, y), shelf: true, skip: skip, top: l.woodDark);
          case 'T':
            _box(fx + .08, fy + .2, fx + .92, fy + .8, .72, .77, l.table);
            for (final (lx, ly) in [(.12, .24), (.84, .24), (.12, .72), (.84, .72)]) {
              _box(fx + lx, fy + ly, fx + lx + .04, fy + ly + .04, 0, .72, l.woodDark);
            }
          case 'C':
            // a reading table with a chair: the chair sits on this tile, facing north
            _box(fx + .1, fy + .1, fx + .9, fy + .45, .72, .77, l.table);
            _box(fx + .12, fy + .12, fx + .16, fy + .16, 0, .72, l.woodDark);
            _box(fx + .84, fy + .12, fx + .88, fy + .16, 0, .72, l.woodDark);
            _box(fx + .3, fy + .55, fx + .7, fy + .9, .42, .48, l.chair);
            _box(fx + .3, fy + .86, fx + .7, fy + .92, .48, .95, l.chair);
            for (final (lx, ly) in [(.31, .56), (.66, .56), (.31, .86), (.66, .86)]) {
              _box(fx + lx, fy + ly, fx + lx + .03, fy + ly + .03, 0, .42, Color.lerp(l.chair, Colors.black, .4)!);
            }
          case 'D':
            _box(fx + .05, fy + .15, fx + .95, fy + .85, 0, 1.0, l.woodDark, top: l.table);
            _box(fx + .55, fy + .35, fx + .8, fy + .6, 1.0, 1.32, const Color(0xFF263238)); // computer screen
          case 'P':
            _box(fx + .32, fy + .32, fx + .68, fy + .68, 0, .45, const Color(0xFF8D6E63));
            _box(fx + .47, fy + .47, fx + .53, fy + .53, .45, .8, const Color(0xFF5D4037));
            _box(fx + .26, fy + .26, fx + .74, fy + .74, .8, 1.15, const Color(0xFF3E7D3A), top: const Color(0xFF5DA153));
            _box(fx + .32, fy + .32, fx + .68, fy + .68, 1.15, 1.42, const Color(0xFF4C8C45), top: const Color(0xFF6DB162));
            _box(fx + .4, fy + .4, fx + .6, fy + .6, 1.42, 1.58, const Color(0xFF5A9E50), top: const Color(0xFF7BC06F));
          case 'F':
            // glass display case / feature
            _box(fx + .08, fy + .08, fx + .92, fy + .92, 0, .8, l.woodDark);
            _box(fx + .12, fy + .12, fx + .88, fy + .88, .8, 1.5, Color.lerp(store.accent, Colors.white, .55)!.withValues(alpha: .55));
        }
      }
    }
  }

  /// Faces in view, far → near, for the given camera. [extra] = moving things (the librarian).
  List<LibFace> visible(double cx, double cy, {List<LibFace> extra = const []}) {
    final out = <LibFace>[];
    void add(LibFace f) {
      var sx = 0.0, sy = 0.0, sz = 0.0;
      for (final p in f.pts) {
        sx += p.x;
        sy += p.y;
        sz += p.z;
      }
      final n = f.pts.length;
      final dx = sx / n - cx, dy = sy / n - cy;
      if (dx * dx + dy * dy > 26 * 26) return;
      // back-face cull vertical faces with a 2D normal test
      if (f.kind != 3 && f.kind != 2 && f.kind != 4 && f.pts[0].z != f.pts[2].z) {
        final ex = f.pts[1].x - f.pts[0].x, ey = f.pts[1].y - f.pts[0].y;
        // outward normal = (-ey, ex) for our winding
        if ((-ey) * (cx - f.pts[0].x) + ex * (cy - f.pts[0].y) < 0) return;
      }
      f.depth = dx * dx + dy * dy + (sz / n - 1.5) * (sz / n - 1.5) * .2;
      out.add(f);
    }

    for (final f in _floorCeil) {
      add(f);
    }
    for (final f in _static) {
      add(f);
    }
    for (final f in extra) {
      final dx = f.pts[0].x - cx, dy = f.pts[0].y - cy;
      final d = math.max(0.0, math.sqrt(dx * dx + dy * dy) - .55); // a robot stands in front of the furniture behind it
      f.depth = d * d;
      out.add(f);
    }
    out.sort((a, b) {
      // floor/ceiling first, then everything else far → near
      final fa = a.kind >= 2 || (a.kind == 0 && a.pts.every((p) => p.z >= ceilingH - .02)) ? 0 : 1;
      final fb = b.kind >= 2 || (b.kind == 0 && b.pts.every((p) => p.z >= ceilingH - .02)) ? 0 : 1;
      if (fa != fb) return fa - fb;
      return b.depth.compareTo(a.depth);
    });
    return out;
  }
}

/// Paints the scene from (cx, cy) at eye height [eye], facing [yaw] (radians, 0 = +x / east).
class RealLibraryPainter extends CustomPainter {
  RealLibraryPainter({required this.scene, required this.cam, required this.stock, required this.highlight, this.detail = 2, this.robot, super.repaint});
  /// The librarian robot: position, walking phase, carrying a book, time.
  final List<({double x, double y, double walk, bool carry, double t, Color color, double yaw})> Function()? robot;
  final LibraryScene scene;
  final ({double x, double y, double yaw, double eye}) Function() cam;
  final Map<(int, int), (String, List<Book>)> stock;
  final (int, int)? Function() highlight;
  final int detail;
  static const horizon = .36;

  static const _bookTones = [
    Color(0xFF7B1F2B), Color(0xFF5C1A22), Color(0xFF1F3A5F), Color(0xFF243B2A), Color(0xFF8A6A3B), Color(0xFFD9CBA3),
    Color(0xFF3C2A21), Color(0xFF6D2E46), Color(0xFF2E4057), Color(0xFFB08D57), Color(0xFF4A5D23), Color(0xFFEDE3C8),
  ];
  static Color _tone(int h) => _bookTones[h % _bookTones.length];

  @override
  void paint(Canvas canvas, Size size) {
    final c = cam();
    final w = size.width, h = size.height;
    final f = w / 2 / math.tan(35 * math.pi / 180);
    final fx = math.cos(c.yaw), fy = math.sin(c.yaw);
    final rx = -math.sin(c.yaw), ry = math.cos(c.yaw);
    final look = scene.look;
    final hi = highlight();

    // camera space: (lateral, height, depth)
    (double, double, double) toCam(LibPoint p) {
      final dx = p.x - c.x, dy = p.y - c.y;
      return (dx * rx + dy * ry, p.z - c.eye, dx * fx + dy * fy);
    }

    // horizon a little above centre = the camera looks slightly down at the reader's robot
    Offset proj((double, double, double) q) => Offset(w / 2 + q.$1 / q.$3 * f, h * horizon - q.$2 / q.$3 * f);
    const near = .06;

    Path? polygon(List<LibPoint> pts) {
      final cs = [for (final p in pts) toCam(p)];
      // clip against the near plane
      final clipped = <(double, double, double)>[];
      for (var i = 0; i < cs.length; i++) {
        final a = cs[i], b = cs[(i + 1) % cs.length];
        final ina = a.$3 > near, inb = b.$3 > near;
        if (ina) clipped.add(a);
        if (ina != inb) {
          final t = (near - a.$3) / (b.$3 - a.$3);
          clipped.add((a.$1 + (b.$1 - a.$1) * t, a.$2 + (b.$2 - a.$2) * t, near));
        }
      }
      if (clipped.length < 3) return null;
      return Path()..addPolygon([for (final q in clipped) proj(q)], true);
    }

    Color fog(Color col, double dist2) => Color.lerp(col, look.fog, (math.sqrt(dist2) / 22).clamp(0.0, .55))!;

    // background (in case of gaps)
    canvas.drawRect(Offset.zero & size, Paint()..color = look.ceiling);
    canvas.drawRect(Rect.fromLTWH(0, h * horizon, w, h * (1 - horizon)), Paint()..color = look.floor);

    final paint = Paint()..isAntiAlias = true;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = look.floorLine;
    final rbs = robot?.call() ?? const [];
    final extra = [for (var i = 0; i < rbs.length; i++) LibFace([LibPoint(rbs[i].x, rbs[i].y, 0)], const Color(0xFFFFFFFF), kind: 9, tile: (i, 0))];
    for (final face in scene.visible(c.x, c.y, extra: extra)) {
      if (face.kind == 9) {
        _robot(canvas, rbs[face.tile!.$1], toCam, proj, near, f);
        continue;
      }
      final path = polygon(face.pts);
      if (path == null) continue;
      switch (face.kind) {
        case 3:
          paint.color = fog(face.color, face.depth);
          canvas.drawPath(path, paint);
          if (detail > 0) canvas.drawPath(path, line..color = fog(look.floorLine, face.depth));
        case 2:
          canvas.drawPath(path, paint..color = face.color);
          if (detail > 1) {
            canvas.drawPath(path, Paint()
              ..color = face.color.withValues(alpha: .5)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8));
          }
        case 4:
          canvas.drawPath(path, paint..color = face.color);
          if (detail > 0) canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = Color.lerp(face.color, Colors.black, .2)!);
        case 1:
          paint.color = fog(face.color, face.depth);
          canvas.drawPath(path, paint);
          _books(canvas, face, toCam, proj, near, fog, detail, face.tile == hi);
        default:
          paint.color = fog(face.color, face.depth);
          canvas.drawPath(path, paint);
      }
    }
    // soft vignette like a camera
    canvas.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.radial(Offset(w / 2, h / 2), math.max(w, h) * .75, [Colors.transparent, Colors.black.withValues(alpha: .18)], [.65, 1]));
  }

  void _books(Canvas canvas, LibFace face, (double, double, double) Function(LibPoint) toCam, Offset Function((double, double, double)) proj, double near, Color Function(Color, double) fog, int detail, bool highlighted) {
    final a = face.pts[0], b = face.pts[1];
    final books = face.tile == null ? null : stock[face.tile]?.$2;
    final rows = 6;
    final far = face.depth > 8 * 8 || detail == 0;
    final perRow = far ? 1 : (detail >= 2 ? 11 : 7);
    final p = Paint()..isAntiAlias = true;
    final plank = Color.lerp(scene.look.woodDark, Colors.black, .1)!;
    LibPoint at(double t, double z) => LibPoint(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, z);
    Path? quad(LibPoint p0, LibPoint p1, LibPoint p2, LibPoint p3) {
      final q = [toCam(p0), toCam(p1), toCam(p2), toCam(p3)];
      if (q.any((e) => e.$3 <= near)) return null;
      return Path()..addPolygon([for (final e in q) proj(e)], true);
    }

    var seed = (face.tile?.$1 ?? 0) * 131 + (face.tile?.$2 ?? 0) * 17 + (a.x * 3 + a.y * 7).round();
    for (var r = 0; r < rows; r++) {
      final z0 = .1 + r * (LibraryScene.shelfH - .15) / rows, z1 = z0 + (LibraryScene.shelfH - .15) / rows;
      // shelf plank
      final pl = quad(at(.02, z0 - .03), at(.98, z0 - .03), at(.98, z0), at(.02, z0));
      if (pl != null) canvas.drawPath(pl, p..color = fog(plank, face.depth));
      if (far) {
        final strip = quad(at(.05, z0), at(.95, z0), at(.95, z1 - .06), at(.05, z1 - .06));
        if (strip != null) canvas.drawPath(strip, p..color = fog(Color.lerp(_tone(seed + r), _tone(seed + r + 3), .5)!, face.depth));
        continue;
      }
      var t = .04;
      for (var k = 0; k < perRow && t < .96; k++) {
        seed = (seed * 1103515245 + 12345) & 0x7fffffff;
        final bw = (.86 / perRow) * (.75 + (seed % 50) / 100);
        final bh = (z1 - z0 - .05) * (.72 + (seed % 27) / 100);
        Color col;
        if (books != null && books.isNotEmpty) {
          final title = books[(r * perRow + k) % books.length].title;
          var hsh = 0;
          for (final u in title.codeUnits) {
            hsh = (hsh * 31 + u) & 0x7fffffff;
          }
          col = _tone(hsh);
        } else {
          col = _tone(seed);
        }
        final q = quad(at(t, z0), at(math.min(t + bw, .96), z0), at(math.min(t + bw, .96), z0 + bh), at(t, z0 + bh));
        if (q != null) {
          canvas.drawPath(q, p..color = fog(col, face.depth));
          if (detail >= 2 && face.depth < 5 * 5) {
            // gold label band on the spine
            final lb = quad(at(t + bw * .15, z0 + bh * .7), at(t + bw * .85, z0 + bh * .7), at(t + bw * .85, z0 + bh * .76), at(t + bw * .15, z0 + bh * .76));
            if (lb != null) canvas.drawPath(lb, p..color = const Color(0xFFD9C27A).withValues(alpha: .7));
          }
        }
        t += bw + .006;
      }
    }
    if (highlighted) {
      final out = quad(at(0, .02), at(1, .02), at(1, LibraryScene.shelfH), at(0, LibraryScene.shelfH));
      if (out != null) canvas.drawPath(out, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = scene.store.accent);
    }
  }

  void _robot(Canvas canvas, ({double x, double y, double walk, bool carry, double t, Color color, double yaw}) r, (double, double, double) Function(LibPoint) toCam, Offset Function((double, double, double)) proj, double near, double f) {
    final b = toCam(LibPoint(r.x, r.y, 0)), tp = toCam(LibPoint(r.x, r.y, 1.62));
    if (b.$3 <= near || tp.$3 <= near) return;
    final base = proj(b), top = proj(tp);
    final h = base.dy - top.dy;
    if (h < 4) return;
    final w = h * .42, cx = base.dx;
    final steel = Paint()..shader = LinearGradient(colors: [Color.lerp(r.color, Colors.white, .55)!, r.color, Color.lerp(r.color, Colors.black, .35)!], stops: const [0, .55, 1]).createShader(Rect.fromLTWH(cx - w / 2, top.dy, w, h));
    final dark = Paint()..color = const Color(0xFF2A303A);
    final glow = Paint()..color = Color.lerp(const Color(0xFF22D3EE), const Color(0xFF5EEAD4), .5 + .5 * math.sin(r.t * 3))!;
    // shadow
    canvas.drawOval(Rect.fromCenter(center: base, width: w * 1.3, height: h * .07), Paint()..color = Colors.black.withValues(alpha: .25));
    // legs
    final step = math.sin(r.walk) * h * .05;
    for (final (dx, ph) in [(-.13, 1.0), (.13, -1.0)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cx + dx * w * 2 - w * .09, base.dy - h * .42 + step * ph * .3, w * .18, h * .42 - step * ph * .3), Radius.circular(w * .08)), steel);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(cx + dx * w * 2 - w * .12, base.dy - h * .05, w * .24, h * .05), Radius.circular(w * .05)), dark);
    }
    // torso
    final torso = RRect.fromRectAndRadius(Rect.fromLTWH(cx - w / 2, top.dy + h * .28, w, h * .34), Radius.circular(w * .3));
    canvas.drawRRect(torso, steel);
    canvas.drawCircle(Offset(cx, top.dy + h * .42), w * .1, glow);
    // arms
    for (final sd in [-1.0, 1.0]) {
      final sh = Offset(cx + sd * w * .55, top.dy + h * .32);
      final swing = r.carry ? -1.1 : math.sin(r.walk + (sd > 0 ? math.pi : 0)) * .45;
      final hand = sh + Offset(math.sin(swing) * h * .06 * sd, h * .26 * math.cos(swing));
      canvas.drawLine(sh, hand, Paint()..color = const Color(0xFFC9D1DA)..strokeWidth = w * .16..strokeCap = StrokeCap.round);
      canvas.drawCircle(hand, w * .09, dark);
    }
    // head + visor + eyes
    final head = Offset(cx, top.dy + h * .14);
    canvas.drawCircle(Offset(cx, top.dy + h * .255), w * .12, dark);
    canvas.drawOval(Rect.fromCenter(center: head, width: w * .78, height: h * .22), steel);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: head + Offset(0, h * .01), width: w * .6, height: h * .09), Radius.circular(h * .04)), Paint()..color = const Color(0xFF0B0F1A));
    for (final e in [-.13, .13]) {
      canvas.drawCircle(head + Offset(e * w, h * .01), w * .045, glow);
    }
    if (r.carry) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(cx, top.dy + h * .5), width: w * .5, height: h * .16), Radius.circular(2)), Paint()..color = const Color(0xFF7B1F2B));
      canvas.drawRect(Rect.fromCenter(center: Offset(cx, top.dy + h * .45), width: w * .46, height: h * .015), Paint()..color = const Color(0xFFD9B45A));
    }
  }

  @override
  bool shouldRepaint(covariant RealLibraryPainter old) => old.scene != scene || old.detail != detail;
}

/// Screen point → floor tile (ray/floor intersection), or null when pointing above the horizon.
(int, int)? pickFloor(Offset p, Size size, ({double x, double y, double yaw, double eye}) c) {
  final w = size.width, h = size.height;
  final f = w / 2 / math.tan(35 * math.pi / 180);
  final sy = p.dy - h * RealLibraryPainter.horizon;
  if (sy <= 1) return null;
  final depth = c.eye * f / sy;
  final lat = (p.dx - w / 2) * depth / f;
  final fx = math.cos(c.yaw), fy = math.sin(c.yaw);
  final rx = -math.sin(c.yaw), ry = math.cos(c.yaw);
  final wx = c.x + fx * depth + rx * lat, wy = c.y + fy * depth + ry * lat;
  return (wx.floor(), wy.floor());
}

/// What the reader tapped: marches the view ray over the tile grid and returns the first object it
/// hits (shelf, table, desk, chair, plant, wall) or the floor tile under it.
(int, int)? pickTile(Offset p, Size size, ({double x, double y, double yaw, double eye}) c, Bookstore store) {
  final w = size.width, h = size.height;
  final f = w / 2 / math.tan(35 * math.pi / 180);
  final lat = (p.dx - w / 2) / f, drop = (p.dy - h * RealLibraryPainter.horizon) / f;
  final fx = math.cos(c.yaw), fy = math.sin(c.yaw), rx = -math.sin(c.yaw), ry = math.cos(c.yaw);
  const heights = {'#': 3.0, 'S': 2.3, 'T': .78, 'D': 1.0, 'C': .95, 'P': 1.6, 'F': 1.5};
  for (var d = .2; d < 26; d += .04) {
    final z = c.eye - drop * d;
    final wx = c.x + fx * d + rx * lat * d, wy = c.y + fy * d + ry * lat * d;
    final tx = wx.floor(), ty = wy.floor();
    if (z <= 0) return (tx, ty);
    final ht = heights[store.at(tx, ty)];
    if (ht != null && z <= ht) return (tx, ty);
  }
  return null;
}
