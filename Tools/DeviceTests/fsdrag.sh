#!/bin/zsh
# File: Tools/DeviceTests/fsdrag.sh
# Description: Full-screen drags on the camera phone (operator 2026-12-30 16:50, iPhone 13: "super slow to react and
#              unreliable ... the shutter speed doesn't work at all"). Runs the on-screen test FullScreenDragTests (Scope:
#              exposure compensation, shutter with the 1/15 s cap, manual up/down; No scope: the shutter limit), then
#              checks the app log:
#              - every "full-screen … drag ended" line: the value sent at the lift is the one the finger's travel at the
#                lift gives from the starting value (60 pt per EV, 12 pt per 1/3 stop, ISO then shutter in manual), and
#                the travel used is the travel at the lift ("translation used" = "at lift");
#              - the camera's [EXPOSURE_RESPONSE] lines: median and longest wait for its first frame with a value, and
#                how long the exposure took to settle after the last command (reported; FAIL when a frame waits > 500 ms).
#              Camera phone only (DEVICE_CAMERA_ONLY=1 is implied). The screen's own settings are put back as found
#              (-diagPutBackKeys from the found preferences), the test ends in auto exposure and the No scope shutter
#              limit at Any; the camera's saved exposure is compared with the found one and the difference reported.
#              Usage: JUSTSCOPE_TEST_CAMERA_ID=<id> DEVICE_CAMERA_ONLY=1 zsh Tools/DeviceTests/fsdrag.sh
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/fsdragfix)
# Created: 2026-12-30
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 gate2): its own found/after files, never run-all's found-camera.plist (focusbracket.sh overwrote it)

export DEVICE_CAMERA_ONLY=1
source "${0:A:h}/lib.sh"
require_unlocked
PROJECT="$HERE/../../DigiScope.xcodeproj"
UIDD="${FSDRAG_DERIVED_DATA:-$DERIVED_DATA-uitests}"

prefs "$C" "$OUT/fsdrag-found-camera.plist"
if [[ ${FSDRAG_SKIP_BUILD:-0} != 1 ]]; then
  say "build UI tests"
  xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination generic/platform=iOS \
    -derivedDataPath "$UIDD" build-for-testing > "$OUT/fsdrag-build.txt" 2>&1 || { result fsdrag FAIL "UI test build failed ($OUT/fsdrag-build.txt)"; exit 1; }
fi

since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
rc=0
for t in testScopeDragsTrackTheFinger testNoScopeShutterLimitDrags; do
  say "UI test $t"
  xcodebuild -project "$PROJECT" -scheme DigiScopeUITests -configuration Release -destination "id=$C" \
    -derivedDataPath "$UIDD" -resultBundlePath "$OUT/ui-fsdrag-$t.xcresult" test-without-building \
    -only-testing:DigiScopeUITests/FullScreenDragTests/$t > "$OUT/ui-fsdrag-$t.txt" 2>&1 || rc=1
  grep -h "UISIM FSDrag" "$OUT/ui-fsdrag-$t.txt" | grep -E " (PASS|FAIL) – " | sed 's/^/   /' | tee -a "$OUT/run.log"
  # Keep justScope in front between tests (iPhone Auto-Lock is at most 5 minutes; a home screen locks).
  launch "$C" camera -isRemoteMode NO
done

# The screen's own settings back as found, app left open in normal view as found.
launch "$C" camera -isRemoteMode NO -diagPutBackKeys "$(putback_json "$OUT/fsdrag-found-camera.plist")"
sleep 4
pull "$C" Documents/Diagnostics/app-log.jsonl "$OUT/fsdrag-app-log.jsonl"
prefs "$C" "$OUT/fsdrag-after-camera.plist"

verdict=$(python3 -I - "$since" "$OUT/fsdrag-app-log.jsonl" <<'EOF'
import json, math, re, sys
since, path = sys.argv[1:3]
STOPS = [1/d for d in (8000, 6400, 5000, 4000, 3200, 2500, 2000, 1600, 1250, 1000, 800, 640, 500, 400, 320, 250, 200, 160,
                       125, 100, 80, 60, 50, 40, 30, 25, 20, 15, 13, 10, 8, 6, 5, 4)] + [0.3, 0.4, 0.5, 0.6, 0.8, 1.0]
def sh(t):
    t = t.strip()
    return 1 / float(t[2:]) if t.startswith("1/") else float(t)
def drag_stops(cur, mn=1/71429, mx=1.0):
    allowed = [s for s in STOPS if mn * 0.999 <= s <= mx * 1.001]
    slow = allowed[min(range(len(allowed)), key=lambda i: abs(math.log2(allowed[i] / cur)))] if cur > 1/15 * 1.001 else 1/15
    return [s for s in allowed if s <= slow * 1.001]
def nearest(d, lst): return min(range(len(lst)), key=lambda i: abs(math.log2(lst[i] / d)))
def rnd(x): return math.floor(abs(x) + 0.5) * (1 if x >= 0 else -1)   # Swift's .rounded() (half away from zero)
fails, n, resp, other, after_drag = [], 0, [], [], False
for line in open(path, encoding="utf-8"):
    try: x = json.loads(line)
    except ValueError: continue
    if x.get("t", "") < since: continue
    e = x.get("ev", "")
    # Only a drag's own response counts (the next one after its end line); the others (an app start restoring a 1 s
    # manual exposure waited 1386 ms for its first frame in run 3) are listed apart.
    if "[EXPOSURE_RESPONSE]" in e:
        (resp if after_drag else other).append(e); after_drag = False
    if not e.startswith("touch: full-screen") or "drag ended:" not in e or "nothing set" in e: continue
    after_drag = True
    n += 1
    lift = re.search(r"at lift (-?\d+),(-?\d+)", e); used = re.search(r"translation used (-?\d+),(-?\d+)", e)
    if not lift or not used: fails.append("no track: " + e[:120]); continue
    dx, dy = int(used.group(1)), int(used.group(2))
    if (lift.group(1), lift.group(2)) != (used.group(1), used.group(2)):
        fails.append(f"travel used {dx},{dy} is not the travel at the lift {lift.group(1)},{lift.group(2)}")
    m = re.search(r"drag ended: (.*?) → (.*?) \((camera phone|remote)\)", e)
    if not m: fails.append("unparsed: " + e[:120]); continue
    frm, to = m.group(1), m.group(2)
    ok, want = True, ""
    if frm.startswith("EV "):
        start = float(frm[3:].replace("−", "-"))
        v = max(-3, min(3, rnd((start - dy / 60) * 3) / 3))
        want = f"EV {v:+.1f}" if abs(v) > 0.04 else "EV 0.0"
        ok = to.replace("−", "-") == want.replace("+0.0", "0.0") or abs(float(to[3:].replace("−", "-")) - v) < 0.05
    elif frm.startswith("shutter limit"):
        cur = re.match(r"shutter limit (\S+)", frm).group(1)
        start = 1/15 if cur == "Any" else sh(cur)
        lst = drag_stops(start)
        i = max(0, min(len(lst) - 1, nearest(start, lst) - rnd(dx / 12)))
        want = f"shutter limit {lst[i]:.5f} s"
        ok = abs(math.log2(sh(re.match(r"shutter limit (\S+)", to).group(1)) / lst[i])) < 0.05
    elif "(manual exposure)" in frm and "ISO" in to and "up/down" in e:
        d0, iso0 = sh(frm.split(" s ")[0]), float(re.search(r"ISO (\d+)", frm).group(1))
        ev = max(-16, min(16, rnd(-dy / 60 * 3) / 3))
        target = d0 * iso0 * 2 ** ev
        iso = max(34, min(7616, target / d0)); d = min(max(1/15, d0), max(1/71429, target / iso))
        got_d, got_iso = sh(to.split(" s ")[0]), float(re.search(r"ISO (\d+)", to).group(1))
        want = f"{d:.5f} s ISO {iso:.0f}"
        ok = abs(math.log2(got_d / d)) < 0.05 and abs(got_iso - iso) <= max(2, iso * 0.02)
    elif "sideways" in e:
        d0 = sh(frm.split(" s ")[0]); lst = drag_stops(d0)
        i = max(0, min(len(lst) - 1, nearest(d0, lst) - rnd(dx / 12)))
        want = f"{lst[i]:.5f} s"
        ok = abs(math.log2(sh(to.split(" s ")[0]) / lst[i])) < 0.05
    if not ok: fails.append(f"{frm} → {to} after {dx},{dy} pt, expected {want}")
applied = [int(v) for r in resp for v in re.findall(r"max (\d+) ms", r)]
medians = [int(v) for r in resp for v in re.findall(r"median (\d+) ms", r)]
settled = [int(v) for r in resp for v in re.findall(r"settled (\d+) ms", r)]
if applied and max(applied) > 500: fails.append(f"a camera frame with the value waited {max(applied)} ms (> 500)")
summary = (f"{n} drags checked against the finger's travel; camera after the drags: {len(resp)} response lines "
           f"(+{len(other)} not after a drag), frame with the value after "
           f"median {sorted(medians)[len(medians)//2] if medians else '?'} ms (longest {max(applied) if applied else '?'} ms), "
           f"exposure settled {min(settled) if settled else '?'}–{max(settled) if settled else '?'} ms after the last command")
print(("PASS " if n >= 8 and not fails else "FAIL ") + summary + ("; " + " | ".join(fails[:6]) if fails else ""))
EOF
)
if [[ $rc -eq 0 && $verdict == PASS* ]]; then result fsdrag PASS "${verdict#PASS }"
else result fsdrag FAIL "UI tests exit $rc; ${verdict#* }"; fi

# The camera's saved exposure, found and now (the tests end in auto; a manual exposure left behind is a FAIL).
python3 -I - "$OUT/fsdrag-found-camera.plist" "$OUT/fsdrag-after-camera.plist" <<'EOF' | tee -a "$OUT/run.log"
import json, plistlib, sys
def cam(p, k):
    try: return json.loads(plistlib.load(open(p, "rb")).get(k, b"{}"))
    except Exception: return {}
for k in ("cameraSettings", "cameraSettings.noScope"):
    a, b = cam(sys.argv[1], k), cam(sys.argv[2], k)
    keys = ("exposureBias", "manualDuration", "manualISO", "shutterLimit", "zoom")
    print(f"   {k}: found " + ", ".join(f"{x}={a.get(x)}" for x in keys) + " | now " + ", ".join(f"{x}={b.get(x)}" for x in keys))
    if b.get("manualDuration") is not None: print(f"   {k}: FAIL manual exposure left set")
EOF
