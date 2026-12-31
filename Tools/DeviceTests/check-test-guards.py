#!/usr/bin/env python3
# File: Tools/DeviceTests/check-test-guards.py
# Description: Mac check (source scan) for the rules the device tests need to judge the app fairly, each from a test that
#              FAILED in build 13 regression 2 (2026-12-31, iPhone 12 camera, iPad remote) although the app was right:
#                1. LayoutMatrixUITests: every "inside:<id>" in allowedOverlaps names a container listed in insideContainers
#                   (the transfer reminder's entry named the tab row "panelTabs", which the overlap check never compares:
#                   it compares the tab buttons, so IOS-CAM-STATE-TRANSFER-REMINDER failed on 7 by-design overlaps).
#                2. ControlsTest margin taps: the lens is compared only with the focus locked (C119: continuous autofocus
#                   moved the lens 0.7686 -> 0.7725 by itself after a tap the app had ignored).
#                3. ControlsTest steps wait at least 8 s for the camera's readback and log slow ones; the camera phone
#                   times its readback (R11: answered in 5.7 s on a hot phone, the wait was 4 s).
#                4. fast-adjustment-same-instant waits for Off to show on the remote before its presses (R13: checked 0.5 s
#                   after Off was sent and still showed High).
#              Usage: check-test-guards.py [repo root] (run by Tools/run-mac-checks.sh as TestGuards). Exit 0 = PASS.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a3417d015d3a76998)
# Created: 2026-12-31
import os
import re
import sys

root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..")
matrix = open(os.path.join(root, "DigiScopeUITests", "LayoutMatrixUITests.swift"), encoding="utf-8").read()
controls = open(os.path.join(root, "DigiScope", "ControlsTest.swift"), encoding="utf-8").read()
failures = 0


def check(name, ok, detail=""):
    global failures
    print(f"{'PASS' if ok else 'FAIL'} {name}{(' – ' + detail) if detail and not ok else ''}")
    if not ok:
        failures += 1


# 1. inside: containers.
start = matrix.find("private let allowedOverlaps")
end = matrix.find("]\n", start)
allowed = matrix[start:end] if start >= 0 and end > start else ""
used = sorted(set(re.findall(r'"inside:([^"]+)"', allowed)))
m = re.search(r"static let insideContainers = \[([^\]]*)\]", matrix)
listed = set(re.findall(r'"([^"]+)"', m.group(1))) if m else set()
check("layout matrix: allowedOverlaps found", bool(allowed))
check("layout matrix: insideContainers list found", bool(m))
missing = [u for u in used if u not in listed]
check(f"layout matrix: every inside:<id> is a listed container ({len(used)} used)", not missing, f"not listed: {missing}")
check("layout matrix: insideFrames is filled from insideContainers", "Self.insideContainers.contains($0.id)" in matrix)
check("layout matrix: the transfer reminder is allowed over the tab buttons",
      '("inside:transferReminder", "inside:panelTabs"' in allowed and '("transferReminder", "inside:panelTabs"' in allowed)

# 2. Margin taps.
m2 = re.search(r"static func marginTapFocusChecks\(_ c: Ctx\) -> \[Check\] \{(.*?)\n    \}", controls, re.S)
body = m2.group(1) if m2 else ""
check("controls: margin taps use marginTapFocusChecks", "same(c, frameToo: frameToo) + Self.marginTapFocusChecks(c)" in controls)
check("controls: lens compared only when the focus was locked",
      'if c.prev?.focus == "locked"' in body and body.find('"lens unchanged"') > body.find('if c.prev?.focus == "locked"') >= 0)
check("controls: under autofocus the focus must stay in autofocus", "focus stays in continuous autofocus" in body)

# 3. Readback wait.
m3 = re.search(r"static let readbackWait: Double = ([\d.]+)", controls)
check("controls: readback wait at least 8 s", bool(m3) and float(m3.group(1)) >= 8, m3.group(1) if m3 else "not found")
check("controls: a slow readback is logged", "slow readback: the camera answered after" in controls)
check("controls: the old 40 x 0.1 s readback loop is gone", "for _ in 0..<40 {\n            if let r = d.readback()" not in controls)
check("controls: the camera phone times its readback", "ControlsTest.readbackTiming(cameraMs:" in controls
      and "read in %.0f ms (camera %.0f ms, live frames %.0f ms)" in controls)

# 4. Same-instant waits for Off.
i = controls.find('fastShots("fast-adjustment-same-instant"')
block = controls[i:i + 1500] if i >= 0 else ""
wait = block.find("while self.d.shown()?.picture.haze != .off")
guard = block.find('return "haze is not Off before the presses')
check("controls: same-instant waits for Off to show before checking it", 0 <= wait < guard, f"wait at {wait}, check at {guard}")

print("check-test-guards: all passed" if failures == 0 else f"check-test-guards: {failures} FAILED")
sys.exit(0 if failures == 0 else 1)
