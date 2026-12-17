import 'package:material_ui/material_ui.dart';

import '../animations/celebrate.dart';
import '../animations/motion.dart';
import 'book_cover.dart';

/// Global key on the cart icon so items can "fly" into it.
final cartIconKey = GlobalKey(debugLabel: 'cart-icon');

/// Animates a miniature cover from [from] into the cart icon.
Future<void> flyToCart(BuildContext context, GlobalKey from, {String? coverUrl, required String title}) async {
  if (Motion.reduced(context)) return;
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final src = from.currentContext?.findRenderObject() as RenderBox?;
  final dst = cartIconKey.currentContext?.findRenderObject() as RenderBox?;
  if (overlay == null || src == null || dst == null || !src.attached || !dst.attached) return;
  final start = src.localToGlobal(src.size.center(Offset.zero));
  final end = dst.localToGlobal(dst.size.center(Offset.zero));
  final controller = AnimationController(vsync: Navigator.of(context), duration: const Duration(milliseconds: 650));
  final curve = CurvedAnimation(parent: controller, curve: Curves.easeInOutCubic);
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) {
      return AnimatedBuilder(
        animation: curve,
        builder: (_, _) {
          final t = curve.value;
          // quadratic bezier arc
          final ctrl = Offset((start.dx + end.dx) / 2, start.dy - 160);
          final p = Offset(
            (1 - t) * (1 - t) * start.dx + 2 * (1 - t) * t * ctrl.dx + t * t * end.dx,
            (1 - t) * (1 - t) * start.dy + 2 * (1 - t) * t * ctrl.dy + t * t * end.dy,
          );
          final scale = 1 - t * 0.75;
          return Positioned(
            left: p.dx - 30 * scale,
            top: p.dy - 45 * scale,
            child: IgnorePointer(
              child: Opacity(
                opacity: t < 0.9 ? 1 : (1 - t) * 10,
                child: Transform.rotate(
                  angle: t * 0.6,
                  child: SizedBox(
                    width: 60 * scale,
                    height: 90 * scale,
                    child: BookCover(url: coverUrl, title: title, radius: 6),
                  ),
                ),
              ),
            ),
          );
        },
      );
    },
  );
  overlay.insert(entry);
  await controller.forward();
  entry.remove();
  controller.dispose();
  // reward burst where the book lands
  if (context.mounted) celebrate(context, at: end);
}
