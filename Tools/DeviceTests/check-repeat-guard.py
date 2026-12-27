#!/usr/bin/env python3
# File: Tools/DeviceTests/check-repeat-guard.py
# Description: Mac check that the user-simulation sweeps cannot inherit Repeat left on by an earlier failed step (build 10
#              regression: ZoomShootScreen's "Repeat off" failed, the shutter read "Start repeat", and HumanMistakes failed
#              "button “Shutter” not on screen"). In DigiScopeUITests/ControlsUserTests.swift: every Sweeps function that
#              presses the shutter by name ("Shutter") calls repeatOff before it; zoomShootScreen ends with repeatOff; both
#              testZoomShootScreen set repeatGuarded (turned off again in tearDown) and tearDown calls repeatOff.
#              Usage: check-repeat-guard.py [repo root]   (run by Tools/run-mac-checks.sh as RepeatGuard). Exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, batch fixes)
# Created: 2026-12-27
import os
import re
import sys


def functions(src):
    """name -> body of each `static func` in the Sweeps enum (up to the next func or MARK)."""
    out = {}
    parts = re.split(r"\n    (?:static )?func ", src)
    for p in parts[1:]:
        name = re.match(r"\w+", p).group(0)
        out.setdefault(name, p)
    return out


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
    path = os.path.join(root, "DigiScopeUITests", "ControlsUserTests.swift")
    src = open(path, encoding="utf-8").read()
    sweeps = src.split("enum Sweeps {", 1)[1].split("\nextension UserSimulation.Check", 1)[0]
    problems = []
    for name, body in functions(sweeps).items():
        if name == "repeatOff":
            continue
        uses = re.search(r'(?:tap|doubleTap|press)\("Shutter"', body)
        if uses and ("repeatOff(" not in body or body.index("repeatOff(") > uses.start()):
            problems.append(f"Sweeps.{name} presses the shutter by name without repeatOff first")
    zss = functions(sweeps).get("zoomShootScreen", "")
    if "repeatOff(" not in zss:
        problems.append("zoomShootScreen does not end with repeatOff")
    if not re.search(r"override func tearDown\(\)[^}]*repeatOff\(", src):
        problems.append("UserTestCase.tearDown does not call repeatOff")
    guarded = re.findall(r"func testZoomShootScreen\(\)[^}]*?repeatGuarded = u", src)
    if len(guarded) < 2:
        problems.append(f"{len(guarded)} of 2 testZoomShootScreen set repeatGuarded")
    print(("PASS" if not problems else "FAIL") + ": repeat guard" + (": " + problems[0] if problems else ""))
    for p in problems:
        print(f"  problem: {p}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
