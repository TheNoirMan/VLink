import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide ImageSource, Size;
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/auth/session_controller.dart';
import 'package:vlink_mobile/core/location/location_service.dart';
import 'package:vlink_mobile/core/maps/mapbox_rest_service.dart';
import 'package:vlink_mobile/core/media/image_upload_service.dart';
import 'package:vlink_mobile/core/supabase/supabase_provider.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';
import 'package:vlink_mobile/features/customer_request/data/request_repository.dart';
import 'package:vlink_mobile/features/vehicles/data/vehicle_repository.dart';
import 'package:vlink_mobile/features/vehicles/presentation/vehicles_screen.dart';

/// Request Help screen rebuilt from `stitch-screens/customer/request-help/RequestHelp.html`.
class RequestFlowScreen extends ConsumerStatefulWidget {
  const RequestFlowScreen({super.key, this.initialPoint});

  final GeoPoint? initialPoint;

  @override
  ConsumerState<RequestFlowScreen> createState() => _RequestFlowScreenState();
}

class _RequestFlowScreenState extends ConsumerState<RequestFlowScreen> {
  VehicleType _selectedType = VehicleType.bike;
  Vehicle? _selectedVehicle;
  ServiceItem? _selectedService;
  late GeoPoint _pin;
  bool _hasGpsLocation = false;
  String _address = '';
  String? _headerArea;
  bool _loadingAddress = false;
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _noteCtrl = TextEditingController();
  Timer? _searchDebounce;
  List<GeocodeSuggestion> _suggestions = const [];
  CompressedPhoto? _photo;
  bool _submitting = false;
  String? _submitError;
  MapboxMap? _mapboxMap;
  final ViewportController _viewportController = ViewportController();

  @override
  void initState() {
    super.initState();
    _pin = widget.initialPoint ?? LocationService.defaultFallbackChennai;
    Future.microtask(_initLocation);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchCtrl.dispose();
    _noteCtrl.dispose();
    _viewportController.dispose();
    super.dispose();
  }

  Future<void> _initLocation() async {
    final loc = await ref.read(locationServiceProvider).getCurrentOrFallback();
    if (!mounted) return;
    setState(() {
      _hasGpsLocation = loc.hasPermission;
      if (widget.initialPoint == null && loc.hasPermission) {
        _pin = loc.point;
      }
    });
    if (loc.hasPermission) {
      _moveCameraTo(_pin);
      await _reverseGeocode(_pin);
    }
  }

  void _moveCameraTo(GeoPoint point) {
    _viewportController.moveTo(
      CameraViewportState(
        center: Point(coordinates: Position(point.lng, point.lat)),
        zoom: 15.5,
      ),
    );
  }

  Future<void> _reverseGeocode(GeoPoint point) async {
    setState(() => _loadingAddress = true);
    final mapbox = ref.read(mapboxRestServiceProvider);
    final results = await Future.wait([
      mapbox.reverseGeocode(point),
      mapbox.reverseGeocodeAreaTown(point),
    ]);
    if (!mounted) return;
    setState(() {
      _address = results[0];
      _headerArea = results[1] == 'Current location' ? null : results[1];
      _searchCtrl.text = results[0];
      _loadingAddress = false;
    });
  }

  void _onSearchChanged(String value) {
    _address = value.trim();
    _searchDebounce?.cancel();
    if (value.trim().length < 3) {
      setState(() => _suggestions = const []);
      return;
    }
    _searchDebounce = Timer(const Duration(milliseconds: 400), () async {
      final hits = await ref
          .read(mapboxRestServiceProvider)
          .searchAddress(value, proximity: _pin);
      if (mounted) setState(() => _suggestions = hits);
    });
  }

  Future<void> _showPhotoSourceSheet() async {
    final l10n = VLinkLocalizations.of(context);
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: StitchColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(StitchRadii.md),
        ),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: Text(l10n.addIssuePhoto),
              onTap: () => Navigator.of(ctx).pop(ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l10n.photoAttached),
              onTap: () => Navigator.of(ctx).pop(ImageSource.gallery),
            ),
          ],
        ),
      ),
    );
    if (source != null) await _pickPhoto(source);
  }

  Future<void> _pickPhoto(ImageSource source) async {
    final l10n = VLinkLocalizations.of(context);
    final res = await ref
        .read(imageUploadServiceProvider)
        .pickAndCompress(source: source);
    if (!mounted) return;
    res.when(
      ok: (photo) {
        if (photo != null) setState(() => _photo = photo);
      },
      err: (e) {
        final msg = e.code == 'photo_too_large'
            ? l10n.photoTooLargeError
            : localizeAppError(e, l10n);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      },
    );
  }

  void _syncSelectedVehicle(List<Vehicle> vehicles) {
    final matching = vehicles.where((v) => v.type == _selectedType).toList();
    if (_selectedVehicle != null &&
        matching.any((v) => v.id == _selectedVehicle!.id)) {
      return;
    }
    _selectedVehicle = matching.isNotEmpty ? matching.first : null;
  }

  Future<void> _openAddVehicle() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => VehiclesScreen(
          onVehicleSelected: (v) {
            Navigator.of(context).pop();
            setState(() {
              _selectedType = v.type;
              _selectedVehicle = v;
            });
          },
        ),
      ),
    );
    ref.invalidate(myVehiclesProvider);
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_selectedVehicle == null) {
      setState(() {
        _submitError =
            'Please add or select a ${_selectedType.wireValue} in your vehicles first.';
      });
      return;
    }
    if (_selectedService == null) {
      setState(() => _submitError = 'Please choose the problem type.');
      return;
    }
    final addressText =
        _address.isNotEmpty ? _address : _searchCtrl.text.trim();
    if (addressText.isEmpty) {
      setState(() {
        _submitError =
            'Please enter an address or pin your pickup location on the map.';
      });
      return;
    }

    final client = ref.read(supabaseClientProvider);
    final repo = ref.read(requestRepositoryProvider);
    final userId = client?.auth.currentUser?.id;
    if (client == null || repo == null || userId == null) return;

    setState(() {
      _submitting = true;
      _submitError = null;
    });

    String? photoPath;
    if (_photo != null) {
      final up = await ref
          .read(imageUploadServiceProvider)
          .uploadBytes(
            client: client,
            bucket: 'issue-photos',
            userId: userId,
            bytes: _photo!.bytes,
          );
      final failed = up.when(
        ok: (path) {
          photoPath = path;
          return null;
        },
        err: (e) => e,
      );
      if (failed != null) {
        if (!mounted) return;
        setState(() {
          _submitting = false;
          _submitError = localizeAppError(
            failed,
            VLinkLocalizations.of(context),
          );
        });
        return;
      }
    }

    final result = await repo.requestJob(
      vehicleId: _selectedVehicle!.id,
      serviceId: _selectedService!.id,
      lat: _pin.lat,
      lng: _pin.lng,
      address: addressText,
      note: _noteCtrl.text,
      photoPath: photoPath,
    );

    if (!mounted) return;
    await result.when(
      ok: (jobId) async {
        await ref.read(sessionControllerProvider.notifier).refresh();
        if (!mounted) return;
        context.go('/customer/searching/$jobId');
      },
      err: (err) async {
        setState(() {
          _submitting = false;
          _submitError = localizeAppError(err, VLinkLocalizations.of(context));
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = VLinkLocalizations.of(context);
    final vehiclesAsync = ref.watch(myVehiclesProvider);
    final servicesAsync = ref.watch(catalogServicesProvider);
    final bandsAsync = ref.watch(priceBandsProvider);
    final settings =
        ref.watch(appSettingsProvider).value ?? const AppSettings();
    final session = ref.watch(sessionControllerProvider);
    final bands = bandsAsync.value ?? const <ServicePriceBand>[];

    vehiclesAsync.whenData((vehicles) {
      if (_selectedVehicle == null && vehicles.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _syncSelectedVehicle(vehicles));
        });
      }
    });

    servicesAsync.whenData((services) {
      if (_selectedService == null && services.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          setState(() => _selectedService = services.first);
        });
      }
    });

    return StitchScaffold(
      header: StitchStickyHeader(
        title: 'Request help',
        subtitle: _headerArea ?? 'Roadside assistance',
        onBack: () => context.pop(),
      ),
      bottomBar: Container(
        decoration: const BoxDecoration(
          color: StitchColors.surface,
          border: Border(
            top: BorderSide(
              color: StitchColors.outlineVariant,
              width: StitchSizes.borderWidth,
            ),
          ),
        ),
        padding: const EdgeInsets.symmetric(
          horizontal: StitchSpacing.pageMargin,
          vertical: StitchSpacing.md,
        ),
        child: StitchButton(
          label: _submitting ? 'Sending...' : l10n.sendRequest,
          icon: Icons.send,
          minHeight: StitchSizes.primaryButtonHeight,
          onPressed: _submitting ? null : _submit,
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(
          horizontal: StitchSpacing.pageMargin,
          vertical: StitchSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (session.openFees.isNotEmpty) ...[
              StitchCard(
                backgroundColor: StitchColors.warningContainer,
                borderColor: StitchColors.warning,
                padding: const EdgeInsets.all(StitchSpacing.md),
                child: Row(
                  children: [
                    const Icon(
                      Icons.warning_amber_rounded,
                      color: StitchColors.onWarningContainer,
                    ),
                    const SizedBox(width: StitchSpacing.sm),
                    Expanded(
                      child: Text(
                        l10n.customerOpenFeeWarning(
                          VLinkFormatters.inr(session.openFees.first.amount),
                        ),
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          color: StitchColors.onWarningContainer,
                        ),
                      ),
                    ),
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
              const SizedBox(height: StitchSpacing.lg),
            ],
            _buildVehicleSection(l10n, vehiclesAsync),
            const SizedBox(height: StitchSpacing.xl),
            _buildProblemSection(l10n, servicesAsync, bands, settings),
            const SizedBox(height: StitchSpacing.xl),
            _buildDetailsSection(l10n),
            const SizedBox(height: StitchSpacing.xl),
            _buildPickupPinSection(l10n),
            if (_submitError != null) ...[
              const SizedBox(height: StitchSpacing.lg),
              StitchCard(
                backgroundColor: StitchColors.dangerContainer,
                borderColor: StitchColors.danger,
                padding: const EdgeInsets.all(StitchSpacing.md),
                child: Row(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: StitchColors.onDangerContainer,
                    ),
                    const SizedBox(width: StitchSpacing.sm),
                    Expanded(
                      child: Text(
                        _submitError!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: StitchColors.onDangerContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: StitchSpacing.lg),
          ],
        ),
      ),
    );
  }

  Widget _buildVehicleSection(
    VLinkLocalizations l10n,
    AsyncValue<List<Vehicle>> vehiclesAsync,
  ) {
    final vehicles = vehiclesAsync.value ?? const <Vehicle>[];
    final matching = vehicles.where((v) => v.type == _selectedType).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '1. Choose your vehicle',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: StitchSpacing.sm),
        Row(
          children: [
            Expanded(
              child: _VehicleTypeCard(
                icon: Icons.two_wheeler,
                title: 'Bike',
                subtitle: 'Scooter / Moto',
                selected: _selectedType == VehicleType.bike,
                onTap: () => setState(() {
                  _selectedType = VehicleType.bike;
                  _syncSelectedVehicle(vehicles);
                }),
              ),
            ),
            const SizedBox(width: StitchSpacing.md),
            Expanded(
              child: _VehicleTypeCard(
                icon: Icons.directions_car,
                title: 'Car',
                subtitle: 'Hatch / Sedan / SUV',
                selected: _selectedType == VehicleType.car,
                onTap: () => setState(() {
                  _selectedType = VehicleType.car;
                  _syncSelectedVehicle(vehicles);
                }),
              ),
            ),
          ],
        ),
        if (vehiclesAsync.isLoading) ...[
          const SizedBox(height: StitchSpacing.sm),
          const LinearProgressIndicator(),
        ] else if (matching.isEmpty) ...[
          const SizedBox(height: StitchSpacing.sm),
          StitchCard(
            backgroundColor: StitchColors.warningContainer,
            borderColor: StitchColors.warning,
            padding: const EdgeInsets.all(StitchSpacing.md),
            child: Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  color: StitchColors.onWarningContainer,
                ),
                const SizedBox(width: StitchSpacing.sm),
                Expanded(
                  child: Text(
                    'Add a ${_selectedType.wireValue} to your profile to send this request.',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: StitchColors.onWarningContainer,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _openAddVehicle,
                  child: Text(l10n.addVehicle),
                ),
              ],
            ),
          ),
        ] else ...[
          const SizedBox(height: StitchSpacing.sm),
          Wrap(
            spacing: StitchSpacing.sm,
            runSpacing: StitchSpacing.sm,
            children: [
              for (final v in matching)
                ChoiceChip(
                  label: Text(v.displayLabel),
                  selected: _selectedVehicle?.id == v.id,
                  selectedColor: StitchColors.primaryContainer,
                  side: BorderSide(
                    color: _selectedVehicle?.id == v.id
                        ? StitchColors.onPrimary
                        : StitchColors.outline,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(StitchRadii.md),
                  ),
                  onSelected: (_) => setState(() => _selectedVehicle = v),
                ),
              ActionChip(
                avatar: const Icon(Icons.add, size: 16),
                label: Text(l10n.addVehicle),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(StitchRadii.md),
                ),
                onPressed: _openAddVehicle,
              ),
            ],
          ),
        ],
      ],
    );
  }

  Widget _buildProblemSection(
    VLinkLocalizations l10n,
    AsyncValue<List<ServiceItem>> servicesAsync,
    List<ServicePriceBand> bands,
    AppSettings settings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '2. What is the problem?',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: StitchSpacing.sm),
        servicesAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (err, _) => StitchCard(
            backgroundColor: StitchColors.dangerContainer,
            borderColor: StitchColors.danger,
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    localizeAppError(AppError.fromException(err), l10n),
                  ),
                ),
                TextButton(
                  onPressed: () => ref.invalidate(catalogServicesProvider),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
          data: (services) {
            if (services.isEmpty) {
              return const StitchCard(
                child: Text('No services available right now.'),
              );
            }
            final featured = services.first;
            final rest = services.skip(1).toList();
            final featuredBand = _findBand(bands, featured.id);
            final featuredSelected = _selectedService?.id == featured.id;

            return Column(
              children: [
                _FeaturedServiceCard(
                  service: featured,
                  band: featuredBand,
                  selected: featuredSelected,
                  onTap: () => setState(() => _selectedService = featured),
                ),
                if (rest.isNotEmpty) ...[
                  const SizedBox(height: StitchSpacing.sm),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final itemWidth =
                          (constraints.maxWidth - StitchSpacing.sm) / 2;
                      return Wrap(
                        spacing: StitchSpacing.sm,
                        runSpacing: StitchSpacing.sm,
                        children: [
                          for (final svc in rest)
                            SizedBox(
                              width: itemWidth,
                              child: _ServiceGridTile(
                                service: svc,
                                selected: _selectedService?.id == svc.id,
                                onTap: () =>
                                    setState(() => _selectedService = svc),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
                if (_selectedService?.requiresQuote == true) ...[
                  const SizedBox(height: StitchSpacing.sm),
                  StitchCard(
                    backgroundColor: StitchColors.primaryContainer,
                    borderColor: StitchColors.outline,
                    padding: const EdgeInsets.all(StitchSpacing.md),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.info_outline,
                          size: 18,
                          color: StitchColors.onPrimaryContainer,
                        ),
                        const SizedBox(width: StitchSpacing.sm),
                        Expanded(
                          child: Text(
                            settings.waiveFeeOnQuoteReject
                                ? 'The mechanic sets the price after inspection.'
                                : 'The mechanic sets the price after inspection. Rejecting the quote after arrival costs ${VLinkFormatters.inr(settings.cancelFeeBase)}–${VLinkFormatters.inr(settings.cancelFeeCap)} based on distance.',
                            style: Theme.of(context)
                                .textTheme
                                .labelMedium
                                ?.copyWith(
                                  color: StitchColors.onPrimaryContainer,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ],
    );
  }

  ServicePriceBand? _findBand(List<ServicePriceBand> bands, int serviceId) {
    for (final b in bands) {
      if (b.serviceId == serviceId && b.vehicleType == _selectedType) {
        return b;
      }
    }
    return null;
  }

  Widget _buildDetailsSection(VLinkLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '3. Details & photo',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: StitchSpacing.md),
        Text(
          'Note for mechanic (optional)',
          style: Theme.of(context).textTheme.labelMedium,
        ),
        const SizedBox(height: StitchSpacing.xs),
        TextField(
          controller: _noteCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            hintText: l10n.landmarkNoteHint,
            fillColor: StitchColors.card,
          ),
        ),
        const SizedBox(height: StitchSpacing.md),
        if (_photo == null)
          InkWell(
            onTap: _showPhotoSourceSheet,
            borderRadius: BorderRadius.circular(StitchRadii.md),
            child: Container(
              constraints: const BoxConstraints(
                minHeight: StitchSizes.primaryButtonHeight,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: StitchSpacing.lg,
                vertical: StitchSpacing.md,
              ),
              decoration: BoxDecoration(
                color: StitchColors.card,
                borderRadius: BorderRadius.circular(StitchRadii.md),
                border: Border.all(
                  color: StitchColors.outline,
                  width: StitchSizes.borderWidth,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: StitchColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(StitchRadii.md),
                    ),
                    child: const Icon(
                      Icons.add_a_photo_outlined,
                      color: StitchColors.onSurface,
                    ),
                  ),
                  const SizedBox(width: StitchSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Add a photo',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        Text(
                          'Helps the mechanic bring the right tyre or part',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: StitchSpacing.sm),
                  Text(
                    'Upload',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          StitchCard(
            padding: const EdgeInsets.all(StitchSpacing.md),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(StitchRadii.sm),
                  child: Image.memory(
                    _photo!.bytes,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: StitchSpacing.md),
                Expanded(
                  child: Text(
                    _photo!.previewName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
                IconButton(
                  tooltip: l10n.removePhoto,
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(() => _photo = null),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildPickupPinSection(VLinkLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '4. Pickup pin',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton.icon(
              onPressed: _initLocation,
              icon: const Icon(Icons.my_location, size: 16),
              label: const Text('Use GPS'),
            ),
          ],
        ),
        const SizedBox(height: StitchSpacing.sm),
        TextField(
          controller: _searchCtrl,
          onChanged: _onSearchChanged,
          decoration: InputDecoration(
            hintText: l10n.searchAddressHint,
            fillColor: StitchColors.card,
            prefixIcon: const Icon(
              Icons.location_on,
              color: StitchColors.danger,
            ),
            suffixIcon: _loadingAddress
                ? const Padding(
                    padding: EdgeInsets.all(StitchSpacing.md),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
        ),
        if (_suggestions.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: StitchSpacing.xs),
            child: StitchCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < _suggestions.length; i++) ...[
                    ListTile(
                      dense: true,
                      leading: const Icon(
                        Icons.place_outlined,
                        color: StitchColors.onSurfaceMuted,
                      ),
                      title: Text(_suggestions[i].placeName),
                      onTap: () {
                        final s = _suggestions[i];
                        setState(() {
                          _pin = s.point;
                          _address = s.placeName;
                          _suggestions = const [];
                          _searchCtrl.text = s.placeName;
                        });
                        _moveCameraTo(s.point);
                      },
                    ),
                    if (i < _suggestions.length - 1) const Divider(height: 1),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: StitchSpacing.xs),
        Text(
          _hasGpsLocation
              ? 'Pinned via GPS · Search or drag map to adjust'
              : 'Location is off · Search address or drag map to pin',
          style: Theme.of(context).textTheme.labelSmall,
        ),
        const SizedBox(height: StitchSpacing.sm),
        SizedBox(
          height: 170,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(StitchRadii.md),
            child: Stack(
              alignment: Alignment.center,
              children: [
                if (EnvConfig.hasMapboxToken)
                  MapWidget(
                    styleUri: MapboxStyles.MAPBOX_STREETS,
                    viewport: CameraViewportState(
                      center: Point(
                        coordinates: Position(_pin.lng, _pin.lat),
                      ),
                      zoom: 15.5,
                    ),
                    viewportController: _viewportController,
                    onMapCreated: (map) async {
                      _mapboxMap = map;
                      await Future.wait([
                        map.scaleBar.updateSettings(
                          ScaleBarSettings(enabled: false),
                        ),
                        map.compass.updateSettings(
                          CompassSettings(enabled: false),
                        ),
                      ]);
                    },
                    onMapIdleListener: (_) async {
                      final cam = await _mapboxMap?.getCameraState();
                      final coords = cam?.center.coordinates;
                      if (coords == null) return;
                      final moved = GeoPoint(
                        coords.lat.toDouble(),
                        coords.lng.toDouble(),
                      );
                      if ((moved.lat - _pin.lat).abs() > 1e-5 ||
                          (moved.lng - _pin.lng).abs() > 1e-5) {
                        _pin = moved;
                        unawaited(_reverseGeocode(moved));
                      }
                    },
                  )
                else
                  Container(
                    color: StitchColors.surfaceSubtle,
                    alignment: Alignment.center,
                    child: Text(
                      '${_pin.lat.toStringAsFixed(4)}, ${_pin.lng.toStringAsFixed(4)}',
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                const IgnorePointer(
                  child: Icon(
                    Icons.location_on,
                    size: 36,
                    color: StitchColors.danger,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _VehicleTypeCard extends StatelessWidget {
  const _VehicleTypeCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? StitchColors.primary : StitchColors.card;
    final fg = selected ? StitchColors.onPrimary : StitchColors.onCard;
    final subFg = selected
        ? StitchColors.onPrimary
        : StitchColors.onSurfaceMuted;
    final border = selected ? StitchColors.onPrimary : StitchColors.outline;

    return StitchCard(
      backgroundColor: bg,
      borderColor: border,
      padding: const EdgeInsets.all(StitchSpacing.lg),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: StitchSizes.primaryButtonHeight,
        ),
        child: Row(
          children: [
            Icon(icon, size: 24, color: fg),
            const SizedBox(width: StitchSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.titleMedium?.copyWith(color: fg),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(
                      context,
                    ).textTheme.labelSmall?.copyWith(color: subFg),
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

class _FeaturedServiceCard extends StatelessWidget {
  const _FeaturedServiceCard({
    required this.service,
    required this.band,
    required this.selected,
    required this.onTap,
  });

  final ServiceItem service;
  final ServicePriceBand? band;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? StitchColors.primaryContainer : StitchColors.card;
    final border = selected ? StitchColors.onPrimary : StitchColors.outline;
    final priceLabel = service.requiresQuote || band == null
        ? 'Quote'
        : band!.minPrice == band!.maxPrice
        ? VLinkFormatters.inr(band!.minPrice)
        : '${VLinkFormatters.inr(band!.minPrice)}–${VLinkFormatters.inr(band!.maxPrice)}';

    return StitchCard(
      backgroundColor: bg,
      borderColor: border,
      padding: const EdgeInsets.symmetric(
        horizontal: StitchSpacing.lg,
        vertical: StitchSpacing.md,
      ),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: StitchSizes.primaryButtonHeight,
        ),
        child: Row(
          children: [
            const Icon(Icons.build_circle_outlined, color: StitchColors.onSurface),
            const SizedBox(width: StitchSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    service.name,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (service.description?.isNotEmpty == true)
                    Text(
                      service.description!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                ],
              ),
            ),
            const SizedBox(width: StitchSpacing.sm),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: StitchSpacing.sm,
                vertical: StitchSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: StitchColors.successContainer,
                borderRadius: BorderRadius.circular(StitchRadii.sm),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    priceLabel,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: StitchColors.onSuccessContainer,
                    ),
                  ),
                  Text(
                    service.requiresQuote ? 'After inspection' : 'Estimate',
                    style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: StitchColors.onSuccessContainer,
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

class _ServiceGridTile extends StatelessWidget {
  const _ServiceGridTile({
    required this.service,
    required this.selected,
    required this.onTap,
  });

  final ServiceItem service;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = selected ? StitchColors.primaryContainer : StitchColors.card;
    final border = selected ? StitchColors.onPrimary : StitchColors.outline;

    return StitchCard(
      backgroundColor: bg,
      borderColor: border,
      padding: const EdgeInsets.symmetric(
        horizontal: StitchSpacing.lg,
        vertical: StitchSpacing.md,
      ),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: StitchSizes.minButtonHeight,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.handyman_outlined,
              size: 18,
              color: StitchColors.onSurface,
            ),
            const SizedBox(width: StitchSpacing.sm),
            Expanded(
              child: Text(
                service.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelLarge,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
