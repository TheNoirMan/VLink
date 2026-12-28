import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vlink_core/stitch_theme.dart';

/// Admin sign-in screen matching `stitch-screens/admin/admin-sign-in/AdminSignIn.html`.
class AdminLogin extends StatefulWidget {
  const AdminLogin({super.key});

  @override
  State<AdminLogin> createState() => _AdminLoginState();
}

class _AdminLoginState extends State<AdminLogin> {
  final email = TextEditingController();
  final password = TextEditingController();
  bool loading = false;
  bool obscure = true;
  String? error;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (email.text.trim().isEmpty || password.text.isEmpty || loading) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await Supabase.instance.client.auth.signInWithPassword(
        email: email.text.trim(),
        password: password.text,
      );
      if (result.session == null) {
        throw const AuthException('No session returned');
      }
      final profile = await Supabase.instance.client
          .from('profiles')
          .select('role')
          .eq('id', result.user!.id)
          .maybeSingle();
      if (profile?['role'] != 'admin') {
        await Supabase.instance.client.auth.signOut();
        throw const AuthException('Not an admin');
      }
      if (mounted) context.go('/');
    } catch (_) {
      if (mounted) {
        setState(() {
          loading = false;
          error = 'Admin sign-in failed or this account is not authorized.';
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
                  boxShadow: const [
                    BoxShadow(
                      color: StitchColors.shadow,
                      blurRadius: 6,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: StitchColors.primary,
                            borderRadius: BorderRadius.circular(StitchRadii.md),
                            border: Border.all(color: StitchColors.onPrimary),
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_outlined,
                            size: 28,
                            color: StitchColors.onPrimary,
                          ),
                        ),
                        const SizedBox(width: StitchSpacing.md),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: StitchSpacing.md,
                            vertical: StitchSpacing.xs,
                          ),
                          decoration: BoxDecoration(
                            color: StitchColors.primaryContainer,
                            borderRadius:
                                BorderRadius.circular(StitchRadii.pill),
                          ),
                          child: Text(
                            'VLink Admin',
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(
                                  color: StitchColors.onPrimaryContainer,
                                ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: StitchSpacing.lg),
                    Text(
                      'Operations console',
                      style: Theme.of(context).textTheme.headlineLarge,
                    ),
                    const SizedBox(height: StitchSpacing.xs),
                    Text(
                      'Manage mechanics, roadside requests, payouts, and reviews.',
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
                    const SizedBox(height: StitchSpacing.md),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Password',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                        TextButton(
                          onPressed: loading
                              ? null
                              : () => context.push('/forgot-password'),
                          child: const Text('Forgot password?'),
                        ),
                      ],
                    ),
                    TextField(
                      controller: password,
                      obscureText: obscure,
                      onSubmitted: (_) => submit(),
                      decoration: InputDecoration(
                        hintText: 'Enter your password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          tooltip: obscure ? 'Show password' : 'Hide password',
                          onPressed: () => setState(() => obscure = !obscure),
                          icon: Icon(
                            obscure
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    if (error != null) ...[
                      const SizedBox(height: StitchSpacing.md),
                      Container(
                        padding: const EdgeInsets.all(StitchSpacing.md),
                        decoration: BoxDecoration(
                          color: StitchColors.dangerContainer,
                          borderRadius: BorderRadius.circular(StitchRadii.md),
                          border: Border.all(color: StitchColors.danger),
                        ),
                        child: Text(
                          error!,
                          style: Theme.of(context)
                              .textTheme
                              .labelMedium
                              ?.copyWith(color: StitchColors.onDangerContainer),
                        ),
                      ),
                    ],
                    const SizedBox(height: StitchSpacing.xl),
                    FilledButton.icon(
                      onPressed: loading ? null : submit,
                      icon: loading
                          ? const SizedBox.square(
                              dimension: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.login),
                      label: Text(loading ? 'Signing in...' : 'Sign in'),
                    ),
                    const SizedBox(height: StitchSpacing.lg),
                    Text(
                      'Access by invitation only',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall,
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
