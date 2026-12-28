import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Sign-up screen matching `SignUp.html` and `PartnerSignUp.html`.
class SignUpReferenceScreen extends ConsumerStatefulWidget {
  const SignUpReferenceScreen({super.key, this.accountType = 'customer'});

  final String accountType;

  @override
  ConsumerState<SignUpReferenceScreen> createState() =>
      _SignUpReferenceScreenState();
}

class _SignUpReferenceScreenState extends ConsumerState<SignUpReferenceScreen> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _acceptedTerms = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_name.text.trim().isEmpty ||
        _email.text.trim().isEmpty ||
        _password.text.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Enter your name, a valid email, and a password of at least 6 characters.',
          ),
        ),
      );
      return;
    }
    if (_password.text != _confirmPassword.text) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Passwords do not match.')),
      );
      return;
    }
    if (!_acceptedTerms) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept Terms of Service and Privacy Policy.'),
        ),
      );
      return;
    }
    setState(() => _busy = true);
    await ref.read(sessionControllerProvider.notifier).signUpWithEmail(
          email: _email.text.trim(),
          password: _password.text,
          fullName: _name.text.trim(),
          accountType: widget.accountType,
        );
    if (mounted) setState(() => _busy = false);
    if (mounted) context.push('/auth/verify-email', extra: _email.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    final isPartner = widget.accountType == 'mechanic';
    return StitchScaffold(
      header: StitchStickyHeader(
        title: isPartner ? 'VLink Partner' : 'VLink',
        onBack: () => context.pop(),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isPartner ? 'Register as a partner' : 'Create your account',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: StitchSpacing.xs),
            Text(
              isPartner
                  ? 'Join VLink as a verified roadside assistance partner.'
                  : 'Join VLink for fast, trusted roadside assistance across Chennai and Sriperumbudur.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: StitchSpacing.lg),
            StitchCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StitchTextField(
                    label: isPartner ? 'Owner name' : 'Full name',
                    controller: _name,
                    hintText: 'Enter your full name',
                    prefixIcon: Icons.person_outline,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchTextField(
                    label: 'Email',
                    controller: _email,
                    hintText: 'you@example.com',
                    keyboardType: TextInputType.emailAddress,
                    prefixIcon: Icons.mail_outline,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchTextField(
                    label: 'Password',
                    controller: _password,
                    hintText: 'At least 6 characters',
                    obscureText: true,
                    prefixIcon: Icons.lock_outline,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchTextField(
                    label: 'Confirm password',
                    controller: _confirmPassword,
                    hintText: 'Re-enter your password',
                    obscureText: true,
                    prefixIcon: Icons.lock_outline,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _acceptedTerms,
                    onChanged: (v) =>
                        setState(() => _acceptedTerms = v ?? false),
                    title: Text.rich(
                      TextSpan(
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: StitchColors.onSurface,
                            ),
                        children: [
                          const TextSpan(text: 'I agree to the '),
                          TextSpan(
                            text: 'Terms of Service',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              color: StitchColors.onSurface,
                            ),
                            recognizer: TapGestureRecognizer()
                              ..onTap = () => context.push('/settings/terms'),
                          ),
                          const TextSpan(text: ' and '),
                          TextSpan(
                            text: 'Privacy Policy',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              decoration: TextDecoration.underline,
                              color: StitchColors.onSurface,
                            ),
                            recognizer: TapGestureRecognizer()
                              ..onTap =
                                  () => context.push('/settings/privacy'),
                          ),
                          const TextSpan(text: '.'),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchButton(
                    label: _busy ? 'Creating...' : 'Create account',
                    minHeight: StitchSizes.primaryButtonHeight,
                    onPressed: _busy ? null : _submit,
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  Center(
                    child: TextButton(
                      onPressed: _busy ? null : () => context.go('/signin'),
                      child: Text(
                        isPartner
                            ? 'Already registered? Sign in'
                            : 'Already have an account? Sign in',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Verify Email screen matching `VerifyEmail.html` & `PartnerVerifyEmail.html`.
class VerifyEmailReferenceScreen extends ConsumerStatefulWidget {
  const VerifyEmailReferenceScreen({super.key, this.email});

  final String? email;

  @override
  ConsumerState<VerifyEmailReferenceScreen> createState() =>
      _VerifyEmailReferenceScreenState();
}

class _VerifyEmailReferenceScreenState
    extends ConsumerState<VerifyEmailReferenceScreen> {
  int _seconds = 0;
  bool _busy = false;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _resend() async {
    if (_seconds > 0 || widget.email == null) return;
    setState(() => _busy = true);
    await ref
        .read(sessionControllerProvider.notifier)
        .resendSignupConfirmation(email: widget.email!);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _seconds = 45;
    });
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_seconds <= 1) {
        t.cancel();
        setState(() => _seconds = 0);
      } else {
        setState(() => _seconds--);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Verify email',
        onBack: () => context.pop(),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(StitchSpacing.pageMargin),
          child: StitchCard(
            padding: const EdgeInsets.all(StitchSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: StitchSizes.emptyIconBox,
                  height: StitchSizes.emptyIconBox,
                  decoration: BoxDecoration(
                    color: StitchColors.primaryContainer,
                    borderRadius: BorderRadius.circular(StitchRadii.md),
                    border: Border.all(color: StitchColors.outline),
                  ),
                  child: const Icon(
                    Icons.mark_email_read_outlined,
                    size: 36,
                    color: StitchColors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: StitchSpacing.xl),
                Text(
                  'Check your inbox',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: StitchSpacing.sm),
                Text(
                  'We sent a confirmation link to ${widget.email ?? 'your email address'}. Confirm it to continue using VLink.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: StitchSpacing.xl),
                StitchButton(
                  label: 'Back to sign in',
                  minHeight: StitchSizes.primaryButtonHeight,
                  onPressed: () => context.go('/signin'),
                ),
                const SizedBox(height: StitchSpacing.sm),
                StitchButton(
                  label: _busy
                      ? 'Sending...'
                      : _seconds > 0
                          ? 'Resend email (0:${_seconds.toString().padLeft(2, '0')})'
                          : 'Resend email',
                  variant: StitchButtonVariant.secondary,
                  onPressed: _busy || _seconds > 0 ? null : _resend,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Forgot Password screen matching `ForgotPassword.html` & `PartnerForgotPassword.html`.
class ForgotPasswordReferenceScreen extends ConsumerStatefulWidget {
  const ForgotPasswordReferenceScreen({super.key});

  @override
  ConsumerState<ForgotPasswordReferenceScreen> createState() =>
      _ForgotPasswordReferenceScreenState();
}

class _ForgotPasswordReferenceScreenState
    extends ConsumerState<ForgotPasswordReferenceScreen> {
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_email.text.trim().isEmpty) return;
    setState(() => _busy = true);
    await ref
        .read(sessionControllerProvider.notifier)
        .resetPassword(email: _email.text.trim());
    if (mounted) {
      setState(() {
        _busy = false;
        _sent = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Reset password',
        onBack: () => context.pop(),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(StitchSpacing.pageMargin),
          child: StitchCard(
            padding: const EdgeInsets.all(StitchSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: StitchSizes.iconButton,
                  height: StitchSizes.iconButton,
                  decoration: BoxDecoration(
                    color: StitchColors.primaryContainer,
                    borderRadius: BorderRadius.circular(StitchRadii.md),
                    border: Border.all(color: StitchColors.outline),
                  ),
                  child: const Icon(
                    Icons.lock_reset,
                    color: StitchColors.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: StitchSpacing.lg),
                Text(
                  'Forgot password?',
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: StitchSpacing.xs),
                Text(
                  'Enter your email address and we’ll send you a secure reset link.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: StitchSpacing.lg),
                StitchTextField(
                  label: 'Email',
                  controller: _email,
                  hintText: 'you@example.com',
                  keyboardType: TextInputType.emailAddress,
                  prefixIcon: Icons.mail_outline,
                ),
                const SizedBox(height: StitchSpacing.lg),
                StitchButton(
                  label: _busy ? 'Sending...' : 'Send reset link',
                  minHeight: StitchSizes.primaryButtonHeight,
                  onPressed: _busy ? null : _submit,
                ),
                if (_sent) ...[
                  const SizedBox(height: StitchSpacing.md),
                  StitchCard(
                    backgroundColor: StitchColors.successContainer,
                    borderColor: StitchColors.success,
                    padding: const EdgeInsets.all(StitchSpacing.md),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle,
                          color: StitchColors.onSuccessContainer,
                        ),
                        const SizedBox(width: StitchSpacing.sm),
                        Expanded(
                          child: Text(
                            'Reset link sent. Check your inbox.',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: StitchColors.onSuccessContainer,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: StitchSpacing.sm),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : () => context.go('/signin'),
                    child: const Text('Back to Sign in'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
