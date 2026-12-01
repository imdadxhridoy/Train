import '../entities/geo.dart';
import '../entities/train.dart';

/// One passenger's report for one train, as read from the live feed.
class CrowdReport {
  const CrowdReport({
    required this.trainId,
    required this.reporterId,
    required this.position,
    required this.timestamp,
    this.speedKmh,
    this.headingDegrees,
    this.accuracyMeters,
  });

  final String trainId;
  final String reporterId;
  final GeoPoint position;

  /// Device-local time of the report (server time already corrected).
  final DateTime timestamp;
  final double? speedKmh;
  final double? headingDegrees;
  final double? accuracyMeters;
}

/// Display info for a train id (number). Null fields fall back to the id.
class TrainLabel {
  const TrainLabel({required this.label, this.originKey, this.destinationKey});
  final String label;
  final String? originKey;
  final String? destinationKey;
}

/// Turns many passengers' reports into one position per train.
///
/// Pure Dart and deterministic so it can be unit tested. Robust to a few bad
/// reports: it keeps the largest group of reports that agree with each other
/// (within [clusterRadiusMeters] of the median) and uses their median.
class CrowdAggregator {
  const CrowdAggregator({
    this.maxAge = const Duration(minutes: 3),
    this.maxAccuracyMeters = 500,
    this.clusterRadiusMeters = 5000,
  });

  /// Reports older than this are ignored (phone closed, signal lost, ...).
  final Duration maxAge;

  /// Reports with a worse GPS accuracy than this are ignored.
  final double maxAccuracyMeters;

  /// Reports further than this from the group's median are treated as outliers.
  final double clusterRadiusMeters;

  List<TrainPosition> aggregate(
    Iterable<CrowdReport> reports,
    DateTime now, {
    TrainLabel Function(String trainId)? labelFor,
  }) {
    final byTrain = <String, List<CrowdReport>>{};
    for (final r in reports) {
      final age = now.difference(r.timestamp);
      if (age > maxAge) continue;
      // Allow small clock skew into the future, reject anything absurd.
      if (age < const Duration(seconds: -30)) continue;
      final acc = r.accuracyMeters;
      if (acc != null && acc > maxAccuracyMeters) continue;
      (byTrain[r.trainId] ??= []).add(r);
    }

    final out = <TrainPosition>[];
    for (final entry in byTrain.entries) {
      final cluster = _consensus(entry.value);
      if (cluster.isEmpty) continue;
      cluster.sort((a, b) => b.timestamp.compareTo(a.timestamp)); // newest first
      final newest = cluster.first;
      final center = _median(cluster.map((r) => r.position));
      final speeds = [
        for (final r in cluster)
          if (r.speedKmh != null) r.speedKmh!
      ];
      final heading = cluster
          .map((r) => r.headingDegrees)
          .firstWhere((h) => h != null, orElse: () => null);
      final info = labelFor?.call(entry.key);
      out.add(TrainPosition(
        id: entry.key,
        label: info?.label ?? entry.key,
        position: center,
        headingDegrees: heading ?? 0,
        speedKmh: speeds.isEmpty ? 0 : _medianOf(speeds),
        timestamp: newest.timestamp,
        originKey: info?.originKey,
        destinationKey: info?.destinationKey,
        reporterCount: cluster.length,
      ));
    }
    out.sort((a, b) => a.id.compareTo(b.id));
    return out;
  }

  List<CrowdReport> _consensus(List<CrowdReport> reports) {
    if (reports.length <= 2) {
      // Two reports that disagree: trust the newest one.
      if (reports.length == 2 &&
          haversineMeters(reports[0].position, reports[1].position) > clusterRadiusMeters) {
        return [
          reports[0].timestamp.isAfter(reports[1].timestamp) ? reports[0] : reports[1]
        ];
      }
      return [...reports];
    }
    final m = _median(reports.map((r) => r.position));
    final close = [
      for (final r in reports)
        if (haversineMeters(m, r.position) <= clusterRadiusMeters) r
    ];
    return close.isEmpty ? [reports.reduce((a, b) => a.timestamp.isAfter(b.timestamp) ? a : b)] : close;
  }

  static GeoPoint _median(Iterable<GeoPoint> points) {
    final list = points.toList();
    return GeoPoint(
      _medianOf([for (final p in list) p.lat]),
      _medianOf([for (final p in list) p.lng]),
    );
  }

  static double _medianOf(List<double> values) {
    final v = [...values]..sort();
    final mid = v.length ~/ 2;
    return v.length.isOdd ? v[mid] : (v[mid - 1] + v[mid]) / 2;
  }
}
