import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Sign-in screen matching `SignIn.html` and `PartnerSignIn.html`.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({this.initialAccountType = 'customer', super.key});

  final String initialAccountType;

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  bool _signingIn = false;
  late String _accountType = widget.initialAccountType;
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _handleGoogleSignIn() async {
    if (_signingIn) return;
    setState(() => _signingIn = true);
    await ref.read(sessionControllerProvider.notifier).signInWithGoogle();
    if (mounted) setState(() => _signingIn = false);
  }

  Future<void> _handleEmailSignIn() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid email address.')),
      );
      return;
    }
    if (password.length < 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Password must be at least 6 characters.')),
      );
      return;
    }
    setState(() => _signingIn = true);
    await ref
        .read(sessionControllerProvider.notifier)
        .signInWithEmail(email: email, password: password);
    if (mounted) setState(() => _signingIn = false);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    final isOffline = ref.watch(isOfflineProvider).value ?? false;

    String? feedbackMessage;
    bool isError = false;
    if (session.error != null) {
      isError = true;
      feedbackMessage = session.error!.code == 'wrong_password'
          ? 'The email or password is incorrect.'
          : session.error!.code == 'email_already_registered'
              ? 'This email is already registered. Sign in instead.'
              : session.error!.code == 'weak_password'
                  ? 'Choose a stronger password with at least 6 characters.'
                  : session.error!.code == 'email_confirmation_required'
                      ? 'Please confirm your email address before signing in.'
                      : session.error!.code == 'sign_in_missing_config'
                          ? l10n.signInMissingConfig
                          : localizeAppError(session.error!, l10n);
    } else if (session.infoMessageKey == 'signInCancelled') {
      feedbackMessage = l10n.signInCancelled;
    } else if (session.infoMessageKey == 'signInUseBrowserFallback') {
      feedbackMessage = l10n.signInUseBrowserFallback;
    } else if (session.infoMessageKey == 'emailConfirmationRequired') {
      feedbackMessage =
          'Account created. Check your email to confirm your address, then sign in.';
    } else if (session.infoMessageKey == 'passwordResetSent') {
      feedbackMessage = 'Check your email for a password reset link.';
    }

    return StitchScaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: StitchSpacing.pageMargin,
          vertical: StitchSpacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (isOffline) ...[
              StitchCard(
                backgroundColor: StitchColors.warningContainer,
                borderColor: StitchColors.warning,
                child: const Text('No internet connection.'),
              ),
              const SizedBox(height: StitchSpacing.md),
            ],
            Row(
              children: [
                Container(
                  width: StitchSizes.iconButton,
                  height: StitchSizes.iconButton,
                  decoration: BoxDecoration(
                    color: StitchColors.primary,
                    borderRadius: BorderRadius.circular(StitchRadii.md),
                    border: Border.all(color: StitchColors.onPrimary),
                  ),
                  child: const Icon(
                    Icons.link_rounded,
                    color: StitchColors.onPrimary,
                    size: 26,
                  ),
                ),
                const SizedBox(width: StitchSpacing.md),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _accountType == 'mechanic' ? 'VLink Partner' : 'VLink',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    Text(
                      'Chennai & Sriperumbudur',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: StitchSpacing.lg),
            Text(
              _accountType == 'mechanic'
                  ? 'Get nearby bike and car jobs'
                  : 'Help for your bike or car, nearby',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: StitchSpacing.xs),
            Text(
              _accountType == 'mechanic'
                  ? 'Accept roadside assistance requests and manage workshop earnings.'
                  : 'Verified mechanics, petrol bunks, and EV charging across Chennai and Sriperumbudur.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: StitchSpacing.lg),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'customer',
                  label: Text('Customer'),
                  icon: Icon(Icons.person_outline),
                ),
                ButtonSegment(
                  value: 'mechanic',
                  label: Text('Partner'),
                  icon: Icon(Icons.build_outlined),
                ),
              ],
              selected: {_accountType},
              onSelectionChanged: _signingIn
                  ? null
                  : (v) => setState(() => _accountType = v.first),
            ),
            const SizedBox(height: StitchSpacing.lg),
            StitchCard(
              padding: const EdgeInsets.all(StitchSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _accountType == 'mechanic'
                        ? 'Sign in to start'
                        : 'Sign in to get started',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: StitchSpacing.xs),
                  Text(
                    _accountType == 'mechanic'
                        ? 'Sign in with your verified partner account.'
                        : 'One tap to share your roadside location and see upfront prices.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (feedbackMessage != null) ...[
                    const SizedBox(height: StitchSpacing.md),
                    StitchCard(
                      backgroundColor: isError
                          ? StitchColors.dangerContainer
                          : StitchColors.primaryContainer,
                      borderColor:
                          isError ? StitchColors.danger : StitchColors.outline,
                      padding: const EdgeInsets.all(StitchSpacing.md),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            feedbackMessage,
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(
                                  color: isError
                                      ? StitchColors.onDangerContainer
                                      : StitchColors.onPrimaryContainer,
                                ),
                          ),
                          if (session.infoMessageKey ==
                              'emailConfirmationRequired')
                            TextButton(
                              onPressed: _signingIn
                                  ? null
                                  : () => ref
                                      .read(sessionControllerProvider.notifier)
                                      .resendSignupConfirmation(
                                        email: _emailController.text.trim(),
                                      ),
                              child: const Text('Resend confirmation email'),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (EnvConfig.googleWebClientId.isNotEmpty) ...[
                    const SizedBox(height: StitchSpacing.lg),
                    StitchButton(
                      label: l10n.signInWithGoogle,
                      icon: Icons.login,
                      minHeight: StitchSizes.primaryButtonHeight,
                      onPressed: isOffline || _signingIn
                          ? null
                          : _handleGoogleSignIn,
                    ),
                    const SizedBox(height: StitchSpacing.lg),
                    Row(
                      children: [
                        const Expanded(child: Divider()),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: StitchSpacing.md,
                          ),
                          child: Text(
                            'or',
                            style: Theme.of(context).textTheme.labelSmall,
                          ),
                        ),
                        const Expanded(child: Divider()),
                      ],
                    ),
                  ],
                  const SizedBox(height: StitchSpacing.lg),
                  StitchTextField(
                    label: 'Email',
                    controller: _emailController,
                    hintText: 'you@example.com',
                    keyboardType: TextInputType.emailAddress,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchTextField(
                    label: 'Password',
                    controller: _passwordController,
                    hintText: 'Enter your password',
                    obscureText: true,
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton(
                      onPressed: _signingIn
                          ? null
                          : () => context.push('/auth/forgot-password'),
                      child: const Text('Forgot password?'),
                    ),
                  ),
                  const SizedBox(height: StitchSpacing.xs),
                  StitchButton(
                    label: _signingIn ? 'Signing in...' : 'Sign in',
                    variant: EnvConfig.googleWebClientId.isNotEmpty
                        ? StitchButtonVariant.secondary
                        : StitchButtonVariant.primary,
                    minHeight: StitchSizes.primaryButtonHeight,
                    onPressed:
                        isOffline || _signingIn ? null : _handleEmailSignIn,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  Center(
                    child: TextButton(
                      onPressed: _signingIn
                          ? null
                          : () => context.push(
                                '/auth/sign-up',
                                extra: _accountType,
                              ),
                      child: Text(
                        _accountType == 'mechanic'
                            ? 'New partner? Sign up'
                            : 'New to VLink? Sign up',
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: StitchSpacing.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TextButton(
                  onPressed: () => context.push('/settings/terms'),
                  child: const Text('Terms'),
                ),
                Text('·', style: Theme.of(context).textTheme.labelSmall),
                TextButton(
                  onPressed: () => context.push('/settings/privacy'),
                  child: const Text('Privacy'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
