import 'package:bd_train_tracker/domain/entities/geo.dart';
import 'package:bd_train_tracker/domain/entities/timetable.dart';
import 'package:bd_train_tracker/domain/usecases/route_finder.dart';
import 'package:bd_train_tracker/domain/usecases/schedule_estimator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/dataset_loader.dart';

TimetableEntry _entry({
  String dep = '07:00',
  String arr = '13:00',
  String? off,
  List<TimetableStop> stops = const [],
}) =>
    TimetableEntry(
      trainNumber: '701',
      nameEn: 'Test Express',
      serviceType: 'intercity',
      originName: 'Dhaka',
      destinationName: 'Chattogram',
      departureTime: dep,
      arrivalTime: arr,
      weeklyOffDay: off,
      verificationStatus: 'test',
      effectiveNote: 'test',
      originKey: 'dhaka',
      destinationKey: 'chattogram',
      stops: stops,
    );

/// Bangladesh local wall-clock time (UTC+6) as an absolute instant.
DateTime _bd(int y, int m, int d, int h, int min) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 6));

void main() {
  final finder = RouteFinder(realBundle().network);

  test('off-day parsing', () {
    expect(ScheduleEstimator.parseOffDays('Saturday'), {DateTime.saturday});
    expect(ScheduleEstimator.parseOffDays('Sat/Sun/Tue/Thu'),
        {DateTime.saturday, DateTime.sunday, DateTime.tuesday, DateTime.thursday});
    expect(ScheduleEstimator.parseOffDays('No'), isEmpty);
    expect(ScheduleEstimator.parseOffDays(null), isEmpty);
  });

  test('halfway through the trip the train is about halfway', () {
    final est = ScheduleEstimator([_entry()], finder);
    // 2026-12-01 is a Tuesday.
    final list = est.estimate(_bd(2026, 12, 1, 10, 0));
    expect(list, hasLength(1));
    expect(list.single.progress, closeTo(0.5, 0.01));
  });

  test('not running before departure, after arrival, or on its off-day', () {
    final est = ScheduleEstimator([_entry(off: 'Tuesday')], finder);
    expect(est.estimate(_bd(2026, 12, 1, 10, 0)), isEmpty); // off-day
    final est2 = ScheduleEstimator([_entry()], finder);
    expect(est2.estimate(_bd(2026, 12, 1, 6, 59)), isEmpty);
    expect(est2.estimate(_bd(2026, 12, 1, 13, 1)), isEmpty);
  });

  test('overnight train that left yesterday is still running after midnight', () {
    final est = ScheduleEstimator([_entry(dep: '23:00', arr: '05:00')], finder);
    final list = est.estimate(_bd(2026, 12, 2, 2, 0));
    expect(list, hasLength(1));
    expect(list.single.progress, closeTo(0.5, 0.01));
  });

  group('with intermediate stops', () {
    final stops = [
      const TimetableStop(stationKey: 'dhaka', departure: '07:00'),
      const TimetableStop(stationKey: 'bhairab', arrival: '09:00', departure: '09:20'),
      const TimetableStop(stationKey: 'chattogram', arrival: '13:00'),
    ];
    final bhairab = realBundle().network.station('bhairab')!.position;

    test('waits at a halt between arrival and departure', () {
      final est = ScheduleEstimator([_entry(stops: stops)], finder);
      final p = est.estimate(_bd(2026, 12, 1, 9, 10)).single;
      expect(haversineMeters(p.position, bhairab), lessThan(2000));
      expect(p.speedKmh, 0);
      expect(p.progress, closeTo(130 / 360, 0.01));
    });

    test('moves between halts and reaches the halt on time', () {
      final est = ScheduleEstimator([_entry(stops: stops)], finder);
      final before = est.estimate(_bd(2026, 12, 1, 8, 0)).single;
      expect(haversineMeters(before.position, bhairab), greaterThan(5000));
      expect(before.speedKmh, greaterThan(0));
      final at = est.estimate(_bd(2026, 12, 1, 8, 59)).single;
      expect(haversineMeters(at.position, bhairab), lessThan(5000));
    });

    test('bad stop times fall back to the direct plan', () {
      final bad = [
        stops.first,
        const TimetableStop(stationKey: 'bhairab', arrival: '06:00', departure: '06:10'),
        stops.last,
      ];
      final est = ScheduleEstimator([_entry(stops: bad)], finder);
      final p = est.estimate(_bd(2026, 12, 1, 10, 0)).single;
      expect(p.progress, closeTo(0.5, 0.01));
    });
  });

  group('guessTrains', () {
    test('finds the train at its scheduled spot', () {
      final est = ScheduleEstimator([_entry()], finder);
      final now = _bd(2026, 12, 1, 10, 0);
      final at = est.estimate(now).single.position;
      final g = est.guessTrains(at, now);
      expect(g.single.trainNumber, '701');
      expect(g.single.delay, Duration.zero);
    });

    test('finds a late train and reports roughly how late', () {
      final est = ScheduleEstimator([_entry()], finder);
      final now = _bd(2026, 12, 1, 10, 0);
      // Where it should have been at 09:00 = running one hour late.
      final at = est.estimate(_bd(2026, 12, 1, 9, 0)).single.position;
      final g = est.guessTrains(at, now);
      expect(g.single.trainNumber, '701');
      expect(g.single.delay.inMinutes, inInclusiveRange(45, 75));
    });

    test('no match far from any running train', () {
      final est = ScheduleEstimator([_entry()], finder);
      // Rajshahi is nowhere near the Dhaka–Chattogram line.
      final g = est.guessTrains(const GeoPoint(24.3745, 88.6042), _bd(2026, 12, 1, 10, 0));
      expect(g, isEmpty);
    });
  });
}
