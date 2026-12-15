#!/bin/zsh
# File: Tools/DeviceTests/capture-location-simulators.sh
# Description: "Record location and direction" (CaptureGeo) on fresh, disposable simulators, one booted at a time:
#              iPhone 12, 13, 15, 11-inch M4 iPad Air, 12.9-inch 6th-gen iPad Pro (8 GB), iOS 26.3. For each: the
#              in-app geo check (-diagGeoCheck) with location permission denied, allowed without a position, and
#              allowed with a simulated position (saved to Photos); the photo and timelapse it leaves read back on
#              the Mac with exiftool; the simulator's Photos library checked for the item's location; then, in a fresh
#              app container (reinstalled), the UI tests of the switch (LocationSettingTests) and the existing simulator compatibility tests. Each
#              simulator is created for this run, shut down and deleted after it. Simulators cannot check real GPS,
#              compass or lens direction: those are physical checks (Design/Capture-Location-And-Direction.md).
#              Usage: Tools/DeviceTests/capture-location-simulators.sh [model ...]   (default: all five)
#              iPads run the remote role only (an iPad is never the camera in justScope): camera-phone checks are
#              written as OUT-OF-SCOPE, and the UI run is the remote location switch (shown, round trip), the sample
#              remote's layout and bridge readback, and on the M4 iPad Air the remote RAW notices and framing editor.
#              Env: OUT (results folder), KEEP_SIMULATORS=1 (do not delete), REGRESSION_MODELS (";"-separated models
#              that also run the existing RAWAvailabilityTests and FramingEditTests; default iPhone 13 and the M4 iPad Air).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-13-worker-d03fd7-02)
# Created: 2026-12-13

set -u
HERE="${0:A:h}"
ROOT="${HERE:h:h}"
OUT=${OUT:-$(mktemp -d /tmp/justscope-capturelocation.XXXXXX)}
DD=${DD:-$OUT/DerivedData}
RUNTIME=com.apple.CoreSimulator.SimRuntime.iOS-26-3
# Kept short: the app's link uses the device name as its peer name, and iOS refuses one over 63 bytes
# (a 70-byte simulator name crashed the app at launch, 2026-12-13). Checked below.
NAME_PREFIX="iphonescope d03fd7 geo"
# A public place west of Greenwich (negative longitude): Royal Observatory, Greenwich.
LAT=51.476852
LON=-0.000500
typeset -A TYPES
TYPES=(
  "iPhone 12" com.apple.CoreSimulator.SimDeviceType.iPhone-12
  "iPhone 13" com.apple.CoreSimulator.SimDeviceType.iPhone-13
  "iPhone 15" com.apple.CoreSimulator.SimDeviceType.iPhone-15
  "iPad Air 11-inch (M4)" com.apple.CoreSimulator.SimDeviceType.iPad-Air-11-inch-M4
  "iPad Pro 12.9-inch (6th gen)" com.apple.CoreSimulator.SimDeviceType.iPad-Pro-12-9-inch-6th-generation-8GB
)
ORDER=("iPhone 12" "iPhone 13" "iPhone 15" "iPad Air 11-inch (M4)" "iPad Pro 12.9-inch (6th gen)")
(( $# > 0 )) && ORDER=("$@")
REGRESSION_MODELS=${REGRESSION_MODELS:-"iPhone 13;iPad Air 11-inch (M4)"}
RESULTS="$OUT/results.txt"
mkdir -p "$OUT"
: > "$RESULTS"
result() { print -r -- "$*" | tee -a "$RESULTS"; }

print "results in $OUT"
xcodebuild -project "$ROOT/DigiScope.xcodeproj" -scheme DigiScopeUITests -configuration Debug \
  -destination 'generic/platform=iOS Simulator' -derivedDataPath "$DD" build-for-testing > "$OUT/build.log" 2>&1 \
  || { result "build FAIL ($OUT/build.log)"; exit 1; }
APP="$DD/Build/Products/Debug-iphonesimulator/DigiScope.app"
BUNDLE=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")
result "build PASS ($BUNDLE)"

current=""
cleanup() {
  [[ -n $current ]] || return
  xcrun simctl shutdown "$current" >/dev/null 2>&1
  [[ ${KEEP_SIMULATORS:-0} == 1 ]] || xcrun simctl delete "$current" >/dev/null 2>&1
  current=""
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# geo_check <udid> <phase> <dir> [extra args…]: launches the check and waits for its verdict.
geo_check() {
  local udid=$1 phase=$2 dir=$3; shift 3
  local data verdict=""
  xcrun simctl launch --terminate-running-process "$udid" "$BUNDLE" -diagCapture YES -isRemoteMode NO \
    -diagGeoCheck "$phase" "$@" > /dev/null || { print "launch failed"; return 1; }
  data=$(xcrun simctl get_app_container "$udid" "$BUNDLE" data)
  for _ in {1..90}; do
    sleep 1
    verdict=$(cat "$data"/Documents/Diagnostics/*.jsonl 2>/dev/null | grep -o "geo check: [A-Z0-9 ]*\(PASS\|FAILED\) ($phase)" | tail -1)
    [[ -n $verdict ]] && break
  done
  xcrun simctl terminate "$udid" "$BUNDLE" >/dev/null 2>&1
  # This phase's lines only (the log keeps earlier launches), parsed as JSON so quotes survive.
  cat "$data"/Documents/Diagnostics/*.jsonl 2>/dev/null | python3 -c '
import json, sys
phase = sys.argv[1]
lines = []
for raw in sys.stdin:
    try: e = json.loads(raw).get("event", "")
    except ValueError: continue
    if not e.startswith("geo check:"): continue
    if e == "geo check: start (%s)" % phase: lines = []
    lines.append(e)
print("\n".join(lines))' "$phase" > "$dir/geo-check-$phase.txt"
  [[ $verdict == "geo check: ALL PASS ($phase)" ]]
}

for model in "${ORDER[@]}"; do
  type=${TYPES[$model]:-}
  [[ -n $type ]] || { result "$model FAIL unknown model"; continue; }
  dir="$OUT/${model// /-}"
  mkdir -p "$dir"
  simname="$NAME_PREFIX $model"
  (( ${#simname} <= 63 )) || { result "$model FAIL simulator name over 63 bytes ($simname)"; continue; }
  current=$(xcrun simctl create "$simname" "$type" "$RUNTIME") || { result "$model FAIL create"; current=""; continue; }
  xcrun simctl boot "$current" && xcrun simctl bootstatus "$current" -b > /dev/null || { result "$model FAIL boot"; cleanup; continue; }
  xcrun simctl install "$current" "$APP" || { result "$model FAIL install"; cleanup; continue; }
  xcrun simctl privacy "$current" grant photos-add "$BUNDLE" > /dev/null

  if [[ $model == iPad* ]]; then
    # justScope on an iPad is a remote only (ContentView): the camera-phone checks do not apply there.
    for part in geo-denied geo-nofix geo-fix exif-readback video-location photos-item-location setting-restored; do
      result "$model $part OUT-OF-SCOPE (iPad is a remote only; camera-phone check)"
    done
  else
  xcrun simctl privacy "$current" revoke location "$BUNDLE" > /dev/null
  xcrun simctl location "$current" clear > /dev/null 2>&1
  geo_check "$current" denied "$dir" && result "$model geo-denied PASS" || result "$model geo-denied FAIL ($dir/geo-check-denied.txt)"

  xcrun simctl privacy "$current" grant location "$BUNDLE" > /dev/null
  geo_check "$current" nofix "$dir" && result "$model geo-nofix PASS" || result "$model geo-nofix FAIL ($dir/geo-check-nofix.txt)"

  xcrun simctl location "$current" set "$LAT,$LON" > /dev/null
  geo_check "$current" fix "$dir" -diagGeoExpect "$LAT,$LON" -diagGeoCheckSave YES \
    && result "$model geo-fix PASS" || result "$model geo-fix FAIL ($dir/geo-check-fix.txt)"

  data=$(xcrun simctl get_app_container "$current" "$BUNDLE" data)
  cp "$data"/Documents/Diagnostics/geo-check/*.heic "$data"/Documents/Diagnostics/geo-check/*.mov "$dir"/ 2>/dev/null
  # exiftool on the files the app made (standard tags only; coordinates go to the result folder, not the log).
  exiftool -n -s -GPSLatitude -GPSLongitude -GPSAltitude -GPSImgDirection -GPSHPositioningError -XMP-digiscope:all \
    "$dir/photo-fix.heic" > "$dir/exif-photo-fix.txt" 2>&1
  exiftool -n -s -GPSLatitude -GPSLongitude "$dir/photo-denied.heic" > "$dir/exif-photo-denied.txt" 2>&1
  exiftool -n -s -Keys:GPSCoordinates -Keys:LocationAccuracyHorizontal "$dir/timelapse-fix.mov" > "$dir/exif-video-fix.txt" 2>&1
  python3 - "$dir/exif-photo-fix.txt" "$dir/exif-photo-denied.txt" "$LAT" "$LON" <<'PY' && result "$model exif-readback PASS" || result "$model exif-readback FAIL ($dir/exif-photo-fix.txt)"
import sys
fix = dict(l.split(":", 1) for l in open(sys.argv[1]) if ":" in l)
fix = {k.strip(): v.strip() for k, v in fix.items()}
denied = open(sys.argv[2]).read()
lat, lon = float(sys.argv[3]), float(sys.argv[4])
ok = abs(float(fix.get("GPSLatitude", "nan")) - lat) < 1e-5 and abs(float(fix.get("GPSLongitude", "nan")) - lon) < 1e-5
ok = ok and "GPSLatitude" not in denied
sys.exit(0 if ok else 1)
PY
  grep -q "GPSCoordinates" "$dir/exif-video-fix.txt" && result "$model video-location PASS" || result "$model video-location FAIL ($dir/exif-video-fix.txt)"
  # The simulator's Photos library: the saved items carry the location (Photos.sqlite, read only).
  db="$HOME/Library/Developer/CoreSimulator/Devices/$current/data/Media/PhotoData/Photos.sqlite"
  sleep 3
  rows=$(sqlite3 -readonly "$db" "SELECT ZKIND, ROUND(ZLATITUDE,5), ROUND(ZLONGITUDE,5) FROM ZASSET WHERE ZTRASHEDSTATE=0 ORDER BY Z_PK DESC LIMIT 2;" 2>&1)
  print -r -- "$rows" > "$dir/photos-library.txt"
  python3 - "$dir/photos-library.txt" "$LAT" "$LON" <<'PY' && result "$model photos-item-location PASS" || result "$model photos-item-location FAIL ($dir/photos-library.txt)"
import sys
rows = [l.split("|") for l in open(sys.argv[1]).read().split() if "|" in l]
lat, lon = float(sys.argv[2]), float(sys.argv[3])
kinds = {r[0] for r in rows if abs(float(r[1]) - lat) < 1e-4 and abs(float(r[2]) - lon) < 1e-4}
sys.exit(0 if {"0", "1"} <= kinds else 1)   # 0 photo, 1 video
PY

  # The geo checks must leave the user's setting as found (off on a fresh install) before anything else runs.
  saved=$(xcrun simctl spawn "$current" defaults read "$BUNDLE" recordLocationInPhotos 2>/dev/null)
  [[ -z $saved || $saved == 0 ]] && result "$model setting-restored PASS" || result "$model setting-restored FAIL (recordLocationInPhotos=$saved after the geo checks)"

  # UI phase in a fresh app container (lead 2026-12-13 14:29): the evidence above is saved, then the app and
  # its data are removed and installed again, so nothing the diagnostics phase did can reach the UI tests.
  xcrun simctl uninstall "$current" "$BUNDLE" && xcrun simctl install "$current" "$APP" \
    && result "$model fresh-container PASS" || result "$model fresh-container FAIL (reinstall)"
  xcrun simctl privacy "$current" grant photos-add "$BUNDLE" > /dev/null
  fi
  # UI: the switch asks iOS's question, so start from "not asked".
  xcrun simctl privacy "$current" reset location "$BUNDLE" > /dev/null
  # Expected on a simulator: LocationSettingTests 2 + SimulatorCompatibilityTests 3; regression models add
  # RAWAvailabilityTests 3 (one skips on iPad by design) + FramingEditTests 3 (the 4th is device-only).
  if [[ $model == iPad* ]]; then
    # Remote role only (lead 2026-12-13 14:46): the remote location switch and its round trip, the sample-remote
    # layout and bridge readback; on the regression iPad also the remote RAW notices and the framing editor.
    # Camera-role tests are out of scope on iPad and not run.
    suites=(-only-testing:DigiScopeUITests/LocationSettingTests/testRemoteShowsLocationSwitch
            -only-testing:DigiScopeUITests/LocationSettingTests/testRemoteLocationSwitchRoundTrip
            -only-testing:DigiScopeUITests/SimulatorCompatibilityTests/testSampleRemoteLayoutAndRotation
            -only-testing:DigiScopeUITests/SimulatorCompatibilityTests/testSampleRemoteBridgeReadback)
    expected=4
    if [[ ";$REGRESSION_MODELS;" == *";$model;"* ]]; then
      suites+=(-only-testing:DigiScopeUITests/RAWAvailabilityTests/testStackAndBurstExplainRAWAndKeepBuild4BurstControls
               -only-testing:DigiScopeUITests/RAWAvailabilityTests/testSingleExplainsWhenConnectedCameraDoesNotSupportRAW
               -only-testing:DigiScopeUITests/FramingEditTests)
      expected=9
    fi
    for t in LocationSettingTests/testCameraPhoneLocationSwitchAsksOnceAndStaysIndependent SimulatorCompatibilityTests/testCameraLayoutAndSetupRoundTrip \
             RAWAvailabilityTests/testSupportedSingleStillOffersTheSwitch; do
      result "$model ui $t OUT-OF-SCOPE (camera role; iPad is a remote only)"
    done
  else
  suites=(-only-testing:DigiScopeUITests/LocationSettingTests/testCameraPhoneLocationSwitchAsksOnceAndStaysIndependent
          -only-testing:DigiScopeUITests/LocationSettingTests/testRemoteShowsLocationSwitch
          -only-testing:DigiScopeUITests/SimulatorCompatibilityTests)
  expected=5
  if [[ ";$REGRESSION_MODELS;" == *";$model;"* ]]; then
    suites+=(-only-testing:DigiScopeUITests/RAWAvailabilityTests -only-testing:DigiScopeUITests/FramingEditTests)
    expected=11
  fi
  fi
  xcodebuild -project "$ROOT/DigiScope.xcodeproj" -scheme DigiScopeUITests -configuration Debug \
    -destination "platform=iOS Simulator,id=$current" -derivedDataPath "$DD" -resultBundlePath "$dir/ui.xcresult" \
    -parallel-testing-enabled NO test-without-building \
    "${suites[@]}" > "$dir/ui.log" 2>&1
  rc=$?
  # Judged from the result bundle, not the console: XCTest's exit status, the expected number of tests, and
  # each skipped test named with its reason.
  if [[ ! -d "$dir/ui.xcresult" ]]; then
    result "$model ui FAIL no result bundle (exit $rc, $dir/ui.log)"
  else
    xcrun xcresulttool get test-results summary --path "$dir/ui.xcresult" --compact > "$dir/ui-summary.json" 2>&1
    xcrun xcresulttool get test-results tests --path "$dir/ui.xcresult" --compact > "$dir/ui-tests.json" 2>&1
    python3 - "$dir/ui-summary.json" "$dir/ui-tests.json" "$expected" "$rc" "$model" <<'PY2' | tee -a "$RESULTS"
import json, sys
summary = json.load(open(sys.argv[1])); tests = json.load(open(sys.argv[2]))
expected, rc, model = int(sys.argv[3]), int(sys.argv[4]), sys.argv[5]
total, passed = summary.get("totalTestCount", 0), summary.get("passedTests", 0)
failed, skipped = summary.get("failedTests", 0), summary.get("skippedTests", 0)
cases = []
def walk(node):
    if node.get("nodeType") == "Test Case":
        reason = " ".join(c.get("name", "") for c in node.get("children", []) if c.get("nodeType") in ("Failure Message", "Skip Reason"))
        cases.append((node.get("result"), node.get("name"), reason))
    for child in node.get("children", []): walk(child)
for root in tests.get("testNodes", []): walk(root)
for result, name, reason in cases:
    print(f"    {result:8} {name}" + (f" — {reason}" if reason and result != "Passed" else ""))
ok = rc == 0 and failed == 0 and total == expected and passed + skipped == total and summary.get("result") == "Passed"
print(f"{model} ui {'PASS' if ok else 'FAIL'} xcodebuild exit {rc}, {total} of {expected} expected tests: {passed} passed, {failed} failed, {skipped} skipped (result bundle {summary.get('result')})")
PY2
  fi
  print -r -- "$model: $(xcrun simctl list devices | grep "$current" | sed 's/^ *//')" >> "$OUT/simulators.txt"
  cleanup
done
print -r -- "revision $(git -C "$ROOT" rev-parse HEAD)$(git -C "$ROOT" status --porcelain | grep -q . && print ' (DIRTY)')" >> "$RESULTS"
grep -q "FAIL\|DIRTY" "$RESULTS" && { print "SOME FAILED ($RESULTS)"; exit 1; }
print "ALL PASS ($RESULTS)"
