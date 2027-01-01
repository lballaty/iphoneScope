#!/bin/zsh
# File: Tools/DeviceTests/test-gate-verdicts.sh
# Description: Mac regression test for the build 13 gate part 2 fixes in the device-test scripts (2027-01-01, iPhone 12):
#              1. found state: focusbracket.sh wrote its own found state into run-all's $OUT/found-camera.plist mid-run,
#                 with the suite's settings backup in it, and the final diff merged that backup, marker included:
#                 "camera: includesVideoSettings found True now None". Checks: no part script but run-all.sh writes
#                 $OUT/found-camera.plist; run-all.sh checks the file unchanged before the restore ([FOUND_STATE_OVERWRITTEN])
#                 and uses its start copy; run-all.sh's own diff (run from its source) treats every includes… marker as
#                 not a setting and still reports a real difference.
#              2. heat: longstack and livelong failed with 0 frames while the app said "long stack stopped: phone too hot
#                 (thermal critical)". Checks, with lib.sh sourced in a throwaway folder (no device, no locks): between
#                 heat_watch and heat_unwatch a FAIL becomes BLOCKED-HEAT naming the thermal state (the gate's own log
#                 lines, and the cool-down form); without heat lines, or after heat_unwatch, a FAIL stays a FAIL; a PASS
#                 stays a PASS; run-all.sh's summary (run from its source) says RESULT BLOCKED-HEAT (exit 4) when heat is
#                 the only problem, RESULT FAIL naming the heat parts too when there is a FAIL, RESULT PASS otherwise;
#                 every capture part calls heat_watch.
#              Also run by Tools/run-mac-checks.sh (GateVerdicts).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 gate2)
# Created: 2027-01-01
HERE="${0:A:h}"
TMP=$(mktemp -d /tmp/justscope-gate-verdicts-XXXXXX)
mkdir -p "$TMP/tools" "$TMP/out"
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

# 1. Found state ---------------------------------------------------------------------------------------------------------
writers=$(grep -l '"\$OUT/found-camera.plist"' "$HERE"/*.sh | grep -v '/run-all.sh$' | grep -v '/test-gate-verdicts.sh$')
check "found state: no part script but run-all.sh writes \$OUT/found-camera.plist (${writers:-none})" '[[ -z $writers ]]'
check "found state: run-all.sh checks it unchanged before the restore" 'grep -q "FOUND_STATE_OVERWRITTEN" "$HERE/run-all.sh" && grep -q "found-camera.start.plist" "$HERE/run-all.sh"'
# run-all.sh's own diff program, taken from its source.
awk '/> "\$OUT\/prefs-diff.txt" <<.EOF.$/ { on = 1; next } on && /^EOF$/ { exit } on { print }' "$HERE/run-all.sh" > "$TMP/prefs-diff.py"
check "found state: run-all.sh's diff program found" '[[ -s $TMP/prefs-diff.py ]]'
python3 -I - "$TMP" <<'EOF'
import json, plistlib, sys
t = sys.argv[1]
video = json.dumps({"fps": 30, "stabilization": "standard"}).encode()
backup = {"includesFrameBurst": True, "includesVideoSettings": True, "videoSettings": video, "focusPeaking": True}
plistlib.dump({"diagSettingsBackup": backup, "panelTab": "Focus"}, open(f"{t}/found.plist", "wb"))
plistlib.dump({"videoSettings": video, "focusPeaking": True, "panelTab": "Focus"}, open(f"{t}/after-same.plist", "wb"))
plistlib.dump({"focusPeaking": True, "panelTab": "Focus"}, open(f"{t}/after-lost.plist", "wb"))
plistlib.dump({"panelTab": "Focus"}, open(f"{t}/remote.plist", "wb"))
EOF
same=$(python3 -I "$TMP/prefs-diff.py" "$TMP/found.plist" "$TMP/after-same.plist" "$TMP/remote.plist" "$TMP/remote.plist" | tail -1)
check "found state: the backup's includes… markers are not settings ($same)" '[[ $same == "settings differences: 0" ]]'
lost=$(python3 -I "$TMP/prefs-diff.py" "$TMP/found.plist" "$TMP/after-lost.plist" "$TMP/remote.plist" "$TMP/remote.plist")
check "found state: a setting really lost is still a difference" '[[ $lost == *"camera: videoSettings found"*"settings differences: 1" ]]'

# 2. Heat ----------------------------------------------------------------------------------------------------------------
cp "$HERE/lib.sh" "$TMP/tools/lib.sh"
cat > "$TMP/tools/config.local.sh" <<'EOF'
CAMERA_ID=test-camera
REMOTE_ID=test-remote
OFF_LIMITS_IDS=""
BUNDLE_ID=test.bundle
DERIVED_DATA=/nonexistent
RESULTS_DIR=/nonexistent
CAMERA_LINK_NAME=test
EOF
# The gate's own lines (longstack-camera.jsonl, 2027-01-01 11:26), a cool-down line in the app's format, a cool log.
cat > "$TMP/out/hot.jsonl" <<'EOF'
{"event":"thermal state: critical","ms":0,"stage":"mark","time":"2027-01-01T11:25:44Z"}
{"event":"long stack start: 300 frames, 1/997 s ISO 33, exposure auto (held), dark frames none kept, thermal critical, battery 100%, battery stop 30%","ms":0,"stage":"mark","time":"2027-01-01T11:25:50Z"}
{"event":"long stack stopped: phone too hot (thermal critical); taken 0, combined 0, skipped 0","ms":0,"stage":"mark","time":"2027-01-01T11:25:50Z"}
EOF
cat > "$TMP/out/cooldown.jsonl" <<'EOF'
{"event":"Stack waits 45 s to cool down first (heat serious, camera pressure nominal)","level":"warning","ms":0,"stage":"mark","time":"2027-01-01T11:30:00Z"}
{"event":"Stack not started: its cool-down wait was cancelled","ms":0,"stage":"mark","time":"2027-01-01T11:30:05Z"}
EOF
cat > "$TMP/out/cool.jsonl" <<'EOF'
{"event":"thermal state: nominal","ms":0,"stage":"mark","time":"2027-01-01T11:25:44Z"}
{"event":"long stack stopped: stopped from the camera phone; taken 12, combined 12, skipped 0","ms":0,"stage":"mark","time":"2027-01-01T11:26:10Z"}
EOF
cat > "$TMP/tools/run-cases.sh" <<'EOF'
export OUT="$1"
export JS_NO_DEVICE_LOCKS=1
source "${0:A:h}/lib.sh" 2>/dev/null
fails=0
check() { if eval "$2"; then echo "PASS $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
: > "$OUT/results.txt"
heat_watch "$OUT/hot.jsonl" 2027-01-01T11:25:00Z
result longstack FAIL "2 starts, 0 frame lines"
result livelong-longexposure-start PASS "start line"
heat_unwatch
result livelong-settings-as-found FAIL "prefs differ"
check "heat: a FAIL during heat stops is BLOCKED-HEAT naming the thermal state" 'grep -q "^longstack BLOCKED-HEAT phone too hot (thermal critical): the app stopped or held 1 capture(s) for heat, first: long stack stopped: phone too hot (thermal critical); taken 0.*rerun on a cool phone (the FAIL it replaces: 2 starts, 0 frame lines)" "$OUT/results.txt"'
check "heat: a PASS stays a PASS" 'grep -q "^livelong-longexposure-start PASS start line" "$OUT/results.txt"'
check "heat: after heat_unwatch a FAIL stays a FAIL" 'grep -q "^livelong-settings-as-found FAIL prefs differ" "$OUT/results.txt"'
check "heat: said in run.log with its code" 'grep -q "heat: phone too hot (thermal critical).*\[BLOCKED_HEAT\]" "$OUT/run.log"'
heat_watch "$OUT/hot.jsonl" 2027-01-01T11:26:00Z
result window FAIL "heat before the part's window"
heat_unwatch
check "heat: lines before the part's start do not count" 'grep -q "^window FAIL heat before" "$OUT/results.txt"'
heat_watch "$OUT/cooldown.jsonl" 2027-01-01T11:29:00Z
result dark FAIL "stack saved 0"
heat_unwatch
check "heat: the cool-down hold counts, with its heat level" 'grep -q "^dark BLOCKED-HEAT phone too hot (thermal serious): the app stopped or held 2 capture(s)" "$OUT/results.txt"'
heat_watch "$OUT/cool.jsonl" 2027-01-01T11:25:00Z
result lucky FAIL "0 saved"
heat_unwatch
check "heat: no heat lines, a FAIL stays a FAIL" 'grep -q "^lucky FAIL 0 saved" "$OUT/results.txt"'
exit $((fails > 0))
EOF
zsh "$TMP/tools/run-cases.sh" "$TMP/out" || fails=$((fails + 1))
for part in longstack livelong slowshutter lucky dark focusbracket; do
  check "heat: $part.sh calls heat_watch" 'grep -q "^[^#]*heat_watch " "$HERE/$part.sh"'
done

# 3. Camera-only: settings.sh launches no remote (the rerun at 12:43 launched the config's remote and stopped the part).
check "camera-only: settings.sh skips its remote launch" 'grep -q "DEVICE_CAMERA_ONLY:-0} == 1 ]]; then say \"settings: remote skipped" "$HERE/settings.sh" && ! grep -q "^rem remote_for_settings" "$HERE/settings.sh"'

# 4. Settings saved after a tap/AF settle wait even when nothing else changes (rerun 13:01: set B never saved, set A back).
settle=$(awk '/private func holdSavesWhileSettling/,/^    }$/' "$HERE/../../DigiScope/CameraModel.swift")
check "settings: the settle wait schedules its own save check" '[[ $settle == *"asyncAfter"*"saveSettingsIfChanged()"* && $settle == *SETTINGS_SETTLED_CHECK* ]]'

# 5. Gate round 3: the layout matrix closed the preset list with a fixed tap that landed on a row and loaded a preset
# (Night scene, 1/4 s ISO 800) the UI tests then inherited; the UI oracle compared the camera's live-view ISO with the
# photo's; R80 required a Steady state that a still phone meets at once.
lm="$HERE/../../DigiScopeUITests/LayoutMatrixUITests.swift"
check "layout matrix: the preset list is closed by a tap outside it" 'grep -q "withOffset(Self.outside(list.frame, screen: app.frame)).tap()" "$lm" && ! grep -q "CGVector(dx: 0.5, dy: 0.3)).tap(); pause(1.0)" "$lm"'
check "UI oracle: a slow shutter compares the camera's ISO with the live view's" 'grep -q "shown live-view ISO (slow shutter)" "$HERE/../../DigiScopeUITests/UserSimulation.swift" && grep -q "(\"liveIso\"" "$HERE/../../DigiScope/UITestSupport.swift"'
check "controls test: Steady met at once counts its photo" 'grep -q "sawWaiting || tookPhoto" "$HERE/../../DigiScope/ControlsTest.swift"'

# 6. Gate round 4: a hold judged by the touch's own times (app), the UI tests close the app's own popovers before a
# covered control and read the camera again once after a mismatch.
us="$HERE/../../DigiScopeUITests/UserSimulation.swift"
check "holds: SwiftUI's hold goes through the late-tap rule" 'grep -q "HoldCenter.shared.recognized(action, key: key, perform: perform)" "$HERE/../../DigiScope/PressAndHoldViews.swift" && grep -q "LateHoldRule.judge" "$HERE/../../DigiScope/PressAndHoldViews.swift"'
check "UI tests: a covered control first closes a tip card or preset list" 'grep -q "if closeAppCover(over: what), e.isHittable" "$us"'
check "UI tests: the camera is read again once after a mismatch" 'grep -q "camera read again after a mismatch" "$us"'
check "UI tests: the EV check does not take the metering correction off twice" 'grep -q "let direct = Self.near(\"shown EV\", b, shown, 0.06)" "$us" && grep -q "d.exposureTargetBias - ringShare" "$HERE/../../DigiScope/CameraModel.swift"'

# run-all.sh's summary, taken from its source, on three results files.
awk '/^heat_parts=\$\(/ { on = 1 } on { print } on && /^say "RESULT PASS"$/ { exit }' "$HERE/run-all.sh" > "$TMP/summary.zsh"
check "summary: run-all.sh's summary found" 'grep -q "RESULT BLOCKED-HEAT" "$TMP/summary.zsh"'
summary() {  # results file -> prints the summary lines, returns its exit code
  OUT_DIR=$(mktemp -d "$TMP/summary-XXXXXX"); cp "$1" "$OUT_DIR/results.txt"
  zsh -c 'say() { echo "== $*"; }; OUT=$1; source $2' zsh "$OUT_DIR" "$TMP/summary.zsh"
}
printf '%s\n' "settings PASS 4 checks" "longstack BLOCKED-HEAT phone too hot (thermal critical)" "livelong-longexposure-frames BLOCKED-HEAT phone too hot" > "$TMP/heat-only.txt"
printf '%s\n' "settings PASS 4 checks" "longstack BLOCKED-HEAT phone too hot (thermal critical)" "found-state FAIL settings differences: 1" > "$TMP/heat-and-fail.txt"
printf '%s\n' "settings PASS 4 checks" "trails PASS on 1" > "$TMP/pass.txt"
out=$(summary "$TMP/heat-only.txt"); rc=$?
check "summary: heat only is RESULT BLOCKED-HEAT, exit 4, naming the parts" '[[ $rc == 4 && $out == *"RESULT BLOCKED-HEAT: no code FAIL, but livelong-longexposure-frames longstack need a rerun on a cool phone"* ]]'
out=$(summary "$TMP/heat-and-fail.txt"); rc=$?
check "summary: a FAIL is RESULT FAIL, exit 1, and names the heat parts" '[[ $rc == 1 && $out == *"RESULT FAIL (and blocked by heat, rerun on a cool phone: longstack)"* ]]'
out=$(summary "$TMP/pass.txt"); rc=$?
check "summary: all PASS is RESULT PASS, exit 0" '[[ $rc == 0 && $out == *"RESULT PASS"* && $out != *BLOCKED* ]]'

echo "$([[ $fails == 0 ]] && echo ALL PASS || echo "$fails FAILED")"
exit $((fails > 0))
