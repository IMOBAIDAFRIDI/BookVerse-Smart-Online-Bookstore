import 'dart:math' as math;
import 'package:bookverse/core/config/texts.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/money.dart';
import '../domain/card_validation.dart';

/// Premium card form with an interactive 3D card.
///
/// Security: the card number and CVV live only in this widget's memory. In
/// sandbox mode they are converted on the device into an opaque test token
/// (see [SandboxCards.tokenize]); only token + brand + last 4 digits leave the
/// device. The CVV is never shown on the card preview, logged or stored.
class CardPaymentForm extends StatefulWidget {
  const CardPaymentForm({super.key, required this.amount, required this.sandbox, required this.busy, required this.onPay, this.debit = false});
  final double amount;
  final bool sandbox;
  final bool busy;
  final bool debit;
  final Future<void> Function(SandboxCardToken token) onPay;

  @override
  State<CardPaymentForm> createState() => _CardPaymentFormState();
}

class _CardPaymentFormState extends State<CardPaymentForm> with SingleTickerProviderStateMixin {
  final _name = TextEditingController();
  final _number = TextEditingController();
  final _expiry = TextEditingController();
  final _cvv = TextEditingController();
  final _cvvFocus = FocusNode();
  late final AnimationController _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 650));
  final _touched = <String>{};
  String? _submitError;
  /// A real (non-test) card was typed in sandbox mode – it is wiped at once.
  bool _realCardWiped = false;

  void _useTestCard(String n) {
    _number.text = CardValidation.format(n);
    if (_name.text.isEmpty) _name.text = 'TEST CARDHOLDER';
    if (_expiry.text.isEmpty) {
      final d = DateTime.now().add(const Duration(days: 730));
      _expiry.text = '${d.month.toString().padLeft(2, '0')}/${(d.year % 100).toString().padLeft(2, '0')}';
    }
    // Published sandbox test CVV (Amex uses 4 digits). Still never stored or sent.
    _cvv.text = CardValidation.detect(n) == CardNetwork.amex ? '1234' : '123';
    setState(() => _realCardWiped = false);
  }

  /// Sandbox: as soon as a complete, valid REAL card number is typed, remove it
  /// (never keep real card data) and explain how to test instead.
  void _checkRealCard() {
    if (!widget.sandbox) return;
    final digits = _number.text.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 13 || CardValidation.numberError(_number.text) != null) return;
    if (SandboxCards.tokenize(_number.text) != null) return;
    _number.clear();
    _cvv.clear();
    setState(() {
      _realCardWiped = true;
      _submitError = null;
    });
  }

  @override
  void initState() {
    super.initState();
    _cvvFocus.addListener(() {
      if (Motion.reduced(context)) {
        _flip.value = _cvvFocus.hasFocus ? 1 : 0;
      } else {
        _cvvFocus.hasFocus ? _flip.forward() : _flip.reverse();
      }
    });
    for (final c in [_name, _number, _expiry, _cvv]) {
      c.addListener(() => setState(() => _submitError = null));
    }
    _number.addListener(_checkRealCard);
  }

  @override
  void dispose() {
    // wipe sensitive values from memory
    _number.clear();
    _cvv.clear();
    for (final c in [_name, _number, _expiry, _cvv]) {
      c.dispose();
    }
    _cvvFocus.dispose();
    _flip.dispose();
    super.dispose();
  }

  CardNetwork get _net => CardValidation.detect(_number.text);
  String? get _numErr => CardValidation.numberError(_number.text);
  String? get _expErr => CardValidation.expiryError(_expiry.text);
  String? get _cvvErr => CardValidation.cvvError(_cvv.text, _net);
  String? get _nameErr => CardValidation.nameError(_name.text);
  bool get _valid => _numErr == null && _expErr == null && _cvvErr == null && _nameErr == null;

  Future<void> _submit() async {
    setState(() => _touched.addAll(['name', 'number', 'expiry', 'cvv']));
    if (!_valid) {
      setState(() => _submitError = 'Please fix the highlighted fields.');
      return;
    }
    // Luhn success is NOT an authorisation – the gateway decides.
    final token = SandboxCards.tokenize(_number.text);
    if (token == null && widget.sandbox) {
      _number.clear();
      _cvv.clear();
      setState(() => _realCardWiped = true);
      return;
    }
    if (token == null) {
      setState(() => _submitError = widget.sandbox
          ? 'Sandbox mode accepts official test cards only – real card numbers are never accepted here.'
          : 'Live card payments need the gateway\'s secure hosted fields. Ask the store administrator to enable the card gateway.');
      return;
    }
    FocusScope.of(context).unfocus();
    _cvv.clear(); // CVV is discarded immediately after tokenisation
    await widget.onPay(token);
  }

  Widget? _status(String key, String? err) {
    final has = switch (key) { 'number' => _number.text, 'expiry' => _expiry.text, 'cvv' => _cvv.text, _ => _name.text }.isNotEmpty;
    if (!has) return null;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
      child: err == null
          ? Icon(Icons.check_circle_rounded, key: ValueKey('ok'), color: AppColors.success)
          : (_touched.contains(key) ? Icon(Icons.error_rounded, key: ValueKey('bad'), color: AppColors.discount) : const SizedBox(key: ValueKey('none'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final net = _net;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: AspectRatio(
              aspectRatio: 1.586,
              child: Tilt3D(
                maxAngle: 0.12,
                radius: 18,
                lift: 0,
                child: AnimatedBuilder(
                  animation: _flip,
                  builder: (context, _) {
                    final v = Curves.easeInOutCubic.transform(_flip.value);
                    final back = v > 0.5;
                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0014)
                        ..rotateY(v * math.pi),
                      child: back
                          ? Transform(alignment: Alignment.center, transform: Matrix4.identity()..rotateY(math.pi), child: _CardBack(net: net, cvvLen: _cvv.text.length))
                          : _CardFront(net: net, number: _number.text, name: _name.text, expiry: _expiry.text, debit: widget.debit),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.characters,
          autofillHints: const [AutofillHints.creditCardName],
          onChanged: (_) => setState(() {}),
          onEditingComplete: () => setState(() => _touched.add('name')),
          decoration: InputDecoration(
            labelText: bvT('Cardholder name'),
            prefixIcon: const Icon(Icons.person_outline_rounded),
            suffixIcon: _status('name', _nameErr),
            errorText: _touched.contains('name') ? _nameErr : null,
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _number,
          keyboardType: TextInputType.number,
          autofillHints: const [AutofillHints.creditCardNumber],
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, _CardNumberFormatter()],
          onChanged: (_) => setState(() {}),
          onEditingComplete: () => setState(() => _touched.add('number')),
          decoration: InputDecoration(
            labelText: bvT('Card number'),
            prefixIcon: Padding(
              padding: const EdgeInsets.all(10),
              child: AnimatedSwitcher(duration: const Duration(milliseconds: 250), child: _NetworkMark(net: net, key: ValueKey(net), small: true)),
            ),
            suffixIcon: _status('number', _numErr),
            helperText: net == CardNetwork.unknown ? null : 'Detected: ${net.label}',
            errorText: _touched.contains('number') || CardValidation.digitsOnly(_number.text).length >= 16 ? (_number.text.isEmpty ? null : _numErr) : null,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                controller: _expiry,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.creditCardExpirationDate],
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9/]')), _ExpiryFormatter()],
                onChanged: (_) => setState(() {}),
                onEditingComplete: () => setState(() => _touched.add('expiry')),
                decoration: InputDecoration(
                  labelText: bvT('Expiry (MM/YY)'),
                  prefixIcon: const Icon(Icons.event_rounded),
                  suffixIcon: _status('expiry', _expErr),
                  errorText: (_touched.contains('expiry') || _expiry.text.length == 5) && _expiry.text.isNotEmpty ? _expErr : null,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _cvv,
                focusNode: _cvvFocus,
                obscureText: true,
                enableSuggestions: false,
                autocorrect: false,
                keyboardType: TextInputType.number,
                autofillHints: const [AutofillHints.creditCardSecurityCode],
                inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(net.cvvLength)],
                onChanged: (_) => setState(() {}),
                onEditingComplete: () => setState(() => _touched.add('cvv')),
                decoration: InputDecoration(
                  labelText: net == CardNetwork.amex ? 'CID (4 digits)' : 'CVV / CVC',
                  prefixIcon: const Icon(Icons.lock_outline_rounded),
                  suffixIcon: _status('cvv', _cvvErr),
                  errorText: _touched.contains('cvv') && _cvv.text.isNotEmpty ? _cvvErr : null,
                ),
              ),
            ),
          ],
        ),
        if (widget.sandbox) ...[
          const SizedBox(height: 14),
          _SandboxCards(onPick: _useTestCard),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 300),
          child: !_realCardWiped
              ? const SizedBox(width: double.infinity)
              : Container(
                  margin: const EdgeInsets.only(top: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF59E0B).withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0xFFF59E0B).withValues(alpha: 0.6)),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(Icons.shield_rounded, color: Color(0xFFF59E0B)),
                      SizedBox(width: 8),
                      Expanded(child: Text(bvT('Real card removed for your safety'), style: TextStyle(fontWeight: FontWeight.w800))),
                    ]),
                    const SizedBox(height: 6),
                    Text(bvT('This store is running in demo (sandbox) mode, so no real card can be charged and real card numbers are never kept. '
                      'Pay with a test card instead – the whole checkout, 3-D Secure and receipt work exactly the same.'),
                    ),
                    const SizedBox(height: 10),
                    Wrap(spacing: 8, runSpacing: 8, children: [
                      FilledButton.icon(
                        onPressed: () => _useTestCard(SandboxCards.labels.keys.first),
                        icon: const Icon(Icons.credit_card_rounded),
                        label: Text(bvT('Use test card')),
                      ),
                      TextButton(onPressed: () => setState(() => _realCardWiped = false), child: Text(bvT('Dismiss'))),
                    ]),
                  ]),
                ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 250),
          child: _submitError == null
              ? const SizedBox(width: double.infinity)
              : Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Text(_submitError!, style: TextStyle(color: AppColors.discount, fontWeight: FontWeight.w600)),
                ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Text(bvT('Total payable'), style: TextStyle(color: AppColors.muted)),
            const Spacer(),
            Text(Money.pkr(widget.amount), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 54,
          child: FilledButton.icon(
            onPressed: widget.busy || !_valid ? null : _submit,
            icon: widget.busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                : const Icon(Icons.lock_rounded),
            label: Text(widget.busy ? 'Processing securely…' : 'Secure Pay Now · ${Money.pkr(widget.amount)}'),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.verified_user_rounded, size: 14, color: AppColors.success),
            SizedBox(width: 6),
            Flexible(
              child: Text(bvT('Encrypted · 3-D Secure ready · CVV is never stored'), style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
            ),
          ],
        ),
      ],
    );
  }
}

class _CardNumberFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final f = CardValidation.format(newValue.text);
    return TextEditingValue(text: f, selection: TextSelection.collapsed(offset: f.length));
  }
}

class _ExpiryFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    if (newValue.text.length < oldValue.text.length) return newValue; // allow deleting the slash
    final f = CardValidation.formatExpiry(newValue.text);
    return TextEditingValue(text: f, selection: TextSelection.collapsed(offset: f.length));
  }
}

/// Network name mark (plain text in the network's colours – official logos can
/// be added as assets by the merchant).
class _NetworkMark extends StatelessWidget {
  const _NetworkMark({super.key, required this.net, this.small = false, this.onCard = false});
  final CardNetwork net;
  final bool small;
  final bool onCard;

  @override
  Widget build(BuildContext context) {
    final label = switch (net) {
      CardNetwork.visa => 'VISA',
      CardNetwork.mastercard => 'mastercard',
      CardNetwork.amex => 'AMEX',
      CardNetwork.unionpay => 'UnionPay',
      CardNetwork.unknown => '',
    };
    if (net == CardNetwork.unknown) return Icon(Icons.credit_card_rounded, size: small ? 20 : 30, color: onCard ? Colors.white70 : AppColors.muted);
    return Text(
      label,
      style: TextStyle(
        fontSize: small ? 11 : 20,
        fontWeight: FontWeight.w900,
        fontStyle: net == CardNetwork.visa ? FontStyle.italic : FontStyle.normal,
        letterSpacing: net == CardNetwork.visa ? 1.5 : 0,
        color: onCard ? Colors.white : AppColors.secondary,
      ),
    );
  }
}

List<Color> _gradient(CardNetwork n) => switch (n) {
  CardNetwork.visa => const [Color(0xFF1A1F71), Color(0xFF2E5BFF)],
  CardNetwork.mastercard => const [Color(0xFF1B1B1B), Color(0xFFEB001B)],
  CardNetwork.amex => const [Color(0xFF006FCF), Color(0xFF4FC3F7)],
  CardNetwork.unionpay => const [Color(0xFF00447C), Color(0xFFD7000F)],
  CardNetwork.unknown => const [Color(0xFF312E81), Color(0xFF7C3AED)],
};

class _CardFront extends StatelessWidget {
  const _CardFront({required this.net, required this.number, required this.name, required this.expiry, required this.debit});
  final CardNetwork net;
  final String number;
  final String name;
  final String expiry;
  final bool debit;

  @override
  Widget build(BuildContext context) {
    final digits = CardValidation.digitsOnly(number);
    // Only the last four digits are ever shown on the preview.
    final shown = digits.isEmpty ? '•••• •••• •••• ••••' : CardValidation.masked(digits);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 500),
      curve: Curves.easeOutCubic,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(colors: _gradient(net), begin: Alignment.topLeft, end: Alignment.bottomRight),
        boxShadow: [BoxShadow(color: _gradient(net).last.withValues(alpha: 0.45), blurRadius: 30, offset: const Offset(0, 14))],
      ),
      child: Stack(
        children: [
          Positioned(
            right: -40,
            top: -60,
            child: Container(width: 180, height: 180, decoration: BoxDecoration(shape: BoxShape.circle, color: Colors.white.withValues(alpha: 0.07))),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 42,
                    height: 32,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(6),
                      gradient: const LinearGradient(colors: [Color(0xFFFDE68A), Color(0xFFD4A017)]),
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Icon(Icons.contactless_rounded, color: Colors.white70),
                  const Spacer(),
                  Text(debit ? 'DEBIT' : 'CREDIT', style: const TextStyle(color: Colors.white54, fontSize: 10, letterSpacing: 2, fontWeight: FontWeight.w700)),
                ],
              ),
              const Spacer(),
              FittedBox(
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Text(shown,
                      key: ValueKey(shown),
                      style: const TextStyle(color: Colors.white, fontSize: 22, letterSpacing: 2, fontWeight: FontWeight.w600, fontFeatures: [FontFeature.tabularFigures()])),
                ),
              ),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(bvT('CARDHOLDER'), style: TextStyle(color: Colors.white54, fontSize: 9, letterSpacing: 1.5)),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 180),
                          transitionBuilder: (c, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(0, .4), end: Offset.zero).animate(a), child: c)),
                          child: Text(
                            name.trim().isEmpty ? 'YOUR NAME' : name.toUpperCase(),
                            key: ValueKey(name),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, letterSpacing: 1),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(bvT('VALID THRU'), style: TextStyle(color: Colors.white54, fontSize: 9, letterSpacing: 1.5)),
                      AnimatedSwitcher(
                        duration: const Duration(milliseconds: 180),
                        child: Text(expiry.isEmpty ? 'MM/YY' : expiry, key: ValueKey(expiry), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(width: 16),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 300),
                    transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
                    child: _NetworkMark(net: net, key: ValueKey(net), onCard: true),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _CardBack extends StatelessWidget {
  const _CardBack({required this.net, required this.cvvLen});
  final CardNetwork net;
  final int cvvLen;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(18),
      gradient: LinearGradient(colors: _gradient(net).reversed.toList(), begin: Alignment.topLeft, end: Alignment.bottomRight),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 22),
        Container(height: 42, color: Colors.black87),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Expanded(child: Container(height: 36, decoration: BoxDecoration(color: Colors.white70, borderRadius: BorderRadius.circular(4)))),
              const SizedBox(width: 8),
              Container(
                width: 64,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(4)),
                // The CVV itself is never rendered – only dots for the digits typed.
                child: Text(cvvLen == 0 ? 'CVV' : '•' * cvvLen, style: const TextStyle(color: Colors.black, fontWeight: FontWeight.w800, letterSpacing: 2)),
              ),
            ],
          ),
        ),
        const Spacer(),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Row(
            children: [
              Expanded(child: Text(bvT('Security code is checked by your bank only'), style: TextStyle(color: Colors.white60, fontSize: 10))),
              _NetworkMark(net: net, onCard: true),
            ],
          ),
        ),
      ],
    ),
  );
}

class _SandboxCards extends StatelessWidget {
  const _SandboxCards({required this.onPick});
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: AppColors.accent.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: AppColors.accent.withValues(alpha: 0.4)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(Icons.science_rounded, size: 16),
            SizedBox(width: 6),
            Text(bvT('SANDBOX TEST CARDS – tap to fill'), style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12, letterSpacing: .5)),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final e in SandboxCards.labels.entries)
              ActionChip(
                label: Text(bvT('${e.value} · ${e.key.substring(e.key.length - 4)}'), style: const TextStyle(fontSize: 11.5)),
                onPressed: () => onPick(e.key),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Text(bvT('Test expiry and CVV are filled for you. No real money moves; real cards are rejected.'), style: TextStyle(fontSize: 11, color: AppColors.muted)),
      ],
    ),
  );
}
