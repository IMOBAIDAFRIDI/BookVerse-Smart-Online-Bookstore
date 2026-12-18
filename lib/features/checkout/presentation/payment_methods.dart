import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/theme/app_colors.dart';

/// Payment methods offered at checkout (all amounts in PKR).
enum PayMethod {
  creditCard('credit_card', 'Credit Card', Icons.credit_card_rounded, 'Visa · Mastercard · UnionPay · Amex', Color(0xFF1E3A8A), PayKind.card),
  debitCard('debit_card', 'Debit Card', Icons.credit_card_rounded, 'Bank debit cards', Color(0xFF0F766E), PayKind.card),
  jazzcash('jazzcash', 'JazzCash', Icons.account_balance_wallet_rounded, 'Approve in your JazzCash app', Color(0xFFB91C1C), PayKind.wallet),
  easypaisa('easypaisa', 'Easypaisa', Icons.phone_android_rounded, 'Approve in your Easypaisa app', Color(0xFF15803D), PayKind.wallet),
  bankTransfer('bank_transfer', 'Bank Transfer', Icons.account_balance_rounded, 'Transfer from your banking app', Color(0xFF334155), PayKind.bank),
  otherWallet('other_wallet', 'Other mobile wallets', Icons.account_balance_wallet_outlined, 'Other supported PKR wallets', Color(0xFF7C3AED), PayKind.wallet),
  cod('cod', 'Cash on Delivery', Icons.payments_rounded, 'Pay when your books arrive', Color(0xFFB45309), PayKind.cod),
  sandbox('sandbox', 'Sandbox test payment', Icons.science_rounded, 'Demonstration only – no real money', Color(0xFF6D28D9), PayKind.sandbox);

  const PayMethod(this.code, this.label, this.icon, this.hint, this.color, this.kind);
  final String code;
  final String label;
  final IconData icon;
  final String hint;
  final Color color;
  final PayKind kind;

  bool get online => kind != PayKind.cod;
  static PayMethod fromCode(String? c) =>
      PayMethod.values.firstWhere((m) => m.code == (c == 'card' ? 'credit_card' : c), orElse: () => PayMethod.sandbox);
}

enum PayKind { card, wallet, bank, cod, sandbox }

/// Shows the official logo when the merchant has added it to
/// assets/payment_logos/<code>.png, otherwise a neutral branded badge.
class PaymentLogo extends StatelessWidget {
  const PaymentLogo({super.key, required this.code, required this.icon, required this.color, this.size = 44});
  final String code;
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size,
    height: size,
    child: Image.asset(
      'assets/payment_logos/$code.png',
      fit: BoxFit.contain,
      errorBuilder: (_, _, _) => Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(size * 0.28),
          gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.35)!], begin: Alignment.topLeft, end: Alignment.bottomRight),
          boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Icon(icon, color: Colors.white, size: size * 0.52),
      ),
    ),
  );
}

/// Selectable method card with a springy selection animation.
class PaymentMethodCard extends StatelessWidget {
  const PaymentMethodCard({super.key, required this.method, required this.selected, required this.onTap, this.disabledReason, this.sandbox = true});
  final PayMethod method;
  final bool selected;
  final VoidCallback? onTap;
  final String? disabledReason;
  final bool sandbox;

  @override
  Widget build(BuildContext context) {
    final disabled = disabledReason != null;
    final d = Motion.of(context);
    return SpaceEntrance(child: Tilt3D(
      maxAngle: 0.06,
      radius: 18,
      lift: 0,
      sheen: !disabled,
      child: PressableScale(
        onTap: disabled ? null : onTap,
        child: AnimatedContainer(
          duration: d,
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: selected ? method.color.withValues(alpha: 0.12) : Theme.of(context).cardTheme.color,
            border: Border.all(color: selected ? method.color : AppColors.border, width: selected ? 2 : 1),
            boxShadow: selected ? [BoxShadow(color: method.color.withValues(alpha: 0.25), blurRadius: 18, offset: const Offset(0, 8))] : const [],
          ),
          child: Opacity(
            opacity: disabled ? 0.45 : 1,
            child: Row(
              children: [
                AnimatedScale(
                  scale: selected ? 1.08 : 1,
                  duration: d,
                  curve: Curves.easeOutBack,
                  child: PaymentLogo(code: method.code, icon: method.icon, color: method.color),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(child: Text(method.label, style: const TextStyle(fontWeight: FontWeight.w800))),
                          if (method.online && sandbox && method != PayMethod.sandbox) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(color: AppColors.accent.withValues(alpha: .2), borderRadius: BorderRadius.circular(6)),
                              child: Text(bvT('SANDBOX'), style: TextStyle(fontSize: 9, fontWeight: FontWeight.w800, letterSpacing: .6)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(disabledReason ?? method.hint, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    ],
                  ),
                ),
                AnimatedSwitcher(
                  duration: d,
                  transitionBuilder: (c, a) => ScaleTransition(scale: CurvedAnimation(parent: a, curve: Curves.elasticOut), child: c),
                  child: selected
                      ? Icon(Icons.check_circle_rounded, key: const ValueKey(1), color: method.color)
                      : Icon(Icons.radio_button_unchecked_rounded, key: ValueKey(0), color: AppColors.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
  }
}
