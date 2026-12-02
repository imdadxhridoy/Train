# RailRadar BD — Advanced plan (v1.1 → v2)

Status 2 Dec 2026: v1.0 works on a phone (map, timetable + stops, route finder, estimates, live sharing, "trains near you").
Goal now: make people **open the app every trip, and share their location** — because live data only exists if riders share.

## 1. The core loop (everything serves this)
Rider opens app → sees their train + delay → feels trust → shares location → other riders benefit → they share too.
Every feature below is scored on: does it get more people to (a) open the app, (b) share?

## 2. Chat system (what you asked for)

**Design: one chat room per train, per day.** Not a global chat (spam, no focus).
- Room id = train number + date (`c_701_20261202`). Riders on that train talk about delay, crowd, AC, food, safety.
- Anonymous sign-in already exists, so no accounts. Display name = the nickname the user already sets in the app.
- Quick-reply chips so most posts need no typing (Bangla keyboard is slow on trains):
  "Running late", "On time", "Very crowded", "AC not working", "Stuck at signal", "Arrived".
  Chip taps also feed the delay/crowd status shown to everyone (so chat doubles as data).
- Text messages: max 200 chars, 1 message / 5 s per user, last 100 messages kept, rooms auto-deleted after 2 days.
- Only people who have the train open (or shared location on it) can post; anyone can read.

**Safety (Google Play requires this for user-generated content — chat will be rejected without it):**
- In-app **Report** on every message, **Block user**, and a visible rule text ("no abuse, no phone numbers").
- Basic word filter (Bangla + English) and no links / phone numbers / images in v1.
- Auto-hide a message after 3 reports from different users; a simple review list for you (Firebase console first, admin screen later).
- Terms + chat rules added to the privacy policy; Data-safety form updated (user content: messages).
- Phase 1 = text + chips only. No images, no private DMs (they multiply moderation cost).

**Cost:** messages are tiny. With the free Firebase plan (100 simultaneous connections) chat shares the same limit; plan to move to Blaze (pay-as-you-go) before big launches.

## 3. Other systems that help users (ranked)

| # | Feature | Why it matters | Effort |
|---|---|---|---|
| 1 | **Arrival alarm** — "wake me 15 min before my station" (local notification + vibrate, works offline) | #1 real pain on overnight trains; needs no server | M |
| 2 | **Delay detection** — compare live position with timetable, show "23 min late" on every card and next-station ETA | Core trust feature; partly built (estimator) | M |
| 3 | **Favourite trains + station alerts** ("tell me when 701 leaves Dhaka / is late") | Daily reasons to return | M |
| 4 | **Share my trip** — WhatsApp/Messenger link "I'm on train 701, track me" (family at the station) | Free growth + more sharers | M |
| 5 | **Report-a-problem chips** (delay, crowd, AC, track blocked) shown as a status line per train | Data without chat; feeds chat | S |
| 6 | **Station page**: next trains, platform notes, facilities, nearby info | Useful at the station | M |
| 7 | **Ticket helper**: links to the official e-ticket site and counter/sale-time info. Link only, no scraping (their robots.txt disallows it) | Users ask for it daily | S |
| 8 | **Contributor badges & streaks** ("You helped 12 riders") + weekly thank-you | Raises share rate; cheap | S |
| 9 | **Home-screen widget** (my train, delay) and persistent trip notification | Retention | M |
| 10 | **Lost & found board** per train/date (text only, reportable) | Sticky, community | M |
| 11 | **3D coach-train map view + follow-train camera** | Wow factor; shareable screenshots | L |
| 12 | **Offline everything** (map already; add cached timetable + last known status) | Weak signal on routes | S |

## 4. Trust & quality of live data
- Add impossible-speed check and per-train "confidence" (number of riders sharing, freshness) shown as a small label.
- Report-abuse button on a train's live position; ignore users who are repeatedly outliers.
- Firebase **App Check** (Play Integrity) so only the real app can write; protects the free quota from scripts.
- Remote timetable updates (JSON in Firebase) so timetable changes don't need a Play update; add a remote kill-switch for chat.
- Crashlytics (crash reports only, no ads, no personal data) + the Play Console vitals dashboard.

## 5. Growth plan (cold start is the biggest risk)
1. **Seed riders first**: invite the 12 closed-test people + friends to share on 2–3 busy routes (Dhaka–Chattogram, Dhaka–Sylhet, Dhaka–Rajshahi/Kushtia side). Dense coverage on a few routes beats thin coverage everywhere.
2. Share-trip links (feature 4) turn each rider into promotion.
3. Facebook train-travel groups and local groups: honest post with a short screen recording, not spam.
4. Launch before Eid / winter holidays when travel peaks.
5. Bangla Play listing + keywords ("ট্রেন কোথায়", "train tracker Bangladesh", "train schedule BD").
6. Ask for a Play review only after a successful trip (arrival screen), never on first open.

## 5b. Money (no ads)
Keep the app free and ad-free as decided. If costs grow: voluntary "support the app" donation, or sponsor-free options only. Decide after 5k+ active users; don't add anything before the data layer is healthy.

## 6. Phases

**v1.1 — Trust & retention (≈1 week)**: delay detection, arrival alarm, favourites, report chips, share-trip link, confidence label, App Check, Crashlytics.
**v1.2 — Chat (≈1 week)**: per-train rooms, chips, report/block/filter, rules + policy + data-safety update, moderation list. Closed test with chat on before public.
**v1.3 — Community (≈1 week)**: badges/streaks, station pages, ticket helper, lost & found, widget.
**v2 — Wow**: 3D coach-train view, follow camera, optional Google-satellite background (needs a Google Maps key), push alerts via FCM.

Each release: run CI → "Release build" with a higher build number → Play closed test → fix → production.

## 7. Decisions needed from you
1. Chat OK to start with **text + quick chips only** (no images, no DMs)?
2. Who moderates? (You, via a simple list; or trusted volunteers later.)
3. Priority: build **v1.1 first** (recommended: chat is useless with few riders) or jump to chat?
4. Confirm Firebase billing plan: stay free now, upgrade to Blaze with a budget alert before launch.

## 8. Metrics
Installs, % opening the app on a travel day, % of sessions that share location, trains with ≥1 live rider at peak hours, median delay-estimate error, crash-free users ≥99%, rating ≥4.2.
