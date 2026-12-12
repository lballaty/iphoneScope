#!/usr/bin/env python3
# File: Tools/DeviceTests/check-transfer-logs.py
# Description: Oracle for transfer.sh ("Save photos on"): reads the camera phone's and the remote's diagnostics logs
#              since a UTC time. PASS needs: the in-app self-test PASS; no "self-check FAILED" line (transfer: resend
#              storm, message loop, Photos prompt without Continue; link: simulator on the real link; layout: banner cut
#              off) on either side; the banner shown on both; every queued item confirmed with matching hashes and
#              saved once on the remote (no duplicate); the expected item count; the queue reloaded after the camera
#              relaunch; a dropped item resent and confirmed. Prints a transfer-time table (labelled with the link's
#              network). First line: summary. Exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
# Created: 2026-12-11
import argparse
import json
import re
import sys
from collections import Counter


def lines(path, since):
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
    ap.add_argument("--expect-items", type=int, default=7, help="items the steps queue (2+1+2+1+1)")
    a = ap.parse_args()
    cam, rem = lines(a.camera_log, a.since), lines(a.remote_log, a.since)
    fails, info = [], []

    def has(log, pattern):
        return [ev for _, ev in log if re.search(pattern, ev)]

    if not has(cam, r"^transfer test: PASS"):
        fails.append("in-app self-test: " + (has(cam, r"^transfer test: FAIL") or ["no PASS line"])[0])
    for side, log in (("camera", cam), ("remote", rem)):
        for ev in has(log, r"self-check FAILED"):
            fails.append(f"{side}: {ev}")
        if not has(log, r"^transfer banner shown at"):
            fails.append(f"{side}: no 'transfer banner shown' line (banner check did not run)")

    queued = {}
    for t, ev in cam:
        m = re.match(r"transfer: queued (\w+) ([0-9A-F]{8}) ", ev)
        if m:
            queued.setdefault(m.group(2), (t, m.group(1)))
    confirmed = {m.group(1) for ev in has(cam, r"confirmed by the remote \(hashes match")
                 if (m := re.search(r" ([0-9A-F]{8}) \(", ev))}
    saved = Counter(m.group(1) for ev in has(rem, r"saved in Photos")
                    if (m := re.search(r" ([0-9A-F]{8}) saved in Photos", ev)))
    if len(queued) != a.expect_items:
        fails.append(f"{len(queued)} items queued, expected {a.expect_items}")
    for item, (t, kind) in sorted(queued.items(), key=lambda x: x[1][0]):
        if item not in confirmed:
            fails.append(f"{kind} {item} (queued {t}) never confirmed with matching hashes")
        if saved[item] != 1:
            fails.append(f"{kind} {item} saved {saved[item]} times on the remote (expected once)")
    for ev in has(cam, r"HASH MISMATCH"):
        fails.append(ev)

    reloads = [int(m.group(1)) for ev in has(cam, r"^transfer: queue loaded") if (m := re.search(r"loaded, (\d+) item", ev))]
    if not any(n >= 2 for n in reloads):
        fails.append(f"queue never reloaded with the 2 waiting photos after the camera relaunch (loads: {reloads})")

    dropped = [m.group(1)[:8] for ev in has(cam, r"link dropped while sending") if (m := re.search(r"sending ([0-9A-F-]+)", ev))]
    if not dropped:
        fails.append("the link was never dropped mid-transfer (drop step too early or too late: check the timing)")
    for item in dropped:
        resent = [ev for ev in has(cam, r"^transfer: timing ") if item in ev and "done" in ev]
        if not resent:
            fails.append(f"dropped item {item} was not resent and confirmed")
        else:
            info.append(f"dropped item {item}: {resent[-1][len('transfer: timing '):]}")

    info.append("transfer times (camera side):")
    info += ["  " + t + " " + ev[len("transfer: "):] for t, ev in cam if ev.startswith("transfer: file ")]
    info += ["  " + t + " " + ev[len("transfer: "):] for t, ev in cam if ev.startswith("transfer: timing ")]
    networks = {m.group(1) for ev in has(cam, r"^transfer: sending ") if (m := re.search(r"link (online[^;]*)", ev))}
    info.append("link network while sending: " + ("; ".join(sorted(networks)) or "unknown"))
    info.append("photos and videos added (camera queue times, UTC): " + ", ".join(f"{t} {k}" for t, k in sorted(queued.values())))

    status = "PASS" if not fails else "FAIL"
    print(f"{status}: {len(queued)} items, {len(confirmed)} confirmed, {len(fails)} problem(s)" + (f": {fails[0]}" if fails else ""))
    for f_ in fails:
        print("FAIL", f_)
    for line in info:
        print(line)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
