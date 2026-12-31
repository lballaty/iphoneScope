#!/bin/zsh
# File: Tools/DeviceTests/preroll.sh
# Description: Device test of video pre-roll (DigiScope/PreRoll.swift, J11) on the wired camera phone (no remote needed),
#              build under test installed. Settings by launch argument only (nothing saved). Steps, judged from the camera's
#              test log (log.jsonl):
#              1. clip: Video mode, pre-roll 10 s, a press 25 s after launch and the stop 5 s later (-diagAutoShoot 2
#                 -diagAutoShootFirst 25): "pre-roll armed", "pre-roll press" with 10 s kept, "pre-roll clip: S s saved"
#                 with S about 10 + 5 s and within 0.5 s of the expected length, "video saved", armed again afterwards, and
#                 exactly one new item in the test-photo record (the clip; nothing else saved);
#              2. heat and battery (SOAK_MINUTES, default 10; 0 skips): BASELINE_MINUTES (default 3) in Video mode without
#                 pre-roll, then pre-roll 30 s armed for SOAK_MINUTES: the once-a-minute "pre-roll measure" lines (battery,
#                 thermal, ring size and bit rate, frames skipped and dropped) and the load lines' CPU, against the baseline.
#                 PASS: never serious heat, no automatic disarm, under 1 % of frames skipped or dropped. A wired phone
#                 charges, so battery % per minute is reported as measured (marked "charging") and the CPU rise is the
#                 battery estimate.
#              Leaves the settings as found: the preferences are copied before and after and the pre-roll keys compared
#              (any other differences listed). Deletes nothing unless DELETE=1: then -diagDeleteTestPhotos YES removes
#              exactly the items on the test record (iOS asks at the phone; never the operator's photos). Leaves justScope
#              open in front at the end.
#              Usage: zsh Tools/DeviceTests/preroll.sh   (SOAK_MINUTES=0 for the clip only; DELETE=1 to remove its clip)
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)
# Created: 2026-12-30
DEVICE_CAMERA_ONLY=${DEVICE_CAMERA_ONLY:-1}
source "${0:A:h}/lib.sh"
require_unlocked
SOAK_MINUTES=${SOAK_MINUTES:-10}
BASELINE_MINUTES=${BASELINE_MINUTES:-3}
now() { date -u +%Y-%m-%dT%H:%M:%S; }
plain() {
  xcrun devicectl device process launch --device "$C" --terminate-existing "$B" -- -isRemoteMode NO >/dev/null 2>&1 \
    || say "camera: plain launch failed (open justScope by hand)"
}

# The build under test (Release, DERIVED_DATA), unless INSTALL=0 (run-all has installed it already).
if [[ ${INSTALL:-1} == 1 ]]; then
  [[ -d $APP ]] || { say "STOP: no build at $APP (build Release into DERIVED_DATA first)"; exit 2; }
  install_app "$C" "$APP" camera
fi
prefs "$C" "$OUT/preroll-prefs-before.plist"
# Mounting mode left on by an earlier run blocks every capture and keeps pre-roll off (first run 2026-12-30 22:35 on the
# iPhone 12: all steps FAILed for that reason only). Ended here as run-all's mounting_left_on does, and said in the results.
found=$(mounting_on "$OUT/preroll-prefs-before.plist")
if [[ -n $found ]]; then
  say "mounting mode found ON (first asked by ${found#on }); ending it for this test"
  launch "$C" camera -isRemoteMode NO -diagPutBackKeys '{"present":{},"absent":["mountingMode.on","mountingMode.by"]}'
  sleep 10
  prefs "$C" "$OUT/preroll-prefs-before.plist"
  if [[ -n $(mounting_on "$OUT/preroll-prefs-before.plist") ]]; then
    result pr-mounting-found-on FAIL "mounting mode was on and could not be ended; the camera steps cannot run"
  else
    result pr-mounting-found-on INFO "mounting mode was on (left by an earlier run, first asked by ${found#on }); ended, left off"
  fi
fi
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/ids-before.txt" || : > "$OUT/ids-before.txt"

T1=$(now)
cam preroll_clip 50 -diagCaptureMode video -preRollSeconds 10 -diagAutoShoot 2 -diagAutoShootFirst 25 -diagAutoShootEvery 5000
T2=$(now)
pull_optional "$C" Documents/Diagnostics/test-photo-ids.txt "$OUT/ids-after.txt" || : > "$OUT/ids-after.txt"
T3=$T2; T4=$T2
if (( SOAK_MINUTES > 0 )); then
  cam preroll_baseline $(( BASELINE_MINUTES * 60 )) -diagCaptureMode video -preRollSeconds 0
  T3=$(now)
  cam preroll_soak $(( SOAK_MINUTES * 60 + 30 )) -diagCaptureMode video -preRollSeconds 30
  T4=$(now)
fi
pull "$C" Documents/Diagnostics/log.jsonl "$OUT/preroll-camera.jsonl"

python3 -I - "$OUT/preroll-camera.jsonl" "$T1" "$T2" "$T3" "$T4" "$OUT/ids-before.txt" "$OUT/ids-after.txt" "$SOAK_MINUTES" \
  > "$OUT/preroll-verdicts.txt" <<'EOF'
import json, re, sys
path, t1, t2, t3, t4, before, after, soak = sys.argv[1:]
rows = []
for line in open(path, encoding="utf-8"):
    try: j = json.loads(line)
    except ValueError: continue
    rows.append((j.get("time", ""), j.get("event", "")))
def ev(a, b): return [e for t, e in rows if a <= t < b]
def say(name, ok, note): print(name, "PASS" if ok else "FAIL", note)
clip = ev(t1, t2)
armed = [i for i, e in enumerate(clip) if e.startswith("pre-roll armed: keeping the last 10 s")]
press = [(i, float(m.group(1))) for i, m in ((i, re.match(r"pre-roll press: ([\d.]+) s from before the press kept", e)) for i, e in enumerate(clip)) if m]
say("pr-armed", bool(armed), clip[armed[0]][:160] if armed else "no 'pre-roll armed: keeping the last 10 s' line")
say("pr-press", bool(press) and press[0][1] >= 9.9, clip[press[0][0]][:200] if press else "no 'pre-roll press' line")
saved = [(i, m) for i, m in ((i, re.match(r"pre-roll clip: ([\d.]+) s saved = ([\d.]+) s before the press \+ ([\d.]+) s after \(expected ([\d.]+) s\)", e)) for i, e in enumerate(clip)) if m]
if saved:
    i, m = saved[0]
    s, pre, aft, exp = map(float, m.groups())
    say("pr-clip-length", abs(s - exp) <= 0.5 and 13.5 <= s <= 16.5 and pre >= 9.9, f"{s:.2f} s saved = {pre:.2f} s before + {aft:.2f} s after, expected {exp:.2f} s (about 10 + 5)")
    say("pr-clip-saved", any(e == "video saved" for e in clip[i:]), "video saved" if any(e == "video saved" for e in clip[i:]) else "no 'video saved' after the clip")
else:
    fail = [e for e in clip if e.startswith("pre-roll clip failed")]
    say("pr-clip-length", False, fail[0][:200] if fail else "no 'pre-roll clip' line")
    say("pr-clip-saved", False, "no clip")
rearmed = press and any(e.startswith("pre-roll armed:") for e in clip[press[0][0]:])
say("pr-rearmed", bool(rearmed), "armed again after the press" if rearmed else "not armed again after the press")
old = set(l.strip() for l in open(before) if l.strip())
new = [l.strip() for l in open(after) if l.strip() and l.strip() not in old]
say("pr-one-item", len(new) == 1, f"{len(new)} new item(s) on the test record (the clip only)")
if int(soak) > 0:
    load = re.compile(r"load: CPU (\d+)%.*thermal (\w+), battery (\d+)%( charging)?")
    def loads(a, b): return [m.groups() for m in map(load.search, ev(a, b)) if m]
    base, arm = loads(t2, t3)[1:], loads(t3, t4)[1:]
    cpu = lambda l: round(sum(int(x[0]) for x in l) / len(l)) if l else None
    print("pr-cpu INFO", f"CPU {cpu(base)}% Video idle, {cpu(arm)}% with pre-roll 30 s armed ({len(base)} and {len(arm)} load lines)")
    meas = [e for e in ev(t3, t4) if e.startswith("pre-roll measure:")]
    for e in meas: print("pr-measure INFO", e[len("pre-roll measure: "):])
    heats = [m.group(1) for m in (re.search(r"thermal (\w+)", e) for e in meas) if m]
    disarmed = [e for e in ev(t3, t4) if e.startswith("pre-roll disarmed") or e.startswith("pre-roll: not armed")]
    off = sum(int(re.search(r"skipped \(encoder busy\) (\d+)", e).group(1)) + int(re.search(r"dropped by the camera (\d+)", e).group(1)) for e in meas[-1:])
    offered = int(re.search(r"frames offered (\d+)", meas[-1]).group(1)) if meas else 0
    say("pr-soak", len(meas) >= int(soak) - 1 and "serious" not in heats and "critical" not in heats and not disarmed
        and offered > 0 and off / offered < 0.01,
        f"{len(meas)} measure lines, thermal {heats[:1]} -> {heats[-1:]}, skipped+dropped {off} of {offered} frames"
        + (f"; {disarmed[0][:120]}" if disarmed else ""))
    if arm: print("pr-battery INFO", f"battery {arm[0][2]}% -> {arm[-1][2]}%{' (charging)' if arm[-1][3] else ''} over {soak} min armed")
EOF
while read -r name verdict note; do result "$name" "$verdict" "$note"; done < "$OUT/preroll-verdicts.txt"

prefs "$C" "$OUT/preroll-prefs-after.plist"
changed=$(diff "$OUT/preroll-prefs-before.plist.txt" "$OUT/preroll-prefs-after.plist.txt" | grep -E '^[<>]' | grep -c -E 'preRollSeconds|preCaptureBest')
others=$(diff "$OUT/preroll-prefs-before.plist.txt" "$OUT/preroll-prefs-after.plist.txt" | grep -E '^[<>]' | grep -v -E 'preRollSeconds|preCaptureBest' | cut -c1-80 | head -5 | tr '\n' ';')
if [[ $changed == 0 ]]; then result pr-settings-as-found PASS "pre-roll keys unchanged${others:+; other changes: $others}"
else result pr-settings-as-found FAIL "pre-roll keys changed in the preferences"; fi

if [[ ${DELETE:-0} == 1 ]]; then
  since=$(date -u +%Y-%m-%dT%H:%M:%S)
  say "camera: delete the test record's items (tap Delete on the camera phone within 60 s)"
  cam delete_test_photos 60 -diagDeleteTestPhotos YES
  pull "$C" Documents/Diagnostics/log.jsonl "$OUT/preroll-delete.jsonl"
  line=$(log_since "$OUT/preroll-delete.jsonl" "$since" | grep -o '"event":"test photos \(deleted\|not deleted\)[^"]*"' | tail -1)
  if [[ $line == *"test photos deleted"* ]]; then result pr-delete PASS "${line#*: }"; else result pr-delete FAIL "${line:-no test photos line}"; fi
fi
plain
say "preroll: results in $OUT/results.txt"
