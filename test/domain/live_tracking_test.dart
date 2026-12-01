import 'dart:async';

import 'package:bd_train_tracker/data/parsers/live_parser.dart';
import 'package:bd_train_tracker/data/repositories/crowd_train_repository.dart';
import 'package:bd_train_tracker/domain/entities/geo.dart';
import 'package:bd_train_tracker/domain/entities/train.dart';
import 'package:bd_train_tracker/domain/usecases/crowd_aggregator.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 1, 6);

CrowdReport _r(String uid, double lat, double lng,
        {String train = '715', Duration age = Duration.zero, double? acc, double? spd}) =>
    CrowdReport(
      trainId: train,
      reporterId: uid,
      position: GeoPoint(lat, lng),
      timestamp: _now.subtract(age),
      accuracyMeters: acc,
      speedKmh: spd,
    );

class _FakeFeed implements LiveFeedSource {
  final tree = StreamController<Object?>.broadcast();
  final connected = StreamController<bool>.broadcast();
  @override
  Stream<Object?> watchTree() => tree.stream;
  @override
  Stream<bool> watchConnected() => connected.stream;
  @override
  Stream<Duration> watchServerOffset() => const Stream.empty();
}

void main() {
  group('CrowdAggregator', () {
    const agg = CrowdAggregator();

    test('one train from several agreeing reports uses the median', () {
      final out = agg.aggregate([
        _r('a', 23.70, 90.40, spd: 50),
        _r('b', 23.71, 90.41, spd: 60),
        _r('c', 23.72, 90.42, spd: 70),
      ], _now);
      expect(out, hasLength(1));
      expect(out.single.id, '715');
      expect(out.single.position, const GeoPoint(23.71, 90.41));
      expect(out.single.speedKmh, 60);
      expect(out.single.reporterCount, 3);
    });

    test('drops stale and inaccurate reports', () {
      final out = agg.aggregate([
        _r('old', 23.7, 90.4, age: const Duration(minutes: 5)),
        _r('fuzzy', 23.7, 90.4, acc: 2000),
      ], _now);
      expect(out, isEmpty);
    });

    test('an outlier far from the group is ignored', () {
      final out = agg.aggregate([
        _r('a', 23.700, 90.400),
        _r('b', 23.701, 90.401),
        _r('c', 23.702, 90.402),
        _r('liar', 22.35, 91.80), // Chattogram, ~200 km away
      ], _now);
      expect(out.single.reporterCount, 3);
      expect(haversineMeters(out.single.position, const GeoPoint(23.701, 90.401)), lessThan(200));
    });

    test('two disagreeing reports: newest wins', () {
      final out = agg.aggregate([
        _r('a', 23.70, 90.40, age: const Duration(seconds: 50)),
        _r('b', 24.90, 91.87, age: const Duration(seconds: 5)),
      ], _now);
      expect(out.single.position, const GeoPoint(24.90, 91.87));
    });

    test('trains are kept separate and labelled', () {
      final out = agg.aggregate(
        [_r('a', 23.7, 90.4), _r('b', 24.9, 91.8, train: '718')],
        _now,
        labelFor: (n) => TrainLabel(label: '$n · Test'),
      );
      expect(out.map((t) => t.label), ['715 · Test', '718 · Test']);
    });
  });

  group('parseLiveTree', () {
    test('reads valid nodes and skips malformed ones', () {
      final ts = _now.millisecondsSinceEpoch;
      final reports = parseLiveTree({
        't_715': {
          'u1': {'lat': 23.7, 'lng': 90.4, 'spd': 55, 'ts': ts},
          'u2': {'lat': 'x', 'lng': 90.4, 'ts': ts}, // bad type
          'u3': {'lat': 10.0, 'lng': 10.0, 'ts': ts}, // outside Bangladesh
          'u4': 'garbage',
        },
        '715': {'u5': {'lat': 23.7, 'lng': 90.4, 'ts': ts}}, // missing prefix
        't_bad key!': {'u6': {'lat': 23.7, 'lng': 90.4, 'ts': ts}},
      }, serverOffset: const Duration(seconds: 2));
      expect(reports, hasLength(1));
      expect(reports.single.trainId, '715');
      expect(reports.single.speedKmh, 55);
      expect(reports.single.timestamp, _now.subtract(const Duration(seconds: 2)));
    });

    test('null or empty tree gives no reports', () {
      expect(parseLiveTree(null), isEmpty);
      expect(parseLiveTree(<String, Object?>{}), isEmpty);
    });

    test('schema keys', () {
      expect(LiveFeedSchema.trainKey('715'), 't_715');
      expect(LiveFeedSchema.trainNumberOf('t_715'), '715');
      expect(LiveFeedSchema.isValidTrainNumber('715'), isTrue);
      expect(LiveFeedSchema.isValidTrainNumber('7/15'), isFalse);
    });
  });

  group('CrowdTrainRepository', () {
    test('emits live snapshots from the feed', () async {
      final feed = _FakeFeed();
      var now = _now;
      final repo = CrowdTrainRepository(feed, clock: () => now, refresh: const Duration(hours: 1));
      final snaps = <TrainSnapshot>[];
      final sub = repo.watchTrainPositions().listen(snaps.add);
      await Future<void>.delayed(Duration.zero);

      feed.connected.add(true);
      feed.tree.add({
        't_715': {
          'u1': {'lat': 23.7, 'lng': 90.4, 'ts': _now.millisecondsSinceEpoch},
        },
      });
      await Future<void>.delayed(Duration.zero);

      expect(repo.sourceKind, TrainDataSourceKind.live);
      expect(snaps.last.source, TrainDataSourceKind.live);
      expect(snaps.last.trains.single.id, '715');

      // Four minutes later the report has expired.
      now = _now.add(const Duration(minutes: 4));
      expect(repo.snapshot().trains, isEmpty);

      final status = await repo.getServiceStatus();
      expect(status.state, ServiceState.operational);

      await sub.cancel();
      repo.dispose();
    });
  });

  test('live staleness policy is more lenient than demo', () {
    final last = _now.subtract(const Duration(seconds: 30));
    expect(const StalenessPolicy().evaluate(last, _now), Freshness.stale);
    expect(StalenessPolicy.live.evaluate(last, _now), Freshness.fresh);
  });
}
