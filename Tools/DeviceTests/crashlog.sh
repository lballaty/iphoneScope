#!/bin/zsh
# File: Tools/DeviceTests/crashlog.sh
# Description: Regression for build 8's iPhone 13 crash and its logging, on the camera phone only (DigiScopeUITests/
#              CrashLoggingTests.swift):
#              1. crashlog-wbcheck: the real camera converts out-of-range white-balance gains (green 0.99, red max+0.2,
#                 blue NaN) through CameraModel.safeTemperatureAndTint without aborting: UI test PASS and the app log's
#                 "white balance self-check: PASS" line.
#              2. crashlog-exception: a deliberate NSException (UI-test launches only) ends the app; its app log holds
#                 "uncaught exception JustScopeUITestException: crash-log test <token> … Stack (first N frames)" at error
#                 level, and the next launch's "previous session … ended UNEXPECTEDLY … uncaught exception
#                 JustScopeUITestException: crash-log test <token>" line names it.
#              3. crashlog-crashreport: exactly one new crash report, the deliberate one; its name is written to
#                 $OUT/expected-crashes-camera.txt so run-all.sh's crash-report check does not count it.
#              Usage: inside the suite (run-all.sh part "crashlog", also in DEVICE_CAMERA_ONLY=1 runs), or alone:
#                     Tools/DeviceTests/crashlog.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9)
# Created: 2026-12-25
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
#               one retry when UI automation does not start (xcui_test); a run that never started says so
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession):
#               UI tests built once per run (ui_build); xcui_test waits for the passcode (ONE-SESSION.md)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 cpu report): resource reports (cpu_resource …) are not counted as the deliberate crash

source "${0:A:h}/lib.sh"
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="$DERIVED_DATA-uitests"
say "crashlog: build UI tests"
ui_build "$OUT/crashlog-build.txt" ||
  { result crashlog FAIL "UI test build failed ($OUT/crashlog-build.txt)"; exit 1; }
xcrun devicectl device install app --device "$C" "$UIDD/Build/Products/Release-iphoneos/DigiScope.app" >/dev/null 2>&1
crashes "$C" > "$OUT/crashlog-crashes-before.txt"
since=$(date -u +%Y-%m-%dT%H:%M:%S)
say "crashlog: UI tests (white-balance self-check, deliberate exception and the next launch)"
xcui_test "$C" "$OUT/ui-crashlog.xcresult" "$OUT/ui-crashlog.txt" CrashLoggingTests
rc=$?
token=$(grep -o 'CRASHLOG token t[0-9]*' "$OUT/ui-crashlog.txt" | tail -1 | awk '{print $3}')
# iOS writes the crash report shortly after the process ends: wait for it (up to 60 s).
for i in {1..12}; do
  crashes "$C" > "$OUT/crashlog-crashes-after.txt"
  # Crashes only: a CPU use report (DigiScope.cpu_resource-…) is not the deliberate crash; run-all.sh reports it apart.
  comm -13 <(sort "$OUT/crashlog-crashes-before.txt") <(sort "$OUT/crashlog-crashes-after.txt") | grep -v '_resource-' > "$OUT/crashlog-crashes-new.txt"
  [[ -s $OUT/crashlog-crashes-new.txt ]] && break
  sleep 5
done
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/crashlog-app-log.jsonl"

python3 -I - "$OUT/crashlog-app-log.jsonl" "$since" "${token:-none}" > "$OUT/crashlog-logs.txt" <<'EOF'
import json, sys
path, since, token = sys.argv[1:4]
lines = []
try:
    for raw in open(path, encoding="utf-8"):
        try: l = json.loads(raw)
        except ValueError: continue
        if l.get("t", "") >= since: lines.append(l)
except FileNotFoundError:
    print("wb FAIL app log not copied"); print("exception FAIL app log not copied"); sys.exit(0)
wb = [l for l in lines if l.get("ev", "").startswith("white balance self-check: PASS")]
wbfail = [l for l in lines if l.get("ev", "").startswith("white balance self-check: FAIL")]
print(("wb PASS " + wb[-1]["ev"][:220]) if wb and not wbfail else "wb FAIL " + (wbfail[-1]["ev"][:220] if wbfail else "no 'white balance self-check: PASS' line"))
want = f"uncaught exception JustScopeUITestException: crash-log test {token}"
rec = [l for l in lines if l.get("ev", "").startswith(want)]
prev = [l for l in lines if "ended UNEXPECTEDLY" in l.get("ev", "") and want in l.get("ev", "")]
problems = []
if not rec: problems.append("no 'uncaught exception …' line from the crashing session")
else:
    r = rec[-1]
    if r.get("lvl") != "error": problems.append(f"the exception line is level {r.get('lvl')}, not error")
    if "Stack (first" not in r["ev"] or "|" not in r["ev"]: problems.append("the exception line has no stack frames")
if not prev: problems.append("the next launch's 'previous session … ended UNEXPECTEDLY' line does not name the exception")
elif rec and rec[-1].get("sess") not in prev[-1]["ev"]: problems.append("the 'previous session' line names another session")
if problems: print("exception FAIL " + "; ".join(problems))
else:
    frames = rec[-1]["ev"].count("|") + 1
    print(f"exception PASS recorded with {frames} stack frames (session {rec[-1]['sess']}) and named by the next launch (session {prev[-1]['sess']}, level {prev[-1].get('lvl')})")
EOF

ui_wb=$(grep -c "Test Case .*testWhiteBalanceSelfCheckOnTheRealCamera.* passed" "$OUT/ui-crashlog.txt")
ui_ex=$(grep -c "Test Case .*testUncaughtExceptionIsNamedByTheNextLaunch.* passed" "$OUT/ui-crashlog.txt")
wbline=$(grep '^wb ' "$OUT/crashlog-logs.txt"); exline=$(grep '^exception ' "$OUT/crashlog-logs.txt")
if [[ $ui_wb -ge 1 && $wbline == "wb PASS"* ]]; then result crashlog-wbcheck PASS "UI test passed; log: ${wbline#wb PASS }"
else result crashlog-wbcheck FAIL "UI test passed: $ui_wb; log: ${wbline#wb }; $OUT/ui-crashlog.txt"; fi
if [[ $ui_ex -ge 1 && $exline == "exception PASS"* ]]; then result crashlog-exception PASS "token $token; ${exline#exception PASS }"
elif grep -q "enabling automation mode" "$OUT/ui-crashlog.txt"; then result crashlog-exception FAIL "not run: UI automation would not start on the camera phone (iOS timed out turning it on: phone locked or asleep, battery very low, or a dialog on screen; otherwise Settings → Developer → Enable UI Automation); $OUT/ui-crashlog.txt"
else result crashlog-exception FAIL "UI test passed: $ui_ex (exit $rc); token ${token:-none}; log: ${exline#exception }; $OUT/ui-crashlog.txt"; fi

newn=$(wc -l < "$OUT/crashlog-crashes-new.txt" | tr -d ' ')
cat "$OUT/crashlog-crashes-new.txt" >> "$OUT/expected-crashes-camera.txt"
if [[ $newn -eq 1 ]]; then result crashlog-crashreport PASS "one new crash report, the deliberate one: $(tr -s ' ' < "$OUT/crashlog-crashes-new.txt" | cut -c1-120)"
else result crashlog-crashreport FAIL "$newn new crash reports during the crash-log test (want exactly 1): $OUT/crashlog-crashes-new.txt"; fi
launch "$C" camera -isRemoteMode NO
