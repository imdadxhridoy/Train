import '../entities/geo.dart';
import '../entities/rail_route.dart';
import '../entities/timetable.dart';
import '../entities/train.dart';
import 'route_finder.dart';

/// Where a train *should* be right now if it runs exactly on time.
///
/// Uses only what the timetable seed knows: origin/destination times and the
/// weekly off-day. The position is interpolated along the shortest track path
/// at constant speed (no intermediate stops are known), so it is a rough guide
/// and must always be labelled as an estimate, never as live.
class ScheduleEstimator {
  ScheduleEstimator(this.entries, RouteFinder finder) {
    for (final e in entries) {
      if (!e.canShowOnMap) continue;
      final route = finder.find(e.originKey!, e.destinationKey!);
      if (route == null || route.polyline.length < 2) continue;
      _routes[e.trainNumber] = (route, cumulativeLengths(route.polyline));
    }
  }

  final List<TimetableEntry> entries;
  final _routes = <String, (RailRoute, List<double>)>{};

  /// Bangladesh Standard Time, no daylight saving.
  static const bst = Duration(hours: 6);

  /// Trains running at [now], ordered by train number.
  List<TrainPosition> estimate(DateTime now) {
    final out = <TrainPosition>[];
    final utcNow = now.toUtc();
    final bdNow = utcNow.add(bst);
    for (final e in entries) {
      final r = _routes[e.trainNumber];
      if (r == null) continue;
      final (route, cumulative) = r;
      final depMin = _minutes(e.departureTime);
      final arrMin = _minutes(e.arrivalTime);
      if (depMin == null || arrMin == null) continue;
      var duration = arrMin - depMin;
      if (duration <= 0) duration += 24 * 60;
      final offDays = parseOffDays(e.weeklyOffDay);

      // A trip running now left either today or (overnight trains) yesterday.
      for (final dayOffset in const [0, -1]) {
        final day = DateTime.utc(bdNow.year, bdNow.month, bdNow.day + dayOffset);
        if (offDays.contains(day.weekday)) continue;
        final dep = DateTime.utc(day.year, day.month, day.day, depMin ~/ 60, depMin % 60)
            .subtract(bst);
        final arr = dep.add(Duration(minutes: duration));
        if (utcNow.isBefore(dep) || !utcNow.isBefore(arr)) continue;

        final fraction = utcNow.difference(dep).inSeconds / (duration * 60);
        final s = route.totalMeters * fraction;
        final pos = pointAlong(route.polyline, s, cumulative: cumulative);
        final ahead = pointAlong(route.polyline, s + 200, cumulative: cumulative);
        out.add(TrainPosition(
          id: e.trainNumber,
          label: e.trainNumber,
          position: pos,
          headingDegrees: pos == ahead ? 0 : bearingDegrees(pos, ahead),
          speedKmh: route.totalMeters / 1000 / (duration / 60),
          timestamp: arr.toLocal(), // used as "due" time by the UI
          originKey: e.originKey,
          destinationKey: e.destinationKey,
          progress: fraction.clamp(0.0, 1.0),
        ));
        break;
      }
    }
    out.sort((a, b) => a.id.compareTo(b.id));
    return out;
  }

  static int? _minutes(String hhmm) {
    final p = hhmm.split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    if (h == null || m == null || h > 23 || m > 59) return null;
    return h * 60 + m;
  }

  static const _days = {
    'mon': DateTime.monday,
    'tue': DateTime.tuesday,
    'wed': DateTime.wednesday,
    'thu': DateTime.thursday,
    'fri': DateTime.friday,
    'sat': DateTime.saturday,
    'sun': DateTime.sunday,
  };

  /// `Saturday`, `Sat/Sun/Tue/Thu`, `No` or null → set of [DateTime.weekday]s.
  static Set<int> parseOffDays(String? value) {
    if (value == null) return const {};
    final out = <int>{};
    for (final part in value.split('/')) {
      final t = part.trim().toLowerCase();
      if (t.length < 3) continue;
      final d = _days[t.substring(0, 3)];
      if (d != null) out.add(d);
    }
    return out;
  }
}
