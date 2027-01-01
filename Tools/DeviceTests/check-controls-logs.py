#!/usr/bin/env python3
# File: Tools/DeviceTests/check-controls-logs.py
# Description: Cross-checks the two phones' diagnostics logs after an all-controls test (in-app sweep
#              R../C.. steps, or UI-test UR../UC.. steps). For every step ID:
#                - the camera phone logged its begin and its readback (the step reached the executing phone);
#                - between begin and readback the camera phone logged what it carried out ("command …",
#                  "touch: …", a focus/exposure/setting line, "tap ignored: …" for a margin tap, or the
#                  test's own "no change: …" when there was nothing to do) – a control with no log line
#                  there is a FAIL;
#                - the remote logged receiving the readback, and what it showed then and 1 s later (both
#                  phones' logs line up step by step).
#              Also reports the test's own PASS/FAIL lines. Exit 0 = all good, 1 = a FAIL.
#              Usage: check-controls-logs.py CAMERA_LOG REMOTE_LOG [--since 2026-12-11T19:00:00Z]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06): a readback within 400 ms of
#               an unasked lens move in its step is a problem (read back while the lens was still moving)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build13 iPad run fixes): steps the remote could not log because its app was in the background (its own
#               "app in the background" … "app on screen" lines) are reported as NOT CHECKED with that period and the
#               touch just before it, not as 14 bare problems (iPad run 2026-12-31, ui-camera-FocusExposureColour: the
#               iPad remote went to the background at 11:22:27 after a cancelled drag at its bottom edge, a system
#               gesture, and came back at 11:24:46; UC4–UC17 ran meanwhile). A missing line outside such a period is
#               still a problem.
# Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-aa3393fb1cae6c56d): --no-remote CAMERA_LOG for a camera-only run (DEVICE_CAMERA_ONLY=1): the
#               camera phone's own sweep checked from its log alone; the remote's lines are not asked for, and the first
#               line says so
import json
import re
import sys

# A readback this soon after the lens last moved on its own caught it moving (the test waits for 0.5 s still).
LENS_STILL_MS = 400


def away_periods(rem):
    """[(start, end, why)] when the remote app was in the background, from its own log lines ("time" strings, UTC).
    Starts at "app in the background", ends at "app on screen" or a new launch (ms 0). `why` names a touch cancelled up
    to 3 s before it (a system gesture such as the home swipe, not the test's own touches)."""
    periods, start, why, last_touch = [], None, "", None
    for e in rem:
        ev, t = e["event"], e.get("time", "")
        if ev.startswith("touch trace:"):
            last_touch = e
        if ev.startswith("app in the background"):
            if start is None:
                start, why = t, ""
                if last_touch is not None and "CANCELLED" in last_touch["event"] \
                        and 0 <= e.get("ms", 0) - last_touch.get("ms", 0) <= 3000:
                    m = re.match(r"touch trace: (\w+) ([\d,]+) .*?, (\d+ ms), (moved \d+ pt)", last_touch["event"])
                    what = f"{m.group(1)} at {m.group(2)} pt, {m.group(3)}, {m.group(4)}" if m else "a touch"
                    why = f"; just before it a {what} was cancelled (a system gesture such as the home swipe, not a test touch)"
        elif start is not None and (ev.startswith("app on screen") or e.get("ms") == 0):
            periods.append((start, t, why))
            start = None
    if start is not None:
        periods.append((start, "the end of the log", why))
    return periods


def away_during(periods, first, last):
    """The period overlapping the step's camera-phone times first..last, or None."""
    for p in periods:
        end = p[1] if p[1] != "the end of the log" else "9999"
        if first <= end and last >= p[0]:
            return p
    return None


def events(path, since):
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


def main():
    args = [a for a in sys.argv[1:]]
    since = ""
    if "--since" in args:
        i = args.index("--since")
        since = args[i + 1]
        del args[i:i + 2]
    # Steps where nothing should happen (touches on empty areas, baselines): no "carried out" line needed.
    quiet = set()
    if "--expect-quiet" in args:
        i = args.index("--expect-quiet")
        quiet = {s for s in args[i + 1].split(",") if s}
        del args[i:i + 2]
    no_remote = "--no-remote" in args
    if no_remote:
        args.remove("--no-remote")
    if len(args) != (1 if no_remote else 2):
        print(__doc__ or "usage: check-controls-logs.py CAMERA_LOG REMOTE_LOG [--since T] | CAMERA_LOG --no-remote [--since T]")
        return 2
    cam = events(args[0], since)
    rem = [] if no_remote else events(args[1], since)
    begin = re.compile(r"^controls test step (\S+) begin")
    readback = re.compile(r"^controls test step (\S+) readback")
    received = re.compile(r"^controls test step (\S+): remote received the readback")
    after = re.compile(r"^controls test step (\S+): remote shows after 1 s")
    acted = re.compile(r"^(command |touch: |focus |autofocus |link received |exposure|white balance|night mode|camera phone screen|live view|stream loupe|setups|configuration|settings saved|repeat|zoom"
                       # A tap in a margin is logged as ignored; a step that found nothing to do (tab
                       # already shown, a greyed control checked) says so (device pass 2026-12-12 02:53).
                       r"|tap ignored: |controls test \([^)]+\): no change: )")

    steps, order = {}, []
    for idx, e in enumerate(cam):
        ev = e["event"]
        m = begin.match(ev)
        if m:
            sid = m.group(1)
            if sid.endswith("-end"):
                continue
            if sid not in steps:
                order.append(sid)
            steps.setdefault(sid, {})["begin"] = idx
            continue
        m = readback.match(ev)
        if m and m.group(1) in steps:
            steps[m.group(1)]["readback"] = idx
    for e in rem:
        for key, rx in (("received", received), ("after", after)):
            m = rx.match(e["event"])
            if m and m.group(1) in steps:
                steps[m.group(1)][key] = True

    # A step the test itself SKIPped (e.g. no margin at that edge) stops before its readback.
    skipped = set()
    for e in cam + rem:
        m = re.search(r"controls test \((?:remote|camera phone)\): step (\S+) SKIP", e["event"])
        if m:
            skipped.add(m.group(1))

    periods = away_periods(rem)
    not_checked = {}
    fails = []
    for sid in order:
        if sid in skipped:
            continue
        s = steps[sid]
        problems = []
        first = cam[s["begin"]].get("time", "")
        last = cam[s["readback"]].get("time", first) if "readback" in s else first
        away = away_during(periods, first, last) if not (s.get("received") and s.get("after")) else None
        if "readback" not in s:
            problems.append("camera phone never read it back")
        elif sid not in quiet:
            between = [cam[i]["event"] for i in range(s["begin"] + 1, s["readback"])]
            if not any(acted.match(ev) for ev in between):
                problems.append("no log line on the camera phone for what was carried out")
            # Read back while the lens was still moving on its own (final Build 5 device run 2026-12-15, C29:
            # an autofocus scan ran 1.4 s after "locked", and the readback caught it mid-scan).
            moved = [cam[i] for i in range(s["begin"] + 1, s["readback"]) if "focus: lens moved while locked" in cam[i]["event"]]
            if moved and cam[s["readback"]].get("ms", 0) - moved[-1].get("ms", 0) < LENS_STILL_MS:
                problems.append(f"read back while the lens was still moving (last move {cam[s['readback']].get('ms', 0) - moved[-1].get('ms', 0)} ms before)")
        if no_remote:
            pass  # camera-only run: the remote was not there to log anything
        elif away is not None:
            # The remote app was in the background: it could not log the step. Not checked, with the reason.
            not_checked.setdefault(away, []).append(sid)
        else:
            if not s.get("received"):
                problems.append("remote log has no 'received the readback'")
            if not s.get("after"):
                problems.append("remote log has no 'shows after 1 s'")
        if problems:
            fails.append(f"{sid}: " + "; ".join(problems))

    results = [e["event"] for e in cam + rem if re.search(r"controls test \((remote|camera phone)\): (step \S+ (PASS|FAIL|SKIP)|summary|RESULT)", e["event"])]
    test_fails = [r for r in results if " FAIL" in r and "summary" not in r and "RESULT" not in r]
    unchecked = sum(len(v) for v in not_checked.values())
    away_text = f"; not cross-checked (remote app in the background): {unchecked}" if unchecked else ""
    remote_text = "; remote lines not checked (camera-only run, no remote)" if no_remote else ""
    print(f"steps seen on the camera phone: {len(order)} ({len(skipped)} skipped by the test); log cross-check problems: {len(fails)}{away_text}{remote_text}; test step FAILs: {len(test_fails)}")
    for (start, end, why), sids in not_checked.items():
        span = sids[0] if len(sids) == 1 else f"{sids[0]}–{sids[-1]}"
        print(f"LOG NOT CHECKED {span} ({len(sids)} steps): the remote app was in the background from {start} to {end} "
              f"(its own log: 'app in the background' … 'app on screen'), so it logged nothing for them{why}")
    for f in fails:
        print("LOG FAIL " + f)
    for r in results:
        if "summary" in r or "RESULT" in r or " FAIL" in r:
            print(r)
    return 1 if fails or test_fails or not order else 0


if __name__ == "__main__":
    sys.exit(main())
