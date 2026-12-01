import 'package:bd_train_tracker/domain/entities/timetable.dart';
import 'package:bd_train_tracker/domain/usecases/route_finder.dart';
import 'package:bd_train_tracker/domain/usecases/schedule_estimator.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/dataset_loader.dart';

TimetableEntry _entry({
  String dep = '07:00',
  String arr = '13:00',
  String? off,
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
}
