import 'dart:async';
import 'package:bookverse/core/config/texts.dart';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/animations/motion.dart';
import '../../../core/widgets/back_aware_app_bar.dart';
import '../../../core/theme/app_colors.dart';
import '../../shell/presentation/app_shell.dart';
import '../data/auth_repository.dart';

/// Shared layout: brand panel on desktop, compact header on phones.
class AuthScaffold extends StatelessWidget {
  const AuthScaffold({super.key, required this.title, required this.subtitle, required this.child, this.showBack = true});
  final String title;
  final String subtitle;
  final Widget child;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final t = Theme.of(context).textTheme;
    final form = Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!wide) const Padding(padding: EdgeInsets.only(bottom: 28), child: BrandLogo()),
              Text(title, style: t.headlineMedium),
              const SizedBox(height: 6),
              Text(subtitle, style: t.bodyMedium?.copyWith(color: AppColors.muted)),
              const SizedBox(height: 28),
              child,
            ],
          ),
        ),
      ),
    );
    return Scaffold(
      // Opened directly (link / refresh / redirect) there is nothing to pop – go home instead.
      appBar: showBack ? AppBar(leading: backFallbackLeading(context, '/home'), backgroundColor: Colors.transparent) : null,
      extendBodyBehindAppBar: wide,
      body: wide
          ? Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(gradient: AppColors.brandGradient),
                    padding: const EdgeInsets.all(56),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const BrandLogo(size: 30, light: true),
                        const SizedBox(height: 28),
                        Text(bvT('Every Book Opens\na New World.'), style: t.displaySmall?.copyWith(color: Colors.white)),
                        const SizedBox(height: 16),
                        Text(bvT('Hard copies delivered across Pakistan. PDFs instantly – always at half price.'),
                          style: t.titleMedium?.copyWith(color: Colors.white70, fontWeight: FontWeight.w400),
                        ),
                      ],
                    ),
                  ),
                ),
                Expanded(child: form),
              ],
            )
          : form,
    );
  }
}

/// Text field that shakes when validation fails.
class ShakeField extends StatefulWidget {
  const ShakeField({
    super.key,
    required this.controller,
    required this.label,
    this.icon,
    this.validator,
    this.obscure = false,
    this.keyboard,
    this.autofill,
    this.onChanged,
    this.textInputAction,
  });
  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final FormFieldValidator<String>? validator;
  final bool obscure;
  final TextInputType? keyboard;
  final Iterable<String>? autofill;
  final ValueChanged<String>? onChanged;
  final TextInputAction? textInputAction;

  @override
  State<ShakeField> createState() => _ShakeFieldState();
}

class _ShakeFieldState extends State<ShakeField> with SingleTickerProviderStateMixin {
  late final AnimationController _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 420));
  late bool _hidden = widget.obscure;

  @override
  void dispose() {
    _shake.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _shake,
      builder: (_, child) => Transform.translate(offset: Offset(math.sin(_shake.value * math.pi * 5) * 8 * (1 - _shake.value), 0), child: child),
      child: TextFormField(
        controller: widget.controller,
        obscureText: _hidden,
        keyboardType: widget.keyboard,
        autofillHints: widget.autofill,
        onChanged: widget.onChanged,
        textInputAction: widget.textInputAction ?? TextInputAction.next,
        decoration: InputDecoration(
          labelText: widget.label,
          prefixIcon: widget.icon == null ? null : Icon(widget.icon),
          suffixIcon: widget.obscure
              ? IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(_hidden ? Icons.visibility_rounded : Icons.visibility_off_rounded),
                  onPressed: () => setState(() => _hidden = !_hidden),
                )
              : null,
        ),
        validator: (v) {
          final r = widget.validator?.call(v);
          if (r != null && !Motion.reduced(context)) _shake.forward(from: 0);
          return r;
        },
      ),
    );
  }
}

class PasswordStrengthBar extends StatelessWidget {
  const PasswordStrengthBar({super.key, required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    final s = passwordStrength(password);
    const labels = ['Too weak', 'Weak', 'Fair', 'Good', 'Strong'];
    final colors = [AppColors.discount, AppColors.discount, AppColors.accent, Color(0xFF22C55E), AppColors.success];
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          for (var i = 0; i < 4; i++)
            Expanded(
              child: AnimatedContainer(
                duration: Motion.of(context),
                height: 5,
                margin: const EdgeInsets.only(right: 4),
                decoration: BoxDecoration(color: i < s ? colors[s] : AppColors.border, borderRadius: BorderRadius.circular(4)),
              ),
            ),
          const SizedBox(width: 8),
          SizedBox(
            width: 62,
            child: Text(
              password.isEmpty ? '' : labels[s],
              style: TextStyle(fontSize: 12, color: colors[s], fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

/// 6-digit OTP boxes with focus hopping, paste support and pop animation.
class OtpInput extends StatefulWidget {
  const OtpInput({super.key, required this.onCompleted, this.error = false});
  final ValueChanged<String> onCompleted;
  final bool error;

  @override
  State<OtpInput> createState() => OtpInputState();
}

class OtpInputState extends State<OtpInput> {
  final _ctrls = List.generate(6, (_) => TextEditingController());
  final _nodes = List.generate(6, (_) => FocusNode());

  void clear() {
    for (final c in _ctrls) {
      c.clear();
    }
    _nodes.first.requestFocus();
    setState(() {});
  }

  @override
  void dispose() {
    for (final c in _ctrls) {
      c.dispose();
    }
    for (final n in _nodes) {
      n.dispose();
    }
    super.dispose();
  }

  void _changed(int i, String v) {
    if (v.length > 1) {
      // paste of the whole code
      final digits = v.replaceAll(RegExp(r'\D'), '');
      for (var k = 0; k < 6; k++) {
        _ctrls[k].text = k < digits.length ? digits[k] : '';
      }
      _nodes[math.min(digits.length, 5)].requestFocus();
    } else if (v.isNotEmpty && i < 5) {
      _nodes[i + 1].requestFocus();
    }
    setState(() {});
    final code = _ctrls.map((c) => c.text).join();
    if (code.length == 6) widget.onCompleted(code);
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        for (var i = 0; i < 6; i++)
          AnimatedScale(
            scale: _ctrls[i].text.isEmpty ? 1 : 1.06,
            duration: Motion.of(context, Motion.fast),
            curve: Curves.easeOutBack,
            child: SizedBox(
              width: 50,
              height: 60,
              child: KeyboardListener(
                focusNode: FocusNode(skipTraversal: true),
                onKeyEvent: (e) {
                  if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.backspace && _ctrls[i].text.isEmpty && i > 0) {
                    _nodes[i - 1].requestFocus();
                  }
                },
                child: TextField(
                  controller: _ctrls[i],
                  focusNode: _nodes[i],
                  autofocus: i == 0,
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  autofillHints: i == 0 ? const [AutofillHints.oneTimeCode] : null,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  decoration: InputDecoration(
                    counterText: '',
                    contentPadding: EdgeInsets.zero,
                    semanticCounterText: 'Digit ${i + 1} of 6',
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: widget.error
                            ? AppColors.discount
                            : (_ctrls[i].text.isEmpty ? (dark ? AppColors.borderDark : AppColors.border) : AppColors.secondary),
                        width: _ctrls[i].text.isEmpty ? 1 : 1.6,
                      ),
                    ),
                  ),
                  onChanged: (v) => _changed(i, v),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// Resend cooldown + expiry countdown for OTP screens.
class OtpTimer extends StatefulWidget {
  const OtpTimer({super.key, required this.onResend, this.cooldown = 60, this.expiry = 600});
  final Future<void> Function() onResend;
  final int cooldown;
  final int expiry;

  @override
  State<OtpTimer> createState() => _OtpTimerState();
}

class _OtpTimerState extends State<OtpTimer> {
  late int _cool = widget.cooldown;
  late int _exp = widget.expiry;
  Timer? _t;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _start() {
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {
        if (_cool > 0) _cool--;
        if (_exp > 0) _exp--;
      });
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String _fmt(int s) => '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.timer_rounded, size: 16, color: _exp == 0 ? AppColors.discount : AppColors.muted),
            const SizedBox(width: 6),
            Text(
              _exp == 0 ? 'Code expired – request a new one' : 'Code expires in ${_fmt(_exp)}',
              style: TextStyle(color: _exp == 0 ? AppColors.discount : AppColors.muted),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: _cool > 0 || _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await widget.onResend();
                    setState(() {
                      _cool = widget.cooldown;
                      _exp = widget.expiry;
                    });
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: Text(_cool > 0 ? 'Resend code in ${_cool}s' : 'Resend code'),
        ),
      ],
    );
  }
}

class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton(
    onPressed: onPressed,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
          child: Text(bvT('G'),
            style: TextStyle(fontWeight: FontWeight.w900, color: Color(0xFF4285F4)),
          ),
        ),
        const SizedBox(width: 12),
        Text(bvT('Continue with Google')),
      ],
    ),
  );
}

class OrDivider extends StatelessWidget {
  const OrDivider({super.key});
  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: 18),
    child: Row(
      children: [
        Expanded(child: Divider()),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 12),
          child: Text(bvT('or'), style: TextStyle(color: AppColors.muted)),
        ),
        Expanded(child: Divider()),
      ],
    ),
  );
}
