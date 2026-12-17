import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import 'motion.dart';

/// Pointer / touch position (−0.5…0.5), fed by a Listener around the whole
/// app – it steers the 3D camera (parallax "look around").
final ambientPointer = ValueNotifier<Offset>(Offset.zero);

/// A small real-time 3D scene behind every page, like a game menu:
/// * a star field flying toward the camera (perspective projection, depth
///   fog, motion streaks);
/// * solid 3D books (box meshes: cover, back, spine, page block) tumbling
///   through space, lit by a directional light (Lambert shading) and
///   depth-sorted (painter's algorithm);
/// * the camera eases toward the pointer.
/// It never takes input and pauses for "reduce motion".
class Ambient3D extends StatefulWidget {
  const Ambient3D({super.key});
  @override
  State<Ambient3D> createState() => _Ambient3DState();
}

/// GPU nebula shader (compiled from shaders/nebula.frag); null until loaded
/// or if the device cannot run it – the scene then simply skips it.
ui.FragmentProgram? _nebula;
bool _nebulaRequested = false;

class _Ambient3DState extends State<Ambient3D> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(seconds: 60));

  @override
  void initState() {
    super.initState();
    if (!_nebulaRequested) {
      _nebulaRequested = true;
      ui.FragmentProgram.fromAsset('shaders/nebula.frag').then((p) {
        _nebula = p;
        if (mounted) setState(() {});
      }).catchError((Object _) {});
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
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
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(painter: _Scene(_c, ambientPointer, dark), size: Size.infinite),
      ),
    );
  }
}

class _V3 {
  const _V3(this.x, this.y, this.z);
  final double x, y, z;
  _V3 operator +(_V3 o) => _V3(x + o.x, y + o.y, z + o.z);
  _V3 operator -(_V3 o) => _V3(x - o.x, y - o.y, z - o.z);
  _V3 cross(_V3 o) => _V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double dot(_V3 o) => x * o.x + y * o.y + z * o.z;
  _V3 norm() {
    final l = math.sqrt(x * x + y * y + z * z);
    return l == 0 ? this : _V3(x / l, y / l, z / l);
  }

  _V3 rotY(double a) => _V3(x * math.cos(a) + z * math.sin(a), y, -x * math.sin(a) + z * math.cos(a));
  _V3 rotX(double a) => _V3(x, y * math.cos(a) - z * math.sin(a), y * math.sin(a) + z * math.cos(a));
  _V3 rotZ(double a) => _V3(x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a), z);
}

class _Scene extends CustomPainter {
  _Scene(this.t, this.pointer, this.dark) : super(repaint: Listenable.merge([t, pointer]));
  final Animation<double> t;
  final ValueNotifier<Offset> pointer;
  final bool dark;

  static Offset _cam = Offset.zero; // eased camera yaw/pitch
  static final _stars = [for (var i = 0; i < 90; i++) (math.Random(i * 7 + 1).nextDouble() * 2 - 1, math.Random(i * 13 + 5).nextDouble() * 2 - 1, math.Random(i * 29 + 3).nextDouble())];
  static final _books = [
    for (var i = 0; i < 7; i++)
      (
        math.Random(i * 41 + 2).nextDouble() * 2 - 1, // x
        math.Random(i * 23 + 9).nextDouble() * 2 - 1, // y
        math.Random(i * 11 + 4).nextDouble(), // z phase
        math.Random(i * 5 + 7).nextDouble(), // spin phase
        i,
      ),
  ];
  static const _palette = [Color(0xFF7C3AED), Color(0xFFF59E0B), Color(0xFF0EA5E9), Color(0xFFEC4899), Color(0xFF10B981), Color(0xFF6366F1), Color(0xFFEF4444)];
  static final _light = const _V3(-0.4, -0.7, -0.6).norm();

  @override
  void paint(Canvas canvas, Size size) {
    final time = t.value * 60; // seconds
    final target = pointer.value;
    _cam = Offset.lerp(_cam, target, 0.06)!;
    final yaw = _cam.dx * 0.5, pitch = _cam.dy * 0.35;
    // ---- GPU nebula (volumetric clouds) behind everything
    final prog = _nebula;
    if (prog != null) {
      try {
        final sh = prog.fragmentShader();
        var k = 0;
        void f1(double v) => sh.setFloat(k++, v);
        void col(Color c) {
          f1(c.r);
          f1(c.g);
          f1(c.b);
          f1(1);
        }

        f1(size.width);
        f1(size.height);
        f1(time);
        f1(_cam.dx);
        f1(_cam.dy);
        col(AppColors.secondary);
        col(AppColors.accent);
        col(dark ? AppColors.darkBackground : AppColors.background);
        f1(dark ? 0.75 : 0.32);
        canvas.drawRect(Offset.zero & size, Paint()..shader = sh);
      } catch (_) {}
    }
    final f = size.shortestSide * 0.9; // focal length
    final c = size.center(Offset.zero);

    Offset? project(_V3 p, [double? outScale]) {
      final q = p.rotY(yaw).rotX(pitch);
      if (q.z <= 0.05) return null;
      return Offset(c.dx + q.x / q.z * f, c.dy + q.y / q.z * f);
    }

    double depthOf(_V3 p) => p.rotY(yaw).rotX(pitch).z;

    // ---- warp star field: stars fly toward the camera, streaks grow with speed
    for (final (sx, sy, sz) in _stars) {
      final z = 4.0 - ((sz * 4 + time * 0.35) % 4.0); // 4 → 0
      final p = _V3(sx * 2.2, sy * 1.4, z + 0.15);
      final a = project(p);
      final b = project(_V3(p.x, p.y, p.z + 0.18));
      if (a == null || b == null) continue;
      final near = (1 - z / 4).clamp(0.0, 1.0);
      final col = (sz > 0.7 ? AppColors.accent : sz > 0.4 ? AppColors.secondary : (dark ? Colors.white : AppColors.secondary));
      canvas.drawLine(a, b, Paint()
        ..color = col.withValues(alpha: (dark ? 0.85 : 0.45) * near * near)
        ..strokeWidth = 0.6 + 2.2 * near
        ..strokeCap = StrokeCap.round);
    }

    // ---- 3D books: build faces, light them, sort back-to-front, draw
    final faces = <(double, List<Offset>, Color)>[];
    for (final (bx, by, bz, ph, i) in _books) {
      final z = 1.4 + 3.2 * ((bz + time * 0.025) % 1.0); // slowly drifting away/back
      final center = _V3(bx * 1.6, by * 0.9 + math.sin(time * 0.6 + i) * 0.08, z);
      final ry = time * (0.35 + ph * 0.4) + ph * 6;
      final rx = math.sin(time * 0.3 + i) * 0.5;
      final rz = math.cos(time * 0.2 + ph * 3) * 0.3;
      const w = 0.18, h = 0.25, d = 0.05; // half sizes
      _V3 tf(_V3 v) => v.rotX(rx).rotY(ry).rotZ(rz) + center;
      final corners = [
        for (final x in [-w, w])
          for (final y in [-h, h])
            for (final zz in [-d, d]) tf(_V3(x, y, zz)),
      ];
      // index: x(0/1)*4 + y(0/1)*2 + z(0/1)
      final quads = <(List<int>, Color)>[
        ([1, 3, 7, 5], _palette[i % _palette.length]), // front cover (z+)
        ([0, 4, 6, 2], Color.lerp(_palette[i % _palette.length], Colors.black, 0.35)!), // back cover
        ([0, 1, 3, 2], Color.lerp(_palette[i % _palette.length], Colors.black, 0.2)!), // spine (x-)
        ([4, 6, 7, 5], const Color(0xFFF4EEDC)), // page block (x+)
        ([2, 3, 7, 6], const Color(0xFFEDE5CF)), // top pages
        ([0, 4, 5, 1], const Color(0xFFE4DAC0)), // bottom pages
      ];
      for (final (q, col) in quads) {
        final pts = q.map((k) => corners[k]).toList();
        final n = (pts[1] - pts[0]).cross(pts[2] - pts[0]).norm();
        final viewDir = (pts[0]).rotY(yaw).rotX(pitch); // camera at origin
        final nv = n.rotY(yaw).rotX(pitch);
        if (nv.dot(viewDir) > 0) continue; // back-face culling
        final proj = <Offset>[];
        var ok = true;
        for (final p in pts) {
          final o = project(p);
          if (o == null) {
            ok = false;
            break;
          }
          proj.add(o);
        }
        if (!ok) continue;
        final lambert = (-n.dot(_light)).clamp(0.0, 1.0);
        final fog = (1 - (depthOf(center) - 1.4) / 3.6).clamp(0.15, 1.0);
        final lit = Color.lerp(Colors.black, col, 0.35 + 0.65 * lambert)!;
        final avgZ = pts.fold(0.0, (a, p) => a + depthOf(p)) / 4;
        faces.add((avgZ, proj, lit.withValues(alpha: (dark ? 0.6 : 0.55) * fog)));
      }
    }
    faces.sort((a, b) => b.$1.compareTo(a.$1));
    for (final (_, pts, col) in faces) {
      final path = Path()..addPolygon(pts, true);
      canvas.drawPath(path, Paint()..color = col);
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6
        ..color = Colors.white.withValues(alpha: col.a * 0.35));
    }
  }

  @override
  bool shouldRepaint(_Scene o) => o.dark != dark;
}
