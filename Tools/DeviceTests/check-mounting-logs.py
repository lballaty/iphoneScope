#!/usr/bin/env python3
# File: Tools/DeviceTests/check-mounting-logs.py
# Description: Checks the camera phone's always-on log for one phase of the mounting mode device test (mounting.sh;
#              Design/Mounting-Mode.md):
#                selftest  -diagMountingTest YES (MountingSelfTest.swift): every step PASS and "DONE, N passed, 0 failed";
#                          one "capture BLOCKED" line for each capture path tried, with its source (on-screen shutter, side
#                          button, remote, Siri/Shortcuts, motion trigger, …); the side-button event line; refused camera
#                          commands; no "capture start" between mounting on and off; the restore self-check PASS; never a
#                          block found only inside the capture code (source=unknown).
#                touch     MountingUITests (taps, swipes, holds and pinches on the mounting screen): between on and off no
#                          capture start and no command but setMounting (no setting changed), except a live-picture command
#                          from the remote (MountingRules.remoteViewCommands: loupe crop, frame ack, live look), which is
#                          noted; any camera change (zoom, focus, exposure, shutter, mode) still FAILs; a "touches ignored" line; a
#                          short tap on Done logged and not leaving; off asked by "camera phone (Done held 1.5 s)"; the
#                          restore self-check PASS.
#              Every phase: the settings saved at "on" and restored at "off" are both logged; no "self-check FAILED"; both
#              screen switches timed and quick ([MOUNTING_SWITCH_TIME] PASS, no [PREVIEW_LAYER_SLOW]).
#              Usage: check-mounting-logs.py <log.jsonl> --since <UTC ISO time> --phase selftest|touch
#              Prints one summary line first, then the details; exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
# Created: 2026-12-26
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 10 regression fixes): screen-switch freeze checks
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               batch fixes): touch phase accepts the remote's live-picture commands (test-mounting-touch-commands.sh)
import argparse
import json
import os
import re
import sys

SELFTEST_STEPS = [
    "on", "state sent to the remote", "camera set", "blocked on-screen shutter", "blocked side button", "blocked remote shutter",
    "blocked timer shutter", "blocked Steady shutter", "blocked video", "blocked Repeat", "blocked Siri/Shortcuts command",
    "blocked motion trigger", "blocked Burst shutter", "blocked Stack shutter", "blocked Lucky shutter", "blocked Video shutter",
    "blocked Lucky run", "blocked long stack", "blocked dark frames", "blocked Siri/Shortcuts take photo", "no photo taken",
    "camera changes refused", "settings restored", "off: commands carried out again",
]
# Sources each must appear at least once in a blocked line during the self-test.
SELFTEST_SOURCES = ["on-screen shutter", "side button (volume or Camera Control)", "remote", "Siri/Shortcuts", "motion trigger"]


# The commands that only shape the remote's own live picture stream (loupe crop, frame ack, live look): read from
# MountingRules.remoteViewCommands in the app source, so the list has one home. A remote left open may send them while
# mounting (build 10 regression run 3: the iPad reconnected 1 s after on and sent setPreviewLoupeArea(on: false)).
APP_RULES = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "DigiScope", "MountingMode.swift")


def remote_view_kinds(path=APP_RULES):
    with open(path, encoding="utf-8") as f:
        m = re.search(r"static let remoteViewCommands: Set<String> = \[(.*?)\]", f.read(), re.S)
    if not m:
        raise SystemExit(f"FAIL: MountingRules.remoteViewCommands not found in {path}")
    return set(re.findall(r'"(\w+)"', m.group(1)))


def is_remote_view_command(line, kinds):
    """A carried-out command line ("command <kind>(…) (asked by remote…)") that only shapes the remote's stream."""
    m = re.match(r"command (\w+)", line)
    return bool(m) and m.group(1) in kinds and "(asked by remote" in line


def events(path, since):
    out = []
    with open(path, encoding="utf-8", errors="replace") as f:
        for line in f:
            try:
                d = json.loads(line)
            except ValueError:
                continue
            if d.get("time", "") >= since:
                out.append(d.get("event", ""))
    return out


def window(ev):
    """Lines from the first MOUNTING_ON to the next MOUNTING_OFF (inclusive), and everything after."""
    on = next((i for i, e in enumerate(ev) if "[MOUNTING_ON]" in e), None)
    if on is None:
        return None, None
    off = next((i for i in range(on, len(ev)) if "[MOUNTING_OFF]" in ev[i]), None)
    if off is None:
        return ev[on:], []
    return ev[on:off + 1], ev[off + 1:]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("log")
    ap.add_argument("--since", required=True)
    ap.add_argument("--phase", required=True, choices=["selftest", "touch"])
    a = ap.parse_args()
    ev = events(a.log, a.since)
    view_kinds = remote_view_kinds()
    problems, notes = [], []
    inside, after = window(ev)
    if inside is None:
        print(f"FAIL: no 'mounting: ON [MOUNTING_ON]' line since {a.since} ({len(ev)} lines)")
        return 1
    if not after and not any("[MOUNTING_OFF]" in e for e in inside):
        problems.append("mounting mode never turned off")
    starts = [e for e in inside if e.startswith("capture start:")]
    if starts:
        problems.append(f"{len(starts)} capture start(s) while mounting: {starts[0]}")
    if not any("[MOUNTING_SAVED]" in e for e in inside):
        problems.append("no 'settings saved [MOUNTING_SAVED]' line at on")
    if not any("[MOUNTING_SET]" in e for e in inside):
        problems.append("no 'camera set [MOUNTING_SET]' line at on")
    restored = [e for e in after if "[MOUNTING_RESTORED]" in e]
    checks = [e for e in after if "[MOUNTING_RESTORE_CHECK]" in e]
    if not restored:
        problems.append("no 'settings restored [MOUNTING_RESTORED]' line after off")
    if not checks:
        problems.append("no restore self-check line after off")
    elif "SELF-CHECK PASS" not in checks[0]:
        problems.append(checks[0])
    unknown = [e for e in ev if "[MOUNTING_CAPTURE_BLOCKED]" in e and "source=unknown" in e]
    if unknown:
        problems.append(f"a capture reached the camera code while mounting (a path missed its check): {unknown[0]}")
    failed_self = [e for e in ev if "self-check FAILED" in e]
    if failed_self:
        problems.append(failed_self[0])
    # The screen switch must not freeze the app (build 10 regression 2026-12-26: 8.4–9.2 s at every switch, a new preview
    # layer per screen). Both switches are timed by the app; a missing line means a build without the timing.
    switches = [e for e in ev if "[MOUNTING_SWITCH_TIME]" in e]
    problems += [e for e in switches if "SELF-CHECK FAIL" in e]
    problems += [e for e in ev if "[PREVIEW_LAYER_SLOW]" in e][:1]
    if len(switches) < 2:
        problems.append(f"{len(switches)} screen-switch timing line(s) [MOUNTING_SWITCH_TIME] (on and off: 2 expected)")
    blocked = [e for e in inside if "[MOUNTING_CAPTURE_BLOCKED]" in e]

    if a.phase == "selftest":
        results = {}
        for e in ev:
            m = re.match(r"mounting test: (.+?) (PASS|FAIL) – (.*)", e)
            if m:
                results.setdefault(m.group(1), (m.group(2), m.group(3)))
        for s in SELFTEST_STEPS:
            if s not in results:
                problems.append(f"step '{s}' missing")
            elif results[s][0] != "PASS":
                problems.append(f"step '{s}' FAIL – {results[s][1]}")
        done = [e for e in ev if e.startswith("mounting test: DONE")]
        if not done:
            problems.append("no 'mounting test: DONE' line")
        elif not re.search(r", 0 failed$", done[-1]):
            problems.append(done[-1])
        for src in SELFTEST_SOURCES:
            if not any(f"source={src}" in e for e in blocked):
                problems.append(f"no blocked capture with source={src}")
        if not any("[SIDE_BUTTON_EVENT]" in e and "mounting mode: ignored" in e for e in inside):
            problems.append("no side-button event line saying it was ignored while mounting")
        refused = [e for e in inside if "[MOUNTING_COMMAND_REFUSED]" in e]
        if len(refused) < 6:
            problems.append(f"only {len(refused)} camera commands refused (8 sent)")
        notes.append(f"{len(blocked)} captures blocked, {len(refused)} commands refused, "
                     f"{sum(1 for v in results.values() if v[0] == 'PASS')}/{len(SELFTEST_STEPS)} steps PASS")
    else:
        commands, remote_view = [], []
        for e in inside:
            if not e.startswith("command ") or "setMounting" in e:
                continue
            (remote_view if is_remote_view_command(e, view_kinds) else commands).append(e)
        if commands:
            problems.append(f"{len(commands)} command(s) carried out while mounting (a touch changed something): {commands[0]}")
        if remote_view:
            notes.append(f"{len(remote_view)} remote live-picture command(s) accepted (MountingRules.remoteViewCommands): "
                         f"{remote_view[0]}")
        if blocked:
            problems.append(f"{len(blocked)} capture attempt(s) while mounting from touches: {blocked[0]}")
        ignored = [e for e in inside if "[MOUNTING_TOUCH_IGNORED]" in e]
        if not ignored:
            problems.append("no 'touches ignored' line")
        if not any("[MOUNTING_DONE_SHORT]" in e for e in inside):
            problems.append("the short tap on Done was not logged")
        off = next((e for e in inside if "[MOUNTING_OFF]" in e), "")
        if "Done held 1.5 s" not in off:
            problems.append(f"off not by holding Done: {off or 'no off line'}")
        if not any("[MOUNTING_SCREEN]" in e for e in inside):
            problems.append("no 'screen shown [MOUNTING_SCREEN]' line")
        notes.append("; ".join(ignored[:3]) or "no touches logged")
        notes.append(off)

    status = "PASS" if not problems else "FAIL"
    head = problems[0] if problems else (checks[0] if checks else "")
    print(f"{status}: mounting {a.phase}: {head}")
    for p in problems:
        print(f"  problem: {p}")
    for n in notes:
        print(f"  note: {n}")
    for e in [e for e in ev if "mounting" in e.lower()][:400]:
        print(f"  log: {e}")
    return 0 if not problems else 1


if __name__ == "__main__":
    sys.exit(main())
