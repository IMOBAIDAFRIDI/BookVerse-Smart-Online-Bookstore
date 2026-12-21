import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../refunds/presentation/refund_screens.dart';
import 'package:material_ui/material_ui.dart';
import 'package:uuid/uuid.dart';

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
import '../../orders/data/orders_repository.dart';
import '../../profile/data/profile_repository.dart';
import '../../profile/presentation/address_form.dart';
import '../../../core/services/firebase_providers.dart';
import 'payment_methods.dart';

/// Payment environment from settings/paymentGateways (public, no secrets).
final paymentModeProvider = StreamProvider<String>((ref) => ref.watch(firestoreProvider).doc('settings/paymentGateways').snapshots().map((d) => (d.data()?['mode'] as String?) ?? 'sandbox'));

/// 5-step checkout: Review → Delivery → Payment → Order review → Confirmation.
/// All money is recalculated by place_order() on the server.
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  int _step = 0;
  String? _addressId;
  PayMethod? _method;
  bool _busy = false;
  final _idempotency = const Uuid().v4(); // one key per checkout attempt

  List<String> _labels(bool physical) => ['Review', if (physical) 'Delivery', 'Payment', 'Confirm'];

  Future<void> _place(CartState s) async {
    setState(() => _busy = true);
    try {
      final r = await ref
          .read(ordersRepositoryProvider)
          .place(method: _method!.code, addressId: s.quote!.hasPhysical ? _addressId : null, coupon: s.coupon, idempotencyKey: _idempotency);
      ref.invalidate(myOrdersProvider);
      await ref.read(cartProvider.notifier).refresh();
      if (!mounted) return;
      if (r.requiresOnlinePayment) {
        context.pushReplacement('/payment/${r.orderId}?pid=${r.paymentId}&method=${_method!.code}');
      } else {
        context.pushReplacement('/order-success/${r.orderId}');
      }
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    return Scaffold(
      appBar: BackAwareAppBar(title: SpaceText(bvT('Checkout')), fallback: '/cart'),
      body: cart.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(cartProvider)),
        data: (s) {
          final q = s.quote;
          if (s.active.isNotEmpty && q == null) {
            return EmptyState(
              icon: Icons.cloud_off_rounded,
              title: bvT('Checkout server not reachable'),
              message: bvT('Secure checkout runs on our server (Cloud Functions). It is not available right now – your cart is saved, please try again shortly.'),
              actionLabel: bvT('Retry'),
              onAction: () => ref.invalidate(cartProvider),
            );
          }
          if (s.active.isEmpty || q == null) {
            return EmptyState(
              icon: Icons.shopping_bag_outlined,
              title: bvT('Nothing to check out'),
              message: bvT('Your cart is empty.'),
              actionLabel: bvT('Browse books'),
              onAction: () => context.go('/home'),
            );
          }
          final physical = q.hasPhysical;
          final labels = _labels(physical);
          final kind = labels[_step];
          if ((_method == PayMethod.cod && !q.codAllowed) || (_method != null && !q.methodEnabled(_method!.code))) _method = null;
          final content = switch (kind) {
            'Review' => _ReviewStep(state: s),
            'Delivery' => _DeliveryStep(selected: _addressId, onSelect: (id) => setState(() => _addressId = id)),
            'Payment' => _PaymentStep(quote: q, selected: _method, onSelect: (m) => setState(() => _method = m)),
            _ => _ConfirmStep(state: s, addressId: _addressId, method: _method!),
          };
          final canNext = switch (kind) {
            'Review' => q.isValid,
            'Delivery' => _addressId != null,
            'Payment' => _method != null,
            _ => !_busy,
          };
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: Column(
                children: [
                  _Progress(labels: [...labels, 'Done'], step: _step),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: Motion.of(context, Motion.slow),
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(begin: const Offset(0.08, 0), end: Offset.zero).animate(a),
                          child: c,
                        ),
                      ),
                      child: KeyedSubtree(key: ValueKey(kind), child: content),
                    ),
                  ),
                  SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          if (_step > 0) OutlinedButton(onPressed: () => setState(() => _step--), child: Text(bvT('Back'))),
                          if (_step > 0) const SizedBox(width: 12),
                          Expanded(
                            child: FilledButton(
                              onPressed: !canNext
                                  ? null
                                  : () {
                                      if (_step < labels.length - 1) {
                                        setState(() => _step++);
                                      } else {
                                        _place(s);
                                      }
                                    },
                              child: _busy
                                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                                  : Text(
                                      kind == 'Confirm'
                                          ? (_method == PayMethod.cod ? 'Place order · ${Money.pkr(q.grandTotal)}' : 'Pay ${Money.pkr(q.grandTotal)}')
                                          : 'Continue',
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.labels, required this.step});
  final List<String> labels;
  final int step;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedContainer(
                duration: Motion.of(context, Motion.slow),
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: i < step ? AppColors.success : (i == step ? AppColors.secondary : Colors.transparent),
                  border: Border.all(color: i <= step ? Colors.transparent : AppColors.border, width: 2),
                ),
                child: Center(
                  child: i < step
                      ? const Icon(Icons.check_rounded, size: 18, color: Colors.white)
                      : Text(bvT('${i + 1}'),
                          style: TextStyle(fontWeight: FontWeight.w800, color: i == step ? Colors.white : AppColors.muted),
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(labels[i], style: TextStyle(fontSize: 11, fontWeight: i == step ? FontWeight.w800 : FontWeight.w500)),
            ],
          ),
          if (i < labels.length - 1)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 18),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(end: i < step ? 1 : 0),
                  duration: Motion.of(context, Motion.slow),
                  builder: (_, v, _) => LinearProgressIndicator(value: v, minHeight: 3, color: AppColors.success, backgroundColor: AppColors.border),
                ),
              ),
            ),
        ],
      ],
    ),
  );
}

class _ReviewStep extends StatelessWidget {
  const _ReviewStep({required this.state});
  final CartState state;

  @override
  Widget build(BuildContext context) {
    final q = state.quote!;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        for (final e in q.errors)
          Card(
            color: AppColors.discount.withValues(alpha: 0.08),
            child: ListTile(
              leading: Icon(Icons.error_outline, color: AppColors.discount),
              title: SpaceText(e['message'] as String),
            ),
          ),
        for (final i in state.active)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: SizedBox(
              width: 44,
              child: BookCover(url: i.book.coverUrl, title: i.book.title, radius: 6),
            ),
            title: SpaceText(i.book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text('${i.format.label}${i.format == BookFormat.hard ? ' × ${i.quantity}' : ''}'),
            trailing: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(Money.pkr(i.line.lineTotal), style: const TextStyle(fontWeight: FontWeight.w800)),
                if (i.price.hasDiscount)
                  Text(
                    Money.pkr(i.line.lineOriginal),
                    style: TextStyle(fontSize: 12, color: AppColors.muted, decoration: TextDecoration.lineThrough),
                  ),
              ],
            ),
          ),
        const Divider(),
        _Totals(quote: q),
        if (q.hasDigital && q.hasPhysical)
          const _Note(
            Icons.info_outline_rounded,
            'Mixed order: PDFs unlock instantly after online payment; hard copies ship to your address. Cash on Delivery is not available for PDFs.',
          ),
        if (q.hasDigital && !q.hasPhysical) const _Note(Icons.bolt_rounded, 'PDF-only order – no address or delivery charges needed.'),
      ],
    );
  }
}

class _Totals extends StatelessWidget {
  const _Totals({required this.quote});
  final Quote quote;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      SummaryRow('Original price', Money.pkr(quote.subtotalOriginal), muted: true, strike: quote.productSavings > dec(0)),
      SummaryRow('Subtotal', Money.pkr(quote.subtotal)),
      if (quote.couponDiscount > dec(0)) SummaryRow('Coupon ${quote.couponCode ?? ''}', '− ${Money.pkr(quote.couponDiscount)}', color: AppColors.success),
      SummaryRow(
        'Delivery',
        quote.hasPhysical ? (quote.deliveryFee > dec(0) ? Money.pkr(quote.deliveryFee) : 'Free') : 'Not required',
        color: quote.deliveryFee == dec(0) ? AppColors.success : null,
      ),
      const Divider(),
      SummaryRow('Total', Money.pkr(quote.grandTotal), bold: true),
      if (quote.totalSavings > dec(0)) SummaryRow('Total savings', Money.pkr(quote.totalSavings), color: AppColors.success),
    ],
  );
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(top: 14),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: AppColors.secondary.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        Icon(icon, color: AppColors.secondary),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _DeliveryStep extends ConsumerWidget {
  const _DeliveryStep({required this.selected, required this.onSelect});
  final String? selected;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return ref
        .watch(addressesProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(addressesProvider)),
          data: (list) {
            if (selected == null && list.isNotEmpty) {
              WidgetsBinding.instance.addPostFrameCallback((_) => onSelect((list.where((a) => a.isDefault).firstOrNull ?? list.first).id));
            }
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(bvT('Deliver to'), style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                RadioGroup<String>(
                  groupValue: selected,
                  onChanged: (v) => v == null ? null : onSelect(v),
                  child: Column(
                    children: [
                      for (final a in list)
                        Card(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: BorderSide(color: selected == a.id ? AppColors.secondary : AppColors.border, width: selected == a.id ? 2 : 1),
                          ),
                          child: RadioListTile<String>(
                            value: a.id,
                            title: SpaceText(bvT('${a.label} · ${a.recipient}')),
                            subtitle: Text(bvT('${a.oneLine}\n${a.phone}')),
                            isThreeLine: true,
                            secondary: IconButton(
                              tooltip: bvT('Edit'),
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => showAddressForm(context, existing: a),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () async {
                    final a = await showAddressForm(context);
                    if (a != null) onSelect(a.id);
                  },
                  icon: const Icon(Icons.add_location_alt_outlined),
                  label: Text(bvT('Add a new address')),
                ),
                const _Note(Icons.local_shipping_outlined, 'Standard delivery across Pakistan in 3–5 working days.'),
              ],
            );
          },
        );
  }
}

class _PaymentStep extends ConsumerWidget {
  const _PaymentStep({required this.quote, required this.selected, required this.onSelect});
  final Quote quote;
  final PayMethod? selected;
  final ValueChanged<PayMethod> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sandbox = (ref.watch(paymentModeProvider).value ?? 'sandbox') == 'sandbox';
    final methods = PayMethod.values.where((m) => (sandbox || m != PayMethod.sandbox) && quote.methodEnabled(m.code)).toList();
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(child: Text(bvT('Choose a payment method'), style: Theme.of(context).textTheme.titleMedium)),
            Text(bvT('All amounts in PKR'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
        ),
        if (quote.hasDigital)
          Padding(
            padding: EdgeInsets.only(top: 6),
            child: Text(bvT('Your cart has PDF books, so an online payment is required. PDFs unlock automatically after the payment is verified.'),
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
          ),
        const SizedBox(height: 10),
        for (final (i, m) in methods.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: Entrance3D(
              index: i,
              child: PaymentMethodCard(
                method: m,
                sandbox: sandbox,
                selected: selected == m,
                onTap: () => onSelect(m),
                disabledReason: m == PayMethod.cod && !quote.codAllowed ? (quote.hasDigital ? 'Not available for PDF purchases' : 'Not available') : null,
              ),
            ),
          ),
        const _Note(
          Icons.lock_outline_rounded,
          'BookVerse never asks for your wallet PIN/MPIN or banking password, and never stores card numbers or CVV. Card details are tokenised on your device; wallets are approved in the official app.',
        ),
      ],
    );
  }
}

class _ConfirmStep extends ConsumerWidget {
  const _ConfirmStep({required this.state, required this.addressId, required this.method});
  final CartState state;
  final String? addressId;
  final PayMethod method;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = state.quote!;
    final addr = (ref.watch(addressesProvider).value ?? const <Address>[]).where((a) => a.id == addressId).firstOrNull;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(bvT('Review your order'), style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 10),
        Card(
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.receipt_long_rounded),
                title: SpaceText(bvT('${state.active.length} item(s)')),
                subtitle: Text(state.active.map((i) => '${i.book.title} (${i.format == BookFormat.pdf ? 'PDF' : 'Hard ×${i.quantity}'})').join(', ')),
              ),
              if (q.hasPhysical && addr != null)
                ListTile(leading: const Icon(Icons.location_on_outlined), title: SpaceText(addr.recipient), subtitle: Text(addr.oneLine)),
              ListTile(leading: Icon(method.icon), title: SpaceText(method.label)),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _Totals(quote: q),
        const SizedBox(height: 8),
        RefundNotice(hasPdf: q.hasDigital, hasHard: q.hasPhysical),
        const SizedBox(height: 4),
        Text(bvT('By placing this order you agree to the BookVerse terms. Totals are verified again by our server.'),
          style: TextStyle(fontSize: 12, color: AppColors.muted),
        ),
      ],
    );
  }
}
