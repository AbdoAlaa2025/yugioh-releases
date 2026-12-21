#!/usr/bin/env bash
set -uo pipefail
mkdir -p shots
PKG=com.aladdinadv.yugioh
say() { echo "== $*"; }

adb wait-for-device
adb shell settings put global window_animation_scale 0 || true
adb shell settings put global transition_animation_scale 0 || true
# A system dialog ("isn't responding") takes the focus and eats every tap.
adb shell settings put global hide_error_dialogs 1 || true

say "allow installs from this app, the way the player does once"
adb shell appops set "$PKG" REQUEST_INSTALL_PACKAGES allow || true

say "install the published 0.2.3"
adb install -r old/*.apk | tee shots/01-install-old.txt
adb shell dumpsys package "$PKG" | grep -E 'versionName|versionCode' | head -3 | tee shots/02-version-old.txt

say "install the plugin build over it"
adb install -r apks/*.apk | tee shots/03-install-new.txt
adb shell dumpsys package "$PKG" | grep -E 'versionName|versionCode' | head -3 | tee shots/04-version-new.txt

say "the probe flag makes the game print its button positions"
adb shell mkdir -p "/sdcard/Android/data/$PKG/files"
adb shell "echo x > /sdcard/Android/data/$PKG/files/uiprobe"

say "launch"
adb logcat -c
adb shell monkey -p "$PKG" -c android.intent.category.LAUNCHER 1 > /dev/null 2>&1
sleep 25
adb logcat -d > shots/05-logcat-launch.txt
grep -E 'LOADER_DONE|PROBE' shots/05-logcat-launch.txt | head -40
adb exec-out screencap -p > shots/06-menu.png

line=$(grep -E 'PROBE update [0-9]+ [0-9]+ [0-9]+ UpdateButton' shots/05-logcat-launch.txt | head -1)
if [ -z "$line" ]; then
  say "the update row never appeared"
  exit 1
fi
x=$(echo "$line" | awk '{print $4}')
y=$(echo "$line" | awk '{print $5}')
say "tapping the update row at $x,$y"
adb shell input tap "$x" "$y"
sleep 20
adb exec-out screencap -p > shots/07-after-tap.png
adb logcat -d > shots/08-logcat-tap.txt
grep -E 'UPDATE |UpdateInstaller|DownloadManager' shots/08-logcat-tap.txt | head -40
adb shell ls -l "/sdcard/Android/data/$PKG/files/updates/" 2>&1 | tee shots/09-updates-dir.txt
sleep 15
adb exec-out screencap -p > shots/10-install-prompt.png
say "done"
