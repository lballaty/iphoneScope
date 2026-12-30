#!/usr/bin/env python3
# File: Tools/DeviceTests/check-shutterdelay-logs.py
# Description: Reads the camera phone's diagnostics log after the shutter delay test (-diagShutterDelayTest,
#              DigiScope/ShutterDelayTest.swift; Design/Shutter-Delay.md). Per group (auto-quality, auto-fast,
#              manual-quality, locked-quality), from its "begin" to its "end" line:
#                - every press gives one photo with a SHUTTER_TIMING line (5 presses, 5 lines, all saved);
#                - press→asked (the app's own wait before the camera is asked), press→taken (iOS: taken by the sensor),
#                  the frame's own time against the press, press→saved (in Photos); medians and all values;
#                - press→capture start (the app's bookkeeping before the shot starts; ~65 ms in two of the baseline's presses).
#              Also the test's own PASS/FAIL lines (idle before each press, photos taken, settings put back), the photo
#              output's options line (zero shutter lag, responsive, fast prioritization, deferred) and the save times for
#              clean-up. First line: one-line summary. Exit 0 = all good, 1 = a problem.
#              Usage: check-shutterdelay-logs.py CAMERA_LOG [--since 2026-12-30T22:00:00Z]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
# Created: 2026-12-30
import json
import re
import sys

TIMING = re.compile(r"\[SHUTTER_TIMING\] capture (?P<id>\d+) \((?P<ref>press|shot start), (?P<exp>\w+)\): "
                    r"press→asked (?:(?P<asked>-?\d+) ms(?: \(requested at (?P<req>-?\d+) ms, session queue from (?P<queue>-?\d+) ms\))?|not asked), "
                    r"press→taken (?:(?P<taken>-?\d+) ms|not reported), "
                    r"frame (?:(?P<frame>\d+) ms (?P<side>before|after) the \w+(?: \w+)?|time not reported), "
                    r"press→saved (?:(?P<saved>-?\d+) ms|not saved)")
BEGIN = re.compile(r"^shutter delay test: group (\S+) begin(.*)$")
END = re.compile(r"^shutter delay test: group (\S+) end")


def marks(path, since):
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            try:
                e = json.loads(line)
            except ValueError:
                continue
            if e.get("stage") != "mark" or (since and e.get("time", "") < since):
                continue
            out.append(e)
    return out


def median(v):
    if not v:
        return None
    s = sorted(v)
    n = len(s)
    return s[n // 2] if n % 2 else (s[n // 2 - 1] + s[n // 2]) / 2


def fmt(v):
    m = median(v)
    return f"{v} (median {m:.0f})" if m is not None else "none"


def main():
    args = sys.argv[1:]
    since = None
    if "--since" in args:
        i = args.index("--since")
        since = args[i + 1]
        del args[i:i + 2]
    evs = marks(args[0], since)
    problems, report, medians = [], [], []
    current, header, group = None, "", []
    for e in evs:
        ev = e["event"]
        m = BEGIN.match(ev)
        if m:
            current, header, group = m.group(1), m.group(2).strip(), []
            continue
        if END.match(ev) and current:
            pressed = [x for x in group if x["event"].startswith("shutter pressed")]
            starts = [x for x in group if x["event"].startswith("capture start: single")]
            lines = [TIMING.search(x["event"]) for x in group if "[SHUTTER_TIMING]" in x["event"]]
            bad = [x["event"] for x in group if "[SHUTTER_TIMING]" in x["event"] and not TIMING.search(x["event"])]
            lines = [l for l in lines if l]
            def ints(name):
                return [int(l.group(name)) for l in lines if l.group(name) is not None]
            asked, req, queue, taken, saved = ints("asked"), ints("req"), ints("queue"), ints("taken"), ints("saved")
            frame = [(-1 if l.group("side") == "before" else 1) * int(l.group("frame")) for l in lines if l.group("frame") is not None]
            to_start = []
            for p in pressed:
                after = [s["ms"] for s in starts if s["ms"] >= p["ms"]]
                if after:
                    to_start.append(after[0] - p["ms"])
            report.append(f"{current} {header}: press→asked ms {fmt(asked)}"
                          + (f" (requested at {fmt(req)}, session queue from {fmt(queue)})" if req else "")
                          + f"; press→taken ms {fmt(taken)}; "
                          f"frame vs press ms {fmt(frame)}; press→saved ms {fmt(saved)}; press→capture start ms {fmt(to_start)}")
            medians.append(f"{current} taken {median(taken) if taken else 'n/a'} saved {median(saved) if saved else 'n/a'}")
            if len(pressed) != 5:
                problems.append(f"{current}: {len(pressed)} presses, expected 5")
            if len(lines) != 5:
                problems.append(f"{current}: {len(lines)} SHUTTER_TIMING lines, expected 5")
            if len(saved) != len(lines):
                problems.append(f"{current}: {len(lines) - len(saved)} photo(s) not saved")
            if bad:
                problems.append(f"{current}: SHUTTER_TIMING line(s) not in the expected form: {bad[:2]}")
            # Shutter sound (R4): every photo of a "-silent" group asked iOS for no sound, no other photo did.
            asks = [x["event"] for x in group if re.match(r"^capture \d+ asks for processing", x["event"])]
            silent = [a for a in asks if a.endswith(", shutter sound off")]
            want_silent = current.endswith("-silent")
            if want_silent and len(silent) != len(asks):
                problems.append(f"{current}: {len(asks) - len(silent)} of {len(asks)} photos asked with the shutter sound on")
            if not want_silent and silent:
                problems.append(f"{current}: {len(silent)} photo(s) asked for no shutter sound with the switch on")
            if want_silent:
                report.append(f"{current}: {len(silent)} of {len(asks)} photos asked iOS for no shutter sound")
            current = None
            continue
        if current:
            group.append(e)
    if not medians:
        problems.append("no group begin/end lines (did the test run?)")
    fails = [e["event"] for e in evs if e["event"].startswith("shutter delay test: FAIL")]
    problems += fails
    options = [e["event"] for e in evs if e["event"].startswith("photo output: zero shutter lag")]
    sound = [e["event"] for e in evs if e["event"].startswith("shutter sound")]
    saves = [e["time"][11:19] for e in evs if e["event"].startswith("save done: single")]
    print(f"shutter delay: {len(problems)} problem(s); medians ms: {'; '.join(medians)}")
    for r in report:
        print(r)
    for o in options[-1:] + sound[-2:]:
        print(o)
    print("photos saved (UTC, for clean-up): " + ", ".join(saves))
    for p in problems:
        print("PROBLEM " + p)
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
