import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/price_widgets.dart';
import '../domain/book.dart';

/// Hard Copy / Soft Copy (PDF) selection cards.
class FormatSelector extends StatelessWidget {
  const FormatSelector({super.key, required this.book, required this.selected, required this.onChanged, this.ownsPdf = false});
  final Book book;
  final BookFormat selected;
  final ValueChanged<BookFormat> onChanged;
  final bool ownsPdf;

  @override
  Widget build(BuildContext context) {
    final hardOk = book.hardAvailable;
    final pdfOk = book.pdfAvailable;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _FormatCard(
              selected: selected == BookFormat.hard,
              enabled: hardOk,
              onTap: () => onChanged(BookFormat.hard),
              icon: Icons.menu_book_rounded,
              name: 'Hard Copy',
              price: book.hard,
              status: !hardOk ? 'Unavailable' : (book.stock <= 0 ? 'Out of stock' : (book.lowStock ? 'Only ${book.stock} left' : 'In stock')),
              statusColor: book.stock <= 0 ? AppColors.discount : (book.lowStock ? const Color(0xFFF59E0B) : AppColors.success),
              badges: const ['Home delivery'],
              info: 'Delivered in 3–5 days · Cash on delivery',
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _FormatCard(
              selected: selected == BookFormat.pdf,
              enabled: pdfOk,
              onTap: () => onChanged(BookFormat.pdf),
              icon: Icons.picture_as_pdf_rounded,
              name: 'Soft Copy (PDF)',
              price: book.pdf,
              status: !pdfOk ? 'Not available' : (ownsPdf ? 'In your library' : 'Available'),
              statusColor: pdfOk ? AppColors.success : AppColors.discount,
              badges: const ['Instant access', '50% cheaper', 'No delivery charges'],
              info: 'Read instantly in the app',
            ),
          ),
        ],
      ),
    );
  }
}

class _FormatCard extends StatelessWidget {
  const _FormatCard({
    required this.selected,
    required this.enabled,
    required this.onTap,
    required this.icon,
    required this.name,
    required this.price,
    required this.status,
    required this.statusColor,
    required this.badges,
    required this.info,
  });
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;
  final IconData icon;
  final String name;
  final FormatPrice price;
  final String status;
  final Color statusColor;
  final List<String> badges;
  final String info;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SpaceEntrance(child: Semantics(
      selected: selected,
      button: true,
      label: bvT('$name, ${Money.pkr(price.selling)}'),
      child: PressableScale(
        onTap: enabled ? onTap : null,
        child: AnimatedContainer(
          duration: Motion.of(context, Motion.normal),
          curve: Motion.emphasized,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: selected ? AppColors.secondary.withValues(alpha: dark ? 0.22 : 0.07) : (dark ? AppColors.darkSurface : Colors.white),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? AppColors.secondary : (dark ? AppColors.borderDark : AppColors.border), width: selected ? 2 : 1),
            boxShadow: selected ? [BoxShadow(color: AppColors.secondary.withValues(alpha: 0.2), blurRadius: 18, offset: const Offset(0, 8))] : const [],
          ),
          child: Opacity(
            opacity: enabled ? 1 : 0.45,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, color: AppColors.secondary),
                    const Spacer(),
                    AnimatedScale(
                      scale: selected ? 1 : 0,
                      duration: Motion.of(context, Motion.slow),
                      curve: Curves.elasticOut,
                      child: Icon(Icons.check_circle_rounded, color: AppColors.secondary, size: 22),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(name, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 6),
                PriceBlock(price: price, size: PriceSize.small),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Container(
                      width: 7,
                      height: 7,
                      decoration: BoxDecoration(color: statusColor, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 5),
                    Flexible(
                      child: Text(
                        status,
                        style: TextStyle(fontSize: 12, color: statusColor, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: [
                    for (final b in badges)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(6)),
                        child: Text(b, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700)),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(info, style: TextStyle(fontSize: 11, color: AppColors.muted)),
              ],
            ),
          ),
        ),
      ),
    ));
  }
}
