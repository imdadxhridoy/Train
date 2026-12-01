import '../../domain/entities/geo.dart';
import '../../domain/usecases/crowd_aggregator.dart';

/// Layout of the live feed in Firebase Realtime Database:
///
/// ```
/// live/
///   t_715/                 <- train node: "t_" + train number
///     <anonymous uid>/     <- one node per sharing passenger
///       lat: 23.71, lng: 90.41,      WGS84 degrees
///       spd: 62.5,                   km/h (optional)
///       hdg: 140,                    degrees, 0 = north (optional)
///       acc: 12,                     GPS accuracy in metres (optional)
///       ts: 1764560000000            server time, ms since epoch
/// ```
///
/// Train numbers are prefixed with `t_` because Realtime Database turns
/// purely numeric keys into a sparse array.
class LiveFeedSchema {
  static const root = 'live';
  static const trainPrefix = 't_';

  static final _validNumber = RegExp(r'^[0-9A-Za-z]{1,8}$');

  static bool isValidTrainNumber(String n) => _validNumber.hasMatch(n);

  static String trainKey(String trainNumber) => '$trainPrefix$trainNumber';

  static String? trainNumberOf(String key) =>
      key.startsWith(trainPrefix) ? key.substring(trainPrefix.length) : null;
}

/// Parses the `live/` tree into reports. Malformed nodes are skipped, never
/// thrown, because any passenger can write (within the security rules).
///
/// [serverOffset] is Firebase's `.info/serverTimeOffset` (server − device), so
/// server timestamps are converted to device time.
List<CrowdReport> parseLiveTree(Object? value, {Duration serverOffset = Duration.zero}) {
  final out = <CrowdReport>[];
  for (final (trainKey, trainNode) in _entries(value)) {
    final number = LiveFeedSchema.trainNumberOf(trainKey);
    if (number == null || !LiveFeedSchema.isValidTrainNumber(number)) continue;
    for (final (uid, node) in _entries(trainNode)) {
      if (node is! Map) continue;
      final lat = _num(node['lat']);
      final lng = _num(node['lng']);
      final ts = _num(node['ts']);
      if (lat == null || lng == null || ts == null) continue;
      final p = GeoPoint(lat, lng);
      if (!GeoBounds.bangladesh.contains(p)) continue;
      out.add(CrowdReport(
        trainId: number,
        reporterId: uid,
        position: p,
        timestamp: DateTime.fromMillisecondsSinceEpoch(ts.round(), isUtc: true).subtract(serverOffset),
        speedKmh: _num(node['spd']),
        headingDegrees: _num(node['hdg']),
        accuracyMeters: _num(node['acc']),
      ));
    }
  }
  return out;
}

Iterable<(String, Object?)> _entries(Object? v) sync* {
  if (v is Map) {
    for (final e in v.entries) {
      yield (e.key.toString(), e.value);
    }
  } else if (v is List) {
    for (var i = 0; i < v.length; i++) {
      if (v[i] != null) yield ('$i', v[i]);
    }
  }
}

double? _num(Object? v) {
  if (v is num && v.isFinite) return v.toDouble();
  return null;
}
