#!/bin/zsh
# File: Tools/DeviceTests/savelock.sh
# Description: The build 12 photo-save freeze (operator's iPhone 13, 2027-01-01 14:04:39 UTC, 0x8BADF00D after 58 s, a
#              Burst's last 2 photos never saved; DigiScope/PhotoNameCounter.swift), camera phone only. One launch of
#              about 2 minutes: a Burst every 8 s (-diagAutoShoot 14), and while each Burst is being saved the camera
#              screen switches the mode Burst <-> Single 30 times a second from SwiftUI on the main thread
#              (-diagModeFlipDuringSave YES, DigiScope/ModeFlipProbe.swift), with the test photo counter written to
#              UserDefaults on every name the way the real counter is (-diagNameCounterStore YES; the key is removed by
#              the plain launch at the end).
#              Checks: every photo queued reached "photo saved [PHOTO_SAVED]", every "save queued" has its "save done",
#              every Burst was taken (auto-shoot 14 of 14), the probe switched the mode during saves, the main thread
#              never waited over 2 s ([MAIN_STALL]), no [LOCK_HELD_TOO_LONG] line, no new iOS crash report.
#              Build 12 froze in this situation; the fix must pass it.
#              Build 12 patch: the app has no [MAIN_STALL] line (build 13's main-thread measure), so that check finds
#              none; a freeze still fails the run (auto-shoot stops, saves never done, photos never saved). Run as
#              DEVICE_CAMERA_ONLY=1 Tools/DeviceTests/run-all.sh --only "script:<this file>" (not in build 12's part list).
#              Run inside run-all.sh (found state, settings backup and put-back, crash reports):
#              DEVICE_CAMERA_ONLY=1 Tools/DeviceTests/run-all.sh --only savelock
#              SAVELOCK_SHOTS / SAVELOCK_EVERY_MS change the number of Bursts and their spacing.
#              Adds 3 photos per Burst (42 by default) to Photos on the camera phone (test mode, "justScope Tests").
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, photo-save deadlock)
# Created: 2027-01-01
source "${0:A:h}/lib.sh"
require_unlocked
shots=${SAVELOCK_SHOTS:-14}
every=${SAVELOCK_EVERY_MS:-8000}
wait_s=$(( 5 + (shots - 1) * every / 1000 + 20 ))

crashes "$C" | grep -v '_resource-' > "$OUT/savelock-crashes-before.txt"
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
cam savelock_bursts_mode_flips "$wait_s" -diagCaptureMode Burst -diagAutoShoot "$shots" -diagAutoShootEvery "$every" \
  -diagModeFlipDuringSave YES -diagNameCounterStore YES
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/savelock.jsonl"
L=$(log_since "$OUT/savelock.jsonl" "$since")
sleep 5
crashes "$C" | grep -v '_resource-' > "$OUT/savelock-crashes-after.txt"
newcrash=$(comm -13 "$OUT/savelock-crashes-before.txt" "$OUT/savelock-crashes-after.txt")

fired=$(echo "$L" | grep -c '"event":"auto-shoot [0-9]* of ')
lastshot=$(echo "$L" | grep -c "\"event\":\"auto-shoot $shots of $shots\"")
queued_lines=$(echo "$L" | grep -c '"event":"save queued: ')
queued_photos=$(echo "$L" | grep -o '"event":"save queued: [^,]*, [0-9]* photo' | grep -o '[0-9]* photo$' | awk '{ s += $1 } END { print s + 0 }')
done_lines=$(echo "$L" | grep -c '"event":"save done: ')
named=$(echo "$L" | grep -c '"event":"photo name: ')
saved=$(echo "$L" | grep -c '"event":"photo saved \[PHOTO_SAVED\] name=')
flips=$(echo "$L" | grep -o '\[MODE_FLIP_PROBE\] [0-9]* mode switches' | awk '{ s += $2 } END { print s + 0 }')
probe_on=$(echo "$L" | grep -c 'MODE_FLIP_PROBE\] on:')
stall_max=$(echo "$L" | grep -o 'STALL \[MAIN_STALL\]: work posted to the main thread waited [0-9]* ms' | grep -o '[0-9]* ms' | awk '{ if ($1 > m) m = $1 } END { print m + 0 }')
stalls=$(echo "$L" | grep -c '\[MAIN_STALL\]')
lockwaits=$(echo "$L" | grep -c 'LOCK_HELD_TOO_LONG')
crashed=$(echo -n "$newcrash" | grep -c .)
[[ -n $newcrash ]] && say "new crash report(s): ${newcrash//$'\n'/, }"
echo "$L" | grep -o '"event":"[^"]*\(save queued\|save done\|MODE_FLIP_PROBE\|MAIN_STALL\|LOCK_HELD_TOO_LONG\)[^"]*' \
  | sed 's/^"event":"/  /' | tail -40 | tee -a "$OUT/run.log"
note="auto-shoots $fired (last $lastshot), saves queued $queued_lines ($queued_photos photos), save done $done_lines, photo names $named, photos saved $saved, mode switches during saves $flips, main-thread stalls $stalls (longest $stall_max ms), lock waits over 100 ms $lockwaits, new crash reports $crashed"
ok=1
[[ $lastshot -ge 1 && $queued_lines -ge 1 && $done_lines -eq $queued_lines && $saved -eq $queued_photos && $probe_on -ge 1 \
   && $flips -ge 10 && $stall_max -le 2000 && $lockwaits -eq 0 && $crashed -eq 0 ]] || ok=0
if [[ $ok == 1 ]]; then result savelock PASS "$note"; else result savelock FAIL "$note (log $OUT/savelock.jsonl)"; fi
# The last launch carried test arguments (Burst, mode switches, stored test counter): open it once more without them,
# which also removes the test counter key (PhotoNaming.tidyTestStore).
cam savelock_plain 6
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/savelock-plain.jsonl"
if log_since "$OUT/savelock-plain.jsonl" "$since" | grep -q 'test counter key removed'; then
  say "test counter key removed by the plain launch"
else
  result savelock-tidy FAIL "the plain launch did not say the test counter key was removed (log $OUT/savelock-plain.jsonl)"
fi
