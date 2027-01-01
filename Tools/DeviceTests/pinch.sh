#!/bin/zsh
# File: Tools/DeviceTests/pinch.sh
# Description: Pinch on the live picture (operator 2026-12-18), on the camera phone and then on the remote (iPad):
#              the on-screen test PinchUserTests spreads two fingers on the picture and then pinches them; the app log
#              must show a two-finger zoom up and then down ("touch: two-finger pinch zoom a → b (camera phone|remote)"),
#              and for the remote the camera phone must have received the zoom commands. Three-finger
#              focus cannot be made by XCUITest: checked by hand (manual playbook) and on the Mac (PinchMappingCheck).
#              The suite's settings backup puts the zoom back afterwards.
#              Usage: Tools/DeviceTests/run-all.sh --only "script:$PWD/Tools/DeviceTests/pinch.sh"
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-18)
# Created: 2026-12-18
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: the camera phone's pinch alone, pinch-remote SKIP

source "${0:A:h}/lib.sh"
require_unlocked
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/pinch-build.txt" 2>&1 || { result pinch FAIL "UI test build failed ($OUT/pinch-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
camera_only || xcrun devicectl device install app --device "$R" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1

# zoom_lines <since> <log> <phone>: the two-finger pinch lines of that phone since then, and PASS when the first goes
# up and the second down.
zoom_verdict() {
  python3 -I -c 'import json,re,sys
since, path, phone = sys.argv[1:4]
v=[]
for line in open(path, encoding="utf-8"):
    try: x=json.loads(line)
    except ValueError: continue
    e=x.get("ev","")
    if x.get("t","") >= since and e.startswith("touch: two-finger pinch") and e.endswith("("+phone+")"):
        m=re.search(r"zoom ([0-9.]+) → ([0-9.]+)", e)
        if m: v.append((float(m.group(1)), float(m.group(2))))
ok=len(v)>=2 and v[0][1]>v[0][0]*1.3 and v[1][1]<v[1][0]
print(("PASS" if ok else "FAIL")+" "+("; ".join(f"{a:.2f}→{b:.2f}" for a,b in v) or "none"))' "$@"
}

# 1. On the camera phone's own picture.
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
say "UI test pinch on the camera phone"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$C" \
  -derivedDataPath "$UIDD" -resultBundlePath "$OUT/ui-pinch.xcresult" test-without-building \
  -only-testing:DigiScopeUITests/PinchUserTests/testTwoFingerPinchZoomsInAndOut > "$OUT/ui-pinch.txt" 2>&1
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/pinch-camera-app-log.jsonl"
verdict=$(zoom_verdict "$since" "$OUT/pinch-camera-app-log.jsonl" "camera phone")
if [[ $rc -eq 0 && $verdict == PASS* ]]; then
  result pinch PASS "two-finger pinch on the camera phone zoomed in and out (${verdict#PASS })"
else
  result pinch FAIL "UI test exit $rc$(grep -q 'enabling automation mode' "$OUT/ui-pinch.txt" && print ' (UI automation would not start)'); zoom lines: ${verdict#* }"
fi

# 2. On the remote's picture: the remote logs the pinch, and the camera phone must have received the zoom.
if camera_only; then
  remote_half_skip pinch-remote "the pinch on the remote's picture"
  launch "$C" camera -isRemoteMode NO
  exit 0
fi
cam pinch_camera_for_remote 8
since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
say "UI test pinch on the remote"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$R" \
  -derivedDataPath "$UIDD" -resultBundlePath "$OUT/ui-pinch-remote.xcresult" test-without-building \
  -only-testing:DigiScopeUITests/PinchUserTests/testTwoFingerPinchOnTheRemote > "$OUT/ui-pinch-remote.txt" 2>&1
rc=$?
pull "$R" Documents/Diagnostics/app-log.jsonl "$OUT/pinch-remote-app-log.jsonl"
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/pinch-camera-after-remote-app-log.jsonl"
verdict=$(zoom_verdict "$since" "$OUT/pinch-remote-app-log.jsonl" "remote")
received=$(python3 -I -c 'import json,sys
n=0
for line in open(sys.argv[2], encoding="utf-8"):
    try: x=json.loads(line)
    except ValueError: continue
    if x.get("t","") >= sys.argv[1] and x.get("ev","").startswith("link received") and "zoom" in x.get("ev","").lower(): n+=1
print(n)' "$since" "$OUT/pinch-camera-after-remote-app-log.jsonl")
if [[ $rc -eq 0 && $verdict == PASS* && $received -gt 0 ]]; then
  result pinch-remote PASS "two-finger pinch on the remote zoomed in and out (${verdict#PASS }); camera phone received $received zoom command(s)"
else
  result pinch-remote FAIL "UI test exit $rc$(grep -q 'enabling automation mode' "$OUT/ui-pinch-remote.txt" && print ' (UI automation would not start)'); remote zoom lines: ${verdict#* }; zoom commands at the camera phone: $received"
fi
launch "$C" camera -isRemoteMode NO
launch "$R" remote -isRemoteMode YES
