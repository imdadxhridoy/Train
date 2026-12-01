import '../entities/geo.dart';

/// A GPS fix from the user's phone, used when sharing a train's position.
class LocationFix {
  const LocationFix({
    required this.position,
    required this.timestamp,
    this.speedKmh,
    this.headingDegrees,
    this.accuracyMeters,
  });

  final GeoPoint position;
  final DateTime timestamp;
  final double? speedKmh;
  final double? headingDegrees;
  final double? accuracyMeters;
}

/// Publishes the user's position for the train they are on (crowdsourcing).
abstract interface class LocationShareRepository {
  /// Writes one report for [trainNumber]. Implementations must make sure the
  /// report is removed if the app disconnects.
  Future<void> publish(String trainNumber, LocationFix fix);

  /// Deletes the user's report for [trainNumber].
  Future<void> remove(String trainNumber);
}
