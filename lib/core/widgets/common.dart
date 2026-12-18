import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';
import 'dart:ui';

import 'package:flutter_animate/flutter_animate.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shimmer/shimmer.dart';

import '../animations/motion.dart';
import '../errors/app_exception.dart';
import '../theme/app_colors.dart';

class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title, this.subtitle, this.onSeeAll, this.trailing});
  final String title;
  final String? subtitle;
  final VoidCallback? onSeeAll;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 26, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: t.titleLarge),
                if (subtitle != null) Text(subtitle!, style: t.bodySmall?.copyWith(color: AppColors.muted)),
              ],
            ),
          ),
          ?trailing,
          if (onSeeAll != null) TextButton(onPressed: onSeeAll, child: Text(bvT('See all'))),
        ],
      ),
    );
  }
}

class ShimmerBox extends StatelessWidget {
  const ShimmerBox({super.key, this.width, this.height, this.radius = 12});
  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Shimmer.fromColors(
      baseColor: dark ? AppColors.darkSurfaceHigh : const Color(0xFFE9EDF3),
      highlightColor: dark ? const Color(0xFF2A3550) : Colors.white,
      enabled: !Motion.reduced(context),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(radius)),
      ),
    );
  }
}

class ShelfShimmer extends StatelessWidget {
  const ShelfShimmer({super.key, this.height = 300});
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      scrollDirection: Axis.horizontal,
      itemCount: 5,
      separatorBuilder: (_, _) => const SizedBox(width: 14),
      itemBuilder: (_, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: const [
          ShimmerBox(width: 150, height: 210),
          SizedBox(height: 10),
          ShimmerBox(width: 120, height: 14),
          SizedBox(height: 6),
          ShimmerBox(width: 80, height: 12),
        ],
      ),
    ),
  );
}

class RatingStars extends StatelessWidget {
  const RatingStars({super.key, required this.rating, this.size = 14, this.count});
  final double rating;
  final double size;
  final int? count;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 1; i <= 5; i++)
        Icon(
          rating >= i ? Icons.star_rounded : (rating >= i - 0.5 ? Icons.star_half_rounded : Icons.star_outline_rounded),
          size: size,
          color: AppColors.accent,
        ),
      if (count != null) ...[
        const SizedBox(width: 4),
        Text(
          count == 0 ? 'No reviews' : '($count)',
          style: TextStyle(fontSize: size * 0.85, color: AppColors.muted),
        ),
      ],
    ],
  );
}

/// Wishlist heart with a particle-burst animation.
class HeartButton extends StatefulWidget {
  const HeartButton({super.key, required this.active, required this.onTap, this.size = 22});
  final bool active;
  final Future<void> Function() onTap;
  final double size;

  @override
  State<HeartButton> createState() => _HeartButtonState();
}

class _HeartButtonState extends State<HeartButton> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 600));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.active ? 'Remove from wishlist' : 'Add to wishlist',
      child: GestureDetector(
        onTap: () {
          if (!widget.active && !Motion.reduced(context)) _c.forward(from: 0);
          widget.onTap();
        },
        child: Container(
          width: widget.size + 16,
          height: widget.size + 16,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.92),
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)],
          ),
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, _) => CustomPaint(
              painter: _BurstPainter(_c.value),
              child: Transform.scale(
                scale: 1 + math.sin(_c.value * math.pi) * 0.35,
                child: Icon(
                  widget.active ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  size: widget.size,
                  color: widget.active ? AppColors.discount : AppColors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BurstPainter extends CustomPainter {
  _BurstPainter(this.t);
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    if (t == 0 || t == 1) return;
    final c = size.center(Offset.zero);
    final colors = [AppColors.discount, AppColors.accent, AppColors.secondary];
    for (var i = 0; i < 10; i++) {
      final a = i * math.pi * 2 / 10;
      final r = size.width * 0.3 + t * size.width * 0.55;
      canvas.drawCircle(c + Offset(math.cos(a), math.sin(a)) * r, (1 - t) * 3.2, Paint()..color = colors[i % 3].withValues(alpha: 1 - t));
    }
  }

  @override
  bool shouldRepaint(_BurstPainter old) => old.t != t;
}

class GlassCard extends StatelessWidget {
  const GlassCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.radius = 20});
  final Widget child;
  final EdgeInsets padding;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            color: (dark ? AppColors.darkSurface : Colors.white).withValues(alpha: dark ? 0.72 : 0.78),
            borderRadius: BorderRadius.circular(radius),
            border: Border.all(color: Colors.white.withValues(alpha: dark ? 0.08 : 0.6)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Animated empty state with a floating illustration.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, required this.message, this.actionLabel, this.onAction});
  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final reduced = Motion.reduced(context);
    Widget art = Container(
      width: 132,
      height: 132,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: [AppColors.secondary.withValues(alpha: 0.16), AppColors.accent.withValues(alpha: 0.16)]),
      ),
      child: Icon(icon, size: 58, color: AppColors.secondary),
    );
    if (!reduced) {
      art = art.animate(onPlay: (c) => c.repeat(reverse: true)).moveY(begin: -6, end: 6, duration: 1800.ms, curve: Curves.easeInOut);
    }
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        art,
        const SizedBox(height: 24),
        Text(title, style: t.headlineSmall, textAlign: TextAlign.center),
        const SizedBox(height: 8),
        Text(
          message,
          style: t.bodyMedium?.copyWith(color: AppColors.muted),
          textAlign: TextAlign.center,
        ),
        if (actionLabel != null) ...[const SizedBox(height: 22), FilledButton(onPressed: onAction, child: Text(actionLabel!))],
      ],
    );
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: reduced ? content : content.animate().fadeIn(duration: Motion.slow).slideY(begin: 0.08, end: 0),
      ),
    );
  }
}

/// Error view with a working retry button. Picks the right illustration
/// for offline / session-expired / server errors.
class ErrorView extends StatelessWidget {
  const ErrorView({super.key, required this.error, this.onRetry});
  final Object error;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final e = AppException.from(error);
    final (icon, title) = switch (e.code) {
      'OFFLINE' => (Icons.wifi_off_rounded, 'No internet connection'),
      'AUTH_REQUIRED' || 'session_expired' => (Icons.lock_clock_rounded, 'Session expired'),
      'FORBIDDEN' || 'PDF_ACCESS_DENIED' => (Icons.lock_rounded, 'Access denied'),
      _ => (Icons.cloud_off_rounded, 'Something went wrong'),
    };
    return EmptyState(icon: icon, title: title, message: e.message, actionLabel: onRetry == null ? null : 'Try again', onAction: onRetry);
  }
}

/// Animated circular success checkmark (CustomPainter).
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({super.key, this.size = 96, this.color});
  final double size;
  final Color? color;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => Motion.reduced(context) ? _c.value = 1 : _c.forward());
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: bvT('Success'),
    child: AnimatedBuilder(
      animation: _c,
      builder: (_, _) => CustomPaint(size: Size.square(widget.size), painter: _CheckPainter(_c.value, widget.color ?? AppColors.success)),
    ),
  );
}

class _CheckPainter extends CustomPainter {
  _CheckPainter(this.t, this.color);
  final double t;
  final Color color;

  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero);
    final circleT = Curves.easeOutBack.transform((t / 0.5).clamp(0, 1));
    canvas.drawCircle(c, s.width / 2 * circleT, Paint()..color = color);
    final checkT = ((t - 0.45) / 0.55).clamp(0.0, 1.0);
    if (checkT == 0) return;
    final path = Path()
      ..moveTo(s.width * 0.28, s.height * 0.52)
      ..lineTo(s.width * 0.44, s.height * 0.67)
      ..lineTo(s.width * 0.73, s.height * 0.36);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * Curves.easeOut.transform(checkT)),
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = s.width * 0.08
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter o) => o.t != t;
}

/// Small badge with an animated count (cart, notifications).
class CountBadge extends StatelessWidget {
  const CountBadge({super.key, required this.count, required this.child});
  final int count;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      child,
      Positioned(
        right: -4,
        top: -4,
        child: AnimatedScale(
          scale: count > 0 ? 1 : 0,
          duration: Motion.of(context, Motion.slow),
          curve: Curves.elasticOut,
          child: AnimatedSwitcher(
            duration: Motion.of(context, Motion.normal),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Container(
              key: ValueKey(count),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              constraints: const BoxConstraints(minWidth: 18),
              decoration: BoxDecoration(color: AppColors.discount, borderRadius: BorderRadius.circular(20)),
              child: Text(
                '${count > 99 ? '99+' : count}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

void showAppSnack(BuildContext context, String message, {bool error = false, String? actionLabel, VoidCallback? onAction}) =>
    showMessengerSnack(ScaffoldMessenger.of(context), message, error: error, actionLabel: actionLabel, onAction: onAction);

/// Same as [showAppSnack] for code that awaits first: grab the messenger
/// before the `await`, so the message still shows if the widget rebuilt.
void showMessengerSnack(ScaffoldMessengerState messenger, String message, {bool error = false, String? actionLabel, VoidCallback? onAction}) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(error ? Icons.error_outline_rounded : Icons.check_circle_rounded, color: error ? const Color(0xFFFCA5A5) : AppColors.success),
            const SizedBox(width: 10),
            Expanded(child: Text(message, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w500))),
          ],
        ),
        action: actionLabel == null ? null : SnackBarAction(label: actionLabel, onPressed: onAction ?? () {}, textColor: AppColors.accent),
      ),
    );
}
