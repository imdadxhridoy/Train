# Handoff: RailRadar BD (Flutter, Radon Shadow)

Upload this zip to a new session/repo, unzip at the repo root, then ask Claude Code:
"Read HANDOFF.md, README.md and docs/*.md, run `flutter pub get && flutter analyze && flutter test`, then continue."

## State
- Phases 1-5 complete: offline vector rail map, Bangla/English search, route finder, station details,
  overlays, labelled DEMO trains behind `TrainRepository`, partial timetable seed, tests (53), Android release build config.
- Phase 6 (Dec 2026): crowdsourced live tracking via Firebase (anonymous auth + Realtime Database).
  Passengers share their GPS for the train they are on; others see one combined marker per train.
  Setup: docs/LIVE_TRACKING_SETUP.md. Without `--dart-define-from-file=firebase.json` the app behaves as before.
  NOTE: phase 6 was written without a Flutter SDK available, so it has not been compiled or tested yet.
  First run `flutter pub get && flutter analyze && flutter test` and fix anything reported.
- Toolchain used: Flutter 3.50.1 (Dart 3.14, uses `package:material_ui`), Android SDK 36, JDK 17, Gradle 9.5 / AGP 9.3.1.
- Build: `flutter build apk --release` (debug-signed unless android/key.properties exists).

## Environment gotchas
- Android SDK downloads need dl.google.com reachable.
- If repo.maven.apache.org returns HTTP 429, point Gradle's Maven Central at https://repo1.maven.org/maven2/ (init script in ~/.gradle/init.d).
- `flutter gen-l10n` regenerates lib/shared/l10n/generated (ARB sources in lib/shared/l10n).

- Phase 7 (Dec 2026): renamed to RailRadar BD (applicationId com.radonshadow.railradar), scheduled-estimate
  positions from the timetable, Settings → Delete my data, docs/PLAN.md, ANALYSIS.md, PLAY_LISTING.md, PRIVACY_POLICY.md.
  Also not compiled yet (no Flutter SDK in the authoring environment).
- Phase 8 (Dec 2026): timetable replaced with all 230 numbered trains from the official Timetable No. 54
  PDFs (Eastern + Western): Bangla/English names, Bangla station names, off days, service types incl.
  commuter. Timetable tab is searchable (number, name, station; Bangla digits). Aliases for Jamalpur and
  Cox's Bazar. Intermediate stops not yet transcribed.

## Next steps (priority)
1. Create the Firebase project (docs/LIVE_TRACKING_SETUP.md), then `flutter analyze && flutter test` and test live sharing with 2 phones.
2. Replace app icon (original branding), confirm licences for font/sounds.
3. Set final applicationId (`-PappId=`), create release keystore (android/key.properties), build .aab.
4. Test on real devices (Bangla shaping, permissions, offline).
5. Privacy policy + Play Store listing.

## Original source material
- docs/REBUILD_SPEC.md (original brief), docs/RAILWAY_RESEARCH_DB_README.md (research DB notes),
  assets/rail/* (untouched datasets), assets/timetable/* (Timetable No. 54 transcription + sources), assets/curated/* (project-made Bangla names).
