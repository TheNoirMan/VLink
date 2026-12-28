import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';

/// Admin forgot-password screen matching `AdminForgotPassword.html`.
class AdminForgotPassword extends StatefulWidget {
  const AdminForgotPassword({super.key});

  @override
  State<AdminForgotPassword> createState() => _AdminForgotPasswordState();
}

class _AdminForgotPasswordState extends State<AdminForgotPassword> {
  final email = TextEditingController();
  bool loading = false;
  bool sent = false;
  String? errorMessage;

  @override
  void dispose() {
    email.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (loading || email.text.trim().isEmpty) return;
    setState(() {
      loading = true;
      sent = false;
      errorMessage = null;
    });
    try {
      await Supabase.instance.client.auth.resetPasswordForEmail(
        email.text.trim(),
      );
      if (mounted) {
        setState(() {
          loading = false;
          sent = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          errorMessage = 'Unable to send the reset link. Please try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: StitchColors.surface,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(StitchSpacing.xl),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 448),
              child: Container(
                padding: const EdgeInsets.all(StitchSpacing.xxl),
                decoration: BoxDecoration(
                  color: StitchColors.card,
                  borderRadius: BorderRadius.circular(StitchRadii.md),
                  border: Border.all(color: StitchColors.outline),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerLeft,
                      child: Container(
                        width: StitchSizes.iconButton,
                        height: StitchSizes.iconButton,
                        decoration: BoxDecoration(
                          color: StitchColors.primaryContainer,
                          borderRadius: BorderRadius.circular(StitchRadii.md),
                        ),
                        child: const Icon(
                          Icons.lock_reset_outlined,
                          color: StitchColors.onPrimaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(height: StitchSpacing.lg),
                    Text(
                      'Forgot password?',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: StitchSpacing.xs),
                    Text(
                      'Enter your administrator email to receive a password reset link.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: StitchSpacing.xl),
                    Text('Email', style: Theme.of(context).textTheme.labelMedium),
                    const SizedBox(height: StitchSpacing.xs),
                    TextField(
                      controller: email,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        hintText: 'admin@vlink.in',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: StitchSpacing.lg),
                    FilledButton(
                      onPressed: loading ? null : submit,
                      child: Text(loading ? 'Sending...' : 'Send reset link'),
                    ),
                    if (sent) ...[
                      const SizedBox(height: StitchSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(StitchSpacing.md),
                        decoration: BoxDecoration(
                          color: StitchColors.successContainer,
                          borderRadius: BorderRadius.circular(StitchRadii.md),
                          border: Border.all(color: StitchColors.success),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_outline,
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
                    if (errorMessage != null) ...[
                      const SizedBox(height: StitchSpacing.md),
                      Text(
                        errorMessage!,
                        style: Theme.of(context)
                            .textTheme
                            .labelMedium
                            ?.copyWith(color: StitchColors.danger),
                      ),
                    ],
                    const SizedBox(height: StitchSpacing.xl),
                    const Divider(height: 1),
                    const SizedBox(height: StitchSpacing.md),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TextButton.icon(
                          onPressed: () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.arrow_back, size: 18),
                          label: const Text('Back to Sign in'),
                        ),
                        Text(
                          'Invitation only',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
