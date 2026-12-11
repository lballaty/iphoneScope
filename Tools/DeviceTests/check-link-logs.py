#!/usr/bin/env python3
# File: Tools/DeviceTests/check-link-logs.py
# Description: Oracle for link.sh: splits the remote's log into launches ("link: starting as remote"), and for each
#              finds the first "link remote attempt N: … CONNECTED +x ms (y ms after starting to look)". PASS needs
#              every launch connected within the window, the median y within --target-ms (5000) and no
#              "link self-check FAILED" line on either side. Prints per launch: attempts, y, and the network state of
#              the first attempt. First line: summary. Exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
import argparse
import json
import re
import statistics
import sys


def events(path, since):
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for raw in f:
            try:
                e = json.loads(raw)
            except json.JSONDecodeError:
                continue
            if e.get("time", "") >= since:
                out.append((e.get("time", "")[11:19], e.get("event", "")))
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("camera_log")
    ap.add_argument("remote_log")
    ap.add_argument("--since", required=True)
    ap.add_argument("--launches", type=int, required=True)
    ap.add_argument("--target-ms", type=int, default=5000)
    a = ap.parse_args()
    cam, rem = events(a.camera_log, a.since), events(a.remote_log, a.since)
    fails, rows = [], []

    for side, log in (("camera", cam), ("remote", rem)):
        fails += [f"{side}: {ev}" for _, ev in log if "link self-check FAILED" in ev]

    launches, current = [], None
    for t, ev in rem:
        if ev.startswith("link: starting as remote"):
            current = {"start": t, "attempts": 0, "connected_ms": None, "network": None}
            launches.append(current)
        elif current is not None:
            if m := re.match(r"link remote attempt (\d+): (?:inviting|connecting to) .*?network (.*?), (transport|invite timeout|radios)", ev):
                current["attempts"] = max(current["attempts"], int(m.group(1)))
                current["network"] = current["network"] or m.group(2)
            if current["connected_ms"] is None and (m := re.search(r"CONNECTED \+\d+ ms \((\d+) ms after starting to look\)", ev)):
                current["connected_ms"] = int(m.group(1))

    if len(launches) != a.launches:
        fails.append(f"{len(launches)} remote launches in the log, expected {a.launches}")
    times = [l["connected_ms"] for l in launches if l["connected_ms"] is not None]
    for i, l in enumerate(launches, 1):
        if l["connected_ms"] is None:
            fails.append(f"launch {i} ({l['start']}) never connected ({l['attempts']} attempts)")
        rows.append(f"launch {i} {l['start']}: {'not connected' if l['connected_ms'] is None else str(l['connected_ms']) + ' ms'}, "
                    f"{l['attempts']} attempt(s), network {l['network'] or 'unknown'}")
    median = statistics.median(times) if times else None
    if median is not None and median > a.target_ms:
        fails.append(f"median time to connect {median:.0f} ms, target {a.target_ms} ms")

    summary = f"{len(times)}/{len(launches)} connected, median {median:.0f} ms" if median is not None else f"0/{len(launches)} connected"
    transports = sorted({m.group(1) for _, ev in rem if (m := re.search(r"transport (MultipeerConnectivity|Network\.framework)", ev))})
    summary += f" ({', '.join(transports) or 'transport not logged'})"
    print(("PASS: " if not fails else "FAIL: ") + summary + (f"; {fails[0]}" if fails else ""))
    for f_ in fails:
        print("FAIL", f_)
    for r in rows:
        print("  " + r)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
