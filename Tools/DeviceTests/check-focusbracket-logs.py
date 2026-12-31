#!/usr/bin/env python3
# File: Tools/DeviceTests/check-focusbracket-logs.py
# Description: Reads the camera phone's diagnostics log after focusbracket.sh (in-app -diagFocusBracketTest,
#              FocusBracketTest.swift): every "focus bracket test: PASS|FAIL|SKIP" line, the start and end, the
#              [FOCUS_BRACKET] lines (plan, each photo's asked and reached lens, the verdict, the fallback reason, the focus
#              put back), the [MERGE_BRACKET] lines (start with memory, alignment, done with time and memory, or the
#              refusal) and the save queue. First line: a one-line summary. Exit 0 = every check passed and the test ended.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14)
# Created: 2026-12-31
import argparse
import json
import sys

PREFIX = "focus bracket test: "


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("camera_log")
    ap.add_argument("--since", required=True, help="UTC ISO time, e.g. 2026-12-31T01:00:00Z")
    a = ap.parse_args()

    events = []
    with open(a.camera_log, encoding="utf-8", errors="replace") as f:
        for raw in f:
            try:
                e = json.loads(raw)
            except json.JSONDecodeError:
                continue
            if e.get("time", "") >= a.since:
                events.append(e.get("event", ""))

    passes = [ev for ev in events if ev.startswith(PREFIX + "PASS")]
    skips = [ev for ev in events if ev.startswith(PREFIX + "SKIP")]
    fails = [ev[len(PREFIX):] for ev in events if ev.startswith(PREFIX + "FAIL")]
    if not any(ev.startswith(PREFIX + "start") for ev in events):
        fails.append("no 'focus bracket test: start' line")
    if not any(ev.startswith(PREFIX + "end") for ev in events):
        fails.append("no 'focus bracket test: end' line")
    focus = [ev for ev in events if "[FOCUS_BRACKET]" in ev]
    plans = [ev for ev in focus if " start: " in ev]
    shots = [ev for ev in focus if ": photo " in ev and "lens asked" in ev]
    verdicts = [ev for ev in focus if " taken: " in ev]
    fallbacks = [ev for ev in focus if "one photo taken instead" in ev]
    putback = [ev for ev in focus if "focus put back" in ev]
    if not plans and not fallbacks:
        fails.append("no focus bracket plan or fallback line")
    if plans and not verdicts:
        fails.append("a focus bracket started without a verdict line")
    if len(putback) < len(plans):
        fails.append(f"focus put back {len(putback)} times for {len(plans)} focus brackets")
    merge = [ev for ev in events if "[MERGE_BRACKET]" in ev]
    merge_done = [ev for ev in merge if " in " in ev and "ms (plan" in ev or "refused (" in ev or "FAILED" in ev]
    if not merge:
        fails.append("no [MERGE_BRACKET] line")
    elif not merge_done:
        fails.append("no merged bracket verdict (done, refused or failed)")
    elif any("FAILED" in ev for ev in merge_done):
        fails.append(next(ev for ev in merge_done if "FAILED" in ev))
    queued = [ev for ev in events if ev.startswith("save queued:")]
    done = [ev for ev in events if ev.startswith("save done:")]
    if len(queued) != len(done):
        fails.append(f"save queue: {len(queued)} queued, {len(done)} done")

    status = "PASS" if not fails else "FAIL"
    print(f"focusbracket {status}: {len(passes)} checks passed, {len(skips)} skipped, {len(fails)} failed; "
          f"{len(plans)} focus brackets ({len(shots)} photos), {len(fallbacks)} fallbacks, merge: "
          + (merge_done[-1] if merge_done else "none")
          + (f"; first failure: {fails[0]}" if fails else ""))
    print("--- focus bracket")
    for ev in focus:
        print(ev)
    print("--- merge bracket")
    for ev in merge:
        print(ev)
    print("--- checks")
    for ev in passes + skips:
        print(ev)
    for f in fails:
        print("FAIL " + f)
    return 0 if not fails else 1


if __name__ == "__main__":
    sys.exit(main())
