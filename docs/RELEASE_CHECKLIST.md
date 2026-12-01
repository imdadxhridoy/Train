# Release checklist — RailRadar BD

Everything below needs the owner's accounts, so it can't be automated from the repo.

## 1. Try the app now
- GitHub → Actions → latest green "CI" run → Artifacts → `railradar-debug-apk` → unzip → install `app-debug.apk`.
- Live tracking stays off until step 2 (map, timetable, stops and estimates all work offline).

## 2. Firebase (live tracking)
1. Follow docs/LIVE_TRACKING_SETUP.md (project, Anonymous auth, Realtime Database, security rules, `firebase.json`).
2. Test locally: `flutter run --dart-define-from-file=firebase.json` on two phones; share from one, watch on the other.
3. Repo → Settings → Secrets and variables → Actions → New secret `FIREBASE_JSON` = the whole file content.

## 3. Upload key (do once, keep backups!)
```bash
keytool -genkeypair -v -keystore upload.jks -alias upload -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 upload.jks > upload.jks.b64      # macOS: base64 -i upload.jks -o upload.jks.b64
```
Add repo secrets: `KEYSTORE_BASE64` (content of upload.jks.b64), `KEYSTORE_PASSWORD`, `KEY_ALIAS` (`upload`),
`KEY_PASSWORD`. Never commit the .jks. Losing it means you need Play support to reset the upload key.

## 4. Build the bundle
Actions → "Release build" → Run workflow (build_name e.g. `1.0.0`, build_number e.g. `1`) →
download artifact `railradar-release-aab`. Increase build_number for every upload.

## 5. Privacy policy URL
Repo → Settings → Pages → Source: Deploy from branch, `main`, folder `/docs`.
URL: https://imdadxhridoy.github.io/Train/privacy/ — open it once to confirm it loads.

## 6. Play Console (Radon Shadow)
- Create app: RailRadar BD, Free, App (not game). Text from docs/PLAY_LISTING.md.
- Graphics: icon docs/store/play_icon_512.png, feature graphic docs/store/feature_graphic_1024x500.png,
  2–8 phone screenshots (map, timetable with stops, train detail, live view, Bangla UI).
- App content: privacy URL (step 5), Ads = **No**, Data safety per PLAY_LISTING.md (approximate/precise location
  shared only while the user chooses to share, anonymous ID; data deletable in Settings), content rating
  questionnaire, target audience 13+ / 18+, not a news app.
- Testing → Closed testing: upload the .aab, add ≥12 testers, keep it running 14 days, then apply for production.

## 7. Before production
- Real-device check: Bangla shaping, location permission flow, offline map, airplane mode, low-end phone.
- Spot-check a few trains' stops against the printed timetable (data is a transcription; the app says so).
