import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import '../../../core/config/site_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/price_widgets.dart';
import '../data/cart_repository.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Shopping cart'))),
      body: cart.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(cartProvider)),
        data: (s) {
          if (s.items.isEmpty) {
            return EmptyState(
              icon: Icons.shopping_bag_outlined,
              title: bvT('Your cart is empty'),
              message: bvT('Hard copies and PDFs you add will appear here.'),
              actionLabel: bvT('Start shopping'),
              onAction: () => context.go('/home'),
            );
          }
          final wide = MediaQuery.sizeOf(context).width >= 900;
          final list = ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (s.quote != null && !s.quote!.isValid)
                for (final e in s.quote!.errors)
                  Card(
                    color: AppColors.discount.withValues(alpha: 0.08),
                    child: ListTile(
                      leading: Icon(Icons.warning_amber_rounded, color: AppColors.discount),
                      title: SpaceText(e['message'] as String),
                    ),
                  ),
              for (final i in s.active) _CartTile(item: i),
              if (s.active.isEmpty)
                Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(bvT('Everything is saved for later.'), textAlign: TextAlign.center),
                ),
              if (s.saved.isNotEmpty) ...[
                const SizedBox(height: 18),
                Text(bvT('Saved for later (${s.saved.length})'), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                for (final i in s.saved) _CartTile(item: i, saved: true),
              ],
            ],
          );
          final summary = _Summary(state: s);
          if (wide) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1200),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: list),
                    Expanded(
                      flex: 4,
                      child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: summary),
                    ),
                  ],
                ),
              ),
            );
          }
          return Column(
            children: [
              Expanded(child: list),
              Material(
                elevation: 12,
                color: Theme.of(context).colorScheme.surface,
                child: SafeArea(
                  top: false,
                  child: Padding(padding: const EdgeInsets.all(16), child: summary),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _CartTile extends ConsumerWidget {
  const _CartTile({required this.item, this.saved = false});
  final CartItem item;
  final bool saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(cartProvider.notifier);
    Future<void> run(Future<void> Function() f) async {
      try {
        await f();
      } catch (e) {
        if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
      }
    }

    final p = item.price;
    return SpaceEntrance(child: Dismissible(
      key: ValueKey(item.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(color: AppColors.discount, borderRadius: BorderRadius.circular(16)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_rounded, color: Colors.white),
            SizedBox(width: 6),
            Text(bvT('Remove'), style: TextStyle(color: Colors.white)),
          ],
        ),
      ),
      onDismissed: (_) => run(() => c.remove(item)),
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => context.push('/book/${item.book.id}'),
                child: SizedBox(
                  width: 70,
                  height: 104,
                  child: BookCover(url: item.book.coverUrl, title: item.book.title, radius: 8),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(item.book.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.titleSmall),
                    Text(item.book.authorLine, style: TextStyle(color: AppColors.muted, fontSize: 12)),
                    const SizedBox(height: 6),
                    // format switcher
                    SegmentedButton<BookFormat>(
                      style: const ButtonStyle(visualDensity: VisualDensity.compact, tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                      showSelectedIcon: false,
                      segments: [
                        ButtonSegment(
                          value: BookFormat.hard,
                          label: Text(bvT('Hard'), style: TextStyle(fontSize: 12)),
                          enabled: item.book.inStock || item.format == BookFormat.hard,
                        ),
                        ButtonSegment(
                          value: BookFormat.pdf,
                          label: Text(bvT('PDF'), style: TextStyle(fontSize: 12)),
                          enabled: item.book.pdfAvailable,
                        ),
                      ],
                      selected: {item.format},
                      onSelectionChanged: saved ? null : (v) => run(() => c.changeFormat(item, v.first)),
                    ),
                    const SizedBox(height: 8),
                    PriceBlock(price: p, size: PriceSize.small),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (item.format == BookFormat.hard && !saved)
                          _Qty(value: item.quantity, max: item.book.stock.clamp(1, 20), onChanged: (q) => run(() => c.setQuantity(item, q)))
                        else if (item.format == BookFormat.pdf)
                          Text(bvT('1 digital copy'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        const Spacer(),
                        TextButton(onPressed: () => run(() => c.saveForLater(item, !saved)), child: Text(saved ? 'Move to cart' : 'Save for later')),
                        // Swipe-to-remove is not discoverable with a mouse – always offer a button too.
                        IconButton(
                          tooltip: bvT('Remove from cart'),
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: () => run(() => c.remove(item)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ));
  }
}

class _Qty extends StatelessWidget {
  const _Qty({required this.value, required this.max, required this.onChanged});
  final int value;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 36,
    decoration: BoxDecoration(
      border: Border.all(color: AppColors.border),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(iconSize: 18, tooltip: bvT('Decrease'), onPressed: value > 1 ? () => onChanged(value - 1) : null, icon: const Icon(Icons.remove_rounded)),
        AnimatedSwitcher(
          duration: Motion.of(context, Motion.fast),
          transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
          child: Text(bvT('$value'),
            key: ValueKey(value),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        IconButton(iconSize: 18, tooltip: bvT('Increase'), onPressed: value < max ? () => onChanged(value + 1) : null, icon: const Icon(Icons.add_rounded)),
      ],
    ),
  );
}

class _Summary extends ConsumerStatefulWidget {
  const _Summary({required this.state});
  final CartState state;

  @override
  ConsumerState<_Summary> createState() => _SummaryState();
}

class _SummaryState extends ConsumerState<_Summary> {
  late final _coupon = TextEditingController(text: widget.state.coupon);
  bool _applying = false;

  @override
  Widget build(BuildContext context) {
    final q = widget.state.quote;
    final local = widget.state.localTotals;
    if (widget.state.active.isEmpty) return const SizedBox.shrink();
    final sub = q?.subtotal ?? local.subtotal;
    final orig = q?.subtotalOriginal ?? local.subtotalOriginal;
    final fee = q?.deliveryFee ?? local.deliveryFee;
    final coupon = q?.couponDiscount ?? local.couponDiscount;
    final total = q?.grandTotal ?? local.grandTotal;
    final savings = q?.totalSavings ?? local.totalSavings;
    final hasHard = q?.hasPhysical ?? local.hasPhysical;
    final threshold = q?.freeDeliveryThreshold ?? dec(5000);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (ref.watch(configProvider).feature('coupons'))
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _coupon,
                textCapitalization: TextCapitalization.characters,
                decoration: InputDecoration(
                  isDense: true,
                  hintText: bvT('Coupon code (try WELCOME10)'),
                  prefixIcon: const Icon(Icons.local_offer_outlined),
                  suffixIcon: widget.state.coupon != null
                      ? IconButton(
                          tooltip: bvT('Remove coupon'),
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () async {
                            _coupon.clear();
                            await ref.read(cartProvider.notifier).applyCoupon(null);
                          },
                        )
                      : null,
                ),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(
              onPressed: _applying
                  ? null
                  : () async {
                      final code = _coupon.text.trim();
                      final messenger = ScaffoldMessenger.of(context);
                      if (code.isEmpty) {
                        showMessengerSnack(messenger, 'Enter a coupon code', error: true);
                        return;
                      }
                      setState(() => _applying = true);
                      try {
                        await ref.read(cartProvider.notifier).applyCoupon(code);
                        showMessengerSnack(messenger, 'Coupon applied');
                      } catch (e) {
                        showMessengerSnack(messenger, AppException.from(e).message, error: true);
                      } finally {
                        if (mounted) setState(() => _applying = false);
                      }
                    },
              style: FilledButton.styleFrom(minimumSize: const Size(80, 48)),
              child: Text(bvT('Apply')),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SummaryRow('Original price', Money.pkr(orig), muted: true, strike: orig > sub),
        SummaryRow('Subtotal', Money.pkr(sub)),
        if (coupon > dec(0)) SummaryRow('Coupon (${q?.couponCode ?? widget.state.coupon})', '− ${Money.pkr(coupon)}', color: AppColors.success),
        SummaryRow('Delivery', !hasHard ? 'Free (PDF only)' : (fee == dec(0) ? 'Free' : Money.pkr(fee)), color: fee == dec(0) ? AppColors.success : null),
        if (hasHard && fee > dec(0))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(bvT('Free delivery on hard copies over ${Money.pkr(threshold)}'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        const Divider(height: 18),
        Row(
          children: [
            Text(bvT('Total'), style: Theme.of(context).textTheme.titleLarge),
            const Spacer(),
            AnimatedSwitcher(
              duration: Motion.of(context),
              transitionBuilder: (c, a) => FadeTransition(
                opacity: a,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, .3), end: Offset.zero).animate(a),
                  child: c,
                ),
              ),
              child: Text(
                Money.pkr(total),
                key: ValueKey(total),
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        if (savings > dec(0))
          Align(
            alignment: Alignment.centerRight,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: savings.toDouble()),
              duration: Motion.of(context, const Duration(milliseconds: 700)),
              builder: (_, v, _) => Text(bvT('You save ${Money.pkr(v.round())}'),
                style: TextStyle(color: AppColors.success, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        const SizedBox(height: 12),
        FilledButton(onPressed: (q?.isValid ?? true) ? () => context.push('/checkout') : null, child: Text(bvT('Proceed to checkout'))),
      ],
    );
  }
}

class SummaryRow extends StatelessWidget {
  const SummaryRow(this.label, this.value, {super.key, this.muted = false, this.strike = false, this.color, this.bold = false});
  final String label;
  final String value;
  final bool muted;
  final bool strike;
  final Color? color;
  final bool bold;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Text(
          label,
          style: TextStyle(color: muted ? AppColors.muted : null, fontWeight: bold ? FontWeight.w800 : null),
        ),
        const Spacer(),
        Text(
          value,
          style: TextStyle(
            color: color ?? (muted ? AppColors.muted : null),
            decoration: strike ? TextDecoration.lineThrough : null,
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
