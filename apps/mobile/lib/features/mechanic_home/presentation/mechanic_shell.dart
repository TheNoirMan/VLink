import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/location/mechanic_foreground_service.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/history/presentation/history_screen.dart';
import 'package:vlink_mobile/features/mechanic_earnings/presentation/earnings_screen.dart';
import 'package:vlink_mobile/features/mechanic_onboarding/data/mechanic_repository.dart';
import 'package:vlink_mobile/features/mechanic_profile/presentation/mechanic_profile_screen.dart';

/// Partner Verification status screen matching `Verification.html`.
class MechanicPendingScreen extends ConsumerWidget {
  const MechanicPendingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = VLinkLocalizations.of(context);
    final mechanic = ref.watch(sessionControllerProvider).mechanic;
    final status = mechanic?.status ?? MechanicStatus.pending;

    final body = switch (status) {
      MechanicStatus.rejected => l10n.mechanicRejectedBody,
      MechanicStatus.suspended => l10n.mechanicSuspendedBody,
      _ => l10n.mechanicPendingBody,
    };

    final pending = status == MechanicStatus.pending;
    return StitchScaffold(
      header: const StitchStickyHeader(
        title: 'Document verification',
        subtitle: 'Partner review status',
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StitchButton(
              label: l10n.refreshStatus,
              icon: Icons.refresh,
              minHeight: StitchSizes.primaryButtonHeight,
              onPressed: () =>
                  ref.read(sessionControllerProvider.notifier).refresh(),
            ),
            const SizedBox(height: StitchSpacing.sm),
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
      body: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Column(
          children: [
            StitchCard(
              backgroundColor: pending
                  ? StitchColors.warningContainer
                  : StitchColors.dangerContainer,
              borderColor:
                  pending ? StitchColors.warning : StitchColors.danger,
              padding: const EdgeInsets.all(StitchSpacing.xl),
              child: Column(
                children: [
                  Icon(
                    pending
                        ? Icons.hourglass_top_outlined
                        : Icons.warning_amber_rounded,
                    size: 44,
                    color: pending
                        ? StitchColors.onWarningContainer
                        : StitchColors.onDangerContainer,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  Text(
                    switch (status) {
                      MechanicStatus.pending => 'Pending admin review',
                      MechanicStatus.rejected => 'Application needs attention',
                      MechanicStatus.suspended => 'Account suspended',
                      _ => status.wireValue,
                    },
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  Text(
                    body,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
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

/// Approved Mechanic shell matching `JobsHome.html` with 4-tab floating pill nav.
class MechanicShell extends ConsumerStatefulWidget {
  const MechanicShell({super.key});

  @override
  ConsumerState<MechanicShell> createState() => _MechanicShellState();
}

class _MechanicShellState extends ConsumerState<MechanicShell> {
  int _tabIndex = 0;
  StreamSubscription<void>? _offerSubscription;
  List<MechanicOffer> _offers = const [];
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_subscribeToOffers);
  }

  Future<void> _subscribeToOffers() async {
    final repo = ref.read(mechanicRepositoryProvider);
    final id = ref.read(sessionControllerProvider).profile?.id;
    if (repo == null || id == null) return;
    _offerSubscription = repo.watchOffers(id).listen((_) async {
      final result = await repo.fetchNearbyRequests();
      if (!mounted) return;
      result.when(
        ok: (offers) => setState(() => _offers = offers),
        err: (_) {},
      );
    });
    final result = await repo.fetchNearbyRequests();
    if (mounted) {
      result.when(
        ok: (offers) => setState(() => _offers = offers),
        err: (_) {},
      );
    }
  }

  @override
  void dispose() {
    _offerSubscription?.cancel();
    super.dispose();
  }

  Future<void> _setOnline(bool online) async {
    final repo = ref.read(mechanicRepositoryProvider);
    final client = ref.read(supabaseClientProvider);
    if (repo == null || client == null) return;
    setState(() => _busy = true);
    if (online) {
      final started = await ref
          .read(mechanicForegroundServiceProvider)
          .startOnlineTracking(client: client, onState: (_) {});
      if (!started) {
        if (mounted) setState(() => _busy = false);
        return;
      }
    } else {
      await ref.read(mechanicForegroundServiceProvider).stop();
    }
    final result = await repo.setOnline(online);
    if (!mounted) return;
    result.when(
      ok: (_) {
        setState(() => _busy = false);
        unawaited(ref.read(sessionControllerProvider.notifier).refresh());
      },
      err: (error) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizeAppError(error, VLinkLocalizations.of(context)),
            ),
          ),
        );
      },
    );
  }

  Future<void> _acceptOffer(MechanicOffer offer) async {
    final repo = ref.read(mechanicRepositoryProvider);
    if (repo == null || _busy) return;
    setState(() => _busy = true);
    final result = await repo.acceptJob(offer.jobId);
    if (!mounted) return;
    result.when(
      ok: (_) {
        setState(() => _busy = false);
        unawaited(ref.read(sessionControllerProvider.notifier).refresh());
      },
      err: (e) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              localizeAppError(e, VLinkLocalizations.of(context)),
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    final isOffline = ref.watch(isOfflineProvider).value ?? false;

    final body = switch (_tabIndex) {
      0 => _buildJobsTab(l10n, session, isOffline),
      1 => const HistoryScreen(),
      2 => const EarningsScreen(),
      _ => const MechanicProfileScreen(),
    };

    return Scaffold(
      backgroundColor: StitchColors.surface,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(child: body),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                StitchSpacing.pageMargin,
                StitchSpacing.sm,
                StitchSpacing.pageMargin,
                StitchSpacing.lg,
              ),
              child: StitchFloatingNavBar(
                currentIndex: _tabIndex,
                onTap: (i) => setState(() => _tabIndex = i),
                items: const [
                  StitchNavItem(
                    label: 'Jobs',
                    icon: Icons.work_outline,
                    selectedIcon: Icons.work,
                  ),
                  StitchNavItem(
                    label: 'History',
                    icon: Icons.history_outlined,
                    selectedIcon: Icons.history,
                  ),
                  StitchNavItem(
                    label: 'Earnings',
                    icon: Icons.payments_outlined,
                    selectedIcon: Icons.payments,
                  ),
                  StitchNavItem(
                    label: 'Profile',
                    icon: Icons.person_outline,
                    selectedIcon: Icons.person,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildJobsTab(
    VLinkLocalizations l10n,
    VLinkSessionState session,
    bool isOffline,
  ) {
    final isOnline = session.mechanic?.isOnline == true;
    final shopName =
        session.mechanic?.shopName ?? session.profile?.fullName ?? 'Workshop';

    return ListView(
      padding: const EdgeInsets.all(StitchSpacing.pageMargin),
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    shopName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  Text(
                    isOnline
                        ? 'Receiving nearby jobs'
                        : 'Go online to receive jobs',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            StitchIconButton(
              icon: Icons.notifications_outlined,
              tooltip: 'Notifications',
              size: StitchSizes.iconButton,
              isPill: true,
              onPressed: () => context.push('/notifications'),
            ),
          ],
        ),
        const SizedBox(height: StitchSpacing.md),
        if (isOffline) ...[
          StitchCard(
            backgroundColor: StitchColors.warningContainer,
            borderColor: StitchColors.warning,
            child: const Text('No internet connection.'),
          ),
          const SizedBox(height: StitchSpacing.md),
        ],
        StitchCard(
          backgroundColor:
              isOnline ? StitchColors.primary : StitchColors.card,
          borderColor:
              isOnline ? StitchColors.onPrimary : StitchColors.outline,
          onTap: isOffline || _busy ? null : () => _setOnline(!isOnline),
          child: Row(
            children: [
              Icon(
                Icons.power_settings_new,
                color: isOnline
                    ? StitchColors.onPrimary
                    : StitchColors.onSurface,
              ),
              const SizedBox(width: StitchSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isOnline ? 'You are Online' : 'You are Offline',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: isOnline
                            ? StitchColors.onPrimary
                            : StitchColors.onCard,
                      ),
                    ),
                    Text(
                      isOnline
                          ? 'Tap to pause incoming requests'
                          : 'Tap to start receiving jobs',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: isOnline
                            ? StitchColors.onPrimary
                            : StitchColors.onSurfaceMuted,
                      ),
                    ),
                  ],
                ),
              ),
              StitchStatusBadge(
                label: isOnline ? 'ON' : 'OFF',
                backgroundColor: isOnline
                    ? StitchColors.onPrimary
                    : StitchColors.surfaceSubtle,
                foregroundColor: isOnline
                    ? StitchColors.card
                    : StitchColors.onSurface,
              ),
            ],
          ),
        ),
        const SizedBox(height: StitchSpacing.md),
        Row(
          children: [
            Expanded(
              child: StitchCard(
                onTap: () => context.push('/mechanic/rates'),
                child: Row(
                  children: [
                    const Icon(Icons.price_change_outlined),
                    const SizedBox(width: StitchSpacing.sm),
                    Expanded(
                      child: Text(
                        'Rate card',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: StitchSpacing.sm),
            Expanded(
              child: StitchCard(
                onTap: () => setState(() => _tabIndex = 2),
                child: Row(
                  children: [
                    const Icon(Icons.account_balance_wallet_outlined),
                    const SizedBox(width: StitchSpacing.sm),
                    Expanded(
                      child: Text(
                        'Earnings',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: StitchSpacing.xl),
        Row(
          children: [
            Expanded(
              child: Text(
                'New requests',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            StitchStatusBadge(label: '${_offers.length} nearby'),
          ],
        ),
        const SizedBox(height: StitchSpacing.sm),
        if (_offers.isEmpty)
          StitchCard(
            child: Column(
              children: [
                const Icon(
                  Icons.search_off_outlined,
                  size: 36,
                  color: StitchColors.onSurfaceMuted,
                ),
                const SizedBox(height: StitchSpacing.sm),
                Text(
                  'No nearby requests',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: StitchSpacing.xs),
                Text(
                  'Stay online and we will notify you when a suitable job arrives.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          )
        else
          for (final offer in _offers) ...[
            StitchCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      StitchStatusBadge(
                        label:
                            '${offer.vehicleType.wireValue} · ${offer.distanceKm.toStringAsFixed(1)} km',
                      ),
                      const Spacer(),
                      if (offer.offeredPrice != null)
                        Text(
                          VLinkFormatters.inr(offer.offeredPrice!),
                          style: Theme.of(context).textTheme.titleLarge,
                        )
                      else
                        StitchStatusBadge(
                          label: 'Quote',
                          backgroundColor: StitchColors.warningContainer,
                          foregroundColor: StitchColors.onWarningContainer,
                        ),
                    ],
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  Text(
                    offer.serviceName,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  StitchButton(
                    label: 'Accept request',
                    icon: Icons.check_circle_outline,
                    onPressed: _busy ? null : () => _acceptOffer(offer),
                  ),
                ],
              ),
            ),
            const SizedBox(height: StitchSpacing.sm),
          ],
      ],
    );
  }
}
