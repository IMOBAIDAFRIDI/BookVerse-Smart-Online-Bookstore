import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

final sharedPrefsProvider = Provider<SharedPreferences>((ref) => throw UnimplementedError('overridden in main()'));

class ThemeController extends Notifier<ThemeMode> {
  @override
  ThemeMode build() {
    final v = ref.read(sharedPrefsProvider).getString('theme_mode');
    return ThemeMode.values.firstWhere((m) => m.name == v, orElse: () => ThemeMode.system);
  }

  void set(ThemeMode m) {
    state = m;
    ref.read(sharedPrefsProvider).setString('theme_mode', m.name);
  }
}

final themeModeProvider = NotifierProvider<ThemeController, ThemeMode>(ThemeController.new);

/// Circular reveal when switching light/dark: snapshot the current frame,
/// switch theme underneath, then shrink a hole in the snapshot outward
/// from the tap point.
class ThemeRevealScope extends StatefulWidget {
  const ThemeRevealScope({super.key, required this.child});
  final Widget child;

  static ThemeRevealScopeState? of(BuildContext context) => context.findAncestorStateOfType<ThemeRevealScopeState>();

  @override
  State<ThemeRevealScope> createState() => ThemeRevealScopeState();
}

class ThemeRevealScopeState extends State<ThemeRevealScope> with SingleTickerProviderStateMixin {
  final _boundary = GlobalKey();
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  ui.Image? _snapshot;
  Offset _origin = Offset.zero;

  /// Call with the global tap position and the actual theme change.
  Future<void> reveal(Offset origin, VoidCallback change) async {
    final reduced = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final ro = _boundary.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (reduced || ro == null || _c.isAnimating) {
      change();
      return;
    }
    final img = await ro.toImage(pixelRatio: MediaQuery.devicePixelRatioOf(context));
    setState(() {
      _snapshot = img;
      _origin = origin;
    });
    change();
    await _c.forward(from: 0);
    setState(() => _snapshot = null);
    img.dispose();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    textDirection: TextDirection.ltr,
    children: [
      RepaintBoundary(key: _boundary, child: widget.child),
      if (_snapshot != null)
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _c,
              builder: (_, _) => ClipPath(
                clipper: _InverseCircle(_origin, Curves.easeInOutCubic.transform(_c.value)),
                child: RawImage(image: _snapshot, fit: BoxFit.cover),
              ),
            ),
          ),
        ),
    ],
  );
}

class _InverseCircle extends CustomClipper<Path> {
  _InverseCircle(this.c, this.t);
  final Offset c;
  final double t;

  @override
  Path getClip(Size s) {
    final maxR = math.sqrt(s.width * s.width + s.height * s.height);
    return Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & s), Path()..addOval(Rect.fromCircle(center: c, radius: maxR * t)));
  }

  @override
  bool shouldReclip(_InverseCircle o) => o.t != t;
}
