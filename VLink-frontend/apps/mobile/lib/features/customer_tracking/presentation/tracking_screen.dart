import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/maps/mapbox_rest_service.dart';
import 'package:vlink_mobile/core/router/app_router.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_request/data/request_repository.dart';

/// Customer Tracking screen matching `MechanicAccepted.html` and `LiveTracking.html`.
class TrackingScreen extends ConsumerStatefulWidget {
  const TrackingScreen({required this.jobId, super.key});

  final String jobId;

  @override
  ConsumerState<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends ConsumerState<TrackingScreen> {
  JobDetail? _job;
  StreamSubscription<JobDetail>? _sub;
  StreamSubscription<LiveLocation>? _locationSub;
  LiveLocation? _mechanicLocation;
  CircleAnnotationManager? _locationMarkerManager;
  CircleAnnotation? _locationMarker;
  PolylineAnnotationManager? _routeManager;
  PolylineAnnotation? _routeLine;
  MapboxMap? _map;
  DirectionsRoute? _directions;
  DateTime? _lastDirectionsAt;
  bool _busy = false;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _load() async {
    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    final first = await repo.fetchJob(widget.jobId);
    if (!mounted) return;
    first.when(
      ok: (job) {
        if (job != null) setState(() => _job = job);
      },
      err: (_) {},
    );
    _sub = repo.watchJob(widget.jobId).listen(
      (job) {
        if (mounted) setState(() => _job = job);
      },
      onError: (_, _) {},
    );
    _locationSub = repo.watchMechanicLocation(widget.jobId).listen(
      (location) {
        if (mounted) {
          setState(() => _mechanicLocation = location);
          final map = _map;
          if (map != null) unawaited(_renderLiveLocation(map));
        }
      },
      onError: (_, _) {},
    );
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _sub?.cancel();
    _locationSub?.cancel();
    super.dispose();
  }

  Future<void> _transition(String action) async {
    final repo = ref.read(requestRepositoryProvider);
    if (repo == null) return;
    setState(() => _busy = true);
    final result = switch (action) {
      'confirm' => await repo.customerConfirmJob(widget.jobId),
      'travel' => await repo.startTravel(widget.jobId),
      'approve' => await repo.respondQuote(widget.jobId, true),
      'reject' => await repo.respondQuote(widget.jobId, false),
      _ => await repo.markArrived(widget.jobId),
    };
    if (!mounted) return;
    result.when(
      ok: (job) => setState(() {
        _job = job;
        _busy = false;
      }),
      err: (e) {
        setState(() => _busy = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(localizeAppError(e, VLinkLocalizations.of(context))),
          ),
        );
      },
    );
  }

  Future<void> _confirmRejectQuote(double rejectFee) async {
    final feeNote = rejectFee > 0
        ? 'Because the mechanic has arrived, rejecting this quote charges a travel convenience fee of ${VLinkFormatters.inr(rejectFee)}.'
        : 'Rejecting this quote will cancel the request.';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reject quote?'),
        content: Text(feeNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Keep quote'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(
              rejectFee > 0
                  ? 'Reject (${VLinkFormatters.inr(rejectFee)} fee)'
                  : 'Reject quote',
            ),
          ),
        ],
      ),
    );
    if (ok == true) await _transition('reject');
  }

  Future<void> _renderLiveLocation(MapboxMap map) async {
    _locationMarkerManager ??=
        await map.annotations.createCircleAnnotationManager();
    _routeManager ??= await map.annotations.createPolylineAnnotationManager();
    final location = _mechanicLocation;
    final pickup = _job?.pickup;
    if (location == null) return;

    final point = Point(
      coordinates: Position(location.point.lng, location.point.lat),
    );
    final markerOptions = CircleAnnotationOptions(
      geometry: point,
      circleColor: StitchColors.onSurface.toARGB32(),
      circleRadius: 9,
      circleStrokeColor: StitchColors.card.toARGB32(),
      circleStrokeWidth: 3,
    );
    if (_locationMarker == null) {
      _locationMarker = await _locationMarkerManager!.create(markerOptions);
    } else {
      _locationMarker!.geometry = point;
      await _locationMarkerManager!.update(_locationMarker!);
    }

    if (pickup == null) return;
    final now = DateTime.now();
    if (_directions == null ||
        _lastDirectionsAt == null ||
        now.difference(_lastDirectionsAt!).inSeconds >= 8) {
      _lastDirectionsAt = now;
      _directions = await ref
          .read(mapboxRestServiceProvider)
          .fetchDirections(location.point, pickup);
    }
    if (!mounted) return;
    final routePoints = _directions?.polyline.isNotEmpty == true
        ? _directions!.polyline
        : [pickup, location.point];
    final route = LineString(
      coordinates: routePoints
          .map((p) => Position(p.lng, p.lat))
          .toList(growable: false),
    );
    final routeOptions = PolylineAnnotationOptions(
      geometry: route,
      lineColor: StitchColors.onSurface.toARGB32(),
      lineWidth: 4,
      lineOpacity: 0.85,
    );
    if (_routeLine == null) {
      _routeLine = await _routeManager!.create(routeOptions);
    } else {
      _routeLine!.geometry = route;
      await _routeManager!.update(_routeLine!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _job;
    if (job == null) {
      return const StitchScaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final rejectFee = settings.waiveFeeOnQuoteReject
        ? 0.0
        : settings.estimateCancelFee(distanceKm: job.routeDistanceKm ?? 0);

    if (job.status == JobStatus.accepted) {
      return _buildAcceptedView(job, settings);
    }

    final etaMinutes = _directions == null
        ? null
        : (_directions!.durationSeconds / 60).ceil();
    final distanceKm = _directions == null
        ? job.routeDistanceKm
        : (_directions!.distanceMeters / 1000);
    final etaTitle = switch (job.status) {
      JobStatus.arrived => 'Mechanic arrived',
      JobStatus.inspecting => 'Inspecting vehicle',
      JobStatus.quoted => 'Inspection quote ready',
      JobStatus.inService => 'Repair in progress',
      JobStatus.completed => 'Service completed',
      _ => etaMinutes != null
          ? '$etaMinutes min away'
          : 'Mechanic on the way',
    };
    final etaSubtitle = distanceKm != null
        ? '${distanceKm.toStringAsFixed(1)} km · ${job.pickupAddress ?? 'Pickup pin'}'
        : (job.pickupAddress ?? 'Pickup pin');

    return Scaffold(
      backgroundColor: StitchColors.surfaceSubtle,
      body: Stack(
        children: [
          Positioned.fill(
            child: EnvConfig.hasMapboxToken && job.pickup != null
                ? MapWidget(
                    styleUri: MapboxStyles.MAPBOX_STREETS,
                    viewport: CameraViewportState(
                      center: Point(
                        coordinates: Position(job.pickup!.lng, job.pickup!.lat),
                      ),
                      zoom: 14.5,
                    ),
                    onMapCreated: (map) async {
                      _map = map;
                      await Future.wait([
                        map.scaleBar.updateSettings(
                          ScaleBarSettings(enabled: false),
                        ),
                        map.compass.updateSettings(
                          CompassSettings(enabled: false),
                        ),
                      ]);
                      unawaited(_renderLiveLocation(map));
                    },
                  )
                : Container(
                    color: StitchColors.surfaceSubtle,
                    alignment: Alignment.center,
                    child: const Icon(
                      Icons.map_outlined,
                      size: 72,
                      color: StitchColors.onSurfaceMuted,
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
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                etaTitle,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: StitchSpacing.xs),
                              Text(
                                etaSubtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: StitchSpacing.sm),
                        StitchStatusBadge(
                          label: 'Live',
                          backgroundColor: StitchColors.successContainer,
                          foregroundColor: StitchColors.onSuccessContainer,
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
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: const BoxDecoration(
                                color: StitchColors.primaryContainer,
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.engineering_outlined,
                                color: StitchColors.onPrimaryContainer,
                              ),
                            ),
                            const SizedBox(width: StitchSpacing.md),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Assigned mechanic',
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                  Text(
                                    job.status.wireValue,
                                    style:
                                        Theme.of(context).textTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                            if (job.agreedPrice != null)
                              Text(
                                VLinkFormatters.inr(job.agreedPrice!),
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                          ],
                        ),
                        const SizedBox(height: StitchSpacing.md),
                        Row(
                          children: [
                            Expanded(
                              child: StitchButton(
                                label: 'Message',
                                icon: Icons.chat_bubble_outline,
                                variant: StitchButtonVariant.secondary,
                                onPressed: () =>
                                    context.push('/job/${widget.jobId}/chat'),
                              ),
                            ),
                            const SizedBox(width: StitchSpacing.sm),
                            Expanded(
                              child: StitchButton(
                                label: 'Call',
                                icon: Icons.phone_outlined,
                                variant: StitchButtonVariant.secondary,
                                onPressed: _callMechanic,
                              ),
                            ),
                          ],
                        ),
                        if (job.status == JobStatus.quoted) ...[
                          const SizedBox(height: StitchSpacing.sm),
                          StitchButton(
                            label: 'View full inspection quote',
                            icon: Icons.receipt_long_outlined,
                            variant: StitchButtonVariant.secondary,
                            onPressed: () => context.push(
                              '/customer/inspection-quote/${widget.jobId}',
                            ),
                          ),
                          const SizedBox(height: StitchSpacing.sm),
                          Row(
                            children: [
                              Expanded(
                                child: StitchButton(
                                  label: rejectFee > 0
                                      ? 'Reject (${VLinkFormatters.inr(rejectFee)})'
                                      : 'Reject',
                                  variant: StitchButtonVariant.dangerOutline,
                                  onPressed: _busy
                                      ? null
                                      : () => _confirmRejectQuote(rejectFee),
                                ),
                              ),
                              const SizedBox(width: StitchSpacing.sm),
                              Expanded(
                                child: StitchButton(
                                  label: 'Approve quote',
                                  variant: StitchButtonVariant.primary,
                                  onPressed:
                                      _busy ? null : () => _transition('approve'),
                                ),
                              ),
                            ],
                          ),
                        ] else if (job.status == JobStatus.arrived) ...[
                          const SizedBox(height: StitchSpacing.sm),
                          StitchButton(
                            label: 'Cancel and pay fee',
                            icon: Icons.cancel_outlined,
                            variant: StitchButtonVariant.dangerOutline,
                            onPressed: () => context.push(
                              '/customer/cancel-fee/${widget.jobId}',
                            ),
                          ),
                        ] else if (job.status == JobStatus.completed) ...[
                          const SizedBox(height: StitchSpacing.sm),
                          StitchButton(
                            label: 'Proceed to payment',
                            icon: Icons.payments_outlined,
                            variant: StitchButtonVariant.primary,
                            onPressed: () =>
                                context.push(AppRoutes.payment, extra: job),
                          ),
                        ],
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

  Widget _buildAcceptedView(JobDetail job, AppSettings settings) {
    final acceptedAt = job.acceptedAt;
    final elapsed = acceptedAt == null
        ? 0
        : DateTime.now().toUtc().difference(acceptedAt.toUtc()).inSeconds;
    final freeLeft = (settings.acceptWindowSeconds - elapsed).clamp(0, 600);

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Mechanic accepted',
        subtitle: 'Job #${job.id.substring(0, 8)}',
      ),
      bottomBar: Padding(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StitchButton(
              label: _busy ? 'Confirming...' : 'Confirm & track live',
              icon: Icons.navigation_outlined,
              minHeight: StitchSizes.primaryButtonHeight,
              onPressed: _busy ? null : () => _transition('confirm'),
            ),
            const SizedBox(height: StitchSpacing.sm),
            StitchButton(
              label: freeLeft > 0
                  ? 'Cancel free (0:${freeLeft.toString().padLeft(2, '0')})'
                  : 'Cancel request',
              icon: Icons.close,
              variant: StitchButtonVariant.dangerOutline,
              onPressed: () async {
                final repo = ref.read(requestRepositoryProvider);
                if (repo == null) return;
                setState(() => _busy = true);
                await repo.cancelJob(
                  widget.jobId,
                  reason: 'customer_cancelled_before_arrival',
                );
                if (mounted) context.go(AppRoutes.customer);
              },
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(StitchSpacing.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StitchStatusBadge(
              label: 'Mechanic accepted',
              icon: Icons.check_circle,
              backgroundColor: StitchColors.successContainer,
              foregroundColor: StitchColors.onSuccessContainer,
            ),
            const SizedBox(height: StitchSpacing.md),
            Text(
              'Your mechanic is getting ready',
              style: Theme.of(context).textTheme.headlineLarge,
            ),
            const SizedBox(height: StitchSpacing.xs),
            Text(
              job.pickupAddress ?? 'Pickup pin confirmed',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: StitchSpacing.lg),
            StitchCard(
              padding: const EdgeInsets.all(StitchSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              job.requiresQuote
                                  ? 'Inspection quote'
                                  : 'Agreed price',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            Text(
                              job.agreedPrice != null
                                  ? VLinkFormatters.inr(job.agreedPrice!)
                                  : 'After inspection',
                              style: Theme.of(context).textTheme.headlineMedium,
                            ),
                          ],
                        ),
                      ),
                      if (job.routeDistanceKm != null)
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Distance',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            Text(
                              '${job.routeDistanceKm!.toStringAsFixed(1)} km',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ),
                    ],
                  ),
                  const SizedBox(height: StitchSpacing.md),
                  Row(
                    children: [
                      Expanded(
                        child: StitchButton(
                          label: 'Message',
                          icon: Icons.chat_bubble_outline,
                          variant: StitchButtonVariant.secondary,
                          onPressed: () =>
                              context.push('/job/${widget.jobId}/chat'),
                        ),
                      ),
                      const SizedBox(width: StitchSpacing.sm),
                      Expanded(
                        child: StitchButton(
                          label: 'Call',
                          icon: Icons.phone_outlined,
                          variant: StitchButtonVariant.secondary,
                          onPressed: _callMechanic,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _callMechanic() async {
    try {
      final res = await Supabase.instance.client.rpc<List<dynamic>>(
        'get_active_job_contact_phone',
        params: {'p_job_id': widget.jobId},
      );
      final first = res.isNotEmpty && res.first is Map
          ? Map<String, dynamic>.from(res.first as Map)
          : null;
      final phone = first?['phone']?.toString().trim() ?? '';
      if (phone.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Phone number is unavailable for this job.'),
          ),
        );
        return;
      }
      final launched = await launchUrl(Uri(scheme: 'tel', path: phone));
      if (!launched && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open dialer for $phone')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to fetch contact number: $e')),
      );
    }
  }
}
