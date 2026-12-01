import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../../domain/repositories/location_share_repository.dart';
import '../../shared/config.dart';
import '../parsers/live_parser.dart';
import 'crowd_train_repository.dart';

/// Firebase setup for live tracking. Everything comes from `--dart-define`s
/// (see `docs/LIVE_TRACKING_SETUP.md`), so the app still builds and runs
/// without Firebase; live tracking is then simply "not connected".
class FirebaseBackend {
  FirebaseBackend._(this.database);

  final FirebaseDatabase database;

  /// Returns null when live tracking is not configured or fails to start.
  static Future<FirebaseBackend?> init() async {
    if (!LiveConfig.configured) return null;
    try {
      final app = await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: LiveConfig.apiKey,
          appId: LiveConfig.appId,
          projectId: LiveConfig.projectId,
          messagingSenderId: LiveConfig.senderId,
          databaseURL: LiveConfig.databaseUrl,
        ),
      );
      final db = FirebaseDatabase.instanceFor(app: app, databaseURL: LiveConfig.databaseUrl);
      return FirebaseBackend._(db);
    } catch (e) {
      debugPrint('Live tracking disabled: Firebase init failed: $e');
      return null;
    }
  }

  /// Anonymous sign-in: no account, no personal data. The uid only lets the
  /// security rules ensure each phone can write (and delete) its own report.
  Future<String> ensureSignedIn() async {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user;
    if (user == null) throw StateError('Anonymous sign-in failed');
    return user.uid;
  }

  /// "Delete my data": removes every report written by this phone, then deletes
  /// the anonymous account. A new anonymous id is created only if the user
  /// shares again.
  Future<void> deleteMyData() async {
    final auth = FirebaseAuth.instance;
    final user = auth.currentUser;
    if (user == null) return;
    final root = database.ref(LiveFeedSchema.root);
    final value = (await root.get()).value;
    if (value is Map) {
      for (final entry in value.entries) {
        final node = entry.value;
        if (node is Map && node.containsKey(user.uid)) {
          await root.child('${entry.key}').child(user.uid).remove();
        }
      }
    }
    try {
      await user.delete();
    } on FirebaseAuthException catch (e) {
      debugPrint('Anonymous account delete failed (${e.code}); signing out instead');
    }
    await auth.signOut();
  }

  LiveFeedSource feed() => _FirebaseFeed(this);

  LocationShareRepository shareRepository() => _FirebaseShare(this);
}

class _FirebaseFeed implements LiveFeedSource {
  _FirebaseFeed(this._b);
  final FirebaseBackend _b;

  @override
  Stream<Object?> watchTree() =>
      // Public read (see database.rules.json): viewers need no account at all.
      _b.database.ref(LiveFeedSchema.root).onValue.map((e) => e.snapshot.value);

  @override
  Stream<Duration> watchServerOffset() => _b.database
      .ref('.info/serverTimeOffset')
      .onValue
      .map((e) => Duration(milliseconds: ((e.snapshot.value as num?) ?? 0).round()));

  @override
  Stream<bool> watchConnected() =>
      _b.database.ref('.info/connected').onValue.map((e) => e.snapshot.value == true);
}

class _FirebaseShare implements LocationShareRepository {
  _FirebaseShare(this._b);
  final FirebaseBackend _b;
  final _armed = <String>{};

  Future<DatabaseReference> _node(String trainNumber) async {
    final uid = await _b.ensureSignedIn();
    return _b.database
        .ref(LiveFeedSchema.root)
        .child(LiveFeedSchema.trainKey(trainNumber))
        .child(uid);
  }

  @override
  Future<void> publish(String trainNumber, LocationFix fix) async {
    final ref = await _node(trainNumber);
    if (_armed.add(trainNumber)) {
      // If the app is killed or loses connection, the server deletes the report.
      await ref.onDisconnect().remove();
    }
    await ref.set(<String, Object>{
      'lat': _round(fix.position.lat, 5),
      'lng': _round(fix.position.lng, 5),
      if (fix.speedKmh != null) 'spd': _round(fix.speedKmh!.clamp(0, 200), 1),
      if (fix.headingDegrees != null) 'hdg': _round(fix.headingDegrees! % 360, 0),
      if (fix.accuracyMeters != null) 'acc': _round(fix.accuracyMeters!.clamp(0, 5000), 0),
      'ts': ServerValue.timestamp,
    });
  }

  @override
  Future<void> remove(String trainNumber) async {
    final ref = await _node(trainNumber);
    _armed.remove(trainNumber);
    await ref.onDisconnect().cancel();
    await ref.remove();
  }

  static double _round(num v, int places) {
    var f = 1.0;
    for (var i = 0; i < places; i++) {
      f *= 10;
    }
    return (v * f).roundToDouble() / f;
  }
}
