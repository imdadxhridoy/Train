/// Build-time configuration (`--dart-define=KEY=value`). No secrets live in code.
class AppConfig {
  /// Optional raster tile URL, e.g. `https://tiles.example.com/{z}/{x}/{y}.png`.
  /// Leave empty to use the offline vector map. Use only a provider whose terms
  /// permit your usage (the public OSM tile servers do not permit app bundling
  /// or heavy use).
  static const tileUrlTemplate = String.fromEnvironment('TILE_URL_TEMPLATE');

  /// Attribution text required by the configured tile provider.
  static const tileAttribution = String.fromEnvironment('TILE_ATTRIBUTION');

  static bool get tilesConfigured => tileUrlTemplate.isNotEmpty;
}

/// Optional modules. Disabled modules add no UI and no permissions.
class FeatureFlags {
  static const audio = bool.fromEnvironment('FF_AUDIO', defaultValue: true);
  static const share = bool.fromEnvironment('FF_SHARE', defaultValue: true);
  static const location = bool.fromEnvironment('FF_LOCATION', defaultValue: true);

  // Not implemented in this codebase (need backend/credentials); kept false so
  // nothing half-working ships. See docs/MISSING_BACKEND.md.
  static const notifications = false;
  static const homeWidget = false;
  // No ads, by owner decision.
}

/// Firebase project used for crowdsourced live tracking. Supplied at build time,
/// e.g. `flutter run --dart-define-from-file=firebase.json` (see
/// `docs/LIVE_TRACKING_SETUP.md`). These are client identifiers, not secrets:
/// access is controlled by `database.rules.json`.
class LiveConfig {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');
  static const databaseUrl = String.fromEnvironment('FIREBASE_DATABASE_URL');

  static bool get configured =>
      apiKey.isNotEmpty && appId.isNotEmpty && projectId.isNotEmpty && databaseUrl.isNotEmpty;

  /// How often a sharing phone sends its position (the rules reject < 4 s).
  static const shareInterval = Duration(seconds: 10);

  /// Resend the last position this often even when the train is standing still.
  static const shareHeartbeat = Duration(seconds: 30);

  /// Sharing is refused when the phone is further than this from any track.
  /// Generous because some OSM segments are sparse (straight "chords").
  static const maxDistanceFromTrackMeters = 3000.0;
}
