import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    return StitchScaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(color: StitchColors.onSurface),
            const SizedBox(height: StitchSpacing.lg),
            Text(l10n.loading, style: Theme.of(context).textTheme.bodyLarge),
          ],
        ),
      ),
    );
  }
}

class AccountBlockedScreen extends ConsumerWidget {
  const AccountBlockedScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = VLinkLocalizations.of(context);
    return StitchScaffold(
      header: StitchStickyHeader(title: l10n.appTitle),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(StitchSpacing.pageMargin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StitchCard(
                backgroundColor: StitchColors.dangerContainer,
                borderColor: StitchColors.danger,
                padding: const EdgeInsets.all(StitchSpacing.xl),
                child: Column(
                  children: [
                    const Icon(
                      Icons.block,
                      size: 40,
                      color: StitchColors.onDangerContainer,
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    Text(
                      l10n.accountBlockedTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: StitchSpacing.sm),
                    Text(
                      l10n.accountBlockedBody,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: StitchSpacing.lg),
              StitchButton(
                label: l10n.signOut,
                icon: Icons.logout,
                variant: StitchButtonVariant.secondary,
                onPressed: () =>
                    ref.read(sessionControllerProvider.notifier).signOut(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class AdminOnMobileScreen extends ConsumerWidget {
  const AdminOnMobileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = VLinkLocalizations.of(context);
    return StitchScaffold(
      header: StitchStickyHeader(title: l10n.appTitle),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(StitchSpacing.pageMargin),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              StitchCard(
                padding: const EdgeInsets.all(StitchSpacing.xl),
                child: Column(
                  children: [
                    const Icon(
                      Icons.admin_panel_settings_outlined,
                      size: 40,
                      color: StitchColors.onSurface,
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    Text(
                      l10n.adminMobileNoticeTitle,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: StitchSpacing.sm),
                    Text(
                      l10n.adminMobileNoticeBody,
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: StitchSpacing.lg),
              StitchButton(
                label: l10n.signOut,
                icon: Icons.logout,
                variant: StitchButtonVariant.secondary,
                onPressed: () =>
                    ref.read(sessionControllerProvider.notifier).signOut(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class SessionErrorScreen extends ConsumerWidget {
  const SessionErrorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = VLinkLocalizations.of(context);
    final err = ref.watch(sessionControllerProvider).error;
    final msg = err != null ? localizeAppError(err, l10n) : l10n.errUnknown;

    return StitchScaffold(
      header: StitchStickyHeader(title: l10n.appTitle),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: StitchButton(
          label: l10n.signOut,
          icon: Icons.logout,
          variant: StitchButtonVariant.secondary,
          onPressed: () =>
              ref.read(sessionControllerProvider.notifier).signOut(),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(StitchSpacing.pageMargin),
          child: StitchCard(
            padding: const EdgeInsets.all(StitchSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.error_outline,
                  size: 40,
                  color: StitchColors.danger,
                ),
                const SizedBox(height: StitchSpacing.md),
                Text(
                  msg,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const SizedBox(height: StitchSpacing.lg),
                StitchButton(
                  label: 'Retry',
                  icon: Icons.refresh,
                  onPressed: () =>
                      ref.read(sessionControllerProvider.notifier).refresh(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
