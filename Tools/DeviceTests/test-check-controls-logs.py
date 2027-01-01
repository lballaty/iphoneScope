#!/usr/bin/env python3
# File: Tools/DeviceTests/test-check-controls-logs.py
# Description: Mac check of check-controls-logs.py on made-up logs (wired into Tools/run-mac-checks.sh as ControlsLogCheck).
#              iPad run 2026-12-31 (ui-camera-FocusExposureColour): 37 of 37 steps passed but the cross-check reported 14
#              problems, "remote log has no 'received the readback'", for UC4–UC17: the remote app had gone to the
#              background (a cancelled drag at its bottom edge, a system gesture) and logged nothing until it came back.
#              Checks:
#                - steps inside the remote's own "app in the background" … "app on screen" period are NOT CHECKED, named
#                  with the period and the cancelled touch, and are not problems (exit 0);
#                - the same missing lines with the remote app on screen are still problems (exit 1);
#                - a camera-side problem inside the period is still a problem.
#              Usage: python3 -I Tools/DeviceTests/test-check-controls-logs.py [REPO_ROOT]   Exit 0 = all pass.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 iPad run fixes)
# Created: 2026-12-31
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): --no-remote (camera-only run) passes a clean camera log, still fails a
#               camera-side problem, and never asks for remote lines
import json
import os
import subprocess
import sys
import tempfile

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CHECKER = os.path.join(ROOT, "Tools/DeviceTests/check-controls-logs.py")
failures = []


def expect(ok, what):
    print(("PASS " if ok else "FAIL ") + what)
    if not ok:
        failures.append(what)


def mark(sec, event, ms=None):
    return {"stage": "mark", "ms": ms if ms is not None else sec * 1000, "time": f"2026-12-31T11:22:{sec:02d}Z", "event": event}


def camera_steps(acted=True):
    out = []
    for i, sid in enumerate(["UC1", "UC2", "UC3"]):
        t = 10 + i * 10
        out.append(mark(t, f"controls test step {sid} begin (asked by camera phone)"))
        if acted:
            out.append(mark(t + 1, "command setLensPosition(1.0) (asked by camera phone)"))
        out.append(mark(t + 3, f"controls test step {sid} readback (asked by camera phone): camera itself: zoom 1.00"))
    return out


def remote_lines(sid, t):
    return [mark(t, f"controls test step {sid}: remote received the readback; remote shows focus locked"),
            mark(t + 1, f"controls test step {sid}: remote shows after 1 s focus locked")]


def run(cam, rem):
    with tempfile.TemporaryDirectory(prefix="test-check-controls-") as d:
        cp, rp = os.path.join(d, "camera.jsonl"), os.path.join(d, "remote.jsonl")
        for path, events in ((cp, cam), (rp, rem)):
            with open(path, "w", encoding="utf-8") as f:
                f.write("".join(json.dumps(e) + "\n" for e in events))
        p = subprocess.run([sys.executable, "-I", CHECKER, cp, rp], capture_output=True, text=True)
        return p.returncode, p.stdout


# 1. UC2 and UC3 while the remote app was in the background (from 11:22:18 to 11:22:45), after a cancelled drag.
away = remote_lines("UC1", 14) + [
    mark(17, "touch trace: drag 570,934 on _UIHostingView<X> (window 1), 1 finger, 63 ms, moved 36 pt, CANCELLED", ms=17000),
    mark(17, "app inactive, battery 100%", ms=17050),
    mark(18, "app in the background, battery 100%", ms=18000),
    mark(45, "app inactive, battery 100%", ms=45000),
    mark(45, "app on screen, battery 100%", ms=45200),
]
rc, out = run(camera_steps(), away)
expect(rc == 0, f"steps in the remote's background period are not problems (exit {rc})")
expect("log cross-check problems: 0; not cross-checked (remote app in the background): 2" in out, "summary counts 2 not cross-checked")
expect("LOG NOT CHECKED UC2–UC3 (2 steps)" in out and "from 2026-12-31T11:22:18Z to 2026-12-31T11:22:45Z" in out,
       "the NOT CHECKED line names the steps and the period")
expect("drag at 570,934 pt, 63 ms, moved 36 pt was cancelled" in out, "the cancelled touch before it is named")
expect("LOG FAIL" not in out, "no LOG FAIL line")

# 2. The same missing lines with the remote app on screen: still problems.
rc, out = run(camera_steps(), remote_lines("UC1", 14))
expect(rc == 1, f"missing remote lines with the app on screen fail (exit {rc})")
expect("log cross-check problems: 2" in out and "LOG FAIL UC2: remote log has no 'received the readback'" in out,
       "they are reported as before")
expect("not cross-checked" not in out, "nothing called not cross-checked")

# 3. A camera-side problem inside the period is still a problem.
rc, out = run(camera_steps(acted=False), away)
expect(rc == 1 and "no log line on the camera phone for what was carried out" in out,
       f"a camera-side problem in the period still fails (exit {rc})")

# 4. No background, all lines present: clean.
rc, out = run(camera_steps(), remote_lines("UC1", 14) + remote_lines("UC2", 24) + remote_lines("UC3", 34))
expect(rc == 0 and "log cross-check problems: 0; test step FAILs: 0" in out, f"all lines present: clean (exit {rc})")

# Camera-only run (--no-remote): the camera phone's own sweep judged from its log alone.
with tempfile.TemporaryDirectory(prefix="test-check-controls-") as d:
    cp = os.path.join(d, "camera.jsonl")
    for acted, want_rc in ((True, 0), (False, 1)):
        with open(cp, "w", encoding="utf-8") as f:
            f.write("".join(json.dumps(e) + "\n" for e in camera_steps(acted)))
        p = subprocess.run([sys.executable, "-I", CHECKER, cp, "--no-remote"], capture_output=True, text=True)
        expect(p.returncode == want_rc and "remote lines not checked (camera-only run, no remote)" in p.stdout
               and "remote log has no" not in p.stdout,
               f"--no-remote: {'clean camera log passes' if acted else 'a camera-side problem still fails'} without asking for remote lines (exit {p.returncode})")

print("test-check-controls-logs: all passed" if not failures else f"test-check-controls-logs: {len(failures)} FAILED")
sys.exit(0 if not failures else 1)
