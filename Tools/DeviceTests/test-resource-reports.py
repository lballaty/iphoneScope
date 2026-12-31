#!/usr/bin/env python3
# File: Tools/DeviceTests/test-resource-reports.py
# Description: Self-test of summarize-resource-report.py and of run-all.sh's split of new crash reports into crashes
#              and resource reports (build 13 regression 2, 2026-12-31: a CPU use report on the iPhone 12 was counted as
#              "1 new crash report"). A shortened copy of that report's layout (header, CPU line, sample tree, binary
#              image line) must give the CPU line, the time window, the sample groups (main thread, screen updates
#              whose stack was cut short, Swift tasks, dispatch queues, other threads) and the app's leaf frames as
#              offsets when no dSYM matches; run-all.sh must count *_resource reports apart and give them their own
#              result. No device, no files written. Usage: test-resource-reports.py <repo root>
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 cpu report)
# Created: 2026-12-31

import importlib.util
import os
import sys

ROOT = sys.argv[1] if len(sys.argv) > 1 else os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
spec = importlib.util.spec_from_file_location("summarize", os.path.join(ROOT, "Tools/DeviceTests/summarize-resource-report.py"))
srr = importlib.util.module_from_spec(spec)
spec.loader.exec_module(srr)

failures = 0


def check(label, ok, detail=""):
    global failures
    print(("PASS " if ok else "FAIL ") + label + ("" if ok else f": {detail}"))
    if not ok:
        failures += 1


REPORT = """{"app_name":"DigiScope","timestamp":"2026-12-31 09:36:34.00 +0000","slice_uuid":"9AC1D8C9-34B6-3AD9-9F9A-A44F17B530FF","bug_type":"202","name":"DigiScope"}
Date/Time:        2026-12-31 09:33:40.106 +0000
End time:         2026-12-31 09:36:25.806 +0000
Event:            cpu usage
Action taken:     none
CPU:              90 seconds cpu time over 166 seconds (54% cpu average), exceeding limit of 50% cpu over 180 seconds

Heaviest stack for the target process:
  3  ??? (dyld + 19484) [0x1a0071c1c]
  3  ??? (DigiScope + 6888120) [0x101391ab8]

Powerstats for:   DigiScope (justScope) [40292]
Num samples:      9 (100%)
  3   ??? (dyld + 19484) [0x1a0071c1c]
    3   ??? (DigiScope + 6888120) [0x101391ab8]
      3   ??? (SwiftUI + 183368) [0x1ac4efc48]
        1   ??? (DigiScope + 7352584) [0x101403108]
  2   ??? (libswift_Concurrency.dylib + 21380) [0x1a1557384]
    2   ??? (DigiScope + 98456) [0x100d18098]
      1   ??? (DigiScope + 2595976) [0x100f79c88]
        1   ??? (ImageIO + 2227240) [0x1a650bc28]
      1   ??? (DigiScope + 2594712) [0x100f79798]
  2   ??? (SwiftUICore + 12302872) [0x1ae357a18]
    2   ??? (SwiftUICore + 557688) [0x1ad824278]
  1   ??? (libsystem_pthread.dylib + 2240) [0x202de28c0]
    1   ??? (libdispatch.dylib + 83628) [0x1ddf716ac]
      1   ??? (DigiScope + 2726400) [0x100f99a00]
  1   ??? (libsystem_pthread.dylib + 2252) [0x202de28cc]
    1   ??? (MultipeerConnectivity + 176328) [0x26064a0c8]


  Binary Images:
           0x100d00000 -                ???  com.liborballaty.digiscope 1.1.0 (12) <9AC1D8C9-34B6-3AD9-9F9A-A44F17B530FF>  /private/var/containers/Bundle/Application/X/DigiScope.app/DigiScope
"""

info, load, roots = srr.parse(REPORT)
check("parse: app load address from its UUID", load == "0x100d00000", load)
check("parse: five sample roots", len(roots) == 5, len(roots))
check("parse: nested frames", roots[1].children[0].children[0].image == "DigiScope", "")
groups = {srr.classify(r, "DigiScope"): r.count for r in roots}
check("classify: main thread, Swift tasks, cut-short screen updates, dispatch queues, other threads",
      groups == {"main thread": 3, "Swift tasks": 2, "screen updates (stack cut short)": 2, "dispatch queues": 1, "other threads": 1}, groups)
leaves = srr.leaf_app_frames(roots, "DigiScope")
check("leaf app frames: only the deepest app frame on each path",
      sorted(a for _, a in leaves) == sorted(["0x101403108", "0x100f79c88", "0x100f79798", "0x100f99a00"]), leaves)
line = srr.summarize_text(REPORT, [], "DigiScope.cpu_resource-2026-12-31-093634.ips")
print("line: " + line)
check("line: called a CPU use report, not a crash", line.startswith("CPU use report (not a crash) DigiScope.cpu_resource-2026-12-31-093634.ips"), line)
check("line: measured against the limit, in plain words", "90 s CPU over 166 s (54%), iOS limit 50% over 180 s" in line, line)
check("line: time window and action", "09:33:40–09:36:25 UTC, action none" in line, line)
check("line: sample groups, largest first", "9 samples: main thread 3," in line and "screen updates (stack cut short) 2" in line, line)
check("line: unsymbolicated frames as offsets, said so", "not symbolicated (no dSYM with UUID 9AC1D8C9" in line and "DigiScope+0x703108 x1" in line, line)
check("shorten: atos symbol to name and file:line",
      srr.shorten("closure #2 in CameraModel.finishAndSave(_:adjustments:setup:success:timelapse:crop:) (in DigiScope) (CameraModel.swift:5549)")
      == "CameraModel.finishAndSave (CameraModel.swift:5549)")
check("shorten: specialized static", srr.shorten("specialized static LiveLuma.upright(_:width:) (in DigiScope) (LiveLuma.swift:90)")
      == "LiveLuma.upright (LiveLuma.swift:90)")

# run-all.sh: resource reports are split from crashes and get their own result.
with open(os.path.join(ROOT, "Tools/DeviceTests/run-all.sh"), encoding="utf-8") as f:
    runall = f.read()
with open(os.path.join(ROOT, "Tools/DeviceTests/lib.sh"), encoding="utf-8") as f:
    lib = f.read()
check("lib.sh: is_resource_report names the *_resource kinds", "is_resource_report()" in lib and "_resource-" in lib)
check("lib.sh: resource_report_line copies and summarizes", "resource_report_line()" in lib and "summarize-resource-report.py" in lib
      and "--domain-type systemCrashLogs" in lib)
check("run-all.sh: crash-reports counts crashes only", "grep -v '_resource-'" in runall or "real_crashes" in runall, "")
check("run-all.sh: resource-reports result line", "result resource-reports" in runall)

print(f"test-resource-reports: {'all passed' if failures == 0 else f'{failures} failed'}")
sys.exit(0 if failures == 0 else 1)
