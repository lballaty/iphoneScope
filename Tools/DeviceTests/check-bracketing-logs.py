#!/usr/bin/env python3
# File: Tools/DeviceTests/check-bracketing-logs.py
# Description: Reads the camera phone's diagnostics log after bracketing.sh (in-app -diagBracketTest, BracketTest.swift):
#              every "bracket test: PASS|FAIL" line, the start and end, the bracket's [BRACKET] lines (each photo as asked
#              and as delivered with its EXIF shutter, ISO and bias, and the "exposures as asked" verdict), the [METERING]
#              lines (spot point of interest, corrections) and the save queue. First line: a one-line summary. Exit 0 =
#              every check passed and the test ended.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
# Created: 2026-12-30
import argparse
import json
import sys


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("camera_log")
    ap.add_argument("--since", required=True, help="UTC ISO time, e.g. 2026-12-30T22:00:00Z")
    a = ap.parse_args()

    lines = []
    with open(a.camera_log, encoding="utf-8", errors="replace") as f:
        for raw in f:
            try:
                e = json.loads(raw)
            except json.JSONDecodeError:
                continue
            if e.get("time", "") >= a.since:
                lines.append((e.get("time", ""), e.get("event", "")))

    events = [ev for _, ev in lines]
    passes = [ev for ev in events if ev.startswith("bracket test: PASS")]
    fails = [ev[len("bracket test: "):] for ev in events if ev.startswith("bracket test: FAIL")]
    if not any(ev.startswith("bracket test: start") for ev in events):
        fails.append("no 'bracket test: start' line")
    if not any(ev.startswith("bracket test: end") for ev in events):
        fails.append("no 'bracket test: end' line")
    delivered = [ev for ev in events if "[BRACKET]" in ev and "delivered:" in ev]
    verdicts = [ev for ev in events if "[BRACKET]" in ev and ": exposures " in ev]
    if not verdicts:
        fails.append("no bracket exposure verdict line")
    elif any("NOT as asked" in v for v in verdicts):
        fails.append(next(v for v in verdicts if "NOT as asked" in v))
    queued = [ev for ev in events if ev.startswith("save queued:")]
    done = [ev for ev in events if ev.startswith("save done:")]
    if len(queued) != len(done):
        fails.append(f"save queue: {len(queued)} queued, {len(done)} done")

    status = "PASS" if not fails else "FAIL"
    print(f"bracketing {status}: {len(passes)} checks passed, {len(fails)} failed; {len(delivered)} bracket photos delivered"
          + (f"; first failure: {fails[0]}" if fails else ""))
    print("--- bracket photos (as delivered, EXIF)")
    for ev in delivered + verdicts:
        print(ev)
    print("--- metering")
    for ev in events:
        if "[METERING]" in ev or ev.startswith("bracket test: spot") or ev.startswith("bracket test: SKIP"):
            print(ev)
    print("--- checks")
    for ev in events:
        if ev.startswith("bracket test: PASS") or ev.startswith("bracket test: FAIL"):
            print(ev)
    for f in fails:
        if not f.startswith("FAIL"):
            print("FAIL " + f)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
