import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:vlink_core/vlink_core.dart';

class LocationResult {
  const LocationResult({required this.point, required this.hasPermission});

  final GeoPoint point;
  final bool hasPermission;
}

final locationServiceProvider = Provider<LocationService>(
  (ref) => const LocationService(),
);

class LocationService {
  const LocationService();

  static const GeoPoint defaultFallbackChennai = GeoPoint(13.0827, 80.2707);

  /// Returns the cached last-known coordinate immediately when permitted,
  /// avoiding a multi-second blank/fallback map on startup.
  Future<LocationResult?> getLastKnownIfPermitted() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return null;
      final permission = await Geolocator.checkPermission();
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return null;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last == null) return null;
      return LocationResult(
        point: GeoPoint(last.latitude, last.longitude),
        hasPermission: true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Requests location permission if needed and resolves the current coordinate,
  /// falling back to last-known position before using Chennai fallback.
  Future<LocationResult> getCurrentOrFallback({
    bool requestPermissionIfNeeded = true,
  }) async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        return const LocationResult(
          point: defaultFallbackChennai,
          hasPermission: false,
        );
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermissionIfNeeded) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        return const LocationResult(
          point: defaultFallbackChennai,
          hasPermission: false,
        );
      }
      try {
        final pos = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 4),
          ),
        );
        return LocationResult(
          point: GeoPoint(pos.latitude, pos.longitude),
          hasPermission: true,
        );
      } catch (_) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null) {
          return LocationResult(
            point: GeoPoint(last.latitude, last.longitude),
            hasPermission: true,
          );
        }
        rethrow;
      }
    } catch (_) {
      return const LocationResult(
        point: defaultFallbackChennai,
        hasPermission: false,
      );
    }
  }
}
