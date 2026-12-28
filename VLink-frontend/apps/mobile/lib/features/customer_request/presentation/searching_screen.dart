import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/location/location_service.dart';
import 'package:vlink_mobile/core/router/app_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_request/data/request_repository.dart';

/// Searching screen matching `stitch-screens/customer/searching/Searching.html`.
class SearchingScreen extends ConsumerStatefulWidget {
  const SearchingScreen({super.key, required this.jobId});

  final String jobId;

  @override
  ConsumerState<SearchingScreen> createState() => _SearchingScreenState();
}

class _SearchingScreenState extends ConsumerState<SearchingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _radarCtrl;
  StreamSubscription<JobDetail>? _jobSub;
  Timer? _tickTimer;
  JobDetail? _job;
  bool _cancelling = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _radarCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();

    final repo = ref.read(requestRepositoryProvider);
    if (repo != null) {
      _jobSub = repo.watchJob(widget.jobId).listen((job) {
        if (!mounted) return;
        setState(() => _job = job);
        if (job.status != JobStatus.requested &&
            job.status != JobStatus.expired &&
            job.status != JobStatus.cancelled) {
          unawaited(ref.read(sessionControllerProvider.notifier).refresh());
        }
      }, onError: (_, _) {});
    }
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _radarCtrl.dispose();
    _jobSub?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _cancelSearch() async {
    final l10n = VLinkLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.confirmCancelSearchTitle),
        content: Text(l10n.confirmCancelSearchBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep searching'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.confirmCancelAction),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    setState(() {
      _cancelling = true;
      _error = null;
    });

    final res = await repo.cancelJob(
      widget.jobId,
      reason: 'Customer cancelled',
    );
    if (!mounted) return;
    await res.when(
      ok: (_) async {
        await ref.read(sessionControllerProvider.notifier).refresh();
        if (mounted) context.go(AppRoutes.customer);
      },
      err: (e) async {
        setState(() {
          _cancelling = false;
          _error = localizeAppError(e, l10n);
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final clock = ref.watch(serverClockProvider);
    final settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final status = _job?.status ?? JobStatus.requested;

    if (status == JobStatus.expired || status == JobStatus.cancelled) {
      return StitchScaffold(
        header: StitchStickyHeader(
          title: 'Searching',
          subtitle: 'Asking nearby mechanics',
          onBack: () => context.go(AppRoutes.customer),
        ),
        body: Center(
          child: Padding(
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
                      color: StitchColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(StitchRadii.md),
                      border: Border.all(color: StitchColors.outline),
                    ),
                    child: const Icon(
                      Icons.search_off,
                      size: 32,
                      color: StitchColors.onSurface,
                    ),
                  ),
                  const SizedBox(height: StitchSpacing.lg),
                  Text(
                    l10n.noMechanicAvailable,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  Text(
                    l10n.noMechanicAvailableHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  const SizedBox(height: StitchSpacing.xl),
                  StitchButton(
                    label: l10n.tryAgain,
                    icon: Icons.refresh,
                    minHeight: StitchSizes.primaryButtonHeight,
                    onPressed: () => context.go(AppRoutes.requestFlow),
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  StitchButton(
                    label: l10n.navHome,
                    variant: StitchButtonVariant.secondary,
                    onPressed: () => context.go(AppRoutes.customer),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final expiresAt = _job?.expiresAt;
    final remaining = expiresAt == null
        ? Duration(seconds: settings.offerExpirySeconds)
        : clock.remainingUntil(expiresAt);
    final mm = remaining.inMinutes.toString().padLeft(2, '0');
    final ss = (remaining.inSeconds % 60).toString().padLeft(2, '0');
    final pickup = _job?.pickup ?? LocationService.defaultFallbackChennai;

    return Scaffold(
      backgroundColor: StitchColors.surfaceSubtle,
      body: Stack(
        children: [
          Positioned.fill(
            child: EnvConfig.hasMapboxToken
                ? MapWidget(
                    styleUri: MapboxStyles.MAPBOX_STREETS,
                    viewport: CameraViewportState(
                      center: Point(
                        coordinates: Position(pickup.lng, pickup.lat),
                      ),
                      zoom: 14.2,
                    ),
                    onMapCreated: (map) async {
                      await Future.wait([
                        map.scaleBar.updateSettings(
                          ScaleBarSettings(enabled: false),
                        ),
                        map.compass.updateSettings(
                          CompassSettings(enabled: false),
                        ),
                      ]);
                    },
                  )
                : Container(color: StitchColors.surfaceSubtle),
          ),
          Center(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _radarCtrl,
                builder: (context, _) {
                  final scale = 0.8 + (_radarCtrl.value * 0.6);
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      Transform.scale(
                        scale: scale,
                        child: Container(
                          width: 180,
                          height: 180,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: StitchColors.primary.withValues(
                              alpha: (1 - _radarCtrl.value) * 0.35,
                            ),
                            border: Border.all(
                              color: StitchColors.primary,
                              width: 1.5,
                            ),
                          ),
                        ),
                      ),
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: StitchColors.primary,
                          border: Border.all(
                            color: StitchColors.onPrimary,
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          Icons.handyman_outlined,
                          size: 28,
                          color: StitchColors.onPrimary,
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          SafeArea(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    StitchSpacing.pageMargin,
                    StitchSpacing.lg,
                    StitchSpacing.pageMargin,
                    0,
                  ),
                  child: StitchCard(
                    borderColor: StitchColors.outline,
                    padding: const EdgeInsets.symmetric(
                      horizontal: StitchSpacing.lg,
                      vertical: StitchSpacing.md,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: StitchColors.primaryContainer,
                            borderRadius: BorderRadius.circular(StitchRadii.md),
                          ),
                          child: const Icon(
                            Icons.radar,
                            color: StitchColors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: StitchSpacing.md),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${settings.broadcastRadiusKm.toStringAsFixed(0)} km search radius',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                _job?.pickupAddress ?? 'Finding nearby mechanics',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: StitchSpacing.sm),
                        StitchStatusBadge(
                          label: '$mm:$ss',
                          icon: Icons.timer_outlined,
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    StitchSpacing.pageMargin,
                    0,
                    StitchSpacing.pageMargin,
                    StitchSpacing.lg,
                  ),
                  child: StitchCard(
                    borderColor: StitchColors.outline,
                    padding: const EdgeInsets.all(StitchSpacing.lg),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.searchingTitle,
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: StitchSpacing.xs),
                        Text(
                          l10n.searchingSubtitle,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: StitchSpacing.md),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: StitchSpacing.md,
                            vertical: StitchSpacing.sm,
                          ),
                          decoration: BoxDecoration(
                            color: StitchColors.surface,
                            borderRadius: BorderRadius.circular(StitchRadii.md),
                            border: Border.all(
                              color: StitchColors.outlineVariant,
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.verified_user_outlined,
                                size: 18,
                                color: StitchColors.success,
                              ),
                              const SizedBox(width: StitchSpacing.sm),
                              Expanded(
                                child: Text(
                                  'Checking verified nearby workshops',
                                  style: Theme.of(context).textTheme.labelMedium,
                                ),
                              ),
                              Text(
                                '~$mm:$ss',
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        if (_error != null) ...[
                          const SizedBox(height: StitchSpacing.sm),
                          Text(
                            _error!,
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(color: StitchColors.danger),
                          ),
                        ],
                        const SizedBox(height: StitchSpacing.md),
                        StitchButton(
                          label: _cancelling
                              ? 'Cancelling...'
                              : l10n.cancelRequest,
                          icon: Icons.close,
                          variant: StitchButtonVariant.dangerOutline,
                          onPressed: _cancelling ? null : _cancelSearch,
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
