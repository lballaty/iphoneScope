#!/bin/zsh
# File: Tools/DeviceTests/mergeexposures.sh
# Description: Merge exposures (experimental) on the camera phone, with the UI test in
#              DigiScopeUITests/MergeExposuresDeviceTests.swift: a bracket of three test photos at -2, 0 and +2 EV, ticked
#              in Review, merged (reference beside the merge) and saved at full resolution as a new test photo. Then the
#              app log must hold the merge's own lines: the three inputs, both alignments, the preview, the save and
#              "merge: save check ok" (the saved photo read back with its provenance). The new photos are test photos
#              (TEST_ names, the justScope Tests album, recorded in test-photo-ids.txt); nothing is deleted. The log lines
#              and the test's screenshots stay in the results folder. Camera phone only (DEVICE_CAMERA_ONLY=1 runs it too).
#              Usage: run-all.sh part "mergeexposures", or alone: Tools/DeviceTests/mergeexposures.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures)
# Created: 2026-12-26

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "mergeexposures: build UI tests"
xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
  -derivedDataPath "$UIDD" build-for-testing > "$OUT/mergeexposures-build.txt" 2>&1 ||
  { result mergeexposures FAIL "UI test build failed ($OUT/mergeexposures-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "mergeexposures: UI test (bracket -2/0/+2 EV, merge, save)"
xcui_test "$C" "$OUT/ui-mergeexposures.xcresult" "$OUT/ui-mergeexposures.txt" MergeExposuresDeviceTests
rc=$?
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/mergeexposures-app-log.jsonl"
# The bracket itself (kept by the app in test runs), for the Mac check on real photos:
#   MERGE_CHECK_INPUTS=$OUT/merge-inputs <check binary> <output folder>
mkdir -p "$OUT/merge-inputs"
for i in 1 2 3; do pull "$C" Documents/Diagnostics/merge-inputs/input-$i.heic "$OUT/merge-inputs/input-$i.heic"; done
python3 -I - "$OUT/mergeexposures-app-log.jsonl" "$since" "$OUT/mergeexposures-merge-lines.txt" > "$OUT/mergeexposures-logs.txt" <<'EOF'
import json, sys
path, since, keep = sys.argv[1:4]
evs = []
try:
    for raw in open(path, encoding="utf-8"):
        try: l = json.loads(raw)
        except ValueError: continue
        if l.get("t", "") >= since: evs.append((l.get("t", ""), l.get("ev", "")))
except FileNotFoundError:
    print("FAIL app log not copied"); sys.exit(0)
merge = [f"{t} {e}" for t, e in evs if e.startswith("review: merge:") or e.startswith("review: select: merge")]
open(keep, "w", encoding="utf-8").write("\n".join(merge) + "\n")
lines = [e for _, e in evs]
need = {"3 inputs": sum(1 for e in lines if e.startswith("review: merge: input ")) >= 3,
        "2 alignments": sum(1 for e in lines if e.startswith("review: merge: align photo ")) >= 2,
        "preview shown": any(e.startswith("review: merge: preview shown") for e in lines),
        "saved": any(e.startswith("review: merge: saved ") for e in lines),
        "save check ok": any(e.startswith("review: merge: save check ok") for e in lines)}
bad = [e for e in lines if e.startswith("review: merge:") and ("FAILED" in e or "refused" in e)]
missing = [k for k, ok in need.items() if not ok]
if missing or bad:
    print("FAIL missing: " + (", ".join(missing) or "none") + ("; " + bad[0] if bad else ""))
else:
    print(f"PASS merge lines logged ({len(merge)} lines)")
EOF
passed=$(grep -c "Test Case .*MergeExposuresDeviceTests.* passed" "$OUT/ui-mergeexposures.txt")
failed=$(grep -c "Test Case .*MergeExposuresDeviceTests.* failed" "$OUT/ui-mergeexposures.txt")
logs=$(tail -1 "$OUT/mergeexposures-logs.txt")
if [[ $rc -eq 0 && $failed -eq 0 && $passed -eq 1 && $logs == PASS* ]]; then
  result mergeexposures PASS "bracket merged and saved; log: ${logs#PASS } ($OUT/mergeexposures-merge-lines.txt)"
else
  why=$(grep -m2 -o "error: .*" "$OUT/ui-mergeexposures.txt" | cut -c1-200 | tr '\n' ' ')
  result mergeexposures FAIL "exit $rc, $passed passed, $failed failed; log: $logs; $why ($OUT/ui-mergeexposures.txt)"
fi
launch "$C" camera -isRemoteMode NO
