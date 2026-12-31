#!/usr/bin/env python3
# File: Tools/DeviceTests/test-check-shutter-logs.py
# Description: Mac check of check-shutter-logs.py on made-up camera logs (wired into Tools/run-mac-checks.sh as
#              ShutterLogCheck). Build 13 night run (2026-12-31): the camera phone's pre-capture step saved 43 frames,
#              each once, over 8 presses spread across 5.10 s, and the fixed bound 5–18 called it a problem; and R12's two
#              photos were both taken with haze High although the first press came before the change. Checks:
#                - the pre-capture bound follows the presses' span (0.40 s: 5–18 as before; 5.10 s: 43 passes);
#                - too many frames for the span still fail; a frame from after a press fails;
#                - fast-adjustment-same-instant: Off then High passes, High twice fails (the R12 defect).
#              Usage: python3 -I Tools/DeviceTests/test-check-shutter-logs.py [REPO_ROOT]   Exit 0 = all pass.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 leftovers)
# Created: 2026-12-31
import importlib.util
import json
import os
import sys
import tempfile

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
spec = importlib.util.spec_from_file_location("check_shutter_logs", os.path.join(ROOT, "Tools/DeviceTests/check-shutter-logs.py"))
csl = importlib.util.module_from_spec(spec)
spec.loader.exec_module(csl)

failures = []


def expect(ok, what):
    print(("PASS " if ok else "FAIL ") + what)
    if not ok:
        failures.append(what)


def mark(ms, event):
    return {"stage": "mark", "ms": ms, "time": f"2026-12-31T02:16:{ms // 1000 % 60:02d}Z", "event": event}


def run(events):
    """Problems and report for one camera log made of these events."""
    with tempfile.TemporaryDirectory(prefix="test-check-shutter-") as d:
        path = os.path.join(d, "camera.jsonl")
        with open(path, "w", encoding="utf-8") as f:
            for e in events:
                f.write(json.dumps(e) + "\n")
        problems, report = [], []
        for name, w in csl.windows(csl.events(path, "")).items():
            csl.check(name, w, problems, report)
        return problems, report


def precapture_step(press_ms, frames_per_press, newest="0.03"):
    step = "C05-fast-single-8-precapture"
    ev = [mark(0, f"controls test step {step} begin (asked by camera phone)")]
    for i, (ms, n) in enumerate(zip(press_ms, frames_per_press)):
        ev.append(mark(ms, "shutter pressed (mode Single, delay 0, 0 saving)"))
        shared = "; frames before 0.30 s ago already saved with the previous press" if i else ""
        ev.append(mark(ms + 5, f"pre-capture: {n} frames from the last 1.0 s (oldest 0.95 s before){shared}; "
                               f"window ends at the press, newest {newest} s before it, capture started 0.40 s after the press"))
        ev.append(mark(ms + 900, "save done: single after 1.20 s (0 waiting)"))
    return ev


# The bound itself.
expect(csl.precapture_bounds([0, 400]) == (5, 18, 0.4), "presses within 0.40 s: 5–18, as the fixed bound was")
low, high, span = csl.precapture_bounds([0, 420, 730, 1160, 1630, 2200, 3780, 5100])
expect((low, high) == (5, 65) and abs(span - 5.1) < 1e-9, f"presses over 5.10 s: 5–65 (got {low}–{high})")

# The night run's camera step: 43 frames over 5.10 s, each once.
night = [0, 420, 730, 1160, 1630, 2200, 3780, 5100]
problems, _ = run(precapture_step(night, [10, 4, 0, 8, 0, 9, 10, 2]))
expect(not [p for p in problems if "pre-capture frames saved" in p], f"43 frames over 5.10 s pass ({problems})")

# The remote's fast presses: 11 frames pass, 30 do not (a frame saved twice would look like this).
fast = [0, 57, 114, 171, 228, 285, 342, 400]
problems, _ = run(precapture_step(fast, [10, 1, 0, 0, 0, 0, 0, 0]))
expect(not [p for p in problems if "pre-capture frames saved" in p], f"11 frames over 0.40 s pass ({problems})")
problems, _ = run(precapture_step(fast, [10, 10, 10, 0, 0, 0, 0, 0]))
expect(any("pre-capture frames saved: expected 5–18" in p for p in problems), f"30 frames over 0.40 s fail ({problems})")

# A frame from after the press.
problems, _ = run(precapture_step(fast, [10, 1, 0, 0, 0, 0, 0, 0], newest="-0.20"))
expect(any("frames from after the press" in p for p in problems), f"a frame from after the press fails ({problems})")


def same_instant(first, second):
    step = "C13-fast-adjustment-same-instant"
    return [mark(0, f"controls test step {step} begin (asked by camera phone)"),
            mark(10, "shutter pressed (mode Single, delay 0, 0 saving)"),
            mark(12, "shutter pressed (mode Single, delay 0, 0 saving, overlapping the picture still being taken)"),
            mark(20, f"shot 15 (Single) taken with picture haze {first}, detail 7, contrast -2, shadows 0, highlights 2"),
            mark(30, f"shot 15 (Single) taken with picture haze {second}, detail 7, contrast -2, shadows 0, highlights 2"),
            mark(900, f"adjusting 1 photo(s) with picture haze {first}, detail 7, contrast -2, shadows 0, highlights 2"),
            mark(2900, f"adjusting 1 photo(s) with picture haze {second}, detail 7, contrast -2, shadows 0, highlights 2")]


problems, _ = run(same_instant("Off", "High"))
expect(not problems, f"same instant: Off then High passes ({problems})")
problems, _ = run(same_instant("High", "High"))
expect(any("expected the first shot with haze Off" in p for p in problems), f"same instant: High twice fails, as R12 ({problems})")

print(f"{'FAIL' if failures else 'PASS'}: {len(failures)} failure(s)")
sys.exit(1 if failures else 0)
