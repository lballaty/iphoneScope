#!/bin/zsh
# File: Tools/DeviceTests/fastframes.sh
# Description: Device test of pre-capture and the high-speed burst (DigiScope/FrameBurst.swift, build 4) on a wired
#              camera phone and remote with the build under test installed (Release). Settings by launch argument
#              only (nothing saved). Steps, each judged from the camera's test log (log.jsonl):
#              1. baseline, 60 s, pre-capture off: CPU, thermal and battery from the load lines;
#              2. pre-capture 2 s on, 60 s (SOAK seconds if set): "frames kept" lines with ~100 copies per 10 s,
#                 the ring at 20 frames (21 with both ends), no frame NOT KEPT; CPU rise against the baseline under 10 points;
#              3. a Single with pre-capture 1.5 s: "pre-capture: N frames" with N >= 13, saved as photos, none
#                 "could not be made into photos", and the Single saved;
#              4. a high-speed Burst: "high-speed burst taken: 10 frames" at 20 or more a second, 10 ranking lines,
#                 3 KEPT, "Saved sharpest 3 of 10 (high speed)".
#              Battery and thermal state at the start and end are reported (heat and battery cost, the plan's
#              condition before pre-capture can be left on). Adds about 20 photos to Photos.
#              The user's settings are backed up first and restored at the end.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, build 4)
# Created: 2026-12-12
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): camera-only run: the remote's plain launches SKIP (judged from the
#               camera's log, so the steps still run)
source "${0:A:h}/lib.sh"
require_unlocked
SOAK=${SOAK:-60}

plain() {
  if is_remote_dev "$1"; then remote_skip "plain launch"; return 0; fi
  xcrun devicectl device process launch --device "$1" --terminate-existing "$B" -- \
    -isRemoteMode $([[ $2 == camera ]] && echo NO || echo YES) >/dev/null 2>&1 || { say "STOP: $2 launch failed"; exit 2; }
}
now() { date -u +%Y-%m-%dT%H:%M:%S; }

cam settings_restore_first 10 -diagSettingsTest restore
cam settings_backup 8 -diagSettingsTest backup
plain "$R" remote; sleep 3
T1=$(now); cam baseline 60 -preCaptureSeconds 0 -highSpeedBurst NO
T2=$(now); cam precapture_soak "$SOAK" -preCaptureSeconds 2 -highSpeedBurst NO
T3=$(now); cam precapture_single 25 -preCaptureSeconds 1.5 -highSpeedBurst NO -diagCaptureMode single -diagAutoShoot 1
T4=$(now); cam highspeed_burst 25 -preCaptureSeconds 0 -highSpeedBurst YES -diagCaptureMode burst -diagAutoShoot 1
T5=$(now)
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/fastframes-camera.jsonl"

python3 -I - "$OUT/fastframes-camera.jsonl" "$T1" "$T2" "$T3" "$T4" "$T5" > "$OUT/fastframes-verdicts.txt" <<'EOF'
import datetime, json, re, sys
path, t1, t2, t3, t4, t5 = sys.argv[1:]
def plus(t, s): return (datetime.datetime.fromisoformat(t) + datetime.timedelta(seconds=s)).strftime("%Y-%m-%dT%H:%M:%S")
rows = []
for line in open(path, encoding="utf-8"):
    try: j = json.loads(line)
    except ValueError: continue
    rows.append((j.get("time", ""), j.get("event", "")))
def ev(a, b): return [e for t, e in rows if a <= t < b]
def say(name, ok, note): print(name, "PASS" if ok else "FAIL", note)
load = re.compile(r"load: CPU (\d+)%.*thermal (\w+), battery (\d+)%")
def loads(a, b): return [m.groups() for m in map(load.search, ev(a, b)) if m]
base, soak = loads(plus(t1, 15), t2), loads(plus(t2, 15), t3)
cpu = lambda l: sum(int(x[0]) for x in l) / len(l) if l else None
cb, cs = cpu(base), cpu(soak)
say("ff-precapture-cpu", cb is not None and cs is not None and cs - cb < 10,
    f"CPU {cb if cb is None else round(cb)}% without, {cs if cs is None else round(cs)}% with pre-capture 2 s")
kept = [e for e in ev(plus(t2, 15), t3) if e.startswith("frames kept:")]
copies = [int(re.search(r"(\d+) copies", e).group(1)) for e in kept]
ring = [int(re.search(r"ring (\d+) frames", e).group(1)) for e in kept]
say("ff-precapture-ring", kept and min(copies) >= 90 and max(ring) in (20, 21) and not any("NOT KEPT" in e for e in kept),
    f"{len(kept)} lines, copies {copies}, ring {ring}" + (f"; {kept[-1][:150]}" if kept else ""))
single = ev(t3, t4)
pre = [int(m.group(1)) for m in (re.match(r"pre-capture: (\d+) frames", e) for e in single) if m]
say("ff-precapture-single", pre and pre[0] >= 13 and any(e.startswith("Saved") or "photos from before the press" in e for e in single)
    and not any("could not be made" in e for e in single) and sum(e.startswith("photos saved") for e in single) >= 2,
    f"pre-capture frames {pre}, photos-saved lines {sum(e.startswith('photos saved') for e in single)}")
burst = ev(t4, t5)
taken = [re.search(r"high-speed burst taken: (\d+) frames in [\d.]+ s \(([\d.]+) per second\)", e) for e in burst]
taken = [m.groups() for m in taken if m]
ranks = [e for e in burst if e.startswith("high-speed burst frame ")]
say("ff-highspeed-burst", taken and int(taken[0][0]) == 10 and float(taken[0][1]) >= 20 and len(ranks) == 10
    and sum(" KEPT" in e for e in ranks) == 3 and any("Saved sharpest 3 of 10 (high speed)" in e for e in burst),
    f"taken {taken}, {len(ranks)} ranking lines, {sum(' KEPT' in e for e in ranks)} kept")
allLoads = loads(t1, t5)
if allLoads:
    print("ff-heat-battery INFO", f"thermal {allLoads[0][1]} -> {allLoads[-1][1]}, battery {allLoads[0][2]}% -> {allLoads[-1][2]}% over the run")
EOF
while read -r name verdict note; do result "$name" "$verdict" "$note"; done < "$OUT/fastframes-verdicts.txt"

cam settings_restore 10 -diagSettingsTest restore
# Inside run-all the suite's own backup was just used up: take a fresh one now, while the settings are as found
# (2026-12-17: the suite's final restore found "no backup" and the camera kept the remote tests' settings).
[[ -n $DEVICE_SUITE ]] && cam settings_backup_for_suite 8 -diagSettingsTest backup
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/fastframes-restore.jsonl"
grep -q "settings test: restore – the user's settings are back" "$OUT/fastframes-restore.jsonl" \
  && result ff-settings-restored PASS "the user's settings are back" || result ff-settings-restored FAIL "no restore line"
plain "$C" camera; sleep 3; plain "$R" remote
say "fast frames done: $OUT"
