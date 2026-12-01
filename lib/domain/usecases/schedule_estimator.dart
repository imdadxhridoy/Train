import '../entities/geo.dart';
import '../entities/timetable.dart';
import '../entities/train.dart';
import 'route_finder.dart';

/// A train the user may be on, from [ScheduleEstimator.guessTrains].
class TrainGuess {
  const TrainGuess(this.trainNumber, this.distanceMeters, this.delay);
  final String trainNumber;
  final double distanceMeters;

  /// How late the train would be running for this match.
  final Duration delay;
}

/// One piece of a scheduled trip, in minutes after departure.
class _Leg {
  _Leg(this.start, this.end, this.polyline, this.cumulative, this.meters);
  final int start, end;
  final List<GeoPoint> polyline;
  final List<double> cumulative;
  final double meters;
  bool get isDwell => meters == 0;
}

class _Plan {
  _Plan(this.legs, this.duration);
  final List<_Leg> legs;
  final int duration;
}

/// Where a train *should* be right now if it runs exactly on time.
///
/// Uses the timetable: departure/arrival, weekly off-day and, when the official
/// PDF lists them, the intermediate halts. Between two halts the position is
/// interpolated along the shortest track path at constant speed; at a halt the
/// train waits until its departure time. Without halts the whole trip is one
/// constant-speed leg. It is a rough guide and must always be labelled as an
/// estimate, never as live.
class ScheduleEstimator {
  ScheduleEstimator(this.entries, RouteFinder finder) {
    for (final e in entries) {
      if (!e.canShowOnMap) continue;
      final plan = _planWithStops(e, finder) ?? _planDirect(e, finder);
      if (plan != null) _plans[e.trainNumber] = plan;
    }
  }

  final List<TimetableEntry> entries;
  final _plans = <String, _Plan>{};

  /// Bangladesh Standard Time, no daylight saving.
  static const bst = Duration(hours: 6);

  static _Plan? _planDirect(TimetableEntry e, RouteFinder finder) {
    final depMin = _minutes(e.departureTime), arrMin = _minutes(e.arrivalTime);
    if (depMin == null || arrMin == null) return null;
    var duration = arrMin - depMin;
    if (duration <= 0) duration += 24 * 60;
    final route = finder.find(e.originKey!, e.destinationKey!);
    if (route == null || route.polyline.length < 2) return null;
    return _Plan([
      _Leg(0, duration, route.polyline, cumulativeLengths(route.polyline), route.totalMeters),
    ], duration);
  }

  /// Turns the halts into alternating move/dwell legs. Returns null (caller
  /// falls back to the direct plan) when times or routes don't line up.
  static _Plan? _planWithStops(TimetableEntry e, RouteFinder finder) {
    final stops = e.stops;
    if (stops.length < 2) return null;
    if (stops.first.stationKey != e.originKey || stops.last.stationKey != e.destinationKey) {
      return null;
    }
    final depMin = _minutes(e.departureTime);
    if (depMin == null) return null;
    // Minutes after departure, unwrapping midnight.
    var last = 0;
    int? rel(String? hhmm) {
      if (hhmm == null) return null;
      final m = _minutes(hhmm);
      if (m == null) return null;
      var r = m - depMin;
      while (r < last - 12 * 60) {
        r += 24 * 60;
      }
      if (r < last) return null; // time goes backwards: bad data
      last = r;
      return r;
    }

    final legs = <_Leg>[];
    var prevDep = 0;
    for (var i = 1; i < stops.length; i++) {
      final a = stops[i - 1], b = stops[i];
      final arr = rel(b.arrival ?? b.departure);
      if (arr == null || arr < prevDep) return null;
      final route = finder.find(a.stationKey, b.stationKey);
      if (route == null || route.polyline.length < 2) return null;
      legs.add(_Leg(prevDep, arr, route.polyline, cumulativeLengths(route.polyline), route.totalMeters));
      if (i == stops.length - 1) {
        return _Plan(legs, arr);
      }
      final dep = rel(b.departure ?? b.arrival);
      if (dep == null) return null;
      if (dep > arr) {
        final p = route.polyline.last;
        legs.add(_Leg(arr, dep, [p, p], const [0, 0], 0));
      }
      prevDep = dep;
    }
    return null;
  }

  /// Which trains could the phone at [me] be on right now?
  ///
  /// Bangladeshi trains often run late, so each train is also tried at
  /// [step] intervals up to [maxDelay] behind schedule. A train matches when
  /// one of those positions is within [radiusMeters] of [me]. Best match
  /// first (closest, then least delay). It is a suggestion for the train
  /// picker; the user still confirms.
  List<TrainGuess> guessTrains(
    GeoPoint me,
    DateTime now, {
    Duration maxDelay = const Duration(hours: 4),
    Duration step = const Duration(minutes: 5),
    double radiusMeters = 8000,
  }) {
    final best = <String, TrainGuess>{};
    for (var d = Duration.zero; d <= maxDelay; d += step) {
      for (final t in estimate(now.subtract(d))) {
        final dist = haversineMeters(me, t.position);
        if (dist > radiusMeters) continue;
        final prev = best[t.id];
        // Prefer the closer fit; on near-ties prefer the smaller delay.
        if (prev == null || dist + 500 < prev.distanceMeters) {
          best[t.id] = TrainGuess(t.id, dist, d);
        }
      }
    }
    final out = best.values.toList()
      ..sort((a, b) {
        final c = a.distanceMeters.compareTo(b.distanceMeters);
        return c != 0 ? c : a.delay.compareTo(b.delay);
      });
    return out;
  }

  /// Trains running at [now], ordered by train number.
  List<TrainPosition> estimate(DateTime now) {
    final out = <TrainPosition>[];
    final utcNow = now.toUtc();
    final bdNow = utcNow.add(bst);
    for (final e in entries) {
      final plan = _plans[e.trainNumber];
      if (plan == null) continue;
      final depMin = _minutes(e.departureTime)!;
      final duration = plan.duration;
      final offDays = parseOffDays(e.weeklyOffDay);

      // A trip running now left either today or (overnight trains) yesterday.
      for (final dayOffset in const [0, -1]) {
        final day = DateTime.utc(bdNow.year, bdNow.month, bdNow.day + dayOffset);
        if (offDays.contains(day.weekday)) continue;
        final dep = DateTime.utc(day.year, day.month, day.day, depMin ~/ 60, depMin % 60)
            .subtract(bst);
        final arr = dep.add(Duration(minutes: duration));
        if (utcNow.isBefore(dep) || !utcNow.isBefore(arr)) continue;

        final t = utcNow.difference(dep).inSeconds / 60;
        final leg = plan.legs.firstWhere((l) => t < l.end, orElse: () => plan.legs.last);
        final span = (leg.end - leg.start).toDouble();
        final f = span <= 0 ? 1.0 : ((t - leg.start) / span).clamp(0.0, 1.0);
        final sMeters = leg.meters * f;
        final pos = pointAlong(leg.polyline, sMeters, cumulative: leg.cumulative);
        final ahead = leg.isDwell
            ? pos
            : pointAlong(leg.polyline, sMeters + 200, cumulative: leg.cumulative);
        out.add(TrainPosition(
          id: e.trainNumber,
          label: e.trainNumber,
          position: pos,
          headingDegrees: pos == ahead ? 0 : bearingDegrees(pos, ahead),
          speedKmh: leg.isDwell ? 0 : leg.meters / 1000 / (span / 60),
          timestamp: arr.toLocal(), // used as "due" time by the UI
          originKey: e.originKey,
          destinationKey: e.destinationKey,
          progress: (t / duration).clamp(0.0, 1.0),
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
