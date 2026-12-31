#!/usr/bin/env python3
# File: Tools/DeviceTests/check-phonehold-logs.py
# Description: Reads the camera phone's capture log (Documents/Diagnostics/log.jsonl) after phonehold.sh and checks each
#              launch's window (labels "mode:hold:kind", e.g. "scope:0:single", "noScope:0:precapture") against
#              Design/Phone-Hold.md: the press's [PHONE_HOLD] line has the fake hold, its source and the mode; every saved
#              photo's [PHOTO_ORIENTATION] line is landscape for holds 0 and 180, portrait for 90 and 270; a camera photo's
#              EXIF orientation is 1 / 6 / 3 / 8 for 0 / 90 / 180 / 270 (photos made from the live picture are turned in
#              their pixels, so only their shape is checked); no SELF-CHECK FAIL. Scope's Auto aspect line is reported (the
#              phone's own saved ratio may be another). One PASS/FAIL line per check, then a summary. Exit 1 on any failure.
#              Usage: check-phonehold-logs.py log.jsonl --windows T1 … Tn+1 --labels L1 … Ln
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3)
# Created: 2026-12-31
import argparse
import json
import re
import sys

p = argparse.ArgumentParser()
p.add_argument("log")
p.add_argument("--windows", nargs="+", required=True)
p.add_argument("--labels", nargs="+", required=True)
a = p.parse_args()
if len(a.windows) != len(a.labels) + 1:
    print("FAIL arguments: need one more time than labels")
    sys.exit(2)

events = []
for raw in open(a.log, encoding="utf-8", errors="replace"):
    try:
        e = json.loads(raw)
    except ValueError:
        continue
    events.append((e.get("time", ""), e.get("event", "")))

failures = 0
seen = []


def check(label, ok, detail=""):
    global failures
    print(("PASS " if ok else "FAIL ") + label + ("" if ok else ": " + detail))
    if not ok:
        failures += 1


HOLD = re.compile(r"phone hold: (\d+)° \([^)]*\) from (.+?), (Scope|No scope), for (\S+) \[PHONE_HOLD\]")
ORIENT = re.compile(r"\[PHOTO_ORIENTATION\] name=(\S+) stored=(\d+)x(\d+) exif=(\d+) upright=(\d+)x(\d+) (\w+)")
EXIF = {0: 1, 90: 6, 180: 3, 270: 8}

for i, label in enumerate(a.labels):
    mode, hold, kind = label.split(":")
    hold = int(hold)
    lo, hi = a.windows[i], a.windows[i + 1]
    lines = [ev for t, ev in events if lo <= t < hi]
    holds = [m for m in (HOLD.search(ev) for ev in lines) if m]
    want_mode = "Scope" if mode == "scope" else "No scope"
    ok_hold = any(int(m.group(1)) == hold and "diagFakeHold" in m.group(2) and m.group(3) == want_mode for m in holds)
    check(f"{label}: press logs hold {hold}° from -diagFakeHold in {want_mode}", ok_hold,
          "; ".join(m.group(0) for m in holds) or "no [PHONE_HOLD] press line")
    photos = [m for m in (ORIENT.search(ev) for ev in lines) if m]
    want_shape = "landscape" if hold in (0, 180) else "portrait"
    check(f"{label}: photos saved", len(photos) >= 1, "no [PHOTO_ORIENTATION] line")
    wrong = [m.group(0) for m in photos if m.group(7) != want_shape]
    check(f"{label}: every photo {want_shape}", photos != [] and not wrong, "; ".join(wrong[:3]))
    if kind == "single":
        # A photo encoded again (picture adjustments, Scope's default; or an aspect crop) has the turn in its pixels:
        # EXIF 1 with the stored size already upright. Otherwise the camera's own EXIF orientation for the hold.
        exifs = sorted({int(m.group(4)) for m in photos})
        reencoded = [m for m in photos if m.group(4) == "1" and m.group(2) == m.group(5) and m.group(3) == m.group(6)]
        check(f"{label}: camera photo EXIF orientation {EXIF[hold]} (or turned in its pixels when encoded again)",
              EXIF[hold] in exifs or (photos != [] and len(reencoded) == len(photos)), f"seen {exifs}")
    else:
        check(f"{label}: photos from before the press as well as the photo", len(photos) >= 2, f"{len(photos)} photos")
    bad = [ev for ev in lines if "SELF-CHECK FAIL" in ev]
    check(f"{label}: no SELF-CHECK FAIL", not bad, "; ".join(bad[:2]))
    auto = [ev for ev in lines if "Auto at the press" in ev]
    seen.append(f"{label} {len(photos)} photo(s) {','.join(sorted({m.group(7) + '/exif' + m.group(4) for m in photos}))}"
                + (f" auto={'yes' if auto else 'no'}" if mode == "scope" else ""))

print(("phonehold: all passed; " if failures == 0 else f"phonehold: {failures} FAILED; ") + " | ".join(seen))
sys.exit(1 if failures else 0)
