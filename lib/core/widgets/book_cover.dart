import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/app_colors.dart';
import '../config/env.dart';

final _storageCover = RegExp(r'firebasestorage\.googleapis\.com/.+/o/covers%2F([A-Za-z0-9-]+)\.jpg');

/// Covers are also published as small WebP files on the website's own CDN
/// (`/c/<id>.webp`, ~5 KB, cached by the browser). They load far faster than
/// the originals in Cloud Storage; the original is used if a copy is missing
/// (for example a book an admin added after the last deploy).
String? fastCoverUrl(String? url) {
  if (url == null) return null;
  final m = _storageCover.firstMatch(url);
  return m == null ? url : '${Env.liveUrl}/c/${m.group(1)}.webp';
}

/// Cached, rounded book cover with a typographic fallback.
class BookCover extends StatelessWidget {
  const BookCover({super.key, required this.url, required this.title, this.radius = 12, this.heroTag, this.width, this.height});
  final String? url;
  final String title;
  final double radius;
  final String? heroTag;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context) {
    final fallback = _Fallback(title: title);
    Widget img = ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: url == null
            ? fallback
            : CachedNetworkImage(
                imageUrl: fastCoverUrl(url)!,
                fit: BoxFit.cover,
                memCacheWidth: 480,
                fadeInDuration: const Duration(milliseconds: 200),
                placeholder: (_, _) => fallback,
                errorWidget: (_, _, _) => fastCoverUrl(url) == url
                    ? fallback
                    : CachedNetworkImage(
                        imageUrl: url!,
                        fit: BoxFit.cover,
                        memCacheWidth: 480,
                        placeholder: (_, _) => fallback,
                        errorWidget: (_, _, _) => fallback,
                      ),
              ),
      ),
    );
    if (heroTag != null) img = Hero(tag: heroTag!, child: img);
    return img;
  }
}

class _Fallback extends StatelessWidget {
  const _Fallback({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    final hue = (title.hashCode % 360).abs().toDouble();
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [HSLColor.fromAHSL(1, hue, 0.55, 0.45).toColor(), AppColors.primary],
        ),
      ),
      padding: const EdgeInsets.all(10),
      alignment: Alignment.bottomLeft,
      child: Text(
        title,
        maxLines: 4,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13, height: 1.2),
      ),
    );
  }
}

/// Interactive 3D book: drag to rotate, shows spine and page block.
/// Built with Transform + perspective (no external 3D engine).
class Book3D extends StatefulWidget {
  const Book3D({super.key, required this.coverUrl, required this.title, this.width = 190, this.heroTag, this.autoRotate = true});
  final String? coverUrl;
  final String title;
  final double width;
  final String? heroTag;
  final bool autoRotate;

  @override
  State<Book3D> createState() => _Book3DState();
}

class _Book3DState extends State<Book3D> with SingleTickerProviderStateMixin {
  late final AnimationController _intro;
  double _angle = -0.35;
  double _dragStart = 0;

  @override
  void initState() {
    super.initState();
    _intro = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))
      ..addListener(() {
        setState(() => _angle = -0.35 + math.sin(_intro.value * math.pi) * 0.25);
      });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (widget.autoRotate && !(MediaQuery.maybeDisableAnimationsOf(context) ?? false)) _intro.forward();
    });
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.width;
    final h = w * 1.5;
    final depth = w * 0.16;
    final showSpine = _angle > 0;
    final cover = BookCover(url: widget.coverUrl, title: widget.title, radius: 4, width: w, height: h, heroTag: widget.heroTag);
    return Semantics(
      label: bvT('3D cover of ${widget.title}. Drag to rotate.'),
      child: GestureDetector(
        onHorizontalDragStart: (d) {
          _intro.stop();
          _dragStart = d.localPosition.dx;
        },
        onHorizontalDragUpdate: (d) => setState(() {
          _angle = (_angle + (d.localPosition.dx - _dragStart) / 220).clamp(-1.25, 1.25);
          _dragStart = d.localPosition.dx;
        }),
        onDoubleTap: () => setState(() => _angle = -0.35),
        child: SizedBox(
          width: w + depth * 1.5,
          height: h + 30,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // soft floor shadow
              Positioned(
                bottom: 0,
                child: Container(
                  width: w * 0.9,
                  height: 18,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(100),
                    boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.28), blurRadius: 22, spreadRadius: 2)],
                  ),
                ),
              ),
              Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateY(_angle),
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    // page block (visible when rotated left)
                    if (!showSpine)
                      Positioned(
                        right: -depth,
                        top: 3,
                        bottom: 3,
                        child: Transform(
                          alignment: Alignment.centerLeft,
                          transform: Matrix4.identity()..rotateY(math.pi / 2),
                          child: Container(
                            width: depth,
                            decoration: const BoxDecoration(gradient: LinearGradient(colors: [Color(0xFFF3EFE6), Color(0xFFE2DCCD), Color(0xFFF3EFE6)])),
                            child: CustomPaint(painter: _PageLines()),
                          ),
                        ),
                      ),
                    // spine (visible when rotated right)
                    if (showSpine)
                      Positioned(
                        left: -depth,
                        top: 0,
                        bottom: 0,
                        child: Transform(
                          alignment: Alignment.centerRight,
                          transform: Matrix4.identity()..rotateY(-math.pi / 2),
                          child: Container(
                            width: depth,
                            color: AppColors.primary,
                            alignment: Alignment.center,
                            child: RotatedBox(
                              quarterTurns: 1,
                              child: Text(
                                widget.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ),
                    Container(
                      decoration: BoxDecoration(
                        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(6, 10))],
                      ),
                      child: Stack(
                        children: [
                          cover,
                          // hinge shading
                          Positioned.fill(
                            child: IgnorePointer(
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  gradient: LinearGradient(
                                    stops: const [0, 0.04, 0.08, 1],
                                    colors: [
                                      Colors.black.withValues(alpha: 0.35),
                                      Colors.white.withValues(alpha: 0.18),
                                      Colors.transparent,
                                      Colors.black.withValues(alpha: 0.06),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageLines extends CustomPainter {
  @override
  void paint(Canvas c, Size s) {
    final p = Paint()
      ..color = const Color(0x22000000)
      ..strokeWidth = 0.6;
    for (var x = 2.0; x < s.width; x += 2.4) {
      c.drawLine(Offset(x, 0), Offset(x, s.height), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
