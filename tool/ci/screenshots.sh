#!/usr/bin/env bash
# Runs inside the emulator: install the app, walk the main screens, save PNGs.
set -u
APK=build/app/outputs/flutter-apk/app-release.apk
OUT=docs/store/raw; mkdir -p "$OUT"
adb install -r "$APK" >/dev/null && echo installed
adb shell settings put global hide_error_dialogs 1
adb shell settings put global window_animation_scale 0
adb shell settings put global transition_animation_scale 0
sleep 45   # let the slow CI emulator settle after boot
adb shell wm size 720x1612; adb shell wm density 320
# Clean status bar: fixed clock, full battery/signal.
adb shell settings put global sysui_demo_allowed 1
adb shell am broadcast -a com.android.systemui.demo -e command enter >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command clock -e hhmm 1000 >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command battery -e level 100 -e plugged false >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command network -e wifi show -e level 4 >/dev/null
adb shell am broadcast -a com.android.systemui.demo -e command notifications -e visible false >/dev/null
adb shell pm grant com.radonshadow.railradar android.permission.ACCESS_FINE_LOCATION 2>/dev/null
for try in 1 2 3 4; do
  adb shell input keyevent KEYCODE_HOME; sleep 3
  adb logcat -c
  adb shell monkey -p com.radonshadow.railradar -c android.intent.category.LAUNCHER 1
  sleep 30
  adb shell dumpsys window | grep -m1 -E "mCurrentFocus|mFocusedApp"
  adb shell dumpsys window | grep -m1 mCurrentFocus | grep -q railradar && { echo "app focused (try $try)"; break; }
  echo "app not focused (try $try)"
  echo "---- logcat ----"; adb logcat -d -t 60 -s AndroidRuntime:E flutter:V DEBUG:E ActivityManager:I | tail -40
done
cap() { adb exec-out screencap -p > "$OUT/$1.png"; echo "saved $1 ($(wc -c < "$OUT/$1.png") bytes)"; }
tap() { adb shell input tap "$1" "$2"; sleep "${3:-3}"; }
cap 01_map
tap 450 1490 4; cap 02_tracking
tap 540 247 4
adb shell input tap 230 682; sleep 2
adb shell input text subarna; sleep 3
adb shell input keyevent KEYCODE_BACK; sleep 2
cap 03_timetable_search
tap 300 1090 2; cap 04_stops
tap 300 1090 2
tap 150 1160 6; cap 05_route_on_map
tap 270 1490 4; cap 06_routes
tap 630 1490 4; cap 07_settings
echo done; ls -la "$OUT"
