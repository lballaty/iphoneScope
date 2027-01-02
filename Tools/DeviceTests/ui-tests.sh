#!/bin/zsh
# File: Tools/DeviceTests/ui-tests.sh
# Description: User-simulation UI tests with real touches (XCUITest target DigiScopeUITests): every
#              control, human mistakes, empty areas and a seeded random session, first on the camera
#              phone (remote app open on the other device), then on the remote (iPad sideways, then
#              upright) with the camera app open. Each test's "UISIM … PASS|FAIL" lines are collected,
#              and the two phones' logs are cross-checked step by step (check-controls-logs.py).
#              Needs "Enable UI Automation" (Settings → Developer) on both devices.
#              Env: UISIM_SEED (default 20261211), UISIM_MINUTES (default 5).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               DEVICE_CAMERA_ONLY=1 runs the camera phone's part only (remote out of reach), the rest reported SKIP
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
#               "strip tap not delivered" when a user-simulation test's steps never reached the app; the camera phone opened
#               for the remote's tests with its screen on; a log that was not copied is reported, not a checker crash
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession):
#               one XCTest session per device (ONE-SESSION.md): the camera phone's tests in one test-without-building run,
#               the remote's in another (orientations as test methods); logs copied as each test ends and judged within its
#               time window; the app reopened once per device after its session (no launch while the runner works);
#               ONESESSION=0 runs one session per test, as before
# Last Updated: 2027-01-02 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a0add3608fcd21a60): the camera phone is put back in Scope before the remote's session (the
#               camera's Setups step loads the list's last configuration, "Portrait", which is No scope)

if [[ ${1:-} == --framing-simulator ]]; then
  # A separate, disposable simulator runs against the in-app sample camera.
  device=${2:?Pass a disposable iPad simulator ID}
  HERE="${0:A:h}"
  OUT=${OUT:-$(mktemp -d /tmp/justscope-framing-ui.XXXXXX)}
  mkdir -p "$OUT" || exit 1
  run=$(mktemp -d "$OUT/framing-simulator.XXXXXX") || exit 1
  if ! xcrun simctl list devices booted | grep -qF "$device"; then
    xcrun simctl boot "$device" || exit 1
    trap 'xcrun simctl shutdown "$device" >/dev/null 2>&1 || true' EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
  fi
  xcodebuild -project "$HERE/../../DigiScope.xcodeproj" -scheme DigiScopeUITests \
    -configuration Release -destination "platform=iOS Simulator,id=$device" \
    -derivedDataPath "${UIDD:-$OUT/DerivedData}" -resultBundlePath "$run/FramingEdit.xcresult" \
    -parallel-testing-enabled NO -test-timeouts-enabled YES -maximum-test-execution-time-allowance 100 \
    -only-testing:DigiScopeUITests/FramingEditTests test > "$run/test.log" 2>&1
  rc=$?
  grep -E 'Test Case .*FramingEditTests|error:|\*\* TEST' "$run/test.log"
  if [[ $rc -eq 0 ]] &&
    grep -Eq 'Test Case .*testRemoteSavedFramingEditAndCancel.* passed' "$run/test.log" &&
    grep -Eq 'Test Case .*testRemoteUnselectedFramingAndNewFramingOpen.* passed' "$run/test.log"; then
    print "ui-framing-simulator PASS 2/2 sample-camera tests ($run/test.log)"
    exit 0
  fi
  print "ui-framing-simulator FAIL ($run/test.log)"
  exit 1
fi

source "${0:A:h}/lib.sh"
# DEVICE_CAMERA_ONLY=1: the remote is out of reach (build 7, 2026-12-25: iPad unreachable from 14:09). Only the camera
# phone's tests run; the log cross-check (which needs the remote's log) and every remote test are reported as not run.
# A partial run: a candidate still needs the full run with both devices.
CAMERA_ONLY=${DEVICE_CAMERA_ONLY:-0}
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
require_unlocked
say "build UI tests"
ui_build "$OUT/ui-build.txt" || { result ui-tests FAIL "UI test build failed ($OUT/ui-build.txt)"; exit 1; }

# One XCTest session per device (ONE-SESSION.md): the camera phone's six tests in one test-without-building run, then the
# remote's ten (both orientations as their own test methods, RemoteUserTests test…_sideways / test…_upright), so iOS turns
# automation on once per device instead of once per test. ONESESSION=0 runs one session per test, as before.
# Each test's part of the output is written to ui-<name>.txt and judged as before.

# ui_pull_hook <name> <test>: both logs copied as soon as a test ends (while the next one runs, so a long session never
# loses a test's lines to the app's log rotation at the next launch); called by ui_group.
ui_pull_hook() {
  local n=$1
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/$n-camera.jsonl"
  [[ $CAMERA_ONLY == 1 ]] || pull "$R" Documents/Diagnostics/log.jsonl "$OUT/$n-remote.jsonl"
}

# uitest_judge <device> <name> <test id>: the verdict of one test from its part of the session's output (ui-<name>.txt),
# its time window (UI_START/UI_END) and the logs ui_pull_hook copied.
uitest_judge() {
  local dev=$1 name=$2 test=$3
  local since=${UI_START[ui-$name]} until=${UI_END[ui-$name]} rc=${UI_RC[ui-$name]}
  if [[ $test == FramingEditTests/testConnectedRemoteFramingEdit ]]; then
    if [[ $rc -eq 0 ]] &&
      grep -Eq 'Test Case .*testConnectedRemoteFramingEdit.* passed' "$OUT/ui-$name.txt" &&
      grep -q 'FRAMING_EDITOR_SAVED_READBACK' "$OUT/ui-$name.txt"; then
      result "ui-$name" PASS "connected camera returned the edited value and fixture removal"
      return 0
    fi
    result "ui-$name" FAIL "connected camera edit/readback gate failed ($OUT/ui-$name.txt)"
    return 1
  fi
  # "Timed out while enabling automation mode": iOS waited for the passcode and nobody typed it within the warm-up's wait
  # (uisession.sh), or the device was locked, asleep or showing a dialog. The test never started.
  if grep -q "enabling automation mode" "$OUT/ui-$name.txt" && ! grep -q "Test Case .* started" "$OUT/ui-$name.txt"; then
    local lock
    lock=$(xcrun devicectl device info lockState --device "$dev" 2>&1 | grep -o "passcodeRequired: [a-z]*")
    result "ui-$name" FAIL "UI automation would not start: the passcode was not entered on the device within ${AUTOMATION_WAIT_MINUTES} min; device ${lock:-lock state unknown}; otherwise Auto-Lock, a dialog on screen, or Settings → Developer → Enable UI Automation ($OUT/ui-$name.txt)"
    return 1
  fi
  local fails steps summary
  steps=$(grep -c "^UISIM .* \(PASS\|FAIL\) –" "$OUT/ui-$name.txt")
  fails=$(grep "^UISIM .* FAIL –" "$OUT/ui-$name.txt" | cut -c1-200)
  summary=$(grep -o "UISIM .* SUMMARY .*" "$OUT/ui-$name.txt" | tail -1)
  # The test's own lines of each log (its time window only: the same session's other tests are in the same files).
  local side
  for side in camera remote; do
    [[ -f $OUT/ui-$name-$side.jsonl ]] && log_window "$OUT/ui-$name-$side.jsonl" "$since" "$until" > "$OUT/ui-$name-$side.window.jsonl"
  done
  # Steps where nothing should be carried out (empty-area touches, baselines, the session's final check).
  local quiet
  quiet=$(tr -d '\r' < "$OUT/ui-$name.txt" | grep -E "^UISIM [^ ]+ [^ ]+ .*(baseline| at [0-9]+,[0-9]+ pt|both agree|backgrounded|held for 2 s|track) begin$" | awk '{print $3}' | paste -sd, -)
  local logrc=0 missing=""
  [[ -f $OUT/ui-$name-camera.jsonl ]] || missing="camera phone"
  [[ -f $OUT/ui-$name-remote.jsonl ]] || missing="${missing:+$missing and }remote"
  if ! tr -d '\r' < "$OUT/ui-$name.txt" | grep -qE "^UISIM [^ ]+ U[CR][0-9]+ "; then
    # Tests without bridge steps (LoupeHit checks the screen only) have nothing to line up in the logs: their own
    # UISIM lines decide (2026-12-17: LoupeHit passed 105 of 105 and was reported FAIL for "0 steps seen").
    echo "log cross-check not applicable: the test has no bridge steps" > "$OUT/ui-$name-check.txt"
  elif [[ $CAMERA_ONLY == 1 && $missing == remote ]]; then
    echo "log cross-check not run: camera-only run (DEVICE_CAMERA_ONLY=1, remote out of reach); the test's own UISIM lines decide" > "$OUT/ui-$name-check.txt"
  elif [[ -n $missing ]]; then
    # A log that could not be copied cannot be cross-checked: say so, as a FAIL, instead of the checker's crash
    # (build 7 device run 2026-12-25 14:09: the iPad was not reachable, FileNotFoundError, empty check file).
    logrc=1
    echo "log cross-check not run: the $missing log was not copied (see the copy-… FAIL line and run.log)" > "$OUT/ui-$name-check.txt"
  else
    python3 -I "$HERE/check-controls-logs.py" "$OUT/ui-$name-camera.window.jsonl" "$OUT/ui-$name-remote.window.jsonl" --since "$since" \
      --expect-quiet "${quiet:-none}" > "$OUT/ui-$name-check.txt" 2>&1
    logrc=$?
  fi
  # A user-simulation test marks every step with a tap on the app's test-step strip, and the operated phone logs
  # "ui test step U… begin". None in its log: no tap reached the strip, so nothing was tested (build 7 device run
  # 2026-12-25: every remote test reported only "0 steps", the strip covered at the iPad's top-left corner).
  if [[ $test == *UserTests/* ]]; then
    local operated="$OUT/ui-$name-camera.window.jsonl"
    [[ $dev == "$R" ]] && operated="$OUT/ui-$name-remote.window.jsonl"
    # (A log that was not copied has its own "copy-… FAIL" line and is not judged here.)
    if [[ -f $operated ]] && ! grep -qE '"event":"ui test step U[CR][0-9]+ begin' "$operated"; then
      local why
      why=$(tr -d '\r' < "$OUT/ui-$name.txt" | grep -m1 -o "strip tap not delivered: .*" | cut -c1-200)
      result "ui-$name" FAIL "strip tap not delivered: no test step reached the app's log${why:+ (${why#strip tap not delivered: })}; $OUT/ui-$name.txt"
      return 1
    fi
  fi
  if [[ $rc -eq 0 && -z $fails && $logrc -eq 0 && $steps -gt 0 ]]; then
    result "ui-$name" PASS "$steps steps; ${summary#*SUMMARY }; $(head -1 "$OUT/ui-$name-check.txt")"
  else
    result "ui-$name" FAIL "$steps steps; ${summary#*SUMMARY }; $(head -1 "$OUT/ui-$name-check.txt"); first FAILs: $(echo "$fails" | head -3 | tr '\n' ' ')"
  fi
}

xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
[[ $CAMERA_ONLY == 1 ]] || xcrun devicectl device install app --device "$R" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
SEED_ENV=(TEST_RUNNER_UISIM_SEED="${UISIM_SEED:-20261211}" TEST_RUNNER_UISIM_MINUTES="${UISIM_MINUTES:-5}")

# 1. Operated on the scope phone; the remote just shows what happens. The last test, LoupeHit: with the loupe on, real
# taps on the top bar, every tab and the shutter must reach them (field report 2026-12-15: the enlarged preview took them
# and the loupe could not be turned off).
[[ $CAMERA_ONLY == 1 ]] || rem remote_watching 5
pairs=(${(f)"$(onesession_pairs ui camera)"})
ui_group "$C" camera "$OUT" ui-session-camera ui_pull_hook $pairs -- $SEED_ENV
for p in $pairs; do uitest_judge "$C" "${${p%%=*}#ui-}" "${p#*=}"; done
# A UI test run ends with the app closed: open it again so the device never idles into auto-lock.
launch "$C" camera -isRemoteMode NO

if [[ $CAMERA_ONLY == 1 ]]; then
  result ui-remote SKIP "camera-only run (DEVICE_CAMERA_ONLY=1): FramingEdit and the remote user tests not run"
  exit 0
fi
# 2. Operated on the remote; the camera phone runs normally. FramingEdit, then sideways first (the operator's usual), then
# upright, then the random session sideways.
# Screen on, as the remote's "camera screen off" step turns it off and on again (a saved screen-off from an earlier part
# would make that step's first tap turn it on instead).
# Scope, as the remote's tests are written for it (∞, − and + on a lockable lens; zoom 1.5×–4×): the camera's ZoomShootScreen
# Setups step loads the list's last configuration when none is in use, "Portrait", a No scope configuration, and the mode
# is saved (iPad Air run 2027-01-01 23:42: "command setups(loadConfiguration “Portrait”)", "[SCOPE_MODE_SWITCH] scope ->
# noScope by=preset"; every remote focus and zoom step then failed, the camera logging "focus set to lens 0.4 refused:
# this camera can't lock a lens position"). The run's settings restore puts the found mode back at the end.
cam camera_running 5 -diagPutBackKeys '{"present":{"cameraScreenDark":false,"scopeMode":"scope"}}'
framing_rc=0
pairs=(${(f)"$(onesession_pairs ui remote)"})
ui_group "$R" remote "$OUT" ui-session-remote ui_pull_hook $pairs -- $SEED_ENV
for p in $pairs; do uitest_judge "$R" "${${p%%=*}#ui-}" "${p#*=}" || { [[ ${p#*=} == FramingEditTests/* ]] && framing_rc=1; }; done
launch "$R" remote -isRemoteMode YES
exit "$framing_rc"
