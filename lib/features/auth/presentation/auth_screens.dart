import 'package:bookverse/core/animations/space_fx.dart';
import 'package:bookverse/core/config/texts.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../profile/data/profile_repository.dart';
import '../data/auth_repository.dart';
import 'auth_widgets.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.from});
  final String? from;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  bool _remember = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    ref.read(authRepositoryProvider).rememberedEmail().then((e) {
      if (e != null && mounted) _email.text = e;
    });
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).signIn(email: _email.text, password: _pass.text, rememberMe: _remember);
      if (mounted) context.go(widget.from ?? '/home');
    } on AppException catch (e) {
      if (!mounted) return;
      if (e.code == 'EMAIL_NOT_VERIFIED') {
        context.push('/verify-otp?email=${Uri.encodeComponent(_email.text.trim())}&type=signup');
      }
      showAppSnack(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: bvT('Welcome back'),
      subtitle: bvT('Sign in to continue your reading journey.'),
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ShakeField(
                controller: _email,
                label: bvT('Email'),
                icon: Icons.mail_outline_rounded,
                validator: validateEmail,
                keyboard: TextInputType.emailAddress,
                autofill: const [AutofillHints.email],
              ),
              const SizedBox(height: 14),
              ShakeField(
                controller: _pass,
                label: bvT('Password'),
                icon: Icons.lock_outline_rounded,
                obscure: true,
                validator: (v) => (v == null || v.isEmpty) ? 'Password is required' : null,
                autofill: const [AutofillHints.password],
                textInputAction: TextInputAction.done,
              ),
              Row(
                children: [
                  Checkbox(value: _remember, onChanged: (v) => setState(() => _remember = v ?? true)),
                  Text(bvT('Remember me')),
                  const Spacer(),
                  TextButton(onPressed: () => context.push('/forgot-password'), child: Text(bvT('Forgot password?'))),
                ],
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Text(bvT('Sign in')),
              ),
              const OrDivider(),
              GoogleButton(
                onPressed: () async {
                  try {
                    await ref.read(authRepositoryProvider).signInWithGoogle();
                  } catch (e) {
                    if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                  }
                },
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(bvT('New to BookVerse?')),
                  TextButton(onPressed: () => context.push('/register'), child: Text(bvT('Create account'))),
                ],
              ),
              TextButton(onPressed: () => context.go('/home'), child: Text(bvT('Continue as guest'))),
            ],
          ),
        ),
      ),
    );
  }
}

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _terms = false;
  bool _marketing = false;
  bool _busy = false;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    if (!_terms) {
      showAppSnack(context, 'Please accept the terms to continue', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).signUp(name: _name.text, email: _email.text, password: _pass.text);
      if (!mounted) return;
      // marketing consent is stored after verification (profile row exists then)
      context.push('/verify-otp?email=${Uri.encodeComponent(_email.text.trim())}&type=signup&marketing=$_marketing');
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: bvT('Create your account'),
      subtitle: bvT('Join BookVerse and get 100 welcome loyalty points.'),
      child: AutofillGroup(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ShakeField(
                controller: _name,
                label: bvT('Full name'),
                icon: Icons.person_outline_rounded,
                autofill: const [AutofillHints.name],
                validator: (v) => (v == null || v.trim().length < 2) ? 'Enter your name' : null,
              ),
              const SizedBox(height: 14),
              ShakeField(
                controller: _email,
                label: bvT('Email'),
                icon: Icons.mail_outline_rounded,
                validator: validateEmail,
                keyboard: TextInputType.emailAddress,
                autofill: const [AutofillHints.email],
              ),
              const SizedBox(height: 14),
              ShakeField(
                controller: _pass,
                label: bvT('Password'),
                icon: Icons.lock_outline_rounded,
                obscure: true,
                validator: validatePassword,
                autofill: const [AutofillHints.newPassword],
                onChanged: (_) => setState(() {}),
              ),
              PasswordStrengthBar(password: _pass.text),
              const SizedBox(height: 14),
              ShakeField(
                controller: _confirm,
                label: bvT('Confirm password'),
                icon: Icons.lock_reset_rounded,
                obscure: true,
                validator: (v) => v != _pass.text ? 'Passwords do not match' : null,
                textInputAction: TextInputAction.done,
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _terms,
                onChanged: (v) => setState(() => _terms = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: SpaceText(bvT('I agree to the Terms of Service and Privacy Policy')),
              ),
              CheckboxListTile(
                value: _marketing,
                onChanged: (v) => setState(() => _marketing = v ?? false),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: SpaceText(bvT('Email me offers and new arrivals (optional)')),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                    : Text(bvT('Create account')),
              ),
              const OrDivider(),
              GoogleButton(
                onPressed: () => ref.read(authRepositoryProvider).signInWithGoogle().catchError((Object e) {
                  if (context.mounted) showAppSnack(context, AppException.from(e).message, error: true);
                }),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(bvT('Already have an account?')),
                  TextButton(onPressed: () => context.go('/login'), child: Text(bvT('Sign in'))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Email verification (signup) or "reset link sent" (recovery).
/// Firebase emails a secure link; the user opens it and comes back.
class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.email, required this.type, this.marketing = false});
  final String email;
  final String type; // signup | recovery
  final bool marketing;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> with WidgetsBindingObserver {
  bool _busy = false;
  bool _done = false;
  int _cooldown = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // auto-check when the user returns from their mail app
  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed && widget.type == 'signup' && !_done) _check(silent: true);
  }

  Future<void> _check({bool silent = false}) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final ok = await ref.read(authRepositoryProvider).checkVerified();
      if (!mounted) return;
      if (!ok) {
        if (!silent) showAppSnack(context, "Not verified yet – open the link in the email we sent you.", error: true);
        return;
      }
      if (widget.marketing) {
        try {
          await ref.read(profileRepositoryProvider).update({'marketing_opt_in': true});
        } catch (_) {
          /* can be changed later in Privacy settings */
        }
      }
      setState(() => _done = true);
      await Future<void>.delayed(const Duration(milliseconds: 1300));
      if (mounted) context.go('/home');
    } catch (e) {
      if (mounted && !silent) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    final repo = ref.read(authRepositoryProvider);
    try {
      widget.type == 'recovery' ? await repo.sendPasswordReset(widget.email) : await repo.resendVerification();
      if (!mounted) return;
      showAppSnack(context, 'A new link is on its way');
      setState(() => _cooldown = 60);
      while (_cooldown > 0 && mounted) {
        await Future<void>.delayed(const Duration(seconds: 1));
        if (mounted) setState(() => _cooldown--);
      }
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    if (_done) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SuccessCheck(size: 110),
              const SizedBox(height: 20),
              Text(bvT('Email verified!'), style: t.headlineSmall),
              const SizedBox(height: 6),
              Text(bvT('Welcome to BookVerse.')),
            ],
          ),
        ),
      );
    }
    final recovery = widget.type == 'recovery';
    return AuthScaffold(
      title: recovery ? 'Check your inbox' : 'Verify your email',
      subtitle: recovery
          ? 'We sent a secure password-reset link to ${widget.email}. Open it, choose a new password, then sign in.'
          : 'We sent a verification link to ${widget.email}. Open it, then come back and tap the button below.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(child: Icon(Icons.mark_email_unread_rounded, size: 84, color: AppColors.primary)),
          const SizedBox(height: 22),
          if (recovery)
            FilledButton(onPressed: () => context.go('/login'), child: Text(bvT('Back to sign in')))
          else
            FilledButton(onPressed: _busy ? null : () => _check(), child: Text(_busy ? 'Checking…' : "I've verified my email")),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: _cooldown > 0 ? null : _resend, child: Text(_cooldown > 0 ? 'Resend in ${_cooldown}s' : 'Resend link')),
          const SizedBox(height: 12),
          Text(bvT("Didn't get it? Check your spam folder. Links expire after 1 hour."),
            textAlign: TextAlign.center,
            style: t.bodySmall?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }
}

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  bool _busy = false;

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(_email.text);
      if (mounted) context.push('/verify-otp?email=${Uri.encodeComponent(_email.text.trim())}&type=recovery');
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AuthScaffold(
    title: bvT('Forgot password?'),
    subtitle: bvT("Enter your email and we'll email you a secure reset link."),
    child: Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ShakeField(
            controller: _email,
            label: bvT('Email'),
            icon: Icons.mail_outline_rounded,
            validator: validateEmail,
            keyboard: TextInputType.emailAddress,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: 20),
          FilledButton(onPressed: _busy ? null : _send, child: Text(_busy ? 'Sending…' : 'Send reset link')),
        ],
      ),
    ),
  );
}

class ResetPasswordScreen extends ConsumerStatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  ConsumerState<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _pass = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;
  bool _done = false;

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(authRepositoryProvider).updatePassword(_pass.text);
      setState(() => _done = true);
    } catch (e) {
      if (mounted) showAppSnack(context, AppException.from(e).message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_done) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.verified_user_rounded,
          title: bvT('Password reset successful'),
          message: bvT("Your password has been updated. We've emailed you a confirmation."),
          actionLabel: bvT('Continue'),
          onAction: () => context.go('/home'),
        ),
      );
    }
    return AuthScaffold(
      title: bvT('Choose a new password'),
      subtitle: bvT('Make it strong – at least 8 characters with a mix of letters, numbers and symbols.'),
      child: Form(
        key: _form,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ShakeField(
              controller: _pass,
              label: bvT('New password'),
              icon: Icons.lock_outline_rounded,
              obscure: true,
              validator: validatePassword,
              onChanged: (_) => setState(() {}),
            ),
            PasswordStrengthBar(password: _pass.text),
            const SizedBox(height: 14),
            ShakeField(
              controller: _confirm,
              label: bvT('Confirm password'),
              icon: Icons.lock_reset_rounded,
              obscure: true,
              validator: (v) => v != _pass.text ? 'Passwords do not match' : null,
              textInputAction: TextInputAction.done,
            ),
            const SizedBox(height: 20),
            FilledButton(onPressed: _busy ? null : _save, child: Text(bvT('Update password'))),
          ],
        ),
      ),
    );
  }
}
