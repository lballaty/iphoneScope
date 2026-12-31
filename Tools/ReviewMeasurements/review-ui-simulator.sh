#!/bin/zsh
# File: Tools/ReviewMeasurements/review-ui-simulator.sh
# Description: Runs the review module's UI tests (DigiScopeUITests/ReviewModuleTests) on disposable simulators:
#              an iPhone (screen pinned to 320 x 693 pt, Display Zoom) and an iPad. For each: creates a simulator
#              with a short name (MCPeerID limit 63 bytes), boots it, adds the synthetic photos from MakeTestPhotos,
#              grants Photos access, runs the tests, prints "review-ui <device> PASS|FAIL", then shuts the
#              simulator down and deletes it (also on failure or Ctrl-C).
#              Usage (from anywhere): Tools/ReviewMeasurements/review-ui-simulator.sh [runtime id]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
# Created: 2026-12-14
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02): also runs
#               ReviewWiringTests (photo icon per "Save photos on", arriving, a photo just taken)
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05): also runs
#               ConnectorSelfTests (the local connector's read tools against the real PhotoKit code)
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): also runs
#               ConnectorScreenTests (assistants screen, approval card); their screenshots go to $OUT/shots
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a5c95f3297497ca6c, E8): REVIEW_UI_ONLY runs only the named tests (e.g. the Stretch layout tests)

HERE="${0:A:h}"
ROOT="${HERE:h:h}"
RUNTIME=${1:-$(xcrun simctl list runtimes | awk '/^iOS/ {id=$NF} END {print id}')}
OUT=${OUT:-$(mktemp -d /tmp/review-ui.XXXXXX)}
mkdir -p "$OUT" || exit 2
BUNDLE=$(xcodebuild -project "$ROOT/DigiScope.xcodeproj" -scheme DigiScope -showBuildSettings 2>/dev/null | awk '$1 == "PRODUCT_BUNDLE_IDENTIFIER" {print $3; exit}')
created=()
cleanup() {
  for id in $created; do
    xcrun simctl shutdown "$id" >/dev/null 2>&1
    xcrun simctl delete "$id" && print "deleted simulator $id"
  done
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

deps=()
for f in SetupRecord PhotoNamePattern CaptureGeo ImageMotionMeter PhotoTools PictureFilter HazeFilter EdgeProtection DiagnosticsText; do deps+="$ROOT/DigiScope/$f.swift"; done
xcrun swiftc -O -o "$OUT/make-review-photos" "$HERE/MakeTestPhotos/main.swift" $deps || exit 2
"$OUT/make-review-photos" "$OUT/photos" || exit 2

# REVIEW_UI_ONLY="DigiScopeUITests/ReviewModuleTests/testZZStretchFitsInCzech …" runs only those tests (each must print
# its REVIEWUI PASS line); otherwise the four classes, at least 10 passes.
if [[ -n ${REVIEW_UI_ONLY:-} ]]; then
  ONLY=""; for t in ${=REVIEW_UI_ONLY}; do ONLY+=" -only-testing:$t"; done; MIN_PASS=${#${=REVIEW_UI_ONLY}}
else
  ONLY="-only-testing:DigiScopeUITests/ReviewModuleTests -only-testing:DigiScopeUITests/ReviewWiringTests -only-testing:DigiScopeUITests/ConnectorSelfTests -only-testing:DigiScopeUITests/ConnectorScreenTests"
  MIN_PASS=10
fi
rc=0
for type in "iPhone 16e" "iPad (A16)"; do
  name="b6review ${type//[()]/}"
  id=$(xcrun simctl create "$name" "$type" "$RUNTIME") || { rc=1; continue; }
  created+=$id
  print "created simulator $name ($id), runtime $RUNTIME, app $BUNDLE"
  xcrun simctl boot "$id" || { rc=1; continue; }
  xcrun simctl bootstatus "$id" >/dev/null
  xcrun simctl addmedia "$id" "$OUT"/photos/*.jpg || { rc=1; continue; }
  xcrun simctl privacy "$id" grant photos "$BUNDLE"
  log="$OUT/${name// /-}.log"
  TEST_RUNNER_CONNECTOR_SHOTS="$OUT/shots" xcodebuild -project "$ROOT/DigiScope.xcodeproj" -scheme DigiScopeUITests -configuration Debug \
    -destination "platform=iOS Simulator,id=$id" -derivedDataPath "${UIDD:-$OUT/DerivedData}" \
    -resultBundlePath "$OUT/${name// /-}.xcresult" -parallel-testing-enabled NO \
    ${=ONLY} test > "$log" 2>&1
  r=$?
  grep -E "REVIEWUI|CONNECTORSELFTEST|CONNECTORSHOT|error:|Test Case .*(passed|failed)|\*\* TEST" "$log" | sed 's/^/  /' | sort -u
  if [[ $r -eq 0 ]] && [[ $(grep -c "REVIEWUI .* PASS" "$log") -ge $MIN_PASS ]]; then print "review-ui $type PASS ($log)"; else print "review-ui $type FAIL ($log)"; rc=1; fi
  # Keep the app's always-on log for correlation before the simulator is deleted.
  data=$(xcrun simctl get_app_container "$id" "$BUNDLE" data 2>/dev/null)
  [[ -d "$data/Documents/Diagnostics" ]] && cp -R "$data/Documents/Diagnostics" "$OUT/${name// /-}-Diagnostics" &&
    print "  app log kept: $OUT/${name// /-}-Diagnostics ($(grep -rh 'review:' "$OUT/${name// /-}-Diagnostics" | grep -c 'lvl\":\"error') review error line(s))"
  xcrun simctl shutdown "$id" >/dev/null 2>&1
done
exit $rc
