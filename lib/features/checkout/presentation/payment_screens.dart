import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import '../../../core/animations/celebrate.dart';
import 'dart:async';

import 'package:confetti/confetti.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../cart/data/cart_repository.dart';
import '../../library/data/library_repository.dart';
import '../../orders/data/orders_repository.dart';
import '../domain/card_validation.dart';
import 'card_payment_form.dart';
import 'payment_methods.dart';

/// Payment page: card form or wallet/bank request, then a real-time waiting
/// screen. The screen only *displays* status – payments are confirmed on the
/// server by the gateway's signed notification + status inquiry.
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({super.key, required this.orderId, required this.paymentId, required this.method});
  final String orderId;
  final String paymentId;
  final String method;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  Map<String, dynamic>? _session;
  Object? _error;
  bool _busy = false;
  late PayMethod _method = PayMethod.fromCode(widget.method);
  final _mobile = TextEditingController();
  String? _mobileError;
  bool _started = false;
  bool _navigated = false;

  OrdersRepository get _repo => ref.read(ordersRepositoryProvider);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _mobile.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final s = await _repo.startPayment(widget.paymentId);
      if (!mounted) return;
      setState(() {
        _session = s;
        final st = s['status'] as String? ?? 'pending';
        _started = !['pending', 'failed', 'cancelled', 'expired'].contains(st) || st == 'paid';
        if (_method == PayMethod.cod) _method = PayMethod.sandbox;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool get _sandbox => (_session?['environment'] ?? 'sandbox') == 'sandbox';
  double get _amount => (_session?['amount'] as num?)?.toDouble() ?? 0;

  Future<void> _start({Map<String, String>? card}) async {
    String? mobile;
    if (_method.kind == PayKind.wallet) {
      mobile = PkMobile.normalize(_mobile.text);
      if (mobile == null) {
        setState(() => _mobileError = 'Enter a valid Pakistani mobile number (03XX XXXXXXX)');
        return;
      }
    }
    setState(() {
      _busy = true;
      _mobileError = null;
    });
    try {
      await _repo.initiatePayment(widget.paymentId, method: _method.code, mobile: mobile, card: card);
      if (mounted) setState(() => _started = true);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _onPaid() {
    if (_navigated) return;
    _navigated = true;
    ref.invalidate(myOrdersProvider);
    // The PDFs were just added on the server – reload the library (and "owned" badges) now.
    ref.invalidate(libraryProvider);
    ref.invalidate(cartProvider);
    Future<void>.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) context.pushReplacement('/order-success/${widget.orderId}');
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(appBar: AppBar(), body: ErrorView(error: _error!, onRetry: () => setState(() { _error = null; _load(); })));
    }
    if (_session == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final enabled = Map<String, dynamic>.from((_session!['enabled'] as Map?) ?? const {});
    final hasDigital = _session!['has_digital'] == true;
    final online = PayMethod.values.where((m) => m.online && (enabled[m.code] ?? true) != false && (_sandbox || m != PayMethod.sandbox)).toList();
    return Scaffold(
      appBar: AppBar(
        leading: backFallbackLeading(context, '/orders'),
        title: SpaceText('Pay for ${_session!['order_number']}'),
        actions: [
          if (_sandbox)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Chip(label: Text(bvT('SANDBOX MODE')), avatar: const Icon(Icons.science_rounded, size: 16), backgroundColor: AppColors.accent.withValues(alpha: .25)),
            ),
        ],
      ),
      body: StreamBuilder<Map<String, dynamic>>(
        stream: _repo.paymentStream(widget.paymentId),
        builder: (context, snap) {
          final p = snap.data ?? _session!;
          final status = (p['status'] as String?) ?? 'pending';
          if (status == 'paid' || status == 'partially_refunded') _onPaid();
          final showWaiting = _started && status != 'pending';
          return Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 40),
                children: [
                  _AmountHeader(amount: _amount, orderNumber: '${_session!['order_number']}', method: _method),
                  const SizedBox(height: 16),
                  AnimatedSwitcher(
                    duration: Motion.of(context, Motion.slow),
                    transitionBuilder: (c, a) => FadeTransition(opacity: a, child: ScaleTransition(scale: Tween(begin: .96, end: 1.0).animate(a), child: c)),
                    child: showWaiting
                        ? PaymentStatusView(
                            key: const ValueKey('wait'),
                            payment: p,
                            method: PayMethod.fromCode(p['method'] as String? ?? _method.code),
                            sandbox: _sandbox,
                            onRetry: () => setState(() => _started = false),
                          )
                        : Column(
                            key: ValueKey('form-${_method.code}'),
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (status == 'failed' || status == 'expired' || status == 'cancelled')
                                _Banner(
                                  icon: Icons.info_outline_rounded,
                                  color: AppColors.discount,
                                  text: 'Previous attempt ${status == 'failed' ? 'failed' : status}: ${p['last_message'] ?? ''}. You have not been charged – choose a method and try again.',
                                ),
                              Text(bvT('Payment method'), style: Theme.of(context).textTheme.titleMedium),
                              const SizedBox(height: 8),
                              SizedBox(
                                height: 46,
                                child: ListView(
                                  scrollDirection: Axis.horizontal,
                                  children: [
                                    for (final m in online)
                                      Padding(
                                        padding: const EdgeInsets.only(right: 8),
                                        child: ChoiceChip(
                                          showCheckmark: false,
                                          avatar: Icon(m.icon, size: 18, color: _method == m && m.color.computeLuminance() > 0.06 ? m.color : null),
                                          label: Text(m.label),
                                          selected: _method == m,
                                          onSelected: (_) => setState(() => _method = m),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 16),
                              ..._methodBody(hasDigital),
                            ],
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

  List<Widget> _methodBody(bool hasDigital) {
    switch (_method.kind) {
      case PayKind.card:
        return [
          CardPaymentForm(
            amount: _amount,
            sandbox: _sandbox,
            busy: _busy,
            debit: _method == PayMethod.debitCard,
            onPay: (t) => _start(card: {'token': t.token, 'brand': t.brand, 'last4': t.last4}),
          ),
        ];
      case PayKind.wallet:
        return [
          Row(
            children: [
              PaymentLogo(code: _method.code, icon: _method.icon, color: _method.color),
              const SizedBox(width: 12),
              Expanded(
                child: Text('We will send a payment request to your ${_method == PayMethod.otherWallet ? 'mobile wallet' : _method.label} account. Approve it in the official app – BookVerse never asks for your PIN or MPIN.',
                    style: TextStyle(color: AppColors.muted)),
              ),
            ],
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _mobile,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            onChanged: (_) => setState(() => _mobileError = null),
            decoration: InputDecoration(
              labelText: _method == PayMethod.otherWallet ? 'Wallet mobile number' : 'Registered ${_method.label} mobile number',
              hintText: bvT('03XX XXXXXXX'),
              prefixIcon: const Icon(Icons.phone_iphone_rounded),
              errorText: _mobileError,
              suffixIcon: PkMobile.normalize(_mobile.text) != null ? Icon(Icons.check_circle_rounded, color: AppColors.success) : null,
            ),
          ),
          const SizedBox(height: 16),
          _payButton('Send payment request · ${Money.pkr(_amount)}', Icons.send_to_mobile_rounded),
        ];
      case PayKind.bank:
        return [
          _Banner(
            icon: Icons.account_balance_rounded,
            color: AppColors.secondary,
            text: 'You will receive a unique payment reference. Pay exactly this amount from your banking app quoting the reference; the bank confirms the transfer to us automatically.',
          ),
          const SizedBox(height: 12),
          _payButton('Get payment reference · ${Money.pkr(_amount)}', Icons.receipt_long_rounded),
        ];
      case PayKind.sandbox:
      case PayKind.cod:
        return [
          _Banner(
            icon: Icons.science_rounded,
            color: AppColors.accent,
            text: 'Sandbox payment for demonstrations. You will approve or decline it in a clearly labelled simulator; no real money is involved.',
          ),
          const SizedBox(height: 12),
          _payButton('Start sandbox payment · ${Money.pkr(_amount)}', Icons.play_arrow_rounded),
        ];
    }
  }

  Widget _payButton(String label, IconData icon) => SizedBox(
    height: 54,
    child: FilledButton.icon(
      onPressed: _busy ? null : () => _start(),
      icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white)) : Icon(icon),
      label: Text(_busy ? 'Contacting the payment gateway…' : label),
    ),
  );
}

class _AmountHeader extends StatelessWidget {
  const _AmountHeader({required this.amount, required this.orderNumber, required this.method});
  final double amount;
  final String orderNumber;
  final PayMethod method;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      gradient: const LinearGradient(colors: [Color(0xFF312E81), Color(0xFF7C3AED)], begin: Alignment.topLeft, end: Alignment.bottomRight),
    ),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(bvT('TOTAL PAYABLE'), style: TextStyle(color: Colors.white60, fontSize: 11, letterSpacing: 1.6, fontWeight: FontWeight.w700)),
              const SizedBox(height: 4),
              Text(Money.pkr(amount), style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(bvT('Order $orderNumber · PKR'), style: const TextStyle(color: Colors.white70)),
            ],
          ),
        ),
        const Icon(Icons.verified_user_rounded, color: Colors.white70, size: 36),
      ],
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.color, required this.text});
  final IconData icon;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14), border: Border.all(color: color.withValues(alpha: 0.35))),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [Icon(icon, color: color, size: 20), const SizedBox(width: 10), Expanded(child: Text(text, style: const TextStyle(fontSize: 13)))],
    ),
  );
}

/// Real-time waiting / result view bound to payments/{id}.
class PaymentStatusView extends ConsumerStatefulWidget {
  const PaymentStatusView({super.key, required this.payment, required this.method, required this.sandbox, required this.onRetry});
  final Map<String, dynamic> payment;
  final PayMethod method;
  final bool sandbox;
  final VoidCallback onRetry;

  @override
  ConsumerState<PaymentStatusView> createState() => _PaymentStatusViewState();
}

class _PaymentStatusViewState extends ConsumerState<PaymentStatusView> {
  Timer? _tick;
  bool _checking = false;
  bool _acting = false;
  DateTime? _nextCheck;
  final _otp = TextEditingController();
  final _confetti = ConfettiController(duration: const Duration(seconds: 2));
  bool _celebrated = false;

  OrdersRepository get _repo => ref.read(ordersRepositoryProvider);
  String get _status => (widget.payment['status'] as String?) ?? 'pending';
  String get _id => widget.payment['id'] as String;

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => mounted ? setState(() {}) : null);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _otp.dispose();
    _confetti.dispose();
    super.dispose();
  }

  Duration get _left {
    final e = DateTime.tryParse('${widget.payment['expires_at'] ?? ''}');
    if (e == null) return Duration.zero;
    final d = e.difference(DateTime.now());
    return d.isNegative ? Duration.zero : d;
  }

  Future<void> _check() async {
    setState(() => _checking = true);
    try {
      final r = await _repo.checkPaymentStatus(_id);
      final wait = (r['retry_after_ms'] as num?)?.toInt();
      if (wait != null && wait > 0) _nextCheck = DateTime.now().add(Duration(milliseconds: wait));
      final bad = const {'failed', 'expired', 'cancelled', 'requires_reconciliation'}.contains(r['status']);
      if (mounted && (r['message'] as String?)?.isNotEmpty == true) showAppSnack(context, r['message'] as String, error: bad);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      _nextCheck ??= DateTime.now().add(const Duration(seconds: 8));
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _sim(String action) async {
    setState(() => _acting = true);
    try {
      await _repo.sandboxAction(_id, action, otp: _otp.text.trim().isEmpty ? null : _otp.text.trim());
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  Future<void> _cancel() async {
    setState(() => _acting = true);
    try {
      await _repo.cancelPayment(_id);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _acting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final st = _status;
    final open = ['awaiting_customer_approval', 'processing', 'verifying', 'pending'].contains(st);
    final paid = st == 'paid' || st == 'partially_refunded';
    final bad = ['failed', 'expired', 'cancelled'].contains(st);
    if (paid && !_celebrated) {
      _celebrated = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !Motion.reduced(context)) {
          _confetti.play();
          celebrate(context, rockets: 7);
        }
      });
    }
    final m = widget.method;
    final card = m.kind == PayKind.card;
    final message = switch (st) {
      'awaiting_customer_approval' => card
          ? 'Your bank needs a 3-D Secure confirmation.'
          : m.kind == PayKind.bank
              ? 'Transfer the amount from your banking app using the reference below.'
              : 'Please approve the payment in your ${m == PayMethod.otherWallet ? 'wallet' : m.label} app.',
      'processing' => 'Waiting for payment confirmation…',
      'verifying' => 'Verifying your transaction…',
      'paid' || 'partially_refunded' => 'Payment received successfully!',
      'failed' => 'Payment failed: ${widget.payment['last_message'] ?? widget.payment['failure_reason'] ?? 'declined'}',
      'expired' => 'The payment window expired before we received your approval.',
      'cancelled' => 'Payment cancelled. You have not been charged.',
      'requires_reconciliation' => 'We received a payment that needs a manual check. Our team will contact you – you will not be charged twice.',
      _ => 'Waiting for payment confirmation…',
    };
    final left = _left;
    final canCheck = !_checking && (_nextCheck == null || DateTime.now().isAfter(_nextCheck!));
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    PaymentLogo(code: m.code, icon: m.icon, color: m.color, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(m.label, style: const TextStyle(fontWeight: FontWeight.w800)),
                          Text('Ref: ${widget.payment['current_reference'] ?? '—'}', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                        ],
                      ),
                    ),
                    _StatusPill(status: st),
                  ],
                ),
                const SizedBox(height: 22),
                SizedBox(
                  height: 170,
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: Motion.of(context, Motion.slow),
                      child: paid
                          ? const SuccessCheck(key: ValueKey('ok'), size: 120)
                          : bad
                              ? const _FailureMark(key: ValueKey('bad'))
                              : _PhoneAnimation(key: const ValueKey('wait'), color: m.color, card: card),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Text(message, key: ValueKey(message), textAlign: TextAlign.center, style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _Info(Icons.payments_rounded, Money.pkr((widget.payment['amount'] as num?)?.toDouble() ?? 0)),
                    if (widget.payment['mobile_masked'] != null) _Info(Icons.phone_iphone_rounded, '${widget.payment['mobile_masked']}'),
                    if (widget.payment['card_last4'] != null) _Info(Icons.credit_card_rounded, '${'${widget.payment['card_brand']}'.toUpperCase()} •••• ${widget.payment['card_last4']}'),
                    if (open && left > Duration.zero)
                      _Info(Icons.timer_rounded, 'Expires in ${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}'),
                  ],
                ),
                if (m.kind == PayKind.bank && open && widget.payment['current_reference'] != null) ...[
                  const SizedBox(height: 14),
                  _ReferenceBox(reference: '${widget.payment['current_reference']}', amount: Money.pkr((widget.payment['amount'] as num?)?.toDouble() ?? 0)),
                ],
                if (open && widget.payment['expires_at'] != null) ...[
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: (left.inSeconds / (((DateTime.tryParse('${widget.payment['expires_at']}') ?? DateTime.now()).difference(DateTime.tryParse('${widget.payment['updated_at'] ?? widget.payment['created_at']}') ?? DateTime.now()).inSeconds).clamp(1, 3600))).clamp(0.0, 1.0),
                      minHeight: 6,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                if (open) ...[
                  FilledButton.icon(
                    onPressed: canCheck ? _check : null,
                    icon: _checking ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync_rounded),
                    label: Text(_checking ? 'Checking with the gateway…' : 'Check Payment Status'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(onPressed: _acting ? null : _cancel, icon: const Icon(Icons.close_rounded), label: Text(bvT('Cancel payment'))),
                ],
                if (bad) ...[
                  FilledButton.icon(onPressed: widget.onRetry, icon: const Icon(Icons.replay_rounded), label: Text(bvT('Retry payment'))),
                  const SizedBox(height: 8),
                  if (st != 'cancelled')
                    OutlinedButton.icon(
                      onPressed: canCheck ? _check : null,
                      icon: const Icon(Icons.sync_rounded),
                      label: Text(bvT('I already paid – check again')),
                    ),
                ],
                if (open && widget.sandbox) ...[
                  const SizedBox(height: 18),
                  _SimulatorPanel(card: card, busy: _acting, otp: _otp, onAction: _sim, method: m),
                ],
                const SizedBox(height: 12),
                Text(bvT('Payments are confirmed only by the gateway, never by screenshots or transaction IDs typed in the app. This page updates automatically.'),
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
        ConfettiWidget(
          confettiController: _confetti,
          blastDirectionality: BlastDirectionality.explosive,
          numberOfParticles: 36,
          colors: [AppColors.secondary, AppColors.accent, AppColors.success, AppColors.discount],
        ),
      ],
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (status) {
      'paid' => ('PAID', AppColors.success),
      'partially_refunded' => ('PART-REFUNDED', AppColors.secondary),
      'refunded' => ('REFUNDED', AppColors.secondary),
      'failed' => ('FAILED', AppColors.discount),
      'expired' => ('EXPIRED', AppColors.discount),
      'cancelled' => ('CANCELLED', AppColors.muted),
      'verifying' => ('VERIFYING', AppColors.accent),
      'processing' => ('PROCESSING', AppColors.accent),
      'requires_reconciliation' => ('UNDER REVIEW', AppColors.accent),
      'awaiting_customer_approval' => ('AWAITING APPROVAL', AppColors.accent),
      _ => ('PENDING', AppColors.muted),
    };
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 10.5, letterSpacing: .6)),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.icon, this.text);
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Chip(avatar: Icon(icon, size: 16), label: Text(text));
}

/// Phone with a pulsing approval prompt (or a card with a scanning beam).
class _PhoneAnimation extends StatefulWidget {
  const _PhoneAnimation({super.key, required this.color, required this.card});
  final Color color;
  final bool card;

  @override
  State<_PhoneAnimation> createState() => _PhoneAnimationState();
}

class _PhoneAnimationState extends State<_PhoneAnimation> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.value = .5;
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
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final v = _c.value;
      return Stack(
        alignment: Alignment.center,
        children: [
          for (final k in [0.0, 0.33, 0.66])
            Opacity(
              opacity: (1 - ((v + k) % 1)).clamp(0.0, 1.0) * 0.5,
              child: Container(
                width: 70 + 110 * ((v + k) % 1),
                height: 70 + 110 * ((v + k) % 1),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: widget.color, width: 2)),
              ),
            ),
          Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.002)
              ..rotateY(0.35 * (v < .5 ? v : 1 - v) - 0.08)
              ..rotateZ(0.04 * (v < .5 ? 1 : -1)),
            child: Container(
              width: widget.card ? 120 : 78,
              height: widget.card ? 76 : 138,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(widget.card ? 10 : 16),
                color: const Color(0xFF0B1120),
                border: Border.all(color: Colors.white24, width: 3),
                boxShadow: [BoxShadow(color: widget.color.withValues(alpha: 0.5), blurRadius: 24)],
              ),
              child: Center(
                child: Transform.scale(
                  scale: 0.9 + 0.15 * (v < .5 ? v : 1 - v) * 2,
                  child: Icon(widget.card ? Icons.lock_clock_rounded : Icons.notifications_active_rounded, color: widget.color, size: 34),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

class _FailureMark extends StatefulWidget {
  const _FailureMark({super.key});

  @override
  State<_FailureMark> createState() => _FailureMarkState();
}

class _FailureMarkState extends State<_FailureMark> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 700))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) {
      final shake = Motion.reduced(context) ? 0.0 : 10 * (1 - _c.value) * (((_c.value * 10).floor().isEven) ? 1 : -1);
      return Transform.translate(
        offset: Offset(shake, 0),
        child: Transform.scale(
          scale: Curves.elasticOut.transform(_c.value.clamp(0.0, 1.0)),
          child: Container(
            width: 110,
            height: 110,
            decoration: BoxDecoration(shape: BoxShape.circle, color: AppColors.discount.withValues(alpha: 0.15), border: Border.all(color: AppColors.discount, width: 4)),
            child: Icon(Icons.close_rounded, color: AppColors.discount, size: 64),
          ),
        ),
      );
    },
  );
}

/// Clearly labelled sandbox controls that stand in for the customer's wallet
/// app / bank 3-D Secure page. Hidden in production mode.
class _SimulatorPanel extends StatelessWidget {
  const _SimulatorPanel({required this.card, required this.busy, required this.otp, required this.onAction, required this.method});
  final bool card;
  final bool busy;
  final TextEditingController otp;
  final ValueChanged<String> onAction;
  final PayMethod method;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      color: AppColors.accent.withValues(alpha: 0.08),
      border: Border.all(color: AppColors.accent.withValues(alpha: 0.5), style: BorderStyle.solid),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Icon(Icons.science_rounded, size: 18),
            const SizedBox(width: 6),
            Expanded(
              child: Text(card ? 'SANDBOX BANK – 3-D Secure simulator' : 'SANDBOX ${method == PayMethod.otherWallet ? 'WALLET' : method.label.toUpperCase()} APP – simulator',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: .4)),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(bvT('Test environment only – simulates the customer acting in the official app. No real money.'), style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
        if (card) ...[
          const SizedBox(height: 10),
          TextField(
            controller: otp,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: bvT('Sandbox OTP'), hintText: bvT('123456'), isDense: true),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            FilledButton.tonalIcon(onPressed: busy ? null : () => onAction('approve'), icon: const Icon(Icons.check_rounded), label: Text(bvT('Approve'))),
            OutlinedButton.icon(onPressed: busy ? null : () => onAction('decline'), icon: const Icon(Icons.block_rounded), label: Text(bvT('Decline'))),
            OutlinedButton.icon(
              onPressed: busy ? null : () => onAction('approve_without_webhook'),
              icon: const Icon(Icons.wifi_off_rounded),
              label: Text(bvT('Approve, notification lost')),
            ),
            OutlinedButton.icon(onPressed: busy ? null : () => onAction('expire'), icon: const Icon(Icons.timer_off_rounded), label: Text(bvT('Let it expire'))),
          ],
        ),
      ],
    ),
  );
}

class OrderSuccessScreen extends ConsumerStatefulWidget {
  const OrderSuccessScreen({super.key, required this.orderId});
  final String orderId;

  @override
  ConsumerState<OrderSuccessScreen> createState() => _OrderSuccessScreenState();
}

class _OrderSuccessScreenState extends ConsumerState<OrderSuccessScreen> {
  final _confetti = ConfettiController(duration: const Duration(seconds: 2));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!Motion.reduced(context)) {
        _confetti.play();
        celebrate(context, rockets: 6);
      }
    });
  }

  @override
  void dispose() {
    _confetti.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final order = ref.watch(orderProvider(widget.orderId));
    return Scaffold(
      body: Stack(
        alignment: Alignment.topCenter,
        children: [
          order.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => ErrorView(error: e, onRetry: () => ref.invalidate(orderProvider(widget.orderId))),
            data: (o) => Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    children: [
                      const SuccessCheck(size: 120),
                      const SizedBox(height: 24),
                      Text(o.paymentMethod == 'cod' ? 'Order placed!' : 'Payment successful!', style: t.headlineMedium, textAlign: TextAlign.center),
                      const SizedBox(height: 8),
                      Text(bvT('Order ${o.number}'), style: t.titleMedium?.copyWith(color: AppColors.secondary)),
                      const SizedBox(height: 16),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              if (o.hasDigital && o.isPaid)
                                ListTile(
                                  leading: Icon(Icons.auto_stories_rounded, color: AppColors.success),
                                  title: SpaceText(bvT('Your PDFs are in My Library')),
                                  subtitle: Text(bvT('Read now on any device')),
                                ),
                              if (o.hasPhysical)
                                ListTile(
                                  leading: Icon(Icons.local_shipping_rounded, color: AppColors.secondary),
                                  title: SpaceText(bvT('Hard copies on the way')),
                                  subtitle: Text(
                                    o.estimatedDelivery == null
                                        ? 'Estimated in 3–5 days'
                                        : 'Estimated delivery: ${o.estimatedDelivery!.day}/${o.estimatedDelivery!.month}/${o.estimatedDelivery!.year}',
                                  ),
                                ),
                              ListTile(
                                leading: Icon(Icons.savings_rounded, color: AppColors.success),
                                title: SpaceText(bvT('You saved ${Money.pkr(o.productSavings + o.couponDiscount)}')),
                                subtitle: Text(o.isPaid ? 'Total paid ${Money.pkr(o.grandTotal)}' : 'To pay on delivery: ${Money.pkr(o.grandTotal)}'),
                              ),
                              ListTile(leading: Icon(Icons.mark_email_read_outlined), title: SpaceText(bvT('Confirmation email sent'))),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                      if (o.hasDigital && o.isPaid)
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(onPressed: () => context.go('/library'), child: Text(bvT('Open My Library'))),
                        ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(onPressed: () => context.go('/orders/${o.id}'), child: Text(bvT('Track order'))),
                      ),
                      TextButton(onPressed: () => context.go('/home'), child: Text(bvT('Continue shopping'))),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ConfettiWidget(
            confettiController: _confetti,
            blastDirectionality: BlastDirectionality.explosive,
            numberOfParticles: 30,
            colors: [AppColors.secondary, AppColors.accent, AppColors.success, AppColors.discount],
          ),
        ],
      ),
    );
  }
}

class PaymentFailedScreen extends ConsumerWidget {
  const PaymentFailedScreen({super.key, required this.orderId});
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    body: EmptyState(
      icon: Icons.credit_card_off_rounded,
      title: bvT('Payment failed'),
      message: bvT('Your payment did not go through and you have not been charged. Reserved stock was released.'),
      actionLabel: bvT('Put items back in cart and retry'),
      onAction: () async {
        try {
          await ref.read(ordersRepositoryProvider).reorder(orderId);
        } catch (_) {}
        if (context.mounted) context.go('/cart');
      },
    ),
  );
}


/// Bank transfer: the reference the customer must quote, with a copy button.
class _ReferenceBox extends StatelessWidget {
  const _ReferenceBox({required this.reference, required this.amount});
  final String reference;
  final String amount;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.secondary.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.secondary.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bvT('Payment reference – quote this in your bank transfer'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                  const SizedBox(height: 4),
                  SelectableText(reference, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
                  const SizedBox(height: 2),
                  Text(bvT('Amount: $amount (exactly)'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            ),
            IconButton(
              tooltip: bvT('Copy reference'),
              icon: const Icon(Icons.copy_rounded),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: reference));
                if (context.mounted) showAppSnack(context, 'Reference copied');
              },
            ),
          ],
        ),
      );
}
