import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart' hide Position;
import 'package:go_router/go_router.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/location/location_service.dart';
import 'package:vlink_mobile/core/maps/mapbox_rest_service.dart';
import 'package:vlink_mobile/core/router/app_router.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/history/presentation/history_screen.dart';

enum _MapFilterCategory { all, mechanic, petrol, ev, landmark }

/// Customer Home shell matching Stitch `HomeNoActive`, `HomeActive`,
/// `TurnOnLocation`, and `NoInternet` designs.
class CustomerShell extends ConsumerStatefulWidget {
  const CustomerShell({super.key});

  @override
  ConsumerState<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends ConsumerState<CustomerShell>
    with WidgetsBindingObserver {
  int _tabIndex = 0;
  _MapFilterCategory _selectedFilter = _MapFilterCategory.all;
  GeoPoint _userCenter = LocationService.defaultFallbackChennai;
  bool _hasLocationPermission = true;
  bool _hasResolvedUserCenter = false;
  String? _locationLabel;
  int _unreadNotifications = 0;
  String? _lastServiceSummary;
  List<CategoryPlace> _petrolPlaces = const [];
  List<CategoryPlace> _evPlaces = const [];
  List<CategoryPlace> _mechanicPlaces = const [];
  PointAnnotationManager? _pinManager;
  MapboxMap? _mapboxMap;
  final ViewportController _viewportController = ViewportController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(_initHomeData);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _viewportController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_hasLocationPermission) {
      unawaited(_locateUser());
    }
  }

  Future<void> _initHomeData() async {
    await Future.wait([
      _locateUser(),
      _loadUnreadNotifications(),
      _loadLastCompletedService(),
    ]);
  }

  Future<void> _moveCameraTo(GeoPoint point, {bool animate = true}) async {
    final target = Point(coordinates: Position(point.lng, point.lat));
    final map = _mapboxMap;
    if (map != null) {
      final opts = CameraOptions(center: target, zoom: 14.5);
      if (animate) {
        await map.easeTo(opts, MapAnimationOptions(duration: 280));
      } else {
        await map.setCamera(opts);
      }
      return;
    }
    _viewportController.moveTo(CameraViewportState(center: target, zoom: 14.5));
  }

  Future<void> _locateUser({bool refreshPins = true}) async {
    final locService = ref.read(locationServiceProvider);
    final fast = await locService.getLastKnownIfPermitted();
    if (fast != null && mounted) {
      setState(() {
        _userCenter = fast.point;
        _hasLocationPermission = true;
        _hasResolvedUserCenter = true;
      });
      unawaited(_moveCameraTo(fast.point, animate: false));
    }

    final res = await locService.getCurrentOrFallback();
    if (!mounted) return;
    setState(() {
      _userCenter = res.point;
      _hasLocationPermission = res.hasPermission;
      _hasResolvedUserCenter = res.hasPermission;
    });
    if (res.hasPermission) {
      unawaited(_moveCameraTo(res.point, animate: fast != null));
      unawaited(_syncMapAnnotations());
      if (refreshPins || _locationLabel == null) {
        final address = await ref
            .read(mapboxRestServiceProvider)
            .reverseGeocodeAreaTown(res.point);
        if (!mounted) return;
        setState(() => _locationLabel = address);
      }
      if (refreshPins) {
        unawaited(_loadMapPins(res.point));
      }
    }
  }

  Future<void> _recenterMap() async {
    if (_hasLocationPermission && _hasResolvedUserCenter) {
      unawaited(_moveCameraTo(_userCenter, animate: true));
      unawaited(_locateUser(refreshPins: false));
      return;
    }
    await _locateUser();
  }

  Future<void> _loadMapPins(GeoPoint center) async {
    final mapbox = ref.read(mapboxRestServiceProvider);
    final results = await Future.wait([
      mapbox.searchCategory('gas_station', center),
      mapbox.searchCategory('ev_charging_station', center),
      _fetchVerifiedMechanics(center),
    ]);
    if (!mounted) return;
    setState(() {
      _petrolPlaces = results[0];
      _evPlaces = results[1];
      _mechanicPlaces = results[2];
    });
    await _syncMapAnnotations();
  }

  /// Queries verified (`approved`) mechanics within 10 km via `nearby_verified_mechanics`.
  Future<List<CategoryPlace>> _fetchVerifiedMechanics(GeoPoint center) async {
    final client = ref.read(supabaseClientProvider);
    if (client == null) return const [];
    try {
      final res = await client.rpc(
        'nearby_verified_mechanics',
        params: {'p_lat': center.lat, 'p_lng': center.lng},
      );
      final rows = (res as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();
      final places = <CategoryPlace>[];
      for (final row in rows) {
        final lat = (row['latitude'] as num?)?.toDouble();
        final lng = (row['longitude'] as num?)?.toDouble();
        final userId = row['user_id'] as String?;
        if (userId == null || lat == null || lng == null) continue;
        places.add(
          CategoryPlace(
            id: userId,
            name: (row['shop_name'] as String?) ?? 'Verified Mechanic',
            point: GeoPoint(lat, lng),
            category: 'mechanic',
          ),
        );
      }
      return places;
    } catch (_) {
      return const [];
    }
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _mapboxMap = map;
    if (_hasLocationPermission && _hasResolvedUserCenter) {
      unawaited(_moveCameraTo(_userCenter, animate: false));
    }
    await Future.wait([
      map.scaleBar.updateSettings(ScaleBarSettings(enabled: false)),
      map.compass.updateSettings(CompassSettings(enabled: false)),
      map.logo.updateSettings(
        LogoSettings(
          position: OrnamentPosition.BOTTOM_LEFT,
          marginLeft: StitchSpacing.pageMargin,
          marginBottom: 292,
        ),
      ),
      map.attribution.updateSettings(
        AttributionSettings(
          position: OrnamentPosition.BOTTOM_LEFT,
          marginLeft: 108,
          marginBottom: 292,
        ),
      ),
    ]);
    _pinManager ??= await map.annotations.createPointAnnotationManager();
    await _syncMapAnnotations();
  }

  Future<void> _syncMapAnnotations() async {
    final manager = _pinManager;
    if (manager == null) return;
    await manager.deleteAll();

    final annotations = <PointAnnotationOptions>[];
    if (_hasLocationPermission) {
      final youBytes = await _buildUserLocationMarkerBytes();
      annotations.add(
        PointAnnotationOptions(
          geometry: Point(
            coordinates: Position(_userCenter.lng, _userCenter.lat),
          ),
          image: youBytes,
          iconAnchor: IconAnchor.CENTER,
        ),
      );
    }

    final showMechanics = _selectedFilter == _MapFilterCategory.all ||
        _selectedFilter == _MapFilterCategory.mechanic;
    final showPetrol = _selectedFilter == _MapFilterCategory.all ||
        _selectedFilter == _MapFilterCategory.petrol;
    final showEv = _selectedFilter == _MapFilterCategory.all ||
        _selectedFilter == _MapFilterCategory.ev;

    if (showMechanics) {
      for (final place in _mechanicPlaces) {
        final bytes = await _buildPinMarkerBytes(
          label: place.name,
          icon: Icons.build,
          background: StitchColors.primary,
          foreground: StitchColors.onPrimary,
          border: StitchColors.onPrimary,
        );
        annotations.add(
          PointAnnotationOptions(
            geometry: Point(
              coordinates: Position(place.point.lng, place.point.lat),
            ),
            image: bytes,
            iconAnchor: IconAnchor.BOTTOM,
          ),
        );
      }
    }

    if (showPetrol) {
      for (final place in _petrolPlaces) {
        final bytes = await _buildPinMarkerBytes(
          label: place.name,
          icon: Icons.local_gas_station,
          background: StitchColors.warning,
          foreground: StitchColors.onWarning,
          border: StitchColors.onSurface,
        );
        annotations.add(
          PointAnnotationOptions(
            geometry: Point(
              coordinates: Position(place.point.lng, place.point.lat),
            ),
            image: bytes,
            iconAnchor: IconAnchor.BOTTOM,
          ),
        );
      }
    }

    if (showEv) {
      for (final place in _evPlaces) {
        final bytes = await _buildPinMarkerBytes(
          label: place.name,
          icon: Icons.ev_station,
          background: StitchColors.success,
          foreground: StitchColors.onSuccess,
          border: StitchColors.onSurface,
        );
        annotations.add(
          PointAnnotationOptions(
            geometry: Point(
              coordinates: Position(place.point.lng, place.point.lat),
            ),
            image: bytes,
            iconAnchor: IconAnchor.BOTTOM,
          ),
        );
      }
    }

    if (annotations.isNotEmpty) {
      await manager.createMulti(annotations);
    }
  }

  Future<Uint8List> _buildUserLocationMarkerBytes() async {
    const scale = 2.0;
    const width = 64.0;
    const height = 74.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);

    const center = Offset(width / 2, 22);
    canvas.drawCircle(
      center,
      22,
      Paint()..color = StitchColors.primary.withValues(alpha: 0.4),
    );
    canvas.drawCircle(
      center,
      10,
      Paint()..color = StitchColors.onSurface,
    );
    canvas.drawCircle(
      center,
      10,
      Paint()
        ..color = StitchColors.card
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    final tp = TextPainter(
      text: const TextSpan(
        text: 'You',
        style: TextStyle(
          color: StitchColors.card,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final pillRect = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: const Offset(width / 2, 58),
        width: tp.width + 16,
        height: 22,
      ),
      const Radius.circular(999),
    );
    canvas.drawRRect(pillRect, Paint()..color = StitchColors.onSurface);
    tp.paint(
      canvas,
      Offset((width - tp.width) / 2, 58 - tp.height / 2),
    );

    final image = await recorder.endRecording().toImage(
      (width * scale).toInt(),
      (height * scale).toInt(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Future<Uint8List> _buildPinMarkerBytes({
    required String label,
    required IconData icon,
    required Color background,
    required Color foreground,
    required Color border,
  }) async {
    const scale = 2.0;
    final shortLabel = label.length > 14 ? '${label.substring(0, 13)}…' : label;
    final tp = TextPainter(
      text: TextSpan(
        text: shortLabel,
        style: TextStyle(
          color: foreground,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: 16,
          color: foreground,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();

    final width = 10 + iconPainter.width + 4 + tp.width + 10;
    const height = 30.0;

    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    canvas.scale(scale);

    final rrect = RRect.fromRectAndRadius(
      Rect.fromLTWH(0.5, 0.5, width - 1, height - 1),
      const Radius.circular(999),
    );
    canvas.drawRRect(rrect, Paint()..color = background);
    canvas.drawRRect(
      rrect,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );

    iconPainter.paint(canvas, Offset(8, (height - iconPainter.height) / 2));
    tp.paint(
      canvas,
      Offset(8 + iconPainter.width + 4, (height - tp.height) / 2),
    );

    final image = await recorder.endRecording().toImage(
      (width * scale).toInt(),
      (height * scale).toInt(),
    );
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }

  Future<void> _enableLocation() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      await Geolocator.openLocationSettings();
      return;
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) {
      perm = await Geolocator.requestPermission();
    }
    if (perm == LocationPermission.deniedForever) {
      await Geolocator.openAppSettings();
      return;
    }
    await _locateUser();
  }

  Future<void> _loadUnreadNotifications() async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    try {
      final rows = await client
          .from('notifications')
          .select('id')
          .eq('user_id', user.id)
          .isFilter('read_at', null);
      if (!mounted) return;
      setState(() => _unreadNotifications = rows.length);
    } catch (_) {
      // Keep default 0 if notifications query fails.
    }
  }

  Future<void> _loadLastCompletedService() async {
    final client = ref.read(supabaseClientProvider);
    final user = client?.auth.currentUser;
    if (client == null || user == null) return;
    try {
      final rows = await client
          .from('jobs')
          .select('id,status,final_amount,created_at')
          .eq('customer_id', user.id)
          .inFilter('status', const ['completed', 'paid'])
          .order('created_at', ascending: false)
          .limit(1);
      if (!mounted) return;
      if (rows.isEmpty) {
        setState(() => _lastServiceSummary = null);
        return;
      }
      final row = rows.first;
      final amount = (row['final_amount'] as num?)?.toDouble();
      final createdRaw = row['created_at'] as String?;
      final createdAt = createdRaw != null ? DateTime.tryParse(createdRaw) : null;
      final datePart = createdAt != null
          ? VLinkFormatters.dateTimeIst(createdAt)
          : 'Completed';
      final amountPart = amount != null ? ' · ${VLinkFormatters.inr(amount)}' : '';
      setState(() => _lastServiceSummary = '$datePart$amountPart');
    } catch (_) {
      // Leave null if query fails.
    }
  }

  String _greetingPrefix() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _greetingTitle(Profile? profile) {
    final prefix = _greetingPrefix();
    final firstName = profile?.fullName?.trim().split(RegExp(r'\s+')).first;
    if (firstName == null || firstName.isEmpty) return prefix;
    return '$prefix, $firstName';
  }

  void _openActiveJob(ActiveJobRef job) {
    if (job.status == JobStatus.requested) {
      context.push('/customer/searching/${job.id}');
    } else if (job.status == JobStatus.completed &&
        job.paymentStatus == PaymentStatus.pending) {
      context.push(AppRoutes.payment, extra: job);
    } else {
      context.push('/customer/tracking/${job.id}');
    }
  }

  void _onNearbyCentersTap() {
    unawaited(_locateUser());
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Nearby centers list is not yet available from backend.'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final session = ref.watch(sessionControllerProvider);
    final isOffline = ref.watch(isOfflineProvider).value ?? false;

    return Scaffold(
      backgroundColor: StitchColors.surface,
      body: switch (_tabIndex) {
        0 => _buildHomeTab(session, isOffline),
        1 => const SafeArea(bottom: false, child: HistoryScreen()),
        _ => SafeArea(bottom: false, child: _buildProfileTab(l10n, session)),
      },
      bottomNavigationBar: _tabIndex == 0
          ? null
          : SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(
                  StitchSpacing.pageMargin,
                  StitchSpacing.sm,
                  StitchSpacing.pageMargin,
                  StitchSpacing.md,
                ),
                child: _buildBottomNav(l10n),
              ),
            ),
    );
  }

  Widget _buildBottomNav(VLinkLocalizations l10n) {
    return StitchFloatingNavBar(
      currentIndex: _tabIndex,
      onTap: (index) => setState(() => _tabIndex = index),
      items: [
        StitchNavItem(
          label: l10n.navHome,
          icon: Icons.home_outlined,
          selectedIcon: Icons.home,
        ),
        StitchNavItem(
          label: l10n.navHistory,
          icon: Icons.history_outlined,
          selectedIcon: Icons.history,
        ),
        StitchNavItem(
          label: l10n.navProfile,
          icon: Icons.person_outlined,
          selectedIcon: Icons.person,
        ),
      ],
    );
  }

  Widget _buildHomeTab(VLinkSessionState session, bool isOffline) {
    if (isOffline) {
      return _OfflineEmptyState(
        onRetry: () {
          ref.invalidate(isOfflineProvider);
          unawaited(ref.read(sessionControllerProvider.notifier).refresh());
          unawaited(_initHomeData());
        },
        bottomNav: _buildBottomNav(VLinkLocalizations.of(context)),
      );
    }

    if (!_hasLocationPermission) {
      return _LocationOffEmptyState(
        onEnableLocation: _enableLocation,
        onRequestHelp: () => context.push(
          AppRoutes.requestFlow,
          extra: _userCenter,
        ),
        bottomNav: _buildBottomNav(VLinkLocalizations.of(context)),
      );
    }

    final l10n = VLinkLocalizations.of(context);
    final activeJob = session.activeJob;

    return Stack(
      children: [
        Positioned.fill(
          child: EnvConfig.hasMapboxToken
              ? MapWidget(
                  // Temporarily using Mapbox Streets to compare with custom style
                  // in env/dev.json (mapbox://styles/skiit/c84yku3p48myd32zcqu2pg735).
                  styleUri: MapboxStyles.MAPBOX_STREETS,
                  viewport: CameraViewportState(
                    center: Point(
                      coordinates: Position(_userCenter.lng, _userCenter.lat),
                    ),
                    zoom: 14.5,
                  ),
                  viewportController: _viewportController,
                  onMapCreated: _onMapCreated,
                )
              : Container(
                  color: StitchColors.surfaceSubtle,
                  child: CustomPaint(
                    painter: _FallbackMapGridPainter(),
                    child: const SizedBox.expand(),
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    StitchCard(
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
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _greetingTitle(session.profile),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                                const SizedBox(height: StitchSpacing.xs),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.location_on_outlined,
                                      size: 16,
                                      color: StitchColors.onSurfaceMuted,
                                    ),
                                    const SizedBox(width: StitchSpacing.xs),
                                    Expanded(
                                      child: Text(
                                        _locationLabel ?? 'Current location',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.labelSmall,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: StitchSpacing.md),
                          StitchIconButton(
                            icon: Icons.notifications_outlined,
                            tooltip: 'Notifications',
                            size: StitchSizes.iconButton,
                            isPill: true,
                            backgroundColor: StitchColors.surface,
                            showBadgeDot: _unreadNotifications > 0,
                            onPressed: () async {
                              await context.push('/notifications');
                              if (mounted) {
                                unawaited(_loadUnreadNotifications());
                              }
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: StitchSpacing.md),
                    SizedBox(
                      height: StitchSizes.chipHeight + StitchSpacing.xs,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          StitchFilterChip(
                            label: 'All',
                            selected:
                                _selectedFilter == _MapFilterCategory.all,
                            onTap: () {
                              setState(
                                () => _selectedFilter = _MapFilterCategory.all,
                              );
                              unawaited(_syncMapAnnotations());
                            },
                          ),
                          const SizedBox(width: StitchSpacing.sm),
                          StitchFilterChip(
                            label: 'Mechanics',
                            icon: Icons.build_outlined,
                            selected:
                                _selectedFilter == _MapFilterCategory.mechanic,
                            onTap: () {
                              setState(
                                () => _selectedFilter =
                                    _MapFilterCategory.mechanic,
                              );
                              unawaited(_syncMapAnnotations());
                            },
                          ),
                          const SizedBox(width: StitchSpacing.sm),
                          StitchFilterChip(
                            label: 'Petrol',
                            icon: Icons.local_gas_station_outlined,
                            selected:
                                _selectedFilter == _MapFilterCategory.petrol,
                            onTap: () {
                              setState(
                                () =>
                                    _selectedFilter = _MapFilterCategory.petrol,
                              );
                              unawaited(_syncMapAnnotations());
                            },
                          ),
                          const SizedBox(width: StitchSpacing.sm),
                          StitchFilterChip(
                            label: 'EV',
                            icon: Icons.ev_station_outlined,
                            selected: _selectedFilter == _MapFilterCategory.ev,
                            onTap: () {
                              setState(
                                () => _selectedFilter = _MapFilterCategory.ev,
                              );
                              unawaited(_syncMapAnnotations());
                            },
                          ),
                          const SizedBox(width: StitchSpacing.sm),
                          StitchFilterChip(
                            label: 'Landmarks',
                            icon: Icons.location_city_outlined,
                            selected:
                                _selectedFilter == _MapFilterCategory.landmark,
                            onTap: () {
                              setState(
                                () => _selectedFilter =
                                    _MapFilterCategory.landmark,
                              );
                              unawaited(_syncMapAnnotations());
                            },
                          ),
                        ],
                      ),
                    ),
                    if (session.openFees.isNotEmpty) ...[
                      const SizedBox(height: StitchSpacing.sm),
                      StitchCard(
                        backgroundColor: StitchColors.warningContainer,
                        borderColor: StitchColors.warning,
                        padding: const EdgeInsets.symmetric(
                          horizontal: StitchSpacing.md,
                          vertical: StitchSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.warning_amber_rounded,
                              size: 20,
                              color: StitchColors.onWarningContainer,
                            ),
                            const SizedBox(width: StitchSpacing.sm),
                            Expanded(
                              child: Text(
                                l10n.customerOpenFeeWarning(
                                  VLinkFormatters.inr(
                                    session.openFees.first.amount,
                                  ),
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .labelMedium
                                    ?.copyWith(
                                      color: StitchColors.onWarningContainer,
                                    ),
                              ),
                            ),
                            const SizedBox(width: StitchSpacing.sm),
                            TextButton(
                              onPressed: () => context.push(
                                '/customer/pay-fee',
                                extra: session.openFees.first,
                              ),
                              child: const Text('Pay now'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  StitchSpacing.pageMargin,
                  0,
                  StitchSpacing.pageMargin,
                  StitchSpacing.lg,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: StitchIconButton(
                        icon: Icons.my_location,
                        tooltip: l10n.recenterMap,
                        onPressed: _recenterMap,
                      ),
                    ),
                    const SizedBox(height: StitchSpacing.sm),
                    Row(
                      children: [
                        Expanded(
                          child: activeJob == null
                              ? StitchButton(
                                  label: 'Request help',
                                  icon: Icons.sos,
                                  variant: StitchButtonVariant.danger,
                                  onPressed: () => context.push(
                                    AppRoutes.requestFlow,
                                    extra: _userCenter,
                                  ),
                                )
                              : StitchButton(
                                  label: 'Track Active Assistance',
                                  icon: Icons.handyman_outlined,
                                  variant: StitchButtonVariant.primary,
                                  onPressed: () => _openActiveJob(activeJob),
                                ),
                        ),
                        const SizedBox(width: StitchSpacing.sm),
                        Expanded(
                          child: StitchButton(
                            label: 'Nearby Centers',
                            icon: Icons.location_on_outlined,
                            variant: StitchButtonVariant.dark,
                            onPressed: _onNearbyCentersTap,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: StitchSpacing.sm),
                    _LastVehicleServiceCard(
                      subtitle: _lastServiceSummary ??
                          'No completed services yet.',
                    ),
                    const SizedBox(height: StitchSpacing.sm),
                    _buildBottomNav(l10n),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildProfileTab(VLinkLocalizations l10n, VLinkSessionState session) {
    final profile = session.profile;
    final colors = context.vlinkColors;
    final items = <(IconData, String, VoidCallback)>[
      (
        Icons.edit_outlined,
        'Edit personal details',
        () => context.push('/customer/profile/edit'),
      ),
      (
        Icons.directions_car_outlined,
        l10n.manageVehicles,
        () => context.push(AppRoutes.vehicles),
      ),
      (
        Icons.history_outlined,
        'Service history',
        () => setState(() => _tabIndex = 1),
      ),
      (
        Icons.help_outline,
        'Help and support',
        () => context.push('/settings/help'),
      ),
      (
        Icons.policy_outlined,
        'Policies',
        () => context.push('/settings/policies'),
      ),
      (Icons.settings_outlined, 'Settings', () => context.push('/settings')),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(
        StitchSpacing.pageMargin,
        StitchSpacing.lg,
        StitchSpacing.pageMargin,
        StitchSpacing.xl,
      ),
      children: [
        Text('Profile', style: Theme.of(context).textTheme.headlineLarge),
        const SizedBox(height: StitchSpacing.md),
        StitchCard(
          padding: const EdgeInsets.all(StitchSpacing.lg),
          child: Row(
            children: [
              VAvatar(
                name: profile?.fullName ?? 'Customer',
                size: 56,
                verified: true,
              ),
              const SizedBox(width: StitchSpacing.lg),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      profile?.fullName ?? 'Your profile',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    if (profile?.phone?.isNotEmpty == true)
                      Text(
                        profile!.phone!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                  ],
                ),
              ),
              TextButton(
                onPressed: () => context.push('/customer/profile/edit'),
                child: const Text('Edit'),
              ),
            ],
          ),
        ),
        const SizedBox(height: StitchSpacing.lg),
        StitchCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < items.length; i++) ...[
                ListTile(
                  leading: Icon(items[i].$1, color: colors.brandDeep),
                  title: Text(items[i].$2),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: items[i].$3,
                ),
                if (i < items.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        ),
        const SizedBox(height: StitchSpacing.md),
        StitchButton(
          label: l10n.signOut,
          icon: Icons.logout,
          variant: StitchButtonVariant.dangerOutline,
          onPressed: () =>
              ref.read(sessionControllerProvider.notifier).signOut(),
        ),
      ],
    );
  }
}

class _LastVehicleServiceCard extends StatelessWidget {
  const _LastVehicleServiceCard({required this.subtitle});

  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: StitchColors.surface,
        borderRadius: BorderRadius.circular(StitchRadii.md),
        border: Border.all(
          color: StitchColors.outline,
          width: StitchSizes.borderWidth,
        ),
        boxShadow: const [
          BoxShadow(
            color: StitchColors.shadow,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(StitchRadii.md),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _ServiceLineArtPainter(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: StitchSpacing.lg,
                vertical: StitchSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        width: StitchSizes.badgeIconBox,
                        height: StitchSizes.badgeIconBox,
                        decoration: const BoxDecoration(
                          color: StitchColors.successContainer,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.calendar_today_outlined,
                          size: 18,
                          color: StitchColors.onSuccessContainer,
                        ),
                      ),
                      const SizedBox(width: StitchSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Last Vehicle Service',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: StitchSpacing.sm),
                  const StitchVLinkBrandMark(),
                  Text(
                    'Powered by Indian Innovation',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.labelSmall,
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

class _LocationOffEmptyState extends StatelessWidget {
  const _LocationOffEmptyState({
    required this.onEnableLocation,
    required this.onRequestHelp,
    required this.bottomNav,
  });

  final VoidCallback onEnableLocation;
  final VoidCallback onRequestHelp;
  final Widget bottomNav;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: StitchSpacing.pageMargin,
          vertical: StitchSpacing.lg,
        ),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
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
                            border: Border.all(
                              color: StitchColors.outline,
                              width: StitchSizes.borderWidth,
                            ),
                          ),
                          child: const Icon(
                            Icons.location_off_outlined,
                            size: 32,
                            color: StitchColors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(height: StitchSpacing.xl),
                        Text(
                          'Turn on location',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: StitchSpacing.sm),
                        Text(
                          'VLink needs your GPS location to show nearby mechanics, petrol bunks, and EV chargers around you.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: StitchSpacing.xl),
                        StitchButton(
                          label: 'Turn on location',
                          icon: Icons.my_location,
                          minHeight: StitchSizes.primaryButtonHeight,
                          onPressed: onEnableLocation,
                        ),
                        const SizedBox(height: StitchSpacing.md),
                        StitchButton(
                          label: 'Request help',
                          icon: Icons.sos,
                          variant: StitchButtonVariant.danger,
                          minHeight: StitchSizes.minButtonHeight,
                          onPressed: onRequestHelp,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: StitchSpacing.sm),
            bottomNav,
          ],
        ),
      ),
    );
  }
}

class _OfflineEmptyState extends StatelessWidget {
  const _OfflineEmptyState({
    required this.onRetry,
    required this.bottomNav,
  });

  final VoidCallback onRetry;
  final Widget bottomNav;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: StitchSpacing.pageMargin,
          vertical: StitchSpacing.lg,
        ),
        child: Column(
          children: [
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: StitchCard(
                    padding: const EdgeInsets.all(StitchSpacing.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: StitchColors.surface,
                            borderRadius: BorderRadius.circular(StitchRadii.md),
                            border: Border.all(
                              color: StitchColors.outlineVariant,
                              width: StitchSizes.borderWidth,
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Image.asset(
                            'assets/images/no_internet.jpg',
                            fit: BoxFit.contain,
                          ),
                        ),
                        const SizedBox(height: StitchSpacing.xl),
                        Text(
                          'No internet connection',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineLarge,
                        ),
                        const SizedBox(height: StitchSpacing.sm),
                        Text(
                          'Check your mobile data or Wi-Fi to load nearby mechanics and live tracking.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        const SizedBox(height: StitchSpacing.xl),
                        StitchButton(
                          label: 'Try again',
                          icon: Icons.refresh,
                          minHeight: StitchSizes.primaryButtonHeight,
                          onPressed: onRetry,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: StitchSpacing.sm),
            bottomNav,
          ],
        ),
      ),
    );
  }
}

class _FallbackMapGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final roadPaint = Paint()
      ..color = StitchColors.card
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke;
    final hStep = size.height / 5;
    final wStep = size.width / 3;
    for (var i = 1; i < 5; i++) {
      canvas.drawLine(
        Offset(0, hStep * i),
        Offset(size.width, hStep * i - 20),
        roadPaint,
      );
    }
    for (var i = 1; i < 3; i++) {
      canvas.drawLine(
        Offset(wStep * i, 0),
        Offset(wStep * i - 12, size.height),
        roadPaint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _ServiceLineArtPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = StitchColors.onSurfaceMuted.withValues(alpha: 0.20)
      ..strokeWidth = 1.2
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final sx = size.width / 360;
    final sy = size.height / 156;

    // 1. Temple Gopuram
    final gopuram = Path()
      ..moveTo(138 * sx, 36 * sy)
      ..lineTo(138 * sx, 20 * sy)
      ..lineTo(144 * sx, 20 * sy)
      ..lineTo(144 * sx, 12 * sy)
      ..lineTo(154 * sx, 12 * sy)
      ..lineTo(154 * sx, 20 * sy)
      ..lineTo(160 * sx, 20 * sy)
      ..lineTo(160 * sx, 36 * sy)
      ..moveTo(145 * sx, 36 * sy)
      ..lineTo(145 * sx, 27 * sy)
      ..lineTo(153 * sx, 27 * sy)
      ..lineTo(153 * sx, 36 * sy);
    canvas.drawPath(gopuram, paint);

    // 2. India Gate
    final indiaGate = Path()
      ..moveTo(182 * sx, 36 * sy)
      ..lineTo(182 * sx, 18 * sy)
      ..cubicTo(182 * sx, 11 * sy, 196 * sx, 11 * sy, 196 * sx, 18 * sy)
      ..lineTo(196 * sx, 36 * sy)
      ..moveTo(176 * sx, 36 * sy)
      ..lineTo(202 * sx, 36 * sy)
      ..moveTo(186 * sx, 36 * sy)
      ..lineTo(186 * sx, 24 * sy)
      ..cubicTo(186 * sx, 20 * sy, 192 * sx, 20 * sy, 192 * sx, 24 * sy)
      ..lineTo(192 * sx, 36 * sy);
    canvas.drawPath(indiaGate, paint);

    // 3. Arch Monument
    final arch = Path()
      ..moveTo(254 * sx, 38 * sy)
      ..lineTo(254 * sx, 14 * sy)
      ..lineTo(284 * sx, 14 * sy)
      ..lineTo(284 * sx, 38 * sy)
      ..moveTo(263 * sx, 38 * sy)
      ..lineTo(263 * sx, 24 * sy)
      ..cubicTo(263 * sx, 19 * sy, 275 * sx, 19 * sy, 275 * sx, 24 * sy)
      ..lineTo(275 * sx, 38 * sy);
    canvas.drawPath(arch, paint);

    // 4. Flyover
    final flyover = Path()
      ..moveTo(300 * sx, 22 * sy)
      ..cubicTo(322 * sx, 14 * sy, 342 * sx, 18 * sy, 358 * sx, 14 * sy)
      ..moveTo(312 * sx, 20 * sy)
      ..lineTo(312 * sx, 38 * sy)
      ..moveTo(336 * sx, 17 * sy)
      ..lineTo(336 * sx, 38 * sy);
    canvas.drawPath(flyover, paint);

    // 5. Winding Road (dashed)
    final road = Path()
      ..moveTo(170 * sx, 46 * sy)
      ..cubicTo(205 * sx, 56 * sy, 140 * sx, 72 * sy, 185 * sx, 88 * sy)
      ..cubicTo(215 * sx, 98 * sy, 165 * sx, 112 * sy, 195 * sx, 124 * sy);
    for (final metric in road.computeMetrics()) {
      var dist = 0.0;
      while (dist < metric.length) {
        final next = (dist + 4 * sx).clamp(0.0, metric.length);
        canvas.drawPath(metric.extractPath(dist, next), paint);
        dist += 7 * sx;
      }
    }

    // 6. Tow Truck (left)
    final towLeft = Path()
      ..moveTo(18 * sx, 92 * sy)
      ..lineTo(58 * sx, 92 * sy)
      ..lineTo(58 * sx, 80 * sy)
      ..lineTo(72 * sx, 80 * sy)
      ..lineTo(78 * sx, 88 * sy)
      ..lineTo(78 * sx, 92 * sy)
      ..lineTo(84 * sx, 92 * sy)
      ..moveTo(34 * sx, 80 * sy)
      ..lineTo(52 * sx, 60 * sy)
      ..lineTo(62 * sx, 72 * sy);
    canvas.drawPath(towLeft, paint);
    canvas.drawCircle(Offset(33 * sx, 92 * sy), 5 * sx, paint);
    canvas.drawCircle(Offset(71 * sx, 92 * sy), 5 * sx, paint);

    // 7. Auto Rickshaw (center-left)
    final auto = Path()
      ..moveTo(126 * sx, 78 * sy)
      ..lineTo(146 * sx, 78 * sy)
      ..lineTo(146 * sx, 64 * sy)
      ..lineTo(132 * sx, 64 * sy)
      ..close();
    canvas.drawPath(auto, paint);
    canvas.drawCircle(Offset(134 * sx, 78 * sy), 4 * sx, paint);
    canvas.drawCircle(Offset(144 * sx, 78 * sy), 4 * sx, paint);

    // 8. Bike (center-right)
    canvas.drawCircle(Offset(210 * sx, 82 * sy), 6 * sx, paint);
    canvas.drawCircle(Offset(232 * sx, 82 * sy), 6 * sx, paint);
    final bikeFrame = Path()
      ..moveTo(210 * sx, 82 * sy)
      ..lineTo(220 * sx, 72 * sy)
      ..lineTo(230 * sx, 72 * sy)
      ..lineTo(232 * sx, 82 * sy);
    canvas.drawPath(bikeFrame, paint);

    // 9. Tow Truck (right)
    final towRight = Path()
      ..moveTo(262 * sx, 90 * sy)
      ..lineTo(304 * sx, 90 * sy)
      ..lineTo(304 * sx, 76 * sy)
      ..lineTo(320 * sx, 76 * sy)
      ..lineTo(326 * sx, 85 * sy)
      ..lineTo(326 * sx, 90 * sy)
      ..lineTo(332 * sx, 90 * sy)
      ..moveTo(276 * sx, 76 * sy)
      ..lineTo(296 * sx, 58 * sy)
      ..lineTo(306 * sx, 70 * sy);
    canvas.drawPath(towRight, paint);
    canvas.drawCircle(Offset(277 * sx, 90 * sy), 5 * sx, paint);
    canvas.drawCircle(Offset(317 * sx, 90 * sy), 5 * sx, paint);

    // 10. Car (bottom left)
    final carLeft = Path()
      ..moveTo(26 * sx, 142 * sy)
      ..lineTo(78 * sx, 142 * sy)
      ..lineTo(72 * sx, 130 * sy)
      ..lineTo(42 * sx, 130 * sy)
      ..lineTo(34 * sx, 136 * sy)
      ..lineTo(26 * sx, 136 * sy)
      ..close();
    canvas.drawPath(carLeft, paint);
    canvas.drawCircle(Offset(42 * sx, 142 * sy), 4 * sx, paint);
    canvas.drawCircle(Offset(66 * sx, 142 * sy), 4 * sx, paint);

    // 11. Car (bottom right)
    final carRight = Path()
      ..moveTo(270 * sx, 144 * sy)
      ..lineTo(324 * sx, 144 * sy)
      ..lineTo(318 * sx, 131 * sy)
      ..lineTo(286 * sx, 131 * sy)
      ..lineTo(278 * sx, 137 * sy)
      ..lineTo(270 * sx, 137 * sy)
      ..close();
    canvas.drawPath(carRight, paint);
    canvas.drawCircle(Offset(286 * sx, 144 * sy), 4 * sx, paint);
    canvas.drawCircle(Offset(312 * sx, 144 * sy), 4 * sx, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
