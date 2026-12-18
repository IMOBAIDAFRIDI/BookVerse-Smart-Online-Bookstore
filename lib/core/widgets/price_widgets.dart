import 'package:material_ui/material_ui.dart';
import 'package:bookverse/core/config/texts.dart';

import '../animations/motion.dart';
import '../pricing/pricing.dart';
import '../theme/app_colors.dart';
import '../utils/money.dart';

class DiscountBadge extends StatelessWidget {
  const DiscountBadge({super.key, required this.percent, this.compact = false});
  final int percent;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (percent <= 0) return const SizedBox.shrink();
    return Container(
      padding: EdgeInsets.symmetric(horizontal: compact ? 7 : 10, vertical: compact ? 3 : 5),
      decoration: BoxDecoration(color: AppColors.discount, borderRadius: BorderRadius.circular(8)),
      child: Text(bvT('$percent% OFF'),
        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: compact ? 10.5 : 12.5, letterSpacing: 0.2),
      ),
    );
  }
}

/// The spec's price presentation:
///   Rs. 15,000 (grey, struck)  ·  Rs. 3,000 (large bold)  ·  80% OFF  ·  You Save Rs. 12,000
/// Prices animate smoothly when the selected format changes.
class PriceBlock extends StatelessWidget {
  const PriceBlock({super.key, required this.price, this.size = PriceSize.large, this.showSavings = true, this.label});
  final FormatPrice price;
  final PriceSize size;
  final bool showSavings;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final big = switch (size) {
      PriceSize.large => 30.0,
      PriceSize.medium => 20.0,
      PriceSize.small => 15.0,
    };
    final d = Motion.of(context, Motion.normal);
    return AnimatedSwitcher(
      duration: d,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.25), end: Offset.zero).animate(a),
          child: child,
        ),
      ),
      child: Column(
        key: ValueKey('${price.format}-${price.selling}-${price.original}'),
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (label != null) Text(label!, style: t.labelSmall?.copyWith(color: AppColors.muted, letterSpacing: 0.8)),
          if (price.hasDiscount)
            Text(
              Money.pkr(price.original),
              style: TextStyle(
                fontSize: big * 0.5,
                color: dark ? AppColors.mutedDark : AppColors.muted,
                decoration: TextDecoration.lineThrough,
                decorationColor: AppColors.muted,
              ),
            ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Text(
                Money.pkr(price.selling),
                style: TextStyle(fontSize: big, fontWeight: FontWeight.w800, color: dark ? Colors.white : AppColors.primary, height: 1.15, letterSpacing: -0.5),
              ),
              if (price.hasDiscount) DiscountBadge(percent: price.discountPercentRounded, compact: size != PriceSize.large),
            ],
          ),
          if (showSavings && price.hasDiscount)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(bvT('You Save ${Money.pkr(price.savings)}'),
                style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w700, fontSize: big * 0.45 < 12 ? 12 : big * 0.45),
              ),
            ),
        ],
      ),
    );
  }
}

enum PriceSize { small, medium, large }

/// Compact two-format price row used on product cards.
class DualPriceRow extends StatelessWidget {
  const DualPriceRow({super.key, required this.pricing});
  final BookPricing pricing;

  @override
  Widget build(BuildContext context) {
    final hard = pricing.hard;
    final pdf = pricing.pdf;
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget row(IconData icon, FormatPrice p) => Row(
      children: [
        Icon(icon, size: 13, color: AppColors.secondary),
        const SizedBox(width: 4),
        Flexible(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: Money.pkr(p.selling),
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: dark ? Colors.white : AppColors.primary),
                ),
                if (p.hasDiscount)
                  TextSpan(
                    text: '  ${Money.pkr(p.original)}',
                    style: TextStyle(fontSize: 11, color: AppColors.muted, decoration: TextDecoration.lineThrough),
                  ),
              ],
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [row(Icons.menu_book_rounded, hard), const SizedBox(height: 2), row(Icons.picture_as_pdf_rounded, pdf)],
    );
  }
}
