# Live tracking setup (crowdsourced, Firebase)

Live train positions come from **passengers on board**. A passenger taps
*"I'm on a train — share my location"*, picks their train and agrees. While the
app is open, their phone sends its GPS position every ~10 s. Every other user
sees one marker per train, combined from everyone sharing on that train.

There is no official Bangladesh Railway live-position API, so this app collects
its own positions from passengers, the same way most BD train-tracking apps do.

## How it works

```
passenger phone --(anonymous auth)--> Realtime Database  live/t_715/<uid>
                                                 |
all app users <--------- live/ (read) ----------+  -> CrowdAggregator -> markers
```

* **Anonymous sign-in, only for sharers.** Viewing live trains needs no account
  (the `live/` data is public and anonymous). The first time someone shares, the
  app signs in anonymously. The uid only lets the security rules make sure a
  phone can write and delete **its own** report. *Settings → Delete my data*
  removes the user's reports and the anonymous account.
* **One node per passenger**: `live/t_<trainNumber>/<uid> = {lat, lng, spd, hdg, acc, ts}`.
  `ts` is server time. The `t_` prefix stops Firebase turning numeric keys into arrays.
* **Auto-cleanup.** `onDisconnect().remove()` deletes the report when the app is
  closed or loses its connection. *Stop sharing* deletes it right away.
* **Combining reports** (`lib/domain/usecases/crowd_aggregator.dart`): reports older
  than 3 min or with GPS accuracy worse than 500 m are ignored. The median of the
  largest agreeing group (within 5 km) is used, so one wrong or fake report
  can't move the train.
* **Basic checks**: the phone must be within 3 km of a railway line to share. The
  rules (`database.rules.json`) only accept coordinates inside Bangladesh, sane
  speed/heading values, server timestamps, valid train keys, and at most one
  write every 4 s per phone.
* **Foreground only.** Sharing runs while the app is open. There is no background
  location, so Play doesn't require the background-location declaration.

## One-time Firebase setup (free Spark plan)

1. Go to <https://console.firebase.google.com>, then **Add project** (Google Analytics is optional).
2. **Build → Authentication → Get started → Sign-in method → Anonymous → Enable.**
3. **Build → Realtime Database → Create database.** Pick **Singapore
   (asia-southeast1)**, the closest region to Bangladesh, and start in **locked mode**.
4. In the Realtime Database **Rules** tab, paste the contents of
   `database.rules.json` and click **Publish**.
5. **Project settings → General → Your apps → Add app → Android.** Use your final
   package name (for example `com.radonshadow.bdtrain`, the same value as
   `applicationId`), then register and **download `google-services.json`**.
6. Copy `firebase.example.json` to `firebase.json` in the project root. It is
   git-ignored. Fill it in from `google-services.json`:

   | firebase.json key | where in google-services.json |
   | --- | --- |
   | `FIREBASE_API_KEY` | `client[0].api_key[0].current_key` |
   | `FIREBASE_APP_ID` | `client[0].client_info.mobilesdk_app_id` |
   | `FIREBASE_PROJECT_ID` | `project_info.project_id` |
   | `FIREBASE_SENDER_ID` | `project_info.project_number` |
   | `FIREBASE_DATABASE_URL` | `project_info.firebase_url` (or copy the URL shown on the Realtime Database page) |

   You don't need to add `google-services.json` or the Google Services Gradle plugin
   to the project. The app passes these values to Firebase in code.

## Build and run

```bash
flutter pub get
flutter run --dart-define-from-file=firebase.json
flutter build appbundle --release --dart-define-from-file=firebase.json
```

Without `--dart-define-from-file`, the app still builds. The Trains tab then shows
*"Live tracking is not connected"*, as before.

> If `flutter pub get` reports a version conflict for the Firebase packages, run
> `flutter pub upgrade --major-versions firebase_core firebase_auth firebase_database`.

### Set the final app ID

Change the default `applicationId` in `android/app/build.gradle.kts` (currently
`dev.bdrail.bd_train_tracker`) to the package name you registered in step 5,
for example `com.radonshadow.bdtrain`.

## Test with two phones

1. On phone A, open **Trains**, tap **I'm on a train**, pick a train and tap **Share**.
   You need to be within 3 km of a railway line, or you'll see the "not near a railway line" message.
2. On phone B, the train appears in the **Trains** list and on the map with a red **LIVE** badge.
3. Tap **Stop sharing** on A (or close the app). The train disappears from B within
   a few seconds, or within 3 minutes if A lost its connection.
4. To watch the raw data, open Firebase console → Realtime Database → `live`.

## Free-plan limits and costs

The Spark plan allows **100 simultaneous connections**, **1 GB stored** and
**10 GB downloaded per month**. Every open copy of the app uses one connection,
so plan to move to **Blaze (pay as you go)** once you regularly have more than
about 80 people using the app at the same time. Set a budget alert in Google Cloud Billing.
Stored data stays tiny because reports are deleted automatically.

## Play Store requirements

* **Data safety form:** Location → *Precise location*: collected; purpose *App
  functionality*; not shared with third parties; optional (only when the user
  taps Share); deleted when sharing stops.
* **Privacy policy** must say that location is shared anonymously only while
  the user chooses to share, and is deleted when they stop or close the app.
* No background-location permission is used.

## Known limitations and next steps

* Sharing pauses when the app goes to the background or the screen turns off.
  To keep sharing with the screen off, add a location **foreground service**
  (Android `FOREGROUND_SERVICE_LOCATION`, plus a Play Console declaration).
* Train names only exist for the 32 trains in the timetable seed. Other trains
  can be shared by number and show as "Train 123".
* Positions aren't snapped to the track, and there are no ETA or delay estimates yet.
* Abuse resistance is basic (median plus rules). For a large audience, add
  Firebase App Check (Play Integrity) and consider a Cloud Function that
  aggregates server-side.
