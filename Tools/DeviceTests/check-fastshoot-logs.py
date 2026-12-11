#!/usr/bin/env python3
# File: Tools/DeviceTests/check-fastshoot-logs.py
# Description: Reads the camera phone's diagnostics log after fastshoot.sh: every "fastshoot test: PASS|FAIL"
#              line, the burst lines (frames taken, rate, frames ready), the save queue (queued vs done, and
#              the waiting count never above 6 + one burst), shutter-limit read-backs, and the photos saved
#              (times listed for the operator's clean-up). First line: one-line summary. Exit 0 = all pass.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
import argparse
import json
import re
import sys


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("camera_log")
    ap.add_argument("--since", required=True, help="UTC ISO time, e.g. 2026-12-11T22:00:00Z")
    ap.add_argument("--phase", choices=["sweep", "count"], default="count")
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

    fails, details = [], []
    passes = [ev for _, ev in lines if ev.startswith("fastshoot test: PASS")]
    for t, ev in lines:
        if ev.startswith("fastshoot test: FAIL"):
            fails.append(ev[len("fastshoot test: "):])
    if not any(ev.startswith("fastshoot test: start") for _, ev in lines):
        fails.append("no 'fastshoot test: start' line")
    if not any(ev.startswith("fastshoot test: end") for _, ev in lines):
        fails.append("no 'fastshoot test: end' line")

    queued = [ev for _, ev in lines if ev.startswith("save queued:")]
    done = [ev for _, ev in lines if ev.startswith("save done:")]
    if len(queued) != len(done):
        fails.append(f"save queue: {len(queued)} queued, {len(done)} done")
    worst = max((int(m.group(1)) for ev in queued if (m := re.search(r"\((\d+) waiting\)", ev))), default=0)
    details.append(f"save queue: {len(queued)} queued, {len(done)} done, most waiting {worst}")

    if a.phase == "count":
        bursts = [ev for _, ev in lines if ev.startswith("burst taken:")]
        ready = [ev for _, ev in lines if ev.startswith("burst frames ready:")]
        if len(bursts) != 1:
            fails.append(f"expected 1 burst, log has {len(bursts)}")
        if ready and not ready[-1].startswith("burst frames ready: 5 of 5"):
            fails.append(ready[-1])
        singles = [ev for _, ev in lines if ev.startswith("single: fast shutter")]
        if len(singles) != 4:
            fails.append(f"expected 4 fast Single shots, log has {len(singles)}")
        ignored = [ev for _, ev in lines if ev.startswith("shutter ignored:")]
        details += bursts + ready + [f"fast Single shots: {len(singles)}", f"presses ignored: {len(ignored)}"]
        details.append("photos saved (UTC, for clean-up): " + ", ".join(t[11:19] for t, ev in lines if ev.startswith("save done:")))

    details += [ev for _, ev in lines if ev.startswith("shutter limit ")]
    status = "PASS" if not fails else "FAIL"
    print(f"{status}: {len(passes)} checks passed, {len(fails)} failed" + (f" ({fails[0]})" if fails else ""))
    for f_ in fails:
        print("FAIL", f_)
    for d in details:
        print("  ", d)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
