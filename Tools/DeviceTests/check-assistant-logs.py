#!/usr/bin/env python3
# File: Tools/DeviceTests/check-assistant-logs.py
# Description: Cross-checks the two phones' logs after an assistant sweep (-diagAssistantSweep, see
#              DigiScope/AssistantSweep.swift):
#                - the sweep's RESULT line on the phone that ran it, and its PASS/FAIL/SKIP step counts;
#                - every Siri/Shortcuts request ("assistant: X asked by Siri/Shortcuts") has an answer
#                  line ("done" or "not done") on the same phone;
#                - every step's begin and readback are in the camera phone's log with the step ID;
#                - when the remote ran it, the camera phone logged its commands as "asked by
#                  Siri/Shortcuts on the remote" (the source travelled over the link).
#              Usage: check-assistant-logs.py <driving phone log.jsonl> <camera phone log.jsonl>
#                     --phone "camera phone"|remote [--since 2026-12-11T19:00:00Z]
#              Prints PASS/FAIL with the first problems; exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
# Created: 2026-12-11
import argparse
import json
import re
import sys


def events(path, since):
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if e.get("stage") == "mark" and (not since or e.get("time", "") >= since):
                out.append(e.get("event", ""))
    return out


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("driver")
    ap.add_argument("camera")
    ap.add_argument("--phone", required=True)
    ap.add_argument("--since", default="")
    a = ap.parse_args()
    drv = events(a.driver, a.since)
    cam = drv if a.driver == a.camera else events(a.camera, a.since)
    prefix = f"assistant sweep ({a.phone}): "
    problems = []

    results = [e for e in drv if e.startswith(prefix + "RESULT")]
    if not results:
        problems.append("no RESULT line on the driving phone")
    steps = {}
    for e in drv:
        m = re.match(re.escape(prefix) + r"step (A[CR]\d\d-\S+) (PASS|FAIL|SKIP)", e)
        if m:
            steps[m.group(1)] = m.group(2)
    failed = [s for s, r in steps.items() if r == "FAIL"]
    if failed:
        problems.append("failed steps: " + ", ".join(failed))

    # Every request answered.
    asked = [re.match(r"assistant: (.+?) asked by Siri/Shortcuts", e).group(1) for e in drv
             if re.match(r"assistant: .+? asked by Siri/Shortcuts", e)]
    answered = [re.match(r"assistant: (.+?) (done|not done): ", e).group(1) for e in drv
                if re.match(r"assistant: .+? (done|not done): ", e)]
    for request in set(asked):
        if answered.count(request) < asked.count(request):
            problems.append(f"request without an answer line: {request}")
    if not asked:
        problems.append("no 'asked by Siri/Shortcuts' lines on the driving phone")

    # Step IDs on the camera phone (begin and readback), for steps that ran.
    for sid, r in steps.items():
        if r == "SKIP":
            continue
        if not any(f"controls test step {sid} begin (asked by Siri/Shortcuts" in e for e in cam):
            problems.append(f"{sid}: no begin line with source Siri/Shortcuts on the camera phone")
        if not any(f"controls test step {sid} readback" in e for e in cam):
            problems.append(f"{sid}: no readback line on the camera phone")

    if a.phone == "remote":
        if not any("(asked by Siri/Shortcuts on the remote)" in e for e in cam):
            problems.append("camera phone never logged a command as asked by Siri/Shortcuts on the remote")

    counts = {k: list(steps.values()).count(k) for k in ("PASS", "FAIL", "SKIP")}
    summary = f"{len(steps)} steps ({counts['PASS']} PASS, {counts['FAIL']} FAIL, {counts['SKIP']} SKIP), {len(asked)} requests"
    if problems:
        print(f"FAIL {summary}")
        for p in problems[:30]:
            print(f"  - {p}")
        return 1
    print(f"PASS {summary}; every request answered and every step on the camera phone's log")
    return 0


if __name__ == "__main__":
    sys.exit(main())
