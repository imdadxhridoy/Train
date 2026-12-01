import 'dart:async';

import '../../domain/entities/train.dart';
import '../../domain/repositories/train_repository.dart';
import '../../domain/usecases/crowd_aggregator.dart';
import '../parsers/live_parser.dart';

/// Raw live feed (Firebase in production, a fake in tests).
abstract interface class LiveFeedSource {
  /// Emits the whole `live/` tree whenever anything in it changes.
  Stream<Object?> watchTree();

  /// Server time − device time.
  Stream<Duration> watchServerOffset();

  /// Whether the device currently has a connection to the backend.
  Stream<bool> watchConnected();
}

/// Live trains built from passengers' crowdsourced reports.
///
/// Re-evaluates on every feed change and every [refresh] tick, so a train
/// disappears once its last report is older than [CrowdAggregator.maxAge].
class CrowdTrainRepository implements TrainRepository {
  CrowdTrainRepository(
    this._source, {
    this.aggregator = const CrowdAggregator(),
    this.refresh = const Duration(seconds: 10),
    TrainLabel Function(String trainId)? labelFor,
    DateTime Function()? clock,
  })  : _labelFor = labelFor,
        _clock = clock ?? DateTime.now;

  final LiveFeedSource _source;
  final CrowdAggregator aggregator;
  final Duration refresh;
  final TrainLabel Function(String trainId)? _labelFor;
  final DateTime Function() _clock;

  Object? _tree;
  Duration _offset = Duration.zero;
  bool _connected = false;
  DateTime? _lastConfirmed;
  final _subs = <StreamSubscription<Object?>>[];
  Timer? _timer;
  StreamController<TrainSnapshot>? _out;

  @override
  TrainDataSourceKind get sourceKind => TrainDataSourceKind.live;

  @override
  Stream<TrainSnapshot> watchTrainPositions() {
    _out ??= StreamController<TrainSnapshot>.broadcast(
      onListen: _start,
      onCancel: _stop,
    );
    return _out!.stream;
  }

  void _start() {
    _subs
      ..add(_source.watchServerOffset().listen((o) => _offset = o, onError: (_) {}))
      ..add(_source.watchConnected().listen((c) {
        _connected = c;
        if (c) _lastConfirmed = _clock();
      }, onError: (_) {}))
      ..add(_source.watchTree().listen((t) {
        _tree = t;
        _lastConfirmed = _clock();
        _emit();
      }, onError: (Object e, StackTrace s) => _out?.addError(e, s)));
    _timer = Timer.periodic(refresh, (_) {
      if (_connected) _lastConfirmed = _clock();
      if (_lastConfirmed != null) _emit();
    });
  }

  void _stop() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _timer?.cancel();
    _timer = null;
  }

  /// Current trains. Public for tests.
  TrainSnapshot snapshot() {
    final now = _clock();
    final reports = parseLiveTree(_tree, serverOffset: _offset);
    return TrainSnapshot(
      source: TrainDataSourceKind.live,
      // "fetchedAt" = last moment we knew the feed was up to date. While
      // connected Firebase pushes every change, so silence still means fresh.
      fetchedAt: _lastConfirmed ?? now,
      trains: aggregator.aggregate(reports, now, labelFor: _labelFor),
    );
  }

  void _emit() {
    final out = _out;
    if (out == null || out.isClosed) return;
    out.add(snapshot());
  }

  @override
  Future<TrainDetails?> getTrainDetails(String trainId) async {
    final t = snapshot().trains.where((t) => t.id == trainId).firstOrNull;
    if (t == null) return null;
    return TrainDetails(
      id: t.id,
      label: t.label,
      source: TrainDataSourceKind.live,
      stationKeys: [
        if (t.originKey != null) t.originKey!,
        if (t.destinationKey != null) t.destinationKey!,
      ],
      lastPosition: t,
    );
  }

  @override
  Future<ServiceStatus> getServiceStatus() async => ServiceStatus(
        source: TrainDataSourceKind.live,
        state: _connected ? ServiceState.operational : ServiceState.offline,
        lastUpdated: _lastConfirmed,
        message: 'Crowdsourced positions from passengers on board.',
      );

  @override
  void dispose() {
    _stop();
    _out?.close();
    _out = null;
  }
}
