# RailRadar BD: Project Plan

> Status 1 Dec 2026: this repo already covers most of phases 1 and 3, using **Firebase** instead of Supabase.
> Done: offline map, search, route finder, timetable seed, crowdsourced live sharing (Firebase),
> trust filter (median + 3-min freshness + near-track check), scheduled estimate, delete my data, rename.
> Done also: all 230 trains from Timetable No. 54 (endpoints, times, off days).
> Next: compile and test on a phone, intermediate stops from the PDFs, icon, release. No ads (owner decision, Dec 2026).

## Goal
Original Bangladesh train tracker under Radon Shadow: accurate schedules, estimated position from the timetable, and crowdsourced live location. Publish on Google Play free, with no ads.

## Phase 1: Foundation (days 1-2)
- ~~New repo~~ (done: github.com/imdadxhridoy/train), run the app on a phone
- Fix any first-build errors
- Firebase project + database.rules.json + anonymous sign-in (docs/LIVE_TRACKING_SETUP.md)
Done when: app runs on a phone, sample trains show, sharing writes a row.

## Phase 2: Real data (days 2-4)
- Collect the official timetable (train, stations, times, off days)
- Collect station coordinates (needed for estimated position)
- Convert to trains.json, validate (times increase, all stations exist)
Done when: top 30+ intercity and mail trains are searchable.

## Phase 3: Quality features (days 4-8)
- ~~Map view with train marker~~ (done, offline vector map)
- ~~Trust filter~~ (done: median, freshness, near-track; still to add: impossible-speed check)
- Delay detection: compare live position with schedule, show "about X min late"
- Settings: language, dark mode, delete my data
- Favourite trains, offline cache

## Phase 4: Compliance (days 8-10)
- No ads and no in-app purchases (owner decision)
- Privacy policy hosted, data-safety form, foreground-service location declaration
- Icon, feature graphic, 6-8 screenshots, Bengali + English listing

## Phase 5: Release (days 10-14)
- Signed .aab, internal test, closed test (Play may require 12 testers for 14 days on new personal accounts; check your account type)
- Production release, then monitor crashes and reviews

## Cold-start strategy (biggest risk)
Live data only exists if passengers share. Mitigate:
- Timetable estimate always available
- Prompt users to share when they search the train they are on
- Share-to-WhatsApp link: "I'm on train 701, track me"
- Launch around Eid/holiday travel peaks; promote in Facebook train groups

## Risks
| Risk | Plan |
|---|---|
| Inaccurate or fake reports | Trust filter, freshness limit, report-abuse button |
| Background location policy rejection | Foreground service only, clear in-app disclosure |
| Timetable changes | Remote JSON update from Firebase, no app update needed |
| Copying claims | Original name, art, UI, copy; no competitor assets |
| Firebase free-tier limits (100 concurrent connections) | 10 s interval, auto-delete on disconnect; move to Blaze when growing |

## Success metrics
- 1,000 installs in month 1
- 5% of users share location at least once
- 4.0+ rating
