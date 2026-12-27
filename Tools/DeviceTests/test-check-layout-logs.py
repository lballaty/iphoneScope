#!/usr/bin/env python3
# File: Tools/DeviceTests/test-check-layout-logs.py
# Description: Self-test for check-layout-logs.py's settled-layout rule (build 10 run 12, iPad Pro upright). Three cases
#              from synthetic log lines: (1) the remote's real pattern, where the picture gives way to the More… card
#              ~30 ms before the panel and the card's open state reach the log, and a panel change is folded into a later
#              pass, must PASS; (2) a picture that really changes size on a tab change (the defect the check exists for)
#              must still FAIL; (3) the same card height giving two pictures, both settled, must still FAIL.
#              Exit 0 = all three as expected. Usage: test-check-layout-logs.py <repo root>
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 10 final regression)
# Created: 2026-12-27
import json
import os
import subprocess
import sys
import tempfile

CTX = "full screen off, screen 1024x1346, panel {p}, more {m}"


def line(ms, reason, tab, panel, more, photo):
    return {"stage": "mark", "time": "2026-12-27T14:50:00Z", "ms": ms,
            "event": f"layout (remote): {reason}; now tab {tab}, " + CTX.format(p=panel, m=more)
                     + f"; photo {photo} pt; loupe off 0.450,0.532"}


BIG, SMALL, MID = "142,48 740x986", "230,48 564x752", "154,48 716x955"

CASES = {
    "settles (must pass)": (0, [
        line(1000, "tab Expo → tab Colour", "Colour", 236, "off", BIG),
        line(2000, f"photo {BIG} → photo {SMALL}", "Colour", 236, "off", SMALL),                  # mid-change
        line(2030, "panel 236 → panel 470, more off → more on", "Colour", 470, "on", SMALL),
        line(5000, f"photo {SMALL} → photo {BIG}", "Colour", 470, "on", BIG),                     # mid-change
        line(5030, "panel 470 → panel 236, more on → more off", "Colour", 236, "off", BIG),
        line(8000, f"photo {BIG} → photo {SMALL}", "Shoot", 236, "off", SMALL),                   # mid-change
        line(8030, f"panel 236 → panel 337, more off → more on, photo {SMALL} → photo {MID}", "Shoot", 337, "on", MID),
        line(9000, f"photo {MID} → photo {BIG}", "Shoot", 267, "on", BIG),                        # panel 267 folded in
        line(9030, "panel 267 → panel 236, more on → more off", "Shoot", 236, "off", BIG),
    ]),
    "picture changes with the tab (must fail)": (1, [
        line(1000, "tab Expo → tab Colour", "Colour", 236, "off", BIG),
        line(3000, "tab Colour → tab Zoom", "Zoom", 236, "off", MID),
    ]),
    "same card, two pictures (must fail)": (1, [
        line(1000, "more off → more on", "Shoot", 337, "on", MID),
        line(3000, "more on → more off", "Shoot", 236, "off", BIG),
        line(5000, "more off → more on", "Shoot", 337, "on", SMALL),
        line(7000, "more on → more off", "Shoot", 236, "off", BIG),
    ]),
}


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else "."
    checker = os.path.join(root, "Tools/DeviceTests/check-layout-logs.py")
    bad = []
    with tempfile.TemporaryDirectory(prefix="layoutcheck-") as tmp:
        for name, (want, entries) in CASES.items():
            path = os.path.join(tmp, "remote.jsonl")
            with open(path, "w", encoding="utf-8") as f:
                f.write("".join(json.dumps(e) + "\n" for e in entries))
            got = subprocess.run([sys.executable, "-I", checker, path], capture_output=True, text=True).returncode
            print(f"{'ok' if got == want else 'WRONG'}  {name}: exit {got}")
            if got != want:
                bad.append(name)
    if bad:
        print("FAIL check-layout-logs self-test: " + "; ".join(bad))
        return 1
    print("PASS check-layout-logs self-test: 3 cases")
    return 0


if __name__ == "__main__":
    sys.exit(main())
