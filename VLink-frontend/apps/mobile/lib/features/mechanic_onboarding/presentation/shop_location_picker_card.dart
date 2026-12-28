import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mapbox_maps_flutter/mapbox_maps_flutter.dart' hide Size;
import 'package:vlink_core/vlink_core.dart';
import 'package:vlink_mobile/core/location/location_service.dart';
import 'package:vlink_mobile/core/maps/mapbox_rest_service.dart';
import 'package:vlink_mobile/core/theme/vlink_stitch_theme.dart';
import 'package:vlink_mobile/core/widgets/stitch_widgets.dart';

/// Map pin picker for capturing or updating a mechanic's fixed shop location.
class ShopLocationPickerCard extends ConsumerStatefulWidget {
  const ShopLocationPickerCard({
    super.key,
    required this.initialPoint,
    required this.addressController,
    required this.onLocationChanged,
    this.onConfirmedChanged,
  });

  final GeoPoint initialPoint;
  final TextEditingController addressController;
  final ValueChanged<GeoPoint> onLocationChanged;
  final ValueChanged<bool>? onConfirmedChanged;

  @override
  ConsumerState<ShopLocationPickerCard> createState() =>
      _ShopLocationPickerCardState();
}

class _ShopLocationPickerCardState
    extends ConsumerState<ShopLocationPickerCard> {
  late GeoPoint _pin;
  bool _locating = false;
  bool _confirmed = false;
  MapboxMap? _map;
  final ViewportController _viewportController = ViewportController();

  @override
  void initState() {
    super.initState();
    _pin = widget.initialPoint;
  }

  @override
  void dispose() {
    _viewportController.dispose();
    super.dispose();
  }

  Future<void> _updatePin(GeoPoint point, {bool moveCamera = false}) async {
    setState(() {
      _pin = point;
      _confirmed = false;
    });
    widget.onConfirmedChanged?.call(false);
    widget.onLocationChanged(point);
    if (moveCamera) {
      _viewportController.moveTo(
        CameraViewportState(
          center: Point(coordinates: Position(point.lng, point.lat)),
          zoom: 15.5,
        ),
      );
    }
    final address = await ref
        .read(mapboxRestServiceProvider)
        .reverseGeocode(point);
    if (!mounted) return;
    widget.addressController.text = address;
  }

  Future<void> _useCurrentGps() async {
    if (_locating) return;
    setState(() => _locating = true);
    final res = await ref.read(locationServiceProvider).getCurrentOrFallback();
    if (!mounted) return;
    setState(() => _locating = false);
    if (!res.hasPermission) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Location permission is off. Pan the map to your shop.'),
        ),
      );
      return;
    }
    await _updatePin(res.point, moveCamera: true);
  }

  void _confirmPin() {
    setState(() => _confirmed = true);
    widget.onLocationChanged(_pin);
    widget.onConfirmedChanged?.call(true);
  }

  Future<void> _onMapCreated(MapboxMap map) async {
    _map = map;
    await Future.wait([
      map.scaleBar.updateSettings(ScaleBarSettings(enabled: false)),
      map.compass.updateSettings(CompassSettings(enabled: false)),
    ]);
  }

  Future<void> _syncCenterFromCamera() async {
    final map = _map;
    if (map == null) return;
    final state = await map.getCameraState();
    final coords = state.center.coordinates;
    final moved = GeoPoint(coords.lat.toDouble(), coords.lng.toDouble());
    if ((moved.lat - _pin.lat).abs() > 0.00005 ||
        (moved.lng - _pin.lng).abs() > 0.00005) {
      await _updatePin(moved);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StitchCard(
      padding: const EdgeInsets.all(StitchSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.location_on,
                color: StitchColors.danger,
                size: 20,
              ),
              const SizedBox(width: StitchSpacing.xs),
              Expanded(
                child: Text(
                  'Shop location pin',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: _locating ? null : _useCurrentGps,
                icon: _locating
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, size: 16),
                label: const Text('Use GPS'),
              ),
            ],
          ),
          const SizedBox(height: StitchSpacing.xs),
          Text(
            'Move the map or tap to place the pin on your workshop.',
            style: Theme.of(context).textTheme.labelSmall,
          ),
          const SizedBox(height: StitchSpacing.sm),
          SizedBox(
            height: 190,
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
                      onMapCreated: _onMapCreated,
                      onMapIdleListener: (_) => unawaited(_syncCenterFromCamera()),
                    )
                  else
                    Container(
                      color: StitchColors.surfaceSubtle,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.map_outlined,
                        size: 40,
                        color: StitchColors.onSurfaceMuted,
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
          const SizedBox(height: StitchSpacing.md),
          Row(
            children: [
              Expanded(
                child: StitchButton(
                  label: _confirmed ? 'Pin confirmed' : 'Confirm shop pin',
                  icon: _confirmed
                      ? Icons.check_circle_outline
                      : Icons.pin_drop_outlined,
                  variant: _confirmed
                      ? StitchButtonVariant.secondary
                      : StitchButtonVariant.primary,
                  onPressed: _confirmPin,
                ),
              ),
            ],
          ),
          const SizedBox(height: StitchSpacing.md),
          StitchTextField(
            label: 'Shop address',
            controller: widget.addressController,
            hintText: 'Enter shop street, area, and landmark',
            prefixIcon: Icons.storefront_outlined,
          ),
        ],
      ),
    );
  }
}
