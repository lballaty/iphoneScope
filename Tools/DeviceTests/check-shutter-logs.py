#!/usr/bin/env python3
# File: Tools/DeviceTests/check-shutter-logs.py
# Description: Checks the camera phone's diagnostics log after the fast-shutter sweep (-diagShutterTest,
#              steps R..-fast-* / C..-fast-*, lead ADDITION 2026-12-11 21:30). Per step, from the camera's
#              own lines between the step's begin and the next step's begin:
#                - presses: "shutter pressed" = presses made; "shutter ignored" only with the reason
#                  "N photos still being saved" (any other reason is a FAIL);
#                - saves: "save done" per picture; "photos saved: N item(s), K with RAW" (no "save FAILED");
#                - Single ×8: 8 pressed, 8 saved; Burst ×2: 2 saves of 3 photos, frames taken in order;
#                  RAW ×4: 4 photos each with RAW; adjustment between shots: each photo saved with the
#                  adjustments it was taken with; Repeat: "repeat finished" and its timelapse saved;
#                - seconds from each press to "taken by the sensor", and presses per second (from the test).
#              Prints the photos added to Photos (for the operator's clean-up). Exit 0 = all good, 1 = a FAIL.
#              Usage: check-shutter-logs.py CAMERA_LOG [REMOTE_LOG] [--since 2026-12-11T19:00:00Z]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
# Created: 2026-12-11
# Last Updated: 2026-12-14 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-05): fast-single-8-precapture
#               (pre-capture 1 s: every press taken, each live frame saved once)
# Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-06): any step read back within
#               400 ms of an unasked lens move is a problem
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               b13 leftovers): pre-capture's bound follows the presses' span (precapture_bounds) and no frame may come from
#               after a press; fast-adjustment-same-instant (shutter, haze High, shutter back to back) checked as -between.
#               Tested by test-check-shutter-logs.py.
import json
import re
import sys
from datetime import datetime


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


BEGIN = re.compile(r"^controls test step (\S+) begin")
SAVED = re.compile(r"^photos saved: (\d+) item\(s\), (\d+) with RAW")
TAKEN_WITH = re.compile(r"^shot \d+ \(\w+\) taken with picture (.*)$")
ADJUSTING = re.compile(r"^adjusting \d+ photo\(s\) with picture (.*)$")
SENSOR = re.compile(r"^capture (\d+) taken by the sensor")
PRE = re.compile(r"^pre-capture: (\d+) frames from the last")
PRE_LAG = re.compile(r"capture started (-?[\d.]+) s after the press")
# Pre-capture keeps live frames at this rate (FrameBurstSettings.preCaptureRate, 10 a second) and saves each once.
PRE_RATE = 10
PRE_SECONDS = 1.0


def precapture_bounds(press_ms):
    """Frames expected from presses at these times (ms) with pre-capture 1 s: at least 5, at most the presses' span plus
    the 1 s before the first, at 10 a second, plus 4 for the cadence and the frame at each window's edge. The fixed 5–18
    fitted only presses within ~0.4 s (the remote's 17 a second); the camera phone's own taps came 1.4 a second in the
    build 13 night run (5.10 s), where 43 frames, each once, was right (Design/Build13-Regression-Layout-Fixes.md)."""
    span = (max(press_ms) - min(press_ms)) / 1000 if press_ms else 0.0
    return 5, int(round((span + PRE_SECONDS) * PRE_RATE)) + 4, span


RATE = re.compile(r"fast shutter (\S+): (\d+) presses in ([\d.]+) s \(([\d.]+) presses/s\)")


def windows(evs):
    """Step id -> its camera events (from its begin to the next step's begin)."""
    out, current = {}, None
    for e in evs:
        m = BEGIN.match(e.get("event", ""))
        if m:
            current = m.group(1)
            out.setdefault(current, [])
        if current:
            out[current].append(e)
    return out


def check(name, w, problems, report, later=()):
    ev = [e["event"] for e in w]
    pressed = [e for e in w if e["event"].startswith("shutter pressed")]
    ignored = [x for x in ev if x.startswith("shutter ignored")]
    # Refused presses with an expected reason: the save queue full, or a repeat of the same press
    # within the duplicate window (main f210d1f: "shutter ignored: duplicate within 0.15 s (from …)").
    duplicates = [x for x in ignored if x.startswith("shutter ignored: duplicate within")]
    bad_ignored = [x for x in ignored if not re.search(r"\d+ photos still being saved", x) and x not in duplicates]
    saves = [x for x in ev if x.startswith("save done")]
    saved = [SAVED.match(x) for x in ev if SAVED.match(x)]
    failed = [x for x in ev if "save FAILED" in x or "Capture failed" in x or "frame failed" in x]
    lag = []
    sensor = [(e["ms"], int(SENSOR.match(e["event"]).group(1))) for e in w if SENSOR.match(e["event"])]
    for p in pressed:
        after = [ms for ms, _ in sensor if ms >= p["ms"]]
        if after:
            lag.append((after[0] - p["ms"]) / 1000)
    report.append(f"{name}: {len(pressed)} pressed, {len(ignored)} refused ({len(duplicates)} as duplicates), {len(saves)} saves done, "
                  f"photos saved {[int(m.group(1)) for m in saved]} (RAW {[int(m.group(2)) for m in saved]}), "
                  f"press→sensor s {[round(x, 2) for x in lag]}")
    if bad_ignored:
        problems.append(f"{name}: shutter ignored for another reason: {bad_ignored}")
    if failed:
        problems.append(f"{name}: capture or save failed: {failed}")
    # A photo lost in any step but the lost-photo run is a FAIL (lead's run 2026-12-11 23:44: steps PASSed
    # while a RAW failed and two Singles were never delivered).
    lost = [x for x in ev if x.startswith("single photo not saved") or "Photo not saved" in x or "NOT DELIVERED" in x]
    if lost and not name.endswith("give-up"):
        problems.append(f"{name}: photo(s) lost: {lost[:3]}")

    def want(label, expected, actual):
        if expected != actual:
            problems.append(f"{name}: {label}: expected {expected}, got {actual}")

    speed = [x for x in ev if re.search(r"^capture \d+: speed priority", x)]
    given_up = [x for x in ev if "NOT DELIVERED" in x]
    if name.endswith("fast-single-8"):
        want("shutter pressed", 8, len(pressed))
        want("saves done", 8, len(saves))
        want("photos saved", 8, sum(int(m.group(1)) for m in saved))
        want("captures given up", 0, len(given_up))
        report.append(f"{name}: {len(speed)} of {len(pressed)} Single photos taken with speed priority (another capture in flight)")
    elif name.endswith("fast-single-8-precapture"):
        # Camera launched with -preCaptureSeconds 1 (build 5, Astro device run 2026-12-14: 7 of 8 refused with
        # "9 photos still being saved"). Every press taken; each live frame saved once, so the frames saved fit the
        # span of the presses plus 1 s at 10 a second (the old behaviour saved ~9 per press, ~72).
        pre = [PRE.match(x) for x in ev if PRE.match(x)]
        frames = sum(int(m.group(1)) for m in pre)
        want("shutter pressed", 8, len(pressed))
        want("presses refused", 0, len(ignored) - len(duplicates))
        want("single photos saved", 8, len([x for x in saves if x.startswith("save done: single")]))
        low, high, span = precapture_bounds([p["ms"] for p in pressed])
        if not low <= frames <= high:
            problems.append(f"{name}: pre-capture frames saved: expected {low}–{high} (each once; presses over {span:.2f} s), "
                            f"got {frames} in {len(pre)} presses")
        # Each press's window ends at the press (build 13 leftovers): no frame from after it, whenever the capture started.
        after = [x for x in ev if PRE.match(x) and re.search(r"newest -\d", x)]
        if after:
            problems.append(f"{name}: pre-capture saved frames from after the press: {after[:2]}")
        lags = [float(m.group(1)) for m in (PRE_LAG.search(x) for x in ev if PRE.match(x)) if m]
        if lags:
            report.append(f"{name}: pre-capture windows end at the press; capture started {min(lags):.2f}–{max(lags):.2f} s after it")
        if len(pre) > 1 and not any("already saved with the previous press" in x for x in ev):
            problems.append(f"{name}: no press noted frames already saved with the previous one")
        report.append(f"{name}: {frames} pre-capture frames in {len(pre)} press(es), {len(speed)} with speed priority")
    elif name.endswith("fast-single-8-give-up"):
        # Camera launched with -diagGiveUpCapture 3: that capture is given up at once, the rest saved.
        want("shutter pressed", 8, len(pressed))
        want("capture marked to give up", 1, len([x for x in ev if "will be given up at once" in x]))
        want("captures given up", 1, len(given_up))
        want("'single photo not saved' lines", 1, len([x for x in ev if x.startswith("single photo not saved")]))
        want("saves done (the lost one included)", 8, len(saves))
        want("photos saved", 7, sum(int(m.group(1)) for m in saved))
        report.append(f"{name}: given up {given_up[:1]}; {len(speed)} with speed priority")
    elif name.endswith("fast-burst-twice"):
        want("shutter pressed", 2, len(pressed))
        want("burst saves done", 2, len([x for x in saves if x.startswith("save done: burst")]))
        want("photos saved per burst", [3, 3], [int(m.group(1)) for m in saved])
        ids = [i for _, i in sensor]
        if ids != sorted(ids):
            problems.append(f"{name}: frames taken out of order: {ids}")
    elif name.endswith("fast-raw-4"):
        want("shutter pressed", 4, len(pressed))
        want("photos saved with RAW", [(1, 1)] * 4, [(int(m.group(1)), int(m.group(2))) for m in saved])
    elif name.endswith("fast-adjustment-between") or name.endswith("fast-adjustment-same-instant"):
        want("shutter pressed", 2, len(pressed))
        taken = [TAKEN_WITH.match(x).group(1) for x in ev if TAKEN_WITH.match(x)]
        adjusted = [ADJUSTING.match(x).group(1) for x in ev if ADJUSTING.match(x)]
        want("adjustments saved = adjustments when taken", taken, adjusted)
        if len(taken) == 2 and not (taken[0].startswith("haze Off") and taken[1].startswith("haze High")):
            problems.append(f"{name}: expected the first shot with haze Off and the second with High, got {taken}")
    elif name.endswith("repeat-3-with-timelapse"):
        finished = [x for x in ev if x.startswith("repeat finished")]
        if not finished:
            problems.append(f"{name}: no 'repeat finished' line")
        # The timelapse is written after the run, possibly after the next step began (worker-logging's
        # run 2026-12-11 23:03: saved 1 s after this step's window): look up to 120 s after the step began.
        tl = [e["event"] for e in later if "timelapse" in e["event"]]
        if not any(x.startswith("timelapse saved") for x in tl):
            problems.append(f"{name}: timelapse not saved within 120 s: {tl[:4]}")
        report.append(f"{name}: {finished[:1]}; {[x for x in tl if x.startswith('timelapse')][:2]}")
        return sum(int(m.group(1)) for m in saved) + (1 if any(x.startswith("timelapse saved") for x in tl) else 0)
    return sum(int(m.group(1)) for m in saved) + len([x for x in ev if x.startswith("timelapse saved")])


def main():
    args = sys.argv[1:]
    since = ""
    if "--since" in args:
        i = args.index("--since")
        since = args[i + 1]
        del args[i:i + 2]
    cam = events(args[0], since)
    remote = events(args[1], since) if len(args) > 1 else []
    problems, report = [], []
    added = 0
    for name, w in windows(cam).items():
        # Any step: a readback within 400 ms of the lens moving on its own caught it moving (final Build 5 device
        # run 2026-12-15, C29-tap-loupe-focus-and-expo: an autofocus scan ran 1.4 s after "locked").
        rb = next((i for i, e in enumerate(w) if e["event"].startswith(f"controls test step {name} readback")), None)
        if rb is not None:
            moved = [e for e in w[:rb] if "focus: lens moved while locked" in e["event"]]
            if moved and w[rb].get("ms", 0) - moved[-1].get("ms", 0) < 400:
                problems.append(f"{name}: read back while the lens was still moving (last move {w[rb].get('ms', 0) - moved[-1].get('ms', 0)} ms before)")
        if "-fast-" in name or name.endswith("repeat-3-with-timelapse"):
            later = []
            if w:
                start = w[0]
                begin = datetime.fromisoformat(start["time"].replace("Z", "+00:00"))
                later = [e for e in cam if e.get("time", "") >= start["time"]
                         and (datetime.fromisoformat(e["time"].replace("Z", "+00:00")) - begin).total_seconds() <= 120]
            added += check(name, w, problems, report, later)
    for e in cam + remote:
        m = RATE.search(e.get("event", ""))
        if m:
            report.append(f"{m.group(1)}: {m.group(2)} presses in {m.group(3)} s = {m.group(4)} presses/s")
    remote_ignored = [e["event"] for e in remote if e["event"].startswith("shutter press ignored")]
    if remote_ignored:
        report.append(f"remote shutter presses ignored while waiting for the camera: {len(remote_ignored)}")
    failed_step = re.compile(r"^controls test \((?:remote|camera phone)\): step \S+ FAIL\b")
    test_fails = [e["event"] for e in cam + remote if failed_step.match(e.get("event", ""))]
    print(f"fast shutter: {len(problems)} log problem(s), {len(test_fails)} test step FAIL(s); photos added to Photos: {added}")
    for line in report + problems + test_fails:
        print(line)
    return 1 if problems or test_fails else 0


if __name__ == "__main__":
    sys.exit(main())
