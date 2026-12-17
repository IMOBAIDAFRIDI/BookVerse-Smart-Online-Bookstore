import 'package:bookverse/core/animations/space_fx.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/pricing/pricing.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/book_cover.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/widgets/common.dart';
import '../../cart/data/cart_repository.dart';
import '../../cart/presentation/cart_screen.dart' show SummaryRow;
import '../../profile/data/profile_repository.dart';
import '../../checkout/presentation/payment_methods.dart';
import '../data/orders_repository.dart';
import 'invoice.dart' deferred as invoice;

Color statusColor(String s) => switch (s) {
  'Delivered' || 'In your library' => AppColors.success,
  'Cancelled' || 'Payment failed' || 'Returned' => AppColors.discount,
  'Refunded' => AppColors.muted,
  'Payment pending' || 'Pending' => const Color(0xFFF59E0B),
  _ => AppColors.secondary,
};

class OrdersScreen extends ConsumerWidget {
  const OrdersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: BackAwareAppBar(title: const SpaceText('My orders'), fallback: '/profile'),
    body: ref
        .watch(myOrdersProvider)
        .when(
          loading: () => ListView(
            padding: const EdgeInsets.all(16),
            children: List.generate(
              4,
              (_) => const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: ShimmerBox(height: 110),
              ),
            ),
          ),
          error: (e, _) => ErrorView(
            error: e,
            onRetry: () => ref.invalidate(myOrdersProvider),
          ),
          data: (orders) => orders.isEmpty
              ? EmptyState(
                  icon: Icons.receipt_long_outlined,
                  title: 'No orders yet',
                  message: 'When you buy books, you can track them here.',
                  actionLabel: 'Shop now',
                  onAction: () => context.go('/home'),
                )
              : RefreshIndicator(
                  onRefresh: () async => ref.invalidate(myOrdersProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: orders.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, i) => Entrance3D(
                      index: i,
                      axis: Axis.vertical,
                      child: Builder(
                        builder: (context) {
                          final o = orders[i];
                          return Card(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => context.push('/orders/${o.id}'),
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Row(
                                  children: [
                                    SizedBox(
                                      width: 70,
                                      height: 90,
                                      child: Stack(
                                        children: [
                                          for (
                                            var k = 0;
                                            k < o.items.length.clamp(0, 3);
                                            k++
                                          )
                                            Positioned(
                                              left: k * 10.0,
                                              top: k * 4.0,
                                              child: SizedBox(
                                                width: 50,
                                                height: 74,
                                                child: BookCover(
                                                  url: o.items[k].cover,
                                                  title: o.items[k].title,
                                                  radius: 6,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            o.number,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                          Text(
                                            DateFormat.yMMMd().add_jm().format(
                                              o.createdAt,
                                            ),
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: AppColors.muted,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            '${o.items.length} item(s) · ${Money.pkr(o.grandTotal)}',
                                          ),
                                          const SizedBox(height: 6),
                                          _StatusPill(o.displayStatus),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.chevron_right_rounded),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),
        ),
  );
}

class _StatusPill extends StatelessWidget {
  const _StatusPill(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    final c = statusColor(text);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(color: c, fontWeight: FontWeight.w700, fontSize: 12),
      ),
    );
  }
}

const physicalSteps = [
  'pending',
  'confirmed',
  'processing',
  'packed',
  'shipped',
  'out_for_delivery',
  'delivered',
];

class OrderDetailScreen extends ConsumerWidget {
  const OrderDetailScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(orderProvider(orderId));
    return Scaffold(
      appBar: BackAwareAppBar(title: const SpaceText('Order details'), fallback: '/orders'),
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(orderProvider(orderId)),
        ),
        data: (o) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            o.number,
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          Text(
                            'Placed ${DateFormat.yMMMd().add_jm().format(o.createdAt)}',
                            style: TextStyle(color: AppColors.muted),
                          ),
                        ],
                      ),
                    ),
                    _StatusPill(o.displayStatus),
                  ],
                ),
                if (o.awaitingOnlinePayment) ...[
                  const SizedBox(height: 12),
                  Card(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.12),
                    child: ListTile(
                      leading: const Icon(Icons.hourglass_top_rounded),
                      title: const SpaceText('Payment pending'),
                      subtitle: const Text(
                        'Complete payment to confirm this order and unlock any PDFs.',
                      ),
                      trailing: FilledButton(
                        onPressed: o.latestPaymentId == null
                            ? null
                            : () => context.push(
                                '/payment/${o.id}?pid=${o.latestPaymentId}&method=${o.paymentMethod}',
                              ),
                        child: const Text('Pay now'),
                      ),
                    ),
                  ),
                ],
                if (o.hasPhysical &&
                    ![
                      'cancelled',
                      'refunded',
                      'returned',
                    ].contains(o.status)) ...[
                  const SizedBox(height: 18),
                  DeliveryTracker(order: o),
                ],
                const SizedBox(height: 18),
                Text('Items', style: Theme.of(context).textTheme.titleMedium),
                for (final i in o.items)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    onTap: () => context.push('/book/${i.bookId}'),
                    leading: SizedBox(
                      width: 44,
                      child: BookCover(url: i.cover, title: i.title, radius: 6),
                    ),
                    title: SpaceText(
                      i.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      i.format == BookFormat.pdf
                          ? 'PDF · ${switch (i.digitalStatus) {
                              _ when i.raw['refund_status'] != null && i.raw['refund_status'] != 'refunded' => _refundLabel(i.raw['refund_status'] as String),
                              'in_library' || 'access_granted' => 'In your library',
                              'refunded' => 'Refunded',
                              _ when i.raw['refund_status'] == 'refunded' => 'Refunded',
                              'access_revoked' => 'Access revoked',
                              _ => o.isCancelled ? 'Cancelled' : 'Awaiting payment',
                            }}'
                          : 'Hard copy × ${i.quantity}${i.raw['refund_status'] == null ? '' : ' · ${_refundLabel(i.raw['refund_status'] as String)}'}',
                    ),
                    trailing: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          Money.pkr(i.lineTotal),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        if (i.unitOriginal != null &&
                            i.unitOriginal! > i.unitPrice)
                          Text(
                            '${i.discountPercent.toDouble().round()}% OFF',
                            style: TextStyle(
                              color: AppColors.discount,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                if (o.items.any((i) => i.digitalStatus == 'in_library'))
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => context.go('/library'),
                      icon: const Icon(Icons.auto_stories_rounded),
                      label: const Text('Open My Library'),
                    ),
                  ),
                const Divider(height: 28),
                SummaryRow(
                  'Original price',
                  Money.pkr(o.subtotalOriginal),
                  muted: true,
                  strike: o.productSavings > dec(0),
                ),
                SummaryRow('Subtotal', Money.pkr(o.subtotal)),
                if (o.couponDiscount > dec(0))
                  SummaryRow(
                    'Coupon ${o.couponCode ?? ''}',
                    '− ${Money.pkr(o.couponDiscount)}',
                    color: AppColors.success,
                  ),
                SummaryRow(
                  'Delivery',
                  o.hasPhysical ? Money.pkr(o.deliveryFee) : 'Not required',
                ),
                SummaryRow('Total', Money.pkr(o.grandTotal), bold: true),
                SummaryRow(
                  'You saved',
                  Money.pkr(o.productSavings + o.couponDiscount),
                  color: AppColors.success,
                ),
                SummaryRow(
                  'Payment',
                  '${PayMethod.fromCode(o.paymentMethod).label} · ${o.paymentStatus.replaceAll('_', ' ')}',
                  muted: true,
                ),
                if (o.address != null) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: SpaceText(o.address!['recipient'] as String? ?? ''),
                      subtitle: Text(
                        [
                          o.address!['line1'],
                          o.address!['line2'],
                          o.address!['city'],
                          o.address!['province'],
                        ].whereType<String>().join(', '),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final p = ref.read(profileProvider).value;
                        final messenger = ScaffoldMessenger.of(context);
                        try {
                          await invoice.loadLibrary();
                          await invoice.shareInvoice(o, customerName: p?.fullName);
                          showMessengerSnack(messenger, 'Invoice BookVerse-${o.number}.pdf downloaded');
                        } catch (e) {
                          showMessengerSnack(messenger, 'Could not create the invoice. Please try again.', error: true);
                        }
                      },
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('Download invoice'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () async {
                        try {
                          final n = await ref
                              .read(ordersRepositoryProvider)
                              .reorder(o.id);
                          await ref.read(cartProvider.notifier).refresh();
                          if (context.mounted) {
                            if (n == 0) {
                              showAppSnack(context, 'You already own every PDF in this order – open it from My Library.',
                                  actionLabel: 'Library', onAction: () => context.go('/library'));
                            } else {
                              showAppSnack(
                                context,
                                n == 1 ? '1 item added to your cart' : '$n items added to your cart',
                                actionLabel: 'Cart',
                                onAction: () => context.push('/cart'),
                              );
                            }
                          }
                        } catch (e) {
                          if (context.mounted) {
                            showAppSnack(
                              context,
                              AppException.from(e).message,
                              error: true,
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.replay_rounded),
                      label: const Text('Reorder'),
                    ),
                    if (o.cancellable)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.discount,
                        ),
                        onPressed: () =>
                            _reasonDialog(context, ref, o, cancel: true),
                        icon: const Icon(Icons.cancel_outlined),
                        label: const Text('Cancel order'),
                      ),
                    if (o.refundable && !o.cancellable)
                      OutlinedButton.icon(
                        onPressed: () => context.push('/orders/${o.id}/refund'),
                        icon: const Icon(Icons.currency_exchange_rounded),
                        label: const Text('Request refund'),
                      ),
                  ],
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _reasonDialog(
    BuildContext context,
    WidgetRef ref,
    Order o, {
    required bool cancel,
  }) async {
    final c = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: SpaceText(cancel ? 'Cancel this order?' : 'Request a refund'),
        content: TextField(
          controller: c,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Reason'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              ctx,
              c.text.trim().isEmpty
                  ? (cancel ? 'Changed my mind' : 'Requested by customer')
                  : c.text.trim(),
            ),
            child: Text(cancel ? 'Cancel order' : 'Submit'),
          ),
        ],
      ),
    );
    if (reason == null) return;
    try {
      final repo = ref.read(ordersRepositoryProvider);
      cancel
          ? await repo.cancel(o.id, reason)
          : await repo.requestRefund(o.id, reason);
      ref.invalidate(orderProvider(o.id));
      ref.invalidate(myOrdersProvider);
      if (context.mounted) {
        showAppSnack(
          context,
          cancel ? 'Order cancelled' : 'Refund request submitted',
        );
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnack(context, AppException.from(e).message, error: true);
      }
    }
  }
}

/// Animated timeline with a delivery van that drives to the current step.
class DeliveryTracker extends StatelessWidget {
  const DeliveryTracker({super.key, required this.order});
  final Order order;

  @override
  Widget build(BuildContext context) {
    final current = physicalSteps
        .indexOf(order.status ?? 'pending')
        .clamp(0, physicalSteps.length - 1);
    final progress = current / (physicalSteps.length - 1);
    final history = {for (final h in order.history) h['status'] as String: h};
    final ship = order.shipment;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Delivery tracking',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const Spacer(),
                if (ship?['tracking_number'] != null)
                  SelectableText(
                    '#${ship!['tracking_number']}',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
              ],
            ),
            if (order.estimatedDelivery != null && order.status != 'delivered')
              Text(
                'Estimated delivery ${DateFormat.MMMEd().format(order.estimatedDelivery!)}',
                style: TextStyle(color: AppColors.muted),
              ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, c) {
                return SizedBox(
                  height: 46,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: progress),
                    duration: Motion.of(
                      context,
                      const Duration(milliseconds: 1400),
                    ),
                    curve: Curves.easeInOutCubic,
                    builder: (_, v, _) => Stack(
                      children: [
                        Positioned(
                          left: 0,
                          right: 0,
                          top: 30,
                          child: Container(
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.border,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        Positioned(
                          left: 0,
                          top: 30,
                          child: Container(
                            width: c.maxWidth * v,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.success,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        Positioned(
                          left: (c.maxWidth - 36) * v,
                          top: 0,
                          child: Icon(
                            order.status == 'delivered'
                                ? Icons.home_rounded
                                : Icons.local_shipping_rounded,
                            color: AppColors.secondary,
                            size: 30,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
            for (var i = 0; i < physicalSteps.length; i++)
              _TimelineRow(
                title: physicalSteps[i]
                    .split('_')
                    .map((w) => w[0].toUpperCase() + w.substring(1))
                    .join(' '),
                time: history[physicalSteps[i]] == null
                    ? null
                    : DateTime.parse(
                        history[physicalSteps[i]]!['created_at'] as String,
                      ).toLocal(),
                note: history[physicalSteps[i]]?['note'] as String?,
                done: i <= current,
                active: i == current,
                last: i == physicalSteps.length - 1,
                index: i,
              ),
          ],
        ),
      ),
    );
  }
}

class _TimelineRow extends StatelessWidget {
  const _TimelineRow({
    required this.title,
    required this.done,
    required this.active,
    required this.last,
    required this.index,
    this.time,
    this.note,
  });
  final String title;
  final DateTime? time;
  final String? note;
  final bool done;
  final bool active;
  final bool last;
  final int index;

  @override
  Widget build(BuildContext context) {
    final row = IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Column(
            children: [
              Container(
                width: 18,
                height: 18,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done ? AppColors.success : Colors.transparent,
                  border: Border.all(
                    color: done ? AppColors.success : AppColors.border,
                    width: 2,
                  ),
                  boxShadow: active
                      ? [
                          BoxShadow(
                            color: AppColors.success.withValues(alpha: 0.4),
                            blurRadius: 10,
                            spreadRadius: 2,
                          ),
                        ]
                      : null,
                ),
                child: done
                    ? const Icon(Icons.check, size: 12, color: Colors.white)
                    : null,
              ),
              if (!last)
                Expanded(
                  child: Container(
                    width: 2,
                    color: done ? AppColors.success : AppColors.border,
                  ),
                ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                      color: done ? null : AppColors.muted,
                    ),
                  ),
                  if (time != null)
                    Text(
                      DateFormat.MMMd().add_jm().format(time!),
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.muted,
                      ),
                    ),
                  if (note != null && note!.isNotEmpty)
                    Text(note!, style: const TextStyle(fontSize: 12)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (Motion.reduced(context)) return row;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: 250 + index * 80),
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 12 * (1 - v)), child: c),
      ),
      child: row,
    );
  }
}

String _refundLabel(String s) => switch (s) {
  'requested' => 'Refund requested',
  'awaiting_return' => 'Return approved – send it back',
  'refunded' => 'Refunded',
  'rejected' => 'Refund rejected',
  _ => s,
};
