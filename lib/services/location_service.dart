import 'package:geolocator/geolocator.dart';

import '../domain/entities/geo.dart';
import '../domain/repositories/location_share_repository.dart';

sealed class LocationOutcome {
  const LocationOutcome();
}

class LocationGranted extends LocationOutcome {
  const LocationGranted(this.point);
  final GeoPoint point;
}

class LocationDenied extends LocationOutcome {
  const LocationDenied();
}

class LocationDeniedForever extends LocationOutcome {
  const LocationDeniedForever();
}

class LocationServiceOff extends LocationOutcome {
  const LocationServiceOff();
}

class LocationFailed extends LocationOutcome {
  const LocationFailed();
}

/// User-initiated location. [getCurrentLocation] is one-shot; [watchFixes] is
/// used only while the user is actively sharing a train's position, in the
/// foreground. Nothing runs in the background and nothing is stored locally.
abstract interface class LocationService {
  Future<LocationOutcome> getCurrentLocation();

  /// Continuous foreground fixes. Call [getCurrentLocation] first so the
  /// permission flow has run.
  Stream<LocationFix> watchFixes();

  Future<void> openAppSettings();
}

class GeolocatorLocationService implements LocationService {
  const GeolocatorLocationService();

  @override
  Future<LocationOutcome> getCurrentLocation() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const LocationServiceOff();
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied) return const LocationDenied();
      if (perm == LocationPermission.deniedForever) {
        return const LocationDeniedForever();
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.medium,
          timeLimit: Duration(seconds: 20),
        ),
      );
      return LocationGranted(GeoPoint(pos.latitude, pos.longitude));
    } catch (_) {
      return const LocationFailed();
    }
  }

  @override
  Stream<LocationFix> watchFixes() => Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).map((p) => LocationFix(
            position: GeoPoint(p.latitude, p.longitude),
            timestamp: p.timestamp,
            speedKmh: p.speed >= 0 ? p.speed * 3.6 : null,
            headingDegrees: p.heading >= 0 ? p.heading : null,
            accuracyMeters: p.accuracy >= 0 ? p.accuracy : null,
          ));

  @override
  Future<void> openAppSettings() async {
    await Geolocator.openAppSettings();
  }
}
