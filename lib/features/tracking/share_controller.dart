import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/repositories/location_share_repository.dart';
import '../../services/location_service.dart';
import '../../shared/config.dart';
import '../../shared/providers.dart';

enum ShareStatus { idle, waitingFix, sharing, offTrack, permissionDenied, error }

class ShareState {
  const ShareState({this.trainNumber, this.status = ShareStatus.idle, this.lastSent});
  final String? trainNumber;
  final ShareStatus status;
  final DateTime? lastSent;

  bool get active =>
      trainNumber != null &&
      (status == ShareStatus.waitingFix ||
          status == ShareStatus.sharing ||
          status == ShareStatus.offTrack ||
          status == ShareStatus.error);
}

/// Shares the user's position for the train they say they are on.
///
/// Foreground only: it listens to GPS while the app is alive, sends at most one
/// report per [LiveConfig.shareInterval], and refuses to send when the phone is
/// far from any railway line.
class ShareController extends Notifier<ShareState> {
  StreamSubscription<LocationFix>? _sub;
  Timer? _heartbeat;
  LocationFix? _last;
  bool _published = false;
  bool _sending = false;

  /// Injectable for tests.
  DateTime Function() clock = DateTime.now;

  @override
  ShareState build() {
    ref.onDispose(_cancel);
    return const ShareState();
  }

  LocationShareRepository? get _repo => ref.read(locationShareRepositoryProvider);

  Future<void> start(String trainNumber) async {
    if (_repo == null) return;
    if (state.trainNumber != null) await stop();
    state = ShareState(trainNumber: trainNumber, status: ShareStatus.waitingFix);

    final location = ref.read(locationServiceProvider);
    final outcome = await location.getCurrentLocation();
    if (state.trainNumber != trainNumber) return; // stopped meanwhile
    if (outcome is! LocationGranted) {
      state = ShareState(
        status: outcome is LocationFailed ? ShareStatus.error : ShareStatus.permissionDenied,
      );
      return;
    }
    _sub = location.watchFixes().listen(_onFix, onError: (_) {
      state = ShareState(trainNumber: state.trainNumber, status: ShareStatus.error);
    });
    _heartbeat = Timer.periodic(LiveConfig.shareHeartbeat, (_) {
      final l = _last;
      if (l != null) _send(l, force: true);
    });
    await _send(LocationFix(position: outcome.point, timestamp: clock()), force: true);
  }

  void _onFix(LocationFix fix) => _send(fix);

  Future<void> _send(LocationFix fix, {bool force = false}) async {
    _last = fix;
    final train = state.trainNumber;
    final repo = _repo;
    if (train == null || repo == null || _sending) return;
    final now = clock();
    final last = state.lastSent;
    if (!force && last != null && now.difference(last) < LiveConfig.shareInterval) return;

    final net = ref.read(networkProvider);
    if (net.distanceToTrackMeters(fix.position) > LiveConfig.maxDistanceFromTrackMeters) {
      if (_published) {
        _published = false;
        unawaited(repo.remove(train).catchError((_) {}));
      }
      state = ShareState(trainNumber: train, status: ShareStatus.offTrack, lastSent: last);
      return;
    }

    _sending = true;
    try {
      await repo.publish(train, fix);
      _published = true;
      if (state.trainNumber == train) {
        state = ShareState(trainNumber: train, status: ShareStatus.sharing, lastSent: now);
      }
    } catch (_) {
      if (state.trainNumber == train) {
        state = ShareState(trainNumber: train, status: ShareStatus.error, lastSent: last);
      }
    } finally {
      _sending = false;
    }
  }

  Future<void> stop() async {
    final train = state.trainNumber;
    _cancel();
    state = const ShareState();
    if (train != null) {
      try {
        await _repo?.remove(train);
      } catch (_) {
        // The server-side onDisconnect cleanup still removes it eventually.
      }
    }
  }

  void _cancel() {
    _sub?.cancel();
    _sub = null;
    _heartbeat?.cancel();
    _heartbeat = null;
    _last = null;
    _published = false;
  }
}

final shareControllerProvider =
    NotifierProvider<ShareController, ShareState>(ShareController.new);
