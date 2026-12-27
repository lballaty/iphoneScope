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
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/ui-build.txt" 2>&1 || { result ui-tests FAIL "UI test build failed ($OUT/ui-build.txt)"; exit 1; }

# Devices whose UI automation would not start in this run (their later tests are reported, not run).
typeset -A NO_AUTOMATION

# run_uitest <device> <name> <bundle> <test id> [env assignments…]: one xcodebuild run into ui-<name>.txt and
# <bundle>.xcresult (a retry gets its own bundle: xcodebuild refuses an existing one).
run_uitest() {
  local dev=$1 name=$2 bundle=$3 test=$4; shift 4
  env TEST_RUNNER_UISIM_SEED="${UISIM_SEED:-20261211}" TEST_RUNNER_UISIM_MINUTES="${UISIM_MINUTES:-5}" "$@" \
    xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$dev" \
    -derivedDataPath "$UIDD" -resultBundlePath "$OUT/$bundle.xcresult" test-without-building \
    -only-testing:"DigiScopeUITests/$test" > "$OUT/ui-$name.txt" 2>&1
}

# uitest <device> <name> <test id> [env assignments…]
uitest() {
  local dev=$1 name=$2 test=$3; shift 3
  local since rc
  if [[ -n ${NO_AUTOMATION[$dev]} ]]; then
    result "ui-$name" FAIL "not run: UI automation would not start on this device earlier in this run (${NO_AUTOMATION[$dev]})"
    return 1
  fi
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  say "UI test $name"
  run_uitest "$dev" "$name" "ui-$name" "$test" "$@"
  rc=$?
  # "Timed out while enabling automation mode" (2026-12-17: all five camera tests, then the loupe test passed): iOS
  # was waiting, locked or for its passcode, before allowing automation. Wake the device with the app and try once more.
  if grep -q "enabling automation mode" "$OUT/ui-$name.txt"; then
    say "UI automation did not start on $name; opening the app and trying once more"
    # Not launch(): a locked device refuses the launch, and that must not end the other device's tests.
    xcrun devicectl device process launch --device "$dev" --terminate-existing "$B" -- -diagCapture YES \
      -diagPairGroup "$JUSTSCOPE_TEST_PAIR_GROUP" -isRemoteMode $([[ $dev == "$R" ]] && echo YES || echo NO) >/dev/null 2>&1 || say "the app did not open on $name"
    sleep 15
    since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
    run_uitest "$dev" "$name" "ui-$name-retry" "$test" "$@"
    rc=$?
  fi
  if [[ $test == FramingEditTests/testConnectedRemoteFramingEdit ]]; then
    launch "$dev" "$name" -isRemoteMode YES
    if [[ $rc -eq 0 ]] &&
      grep -Eq 'Test Case .*testConnectedRemoteFramingEdit.* passed' "$OUT/ui-$name.txt" &&
      grep -q 'FRAMING_EDITOR_SAVED_READBACK' "$OUT/ui-$name.txt"; then
      result "ui-$name" PASS "connected camera returned the edited value and fixture removal"
      return 0
    fi
    result "ui-$name" FAIL "connected camera edit/readback gate failed ($OUT/ui-$name.txt)"
    return 1
  fi
  if grep -q "enabling automation mode" "$OUT/ui-$name.txt"; then
    local lock
    lock=$(xcrun devicectl device info lockState --device "$dev" 2>&1 | grep -o "passcodeRequired: [a-z]*")
    NO_AUTOMATION[$dev]="timed out enabling automation mode twice; device ${lock:-lock state unknown}; needs Auto-Lock Never and no passcode, or Settings → Developer → Enable UI Automation"
    result "ui-$name" FAIL "UI automation would not start: ${NO_AUTOMATION[$dev]} ($OUT/ui-$name.txt)"
    return 1
  fi
  local fails steps summary
  steps=$(grep -c "^UISIM .* \(PASS\|FAIL\) –" "$OUT/ui-$name.txt")
  fails=$(grep "^UISIM .* FAIL –" "$OUT/ui-$name.txt" | cut -c1-200)
  summary=$(grep -o "UISIM .* SUMMARY .*" "$OUT/ui-$name.txt" | tail -1)
  # The camera phone executes every step: its log and the remote's must line up.
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/ui-$name-camera.jsonl"
  [[ $CAMERA_ONLY == 1 ]] || pull "$R" Documents/Diagnostics/log.jsonl "$OUT/ui-$name-remote.jsonl"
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
    python3 -I "$HERE/check-controls-logs.py" "$OUT/ui-$name-camera.jsonl" "$OUT/ui-$name-remote.jsonl" --since "$since" \
      --expect-quiet "${quiet:-none}" > "$OUT/ui-$name-check.txt" 2>&1
    logrc=$?
  fi
  # A user-simulation test marks every step with a tap on the app's test-step strip, and the operated phone logs
  # "ui test step U… begin". None in its log: no tap reached the strip, so nothing was tested (build 7 device run
  # 2026-12-25: every remote test reported only "0 steps", the strip covered at the iPad's top-left corner).
  if [[ $test == *UserTests/* ]]; then
    local operated="$OUT/ui-$name-camera.jsonl"
    [[ $dev == "$R" ]] && operated="$OUT/ui-$name-remote.jsonl"
    # (A log that was not copied has its own "copy-… FAIL" line and is not judged here.)
    if [[ -f $operated ]] && ! log_since "$operated" "$since" | grep -qE '"event":"ui test step U[CR][0-9]+ begin'; then
      local why
      why=$(tr -d '\r' < "$OUT/ui-$name.txt" | grep -m1 -o "strip tap not delivered: .*" | cut -c1-200)
      result "ui-$name" FAIL "strip tap not delivered: no test step reached the app's log${why:+ (${why#strip tap not delivered: })}; $OUT/ui-$name.txt"
      launch "$dev" "$name" -isRemoteMode $([[ $dev == "$R" ]] && echo YES || echo NO)
      return 1
    fi
  fi
  if [[ $rc -eq 0 && -z $fails && $logrc -eq 0 && $steps -gt 0 ]]; then
    result "ui-$name" PASS "$steps steps; ${summary#*SUMMARY }; $(head -1 "$OUT/ui-$name-check.txt")"
  else
    result "ui-$name" FAIL "$steps steps; ${summary#*SUMMARY }; $(head -1 "$OUT/ui-$name-check.txt"); first FAILs: $(echo "$fails" | head -3 | tr '\n' ' ')"
  fi
  # A UI test run ends with the app closed: open it again so the device never idles into auto-lock.
  launch "$dev" "$name" -isRemoteMode $([[ $dev == "$R" ]] && echo YES || echo NO)
}

xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
[[ $CAMERA_ONLY == 1 ]] || xcrun devicectl device install app --device "$R" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1

# 1. Operated on the scope phone; the remote just shows what happens.
[[ $CAMERA_ONLY == 1 ]] || rem remote_watching 5
for t in FocusExposureColour ZoomShootScreen HumanMistakes EmptyAreas RandomSession; do
  uitest "$C" "camera-$t" "CameraPhoneUserTests/test$t"
done
# With the loupe on, real taps on the top bar, every tab and the shutter must reach them (field report 2026-12-15:
# the enlarged preview took them and the loupe could not be turned off).
uitest "$C" "camera-LoupeHit" "LoupeHitTests/testControlsReactWithLoupeOnEverywhere"

if [[ $CAMERA_ONLY == 1 ]]; then
  result ui-remote SKIP "camera-only run (DEVICE_CAMERA_ONLY=1): FramingEdit and the remote user tests not run"
  exit 0
fi
# 2. Operated on the remote; the camera phone runs normally. Sideways first (the operator's usual), then upright.
# Screen on, as the remote's "camera screen off" step turns it off and on again (a saved screen-off from an earlier part
# would make that step's first tap turn it on instead).
cam camera_running 5 -diagPutBackKeys '{"present":{"cameraScreenDark":false}}'
framing_rc=0
uitest "$R" remote-sideways-FramingEdit "FramingEditTests/testConnectedRemoteFramingEdit" || framing_rc=1
for o in sideways upright; do
  for t in FocusExposureColour ZoomShootScreen HumanMistakes EmptyAreas; do
    uitest "$R" "remote-$o-$t" "RemoteUserTests/test$t" TEST_RUNNER_UISIM_ORIENTATION=$o
  done
done
uitest "$R" "remote-sideways-RandomSession" "RemoteUserTests/testRandomSession" TEST_RUNNER_UISIM_ORIENTATION=sideways
exit "$framing_rc"
