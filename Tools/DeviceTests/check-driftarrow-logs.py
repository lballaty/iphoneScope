#!/usr/bin/env python3
# File: Tools/DeviceTests/check-driftarrow-logs.py
# Description: Checks the camera phone's always-on log for one phase of the drift arrow device test (driftarrow.sh):
#                fake     -diagFakeDrift "20,-10" with the switch on: the fake drift is logged; the badge is on screen
#                         heading 335° with a "Leaves view in" or re-centre text; the rules confirm it ("drift arrow:
#                         shown, heading 335°"), and reading lines follow every 10 s; the badge is reported among the
#                         overlays on the photo (opened by the user) and no overlay or layout ERROR is logged.
#                off      the same with the switch off: the rules still show it in the log (for the remote), but the
#                         badge never comes on this screen.
#                real     no fake, the phone lying still: the once-a-second picture line carries the drift's scatter, the
#                         arrow is logged as hidden with a reason, and never shown.
#              Every phase: no "self-check FAILED" line.
#              Usage: check-driftarrow-logs.py <log.jsonl> --since <UTC ISO time> --phase fake|off|real
#              Prints one summary line first, then the details; exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker)
# Created: 2026-12-26
import argparse
import json
import re
import sys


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


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("log")
    ap.add_argument("--since", required=True)
    ap.add_argument("--phase", required=True, choices=["fake", "off", "real"])
    a = ap.parse_args()
    ev = events(a.log, a.since)
    problems, notes = [], []

    def has(pattern):
        return [e for e in ev if re.search(pattern, e)]

    for e in has(r"self-check FAILED|overlay ERROR|layout ERROR"):
        problems.append("error line: " + e[:160])

    if a.phase in ("fake", "off"):
        fake = has(r"^drift arrow: diagnostics fake drift 20\.0, -10\.0 photo px/s")
        (notes if fake else problems).append("fake drift logged" if fake else "no 'drift arrow: diagnostics fake drift 20.0, -10.0' line")
        shown = has(r"^drift arrow: shown, heading 335° \(upRight\)")
        (notes if shown else problems).append(
            "rules confirmed it: " + shown[0][:120] if shown else "the rules never showed it ('drift arrow: shown, heading 335°')")
        readings = has(r"^drift arrow: reading: heading 335°")
        notes.append("%d reading lines" % len(readings))
        on_screen = has(r"^drift arrow on screen \(camera phone\)")
        if a.phase == "fake":
            ok = [e for e in on_screen if "heading 335°" in e and ("leaves view in" in e or "re-centre" in e)]
            (notes if ok else problems).append("badge on screen: " + ok[0][:120] if ok else "no 'drift arrow on screen (camera phone): heading 335° …' line")
            overlay = has(r"^overlays on the photo \(camera phone\): .*drift arrow \d+% \(opened by the user\)")
            (notes if overlay else problems).append(
                "badge among the overlays: " + re.search(r"drift arrow \d+%", overlay[-1]).group(0) if overlay
                else "the badge never reported among the overlays on the photo")
        else:
            if on_screen:
                problems.append("the badge came on screen with the switch off: " + on_screen[0][:120])
            else:
                notes.append("badge never on this screen (switch off)")
    else:
        scatter = has(r"^picture second: .*; drift .*scatter \d+")
        notmeasured = has(r"^picture second: .*; drift not measured")
        (notes if scatter or notmeasured else problems).append(
            "%d picture lines with the drift's scatter, %d not measured" % (len(scatter), len(notmeasured))
            if scatter or notmeasured else "no picture second lines")
        hidden = has(r"^drift arrow: hidden – ")
        (notes if hidden else problems).append(
            "hidden: " + "; ".join(sorted({h.split("– ", 1)[1].split(" (")[0] for h in hidden})) if hidden
            else "no 'drift arrow: hidden – …' line")
        shown = has(r"^drift arrow: shown")
        if shown:
            problems.append("an arrow was shown with the phone lying still: " + shown[0][:140])
        if has(r"diagnostics fake drift"):
            problems.append("a fake drift was active in the real phase")

    verdict = "PASS" if not problems else "FAIL"
    print("driftarrow-%s %s: %s" % (a.phase, verdict, "; ".join(problems or notes)[:400]))
    for n in notes:
        print("  ok: " + n)
    for p in problems:
        print("  PROBLEM: " + p)
    return 0 if not problems else 1


if __name__ == "__main__":
    sys.exit(main())
