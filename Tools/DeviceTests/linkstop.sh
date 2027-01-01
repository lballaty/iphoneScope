#!/bin/zsh
# File: Tools/DeviceTests/linkstop.sh
# Description: Regression for the link crash fixed in 0847b60 (RemoteLink.retire: a session is let go with its delegate
#              cleared first). The camera phone runs; on the remote (UI automation needed there) LinkStopTests connects,
#              chooses ⋯ → "Use this phone as camera" while connected, twice. PASS needs the UI test, the remote's log line
#              "link: stopped while connected to …" and no new crash report on the remote. Any iPhone or iPad can be
#              the remote: JUSTSCOPE_TEST_REMOTE_ID=<id>; an iPad remote is a SKIP (it has no camera role).
#              Usage: run-all.sh part "linkstop" (needs both devices), or alone: Tools/DeviceTests/linkstop.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9)
# Created: 2026-12-26
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession):
#               UI tests built once per run (ui_build); xcui_test waits for the passcode (ONE-SESSION.md)
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): SKIP in a camera-only run (DEVICE_CAMERA_ONLY=1)

source "${0:A:h}/lib.sh"
needs_remote linkstop "the link-stop regression (the remote switches to camera while connected)"
# An iPad is the remote only: its ⋯ menu has no "Use this phone as camera" (RemoteScreen.swift), so the switch this
# test makes cannot happen there. Build 10 runs 1, 2 and 12 (iPad remotes) failed with "menu item not found" and
# 0 stop lines. Reported as SKIP, so a run with an iPhone remote is still needed to cover it.
if xcrun devicectl list devices 2>/dev/null | grep -F "$R" | grep -q "iPad"; then
  result linkstop SKIP "the remote is an iPad, which has no camera role (no ⋯ → Use this phone as camera): needs an iPhone remote"
  exit 0
fi
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "linkstop: build UI tests"
ui_build "$OUT/linkstop-build.txt" ||
  { result linkstop FAIL "UI test build failed ($OUT/linkstop-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$R" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
crashes "$R" > "$OUT/linkstop-crashes-before.txt"
cam camera_running 5
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "linkstop: remote switches to camera while connected (twice)"
xcui_test "$R" "$OUT/ui-linkstop.xcresult" "$OUT/ui-linkstop.txt" LinkStopTests
rc=$?
sleep 10
crashes "$R" > "$OUT/linkstop-crashes-after.txt"
newr=$(comm -13 <(sort "$OUT/linkstop-crashes-before.txt") <(sort "$OUT/linkstop-crashes-after.txt") | wc -l | tr -d ' ')
pull "$R" Documents/Diagnostics/app-log.jsonl "$OUT/linkstop-remote-app-log.jsonl"
stops=$(python3 -I - "$OUT/linkstop-remote-app-log.jsonl" "$since" <<'EOF'
import json, sys
n = 0
try:
    for raw in open(sys.argv[1], encoding="utf-8"):
        try: l = json.loads(raw)
        except ValueError: continue
        if l.get("t", "") >= sys.argv[2] and l.get("ev", "").startswith("link: stopped while connected to"): n += 1
except FileNotFoundError: pass
print(n)
EOF
)
passed=$(grep -c "Test Case .*testSwitchToCameraWhileConnectedDoesNotCrash.* passed" "$OUT/ui-linkstop.txt")
if [[ $rc -eq 0 && $passed -ge 1 && $stops -ge 2 && $newr -eq 0 ]]; then
  result linkstop PASS "2 switches to camera while connected, no crash; $stops 'link: stopped while connected' lines"
else
  result linkstop FAIL "UI test exit $rc (passed $passed); stop lines $stops (want 2); new crash reports on the remote $newr ($OUT/ui-linkstop.txt)"
fi
launch "$R" remote -isRemoteMode YES
