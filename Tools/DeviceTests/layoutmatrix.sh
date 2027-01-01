#!/bin/zsh
# File: Tools/DeviceTests/layoutmatrix.sh
# Description: The layout matrix on the wired devices (Design/Layout-Matrix.md): LayoutMatrixUITests walks every screen,
#              More… page, sheet, menu and notable state it can reach and checks each for overlapping controls, controls
#              outside the screen (or the pinned 320 x 693 pt frame) and content squeezed into a small scroll box, with a
#              screenshot of each. Camera role on the camera phone, then the remote role on the remote (an iPad: sideways,
#              then upright), each in English and Czech. Afterwards both phones' logs since the start must hold no
#              "layout self-check FAILED", "layout ERROR" or "hit check FAILED" line (the app's own always-on checks).
#              Screenshots are exported from the .xcresult bundles to $OUT/layoutmatrix/<run>/.
#              Results: "layoutmatrix-<role>-<lang>[-<orientation>] PASS|FAIL …" and "layoutmatrix-selfchecks-<role> …".
#              Usage: Tools/DeviceTests/layoutmatrix.sh [--langs "en cs"] [--orientations "sideways upright"] [--fake-camera]
#                     [--roles "camera remote"]
#                     (also a default part of run-all.sh: --only layoutmatrix). Needs "Enable UI Automation" on both.
#              DEVICE_CAMERA_ONLY=1 (remote out of reach): the camera role only, without the remote watching; the remote
#              role is reported SKIP. --roles remote --fake-camera checks the remote role alone against its sample camera
#              (e.g. an iPhone as the remote: JUSTSCOPE_TEST_REMOTE_ID=<iPhone> … --orientations upright).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, layout-matrix)
# Created: 2026-12-25
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
#               --roles and DEVICE_CAMERA_ONLY=1 (the iPads were out of reach for build 9)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build10-verify):
#               the remote role pins the bench's camera (TEST_RUNNER_LINK_PREFER_CAMERA) and fails a "bench camera" check if
#               the remote drives any other (the iPad Air joined another worker's iPhone 13, 2026-12-26); the camera phone
#               drifts on purpose for the remote role (-diagFakeDrift), so the remote's screens show the drift arrow
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, batch fixes):
#               the self-checks also fail on a sheet redrawn with nothing changed ([…_SHEET_REDRAWS] SELF-CHECK FAIL) and on the
#               test strip placed outside the safe area ([TEST_STRIP_OUTSIDE])
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession):
#               one XCTest session per role (ONE-SESSION.md): all languages, then all orientations and languages, in one
#               test-without-building run each (camera-session / remote-session .txt and .xcresult); each combination's
#               part of the output is still written to <name>.txt and judged as before, screenshots exported per test;
#               the UI tests are built once per run (ui_build); ONESESSION=0 runs one session per combination
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): a camera-only run drops the remote role even when --roles names it

source "${0:A:h}/lib.sh"
LANGS="en cs"; ORIENTATIONS="sideways upright"; FAKE=0; ROLES="camera remote"
[[ ${DEVICE_CAMERA_ONLY:-0} == 1 ]] && ROLES=camera
while [[ $# -gt 0 ]]; do
  case $1 in
    --langs) LANGS=$2; shift ;;
    --orientations) ORIENTATIONS=$2; shift ;;
    # The remote against its built-in sample camera (no camera phone connection needed).
    --fake-camera) FAKE=1 ;;
    --roles) ROLES=$2; shift ;;
    *) echo "unknown option $1"; exit 2 ;;
  esac
  shift
done
# A camera-only run never takes the remote role, whatever --roles says (the remote is not touched).
if camera_only && [[ $ROLES == *remote* ]]; then say "layout matrix: remote role dropped ($CAMERA_ONLY_WHY)"; ROLES=${ROLES//remote/}; fi
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
LM="$OUT/layoutmatrix"
mkdir -p "$LM" || exit 1
require_unlocked
say "layout matrix: build UI tests"
ui_build "$LM/build.txt" || { result layoutmatrix FAIL "UI test build failed ($LM/build.txt)"; exit 1; }
[[ $ROLES == *camera* ]] && xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
[[ $ROLES == *remote* ]] && xcrun devicectl device install app --device "$R" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
overall=0
# One XCTest session per role (ONE-SESSION.md): every language and orientation is its own test method
# (testCameraScreens_<lang>, testRemoteScreens_<lang>_<orientation>), so iOS turns automation on once per device, not once
# per combination. ONESESSION=0 runs one session per combination, as before.
export LM_LANGS=$LANGS LM_ORIENTATIONS=$ORIENTATIONS
for l in ${=LANGS}; do [[ $l == (en|cs) ]] || { result layoutmatrix FAIL "language '$l' has no test method (en, cs)"; exit 1; }; done
for o in ${=ORIENTATIONS}; do [[ $o == (sideways|upright) ]] || { result layoutmatrix FAIL "orientation '$o' has no test method (sideways, upright)"; exit 1; }; done

# lm_judge <name> <test id>: the verdict of one combination from its part of the session's output ($LM/<name>.txt,
# written by ui_group), with its screenshots exported from the session's bundle.
lm_judge() {
  local name=$1 test=$2
  local bundle=${UI_BUNDLE[$name]} rc=${UI_RC[$name]}
  say "layout matrix: $name"
  # Screenshots, named by inventory ID (manifest.json maps the exported files to their names), this test's only: the
  # bundle's test identifier is "Class/method()" (xcresulttool refuses it without the brackets).
  if [[ -d $bundle ]]; then
    mkdir -p "$LM/$name-shots"
    xcrun xcresulttool export attachments --path "$bundle" --test-id "$test()" --output-path "$LM/$name-shots" >/dev/null 2>&1 ||
      say "screenshots of $name not exported (xcresulttool export attachments --test-id $test() failed)"
  fi
  local lines fails summary
  lines=$(tr -d '\r' < "$LM/$name.txt" | grep -E "^UISIM LayoutMatrix ")
  fails=$(grep -E " FAIL – " <<< "$lines" | cut -c20-220)
  summary=$(grep -o "SUMMARY .*" <<< "$lines" | tail -1)
  grep -E " (FAIL|WARN|SKIP) – " <<< "$lines" > "$LM/$name-findings.txt"
  if [[ $rc -eq 0 && -z $fails && -n $summary ]]; then
    result "layoutmatrix-$name" PASS "${summary#SUMMARY }; screenshots $LM/$name-shots"
  else
    overall=1
    result "layoutmatrix-$name" FAIL "${summary:-no summary (xcodebuild exit $rc)}; first FAILs: $(echo "$fails" | head -3 | tr '\n' ' ') ($LM/$name-findings.txt)"
  fi
}

# 1. Camera role, with the remote open on the other device (not in a camera-only run).
if [[ $ROLES == *camera* ]]; then
  [[ ${DEVICE_CAMERA_ONLY:-0} == 1 ]] || rem remote_watching 5
  pairs=(${(f)"$(onesession_pairs layoutmatrix camera)"})
  ui_group "$C" camera "$LM" camera-session "" $pairs
  for p in $pairs; do lm_judge "${p%%=*}" "${p#*=}"; done
  launch "$C" camera -isRemoteMode NO
fi

# 2. Remote role, connected to the camera phone (or its sample camera).
if [[ $ROLES == *remote* ]]; then
  # The drift arrow on the remote's screens too: the remote shows the camera phone's reading, so the camera drifts on
  # purpose (-diagFakeDrift, as the camera role's own test launch does). Without it the remote role's badge check was
  # SKIP ("no camera state on the remote") and the badge was in none of its pictures (iPad Air run 2026-12-26).
  [[ $FAKE == 1 ]] || cam camera_running 5 -diagFakeDrift "18,-9" -driftArrow YES
  pairs=(${(f)"$(onesession_pairs layoutmatrix remote)"})
  ui_group "$R" remote "$LM" remote-session "" $pairs -- TEST_RUNNER_UISIM_FAKE_CAMERA=$FAKE TEST_RUNNER_LINK_PREFER_CAMERA="$CAMERA_LINK_NAME"
  for p in $pairs; do lm_judge "${p%%=*}" "${p#*=}"; done
  launch "$R" remote -isRemoteMode YES
else
  result layoutmatrix-remote SKIP "remote role not run (DEVICE_CAMERA_ONLY=1 or --roles camera): a tester build still needs it"
fi

# 3. The app's own layout checks, from the phones' logs since the start of this part.
for side in ${=ROLES}; do
  dev=$C; [[ $side == remote ]] && dev=$R
  if ! pull "$dev" Documents/Diagnostics/log.jsonl "$LM/log-$side.jsonl"; then
    overall=1; result "layoutmatrix-selfchecks-$side" FAIL "log not copied"; continue
  fi
  log_since "$LM/log-$side.jsonl" "$since" > "$LM/log-$side-run.jsonl"
  bad=$(grep -E "layout self-check FAILED|layout ERROR|hit check FAILED|SELF-CHECK FAIL \[[A-Z_]*SHEET_REDRAWS\]|\[TEST_STRIP_OUTSIDE\]" "$LM/log-$side-run.jsonl")
  topbar=$(grep -c "review top bar check PASS" "$LM/log-$side-run.jsonl")
  hits=$(grep -c "hit check PASS" "$LM/log-$side-run.jsonl")
  if [[ -z $bad ]]; then
    result "layoutmatrix-selfchecks-$side" PASS "no layout self-check failure; hit check PASS $hits, review top bar check PASS $topbar"
  else
    overall=1
    echo "$bad" > "$LM/selfchecks-$side-failed.txt"
    result "layoutmatrix-selfchecks-$side" FAIL "$(echo "$bad" | wc -l | tr -d ' ') failure lines, first: $(echo "$bad" | head -1 | grep -o '"event":"[^"]*"' | cut -c1-200) ($LM/selfchecks-$side-failed.txt)"
  fi
done
exit $overall
