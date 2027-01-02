#!/bin/bash
# The Android TV app under load, in the emulator of android-tv.yml: the remote's keys only, and after
# each test whether the app is alive in the same process, what memory it holds (with its web views)
# and what the TV has left. Results: $1/results.md, pictures and the log next to it.
# Few pages of the site are opened, one at a time.
out=${1:-stress}; part=$2 # browse, films; empty: both, one after the other
mkdir -p "$out"
app=com.rustampy.kinolet.tv
apk=$(ls out/*.apk | head -1)
sh() { adb shell "$@" 2>/dev/null | tr -d '\r'; }
adb wait-for-device
adb shell 'while [ "$(getprop sys.boot_completed)" != 1 ]; do sleep 2; done'
adb install -r -g "$apk" >/dev/null && echo "installed $apk"
adb logcat -c; adb logcat -v time > "$out/logcat.txt" & log=$!

md=$out/results.md; bad=0; before=
key() { adb shell input keyevent "$@"; }           # several at once come as fast as a held button
pid() { sh pidof $app | awk '{print $1}'; }
pss() { sh dumpsys meminfo "$1" | awk '/^ *TOTAL/ {print int($2/1024); exit}'; }
free() { sh cat /proc/meminfo | awk '/MemAvailable/ {print int($2/1024)}'; }
ticks() { sh cat /proc/"$1"/stat | awk '{print $14+$15}'; }
events() { grep -c "KINOLET {.*\"m\":\"$1\"" "$out/logcat.txt"; }
n=0
shot() { n=$((n+1)); adb exec-out screencap -p > "$out/$(printf %02d $n)-$1.png"; }
# row <name> <what was seen> : writes the line, and counts a lost app
row() {
  local p; p=$(pid); local ok=yes
  if [ -z "$p" ]; then ok="NO: closed"; bad=$((bad+1)); elif [ -n "$before" ] && [ "$p" != "$before" ]; then ok="NO: restarted"; bad=$((bad+1)); fi
  local own web=0; own=$(pss $app)
  for w in $(sh ps -A -o PID,NAME | awk '/sandboxed_process/ {print $1}'); do m=$(pss "$w"); web=$((web + ${m:-0})); done
  echo "| $1 | $ok | ${own:-0} | $web | $(free) | $2 |" | tee -a "$md"
  before=$p; shot "$1"
}
launch() { sh am start -W -n $app/com.rustampy.kinolet.MainActivity | awk -F: '/TotalTime/ {print $2+0}'; }
front() { sh dumpsys window | grep -q "mCurrentFocus.*$app" || launch >/dev/null; }
home() { for i in 1 2 3 4 5; do sh dumpsys window | grep -q "mCurrentFocus.*$app" || break; key KEYCODE_BACK; sleep 1; done; sleep 1; front; sleep 3; }

{ echo "### Android $(sh getprop ro.build.version.release)"; echo; cat weak.txt
  echo; echo '| Test | Alive | App, MB | Web views, MB | TV has left, MB | Seen |'; echo '|---|---|---|---|---|---|'; } | tee "$md"

t=; for i in 1 2 3; do adb shell am force-stop $app; sleep 2; t="$t $(launch)"; sleep 6; done
sleep 20; before=$(pid); row cold-start "first frame, ms:$t"

if [ "$part" != films ]; then

key KEYCODE_DPAD_DOWN KEYCODE_DPAD_DOWN KEYCODE_DPAD_DOWN
for i in $(seq 6); do key $(printf 'KEYCODE_DPAD_RIGHT %.0s' $(seq 10)); sleep 2; done
sleep 6; row shelf-60-right "pages of the site read: $(events page)"

for i in $(seq 8); do key $(printf 'KEYCODE_DPAD_DOWN %.0s' $(seq 8)); key $(printf 'KEYCODE_DPAD_UP %.0s' $(seq 7)); done
sleep 3; row up-down-120 "120 presses in a row"
for i in $(seq 20); do key $(printf 'KEYCODE_DPAD_DOWN %.0s' $(seq 50)); key $(printf 'KEYCODE_DPAD_UP %.0s' $(seq 50)); done
sleep 3; row up-down-2000 "2000 presses in a row"

home; key KEYCODE_DPAD_DOWN KEYCODE_DPAD_DOWN KEYCODE_DPAD_DOWN; sleep 1
for i in $(seq 8); do key KEYCODE_DPAD_CENTER; sleep 7; key KEYCODE_BACK; sleep 1; key KEYCODE_DPAD_RIGHT; sleep 1; done
row open-8-films "failed pages: $(events page-failed)"

for i in $(seq 10); do key KEYCODE_HOME; sleep 1; launch >/dev/null; sleep 1; done
sleep 4; row leave-return-10 ""

sh svc wifi disable; sh svc data disable; sleep 3
key KEYCODE_DPAD_RIGHT; key KEYCODE_DPAD_CENTER; sleep 15; row no-internet "a film opened with no network"
sh svc wifi enable; sh svc data enable; sleep 12; key KEYCODE_BACK; sleep 1; key KEYCODE_DPAD_RIGHT; key KEYCODE_DPAD_CENTER; sleep 18; row internet-back ""

home; adb shell monkey -p $app -s 42 --throttle 250 --pct-touch 0 --pct-motion 0 --pct-trackball 0 --pct-syskeys 0 --pct-appswitch 0 --pct-anyevent 0 --pct-nav 30 --pct-majornav 70 300 > "$out/monkey.txt" 2>&1
sleep 5; row random-300-keys "$(grep -E 'CRASH|NOT RESPONDING|finished' "$out/monkey.txt" | head -1 | tr -d '/|')"

fi
if [ "$part" != browse ]; then

key KEYCODE_DPAD_DOWN KEYCODE_DPAD_DOWN KEYCODE_DPAD_DOWN; sleep 1
for i in 1 2 3; do
  key KEYCODE_DPAD_CENTER; sleep 14; key KEYCODE_DPAD_CENTER; sleep 30; shot "film-$i-a"; sleep 4
  row "film-$i" "films with a picture so far: $(events video), errors: $(events error)"
  if [ $i = 1 ]; then
    for k in 1 2 3 4 5 6 7 8; do key KEYCODE_DPAD_RIGHT; sleep 1; done; sleep 12; row film-seek-8 "eight jumps ahead"
    key KEYCODE_DPAD_CENTER; sleep 5; key KEYCODE_DPAD_CENTER; sleep 6; row film-pause-play ""
  fi
  for k in 1 2 3; do key KEYCODE_BACK; sleep 2; done; front; sleep 2
  key KEYCODE_DPAD_DOWN KEYCODE_DPAD_DOWN KEYCODE_DPAD_RIGHT; sleep 1
done
sleep 8; row after-films "memory given back"

# Five minutes of one film without a stop: memory that only grows would show here.
key KEYCODE_DPAD_CENTER; sleep 14; key KEYCODE_DPAD_CENTER; sleep 20
for i in 1 2 3 4 5; do row "long-film-min-$i" "errors so far: $(events error)"; sleep 55; done
for k in 1 2 3; do key KEYCODE_BACK; sleep 2; done; front; sleep 8; row after-long-film "memory given back"

sh am send-trim-memory $app RUNNING_CRITICAL; sleep 5; row memory-alarm "Android asked for memory back"

fi
home; sleep 20; p=$(pid); a=$(ticks "$p"); sleep 20; b=$(ticks "$p"); row idle "processor while nothing is done: $(( (b-a) * 100 / 2000 ))% of one core"

kill $log
crashes=$(grep -A3 -E 'FATAL EXCEPTION|Fatal signal' "$out/logcat.txt" | grep -c "$app")
anr=$(grep -c "ANR in $app" "$out/logcat.txt"); code=$(grep -c 'E/flutter.*Unhandled' "$out/logcat.txt")
pages=$(events page); played=$(events video); why=
[ "$bad" = 0 ] || why="$why; closed or restarted: $bad"
[ "$crashes" = 0 ] || why="$why; crashes: $crashes"
[ "$anr" = 0 ] || why="$why; not responding: $anr"
[ "$pages" -gt 0 ] || why="$why; no page of the site was read"
# Alive is not enough: each film opened has to have shown its picture (three, and the long one).
# "playing" does not do: a film opened again the other way says it twice.
[ "$part" = browse ] || [ "$played" -ge 4 ] || why="$why; films with a picture: $played of 4"
{ echo; echo "- App closed or restarted by itself: $bad"
  echo "- Crashes of the app: $crashes, \"not responding\": $anr, errors in its own code: $code"
  echo "- Other programs Android closed for memory: $(grep 'has died: cch' "$out/logcat.txt" | grep -vc "$app")"
  echo "- Site pages read: $pages, failed: $(events page-failed); films with a picture: $played"
  if [ -z "$why" ]; then echo "- Result: passed"; else echo "- Result: FAILED$why"; fi; } | tee -a "$md"
grep -o 'KINOLET {.*' "$out/logcat.txt" > "$out/events.txt"
[ -n "$GITHUB_STEP_SUMMARY" ] && cat "$md" >> "$GITHUB_STEP_SUMMARY"
[ -z "$why" ]
