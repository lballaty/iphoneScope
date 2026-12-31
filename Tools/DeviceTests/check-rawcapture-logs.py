#!/usr/bin/env python3
# File: Tools/DeviceTests/check-rawcapture-logs.py
# Description: Reads the camera phone's capture log (Documents/Diagnostics/log.jsonl) after rawcapture.sh and checks the
#              four windows (Single 1x, Single 2x, Burst, Stack; the fifth time ends the last) against the RAW rules of
#              Design/RAW-And-High-Resolution.md: the [RAW_PLAN] line per shot, the [PHOTO_SAVED] line per item (format,
#              pixel size, bytes, RAW kind), the zoom put back after the whole-sensor RAW, the Stack's 16-bit TIFF, and the
#              gating lines (ProRAW none, Full not offered) on a phone without them. One PASS/FAIL line per check, then a
#              summary with the values seen. Exit 1 on any failure.
#              Usage: check-rawcapture-logs.py log.jsonl --windows T1 T2 T3 T4 T5 [--expect-raw 4032x3024]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
# Created: 2026-12-30
import argparse
import json
import re
import sys

p = argparse.ArgumentParser()
p.add_argument("log")
p.add_argument("--windows", nargs=5, required=True)
p.add_argument("--expect-raw", default="4032x3024")
a = p.parse_args()

events = []
for raw in open(a.log, encoding="utf-8", errors="replace"):
    try:
        e = json.loads(raw)
    except ValueError:
        continue
    events.append((e.get("time", ""), e.get("event", "")))

failures = 0
seen = []


def check(label, ok, detail=""):
    global failures
    print(("PASS " if ok else "FAIL ") + label + ("" if ok else ": " + detail))
    if not ok:
        failures += 1


def window(i):
    lo, hi = a.windows[i], a.windows[i + 1]
    return [ev for t, ev in events if lo <= t < hi]


SAVED = re.compile(r"\[PHOTO_SAVED\] name=(\S+) photo=(\S+) (\d+x\d+|\?x\?) ([\d.]+) MB raw=(?:(none)|(\S+) (\S+) (\d+x\d+|\?x\?) ([\d.]+) MB)")


def saved(lines):
    out = []
    for ev in lines:
        m = SAVED.search(ev)
        if m:
            out.append({"name": m.group(1), "format": m.group(2), "size": m.group(3), "mb": float(m.group(4)),
                        "raw": None if m.group(5) else {"kind": m.group(6), "format": m.group(7), "size": m.group(8),
                                                        "mb": float(m.group(9))}, "line": ev})
    return out


names = ["single 1x", "single 2x", "burst", "stack"]
# 1. Single 1x
w = window(0)
plan = [ev for ev in w if "[RAW_PLAN] shot=single" in ev]
check("single 1x: plan Bayer in the capture", any("Bayer RAW in the same capture" in ev for ev in plan), str(plan[-1:]))
s = saved(w)
ok = [x for x in s if x["raw"] and x["raw"]["kind"] == "Bayer" and x["raw"]["format"] == "DNG" and x["raw"]["size"] == a.expect_raw]
check("single 1x: photo saved with a Bayer DNG " + a.expect_raw, len(ok) >= 1, str([x["line"] for x in s]))
if ok:
    check("single 1x: DNG bytes plausible (> 4 MB)", ok[0]["raw"]["mb"] > 4, ok[0]["line"])
    seen.append("1x %s %s %.1f MB + DNG %s %.1f MB" % (ok[0]["format"], ok[0]["size"], ok[0]["mb"], ok[0]["raw"]["size"], ok[0]["raw"]["mb"]))
# 2. Single 2x (whole sensor)
w = window(1)
plan = [ev for ev in w if "[RAW_PLAN] shot=single" in ev]
check("single 2x: plan whole sensor at 1x", any("whole sensor at 1x right after" in ev for ev in plan), str(plan[-1:]))
check("single 2x: zoom put back to 2x", any(re.search(r"zoom put back to 2\.00x after \d+ ms", ev) for ev in w),
      str([ev for ev in w if "zoom" in ev][-3:]))
s = saved(w)
ok = [x for x in s if x["raw"] and x["raw"]["size"] == a.expect_raw and "whole sensor" in x["line"]]
check("single 2x: photo saved with the whole-sensor DNG " + a.expect_raw, len(ok) >= 1, str([x["line"] for x in s]))
if ok:
    put = [ev for ev in w if "zoom put back" in ev]
    seen.append("2x %s %s + whole-sensor DNG %s %.1f MB (%s)" % (ok[0]["format"], ok[0]["size"], ok[0]["raw"]["size"], ok[0]["raw"]["mb"],
                                                                 put[-1].split(": ", 1)[-1] if put else "?"))
# 3. Burst
w = window(2)
plan = [ev for ev in w if "[RAW_PLAN] shot=burst" in ev]
check("burst: plan line", len(plan) >= 1, "no [RAW_PLAN] shot=burst line")
s = saved(w)
if plan and "burst of more than 10 frames" in plan[-1]:
    check("burst over 10 frames: saved without RAW", len(s) >= 1 and all(x["raw"] is None for x in s), str([x["line"] for x in s]))
    seen.append("burst over 10 frames: %d saved without RAW (rule)" % len(s))
else:
    with_raw = [x for x in s if x["raw"] and x["raw"]["format"] == "DNG" and x["raw"]["size"] == a.expect_raw]
    check("burst: every kept photo has its DNG", len(s) >= 1 and len(with_raw) == len(s), str([x["line"] for x in s]))
    rate = [ev for ev in w if ev.startswith("burst taken:")]
    seen.append("burst %d/%d photos with DNG (%s)" % (len(with_raw), len(s), rate[-1] if rate else "no rate line"))
# 4. Stack
w = window(3)
tiff_lines = [ev for ev in w if "stack 16-bit TIFF:" in ev]
check("stack: 16-bit TIFF made", len(tiff_lines) >= 1, str([ev for ev in w if "TIFF" in ev][-3:]))
s = saved(w)
tiffs = [x for x in s if x["format"] == "TIFF"]
check("stack: TIFF item saved", len(tiffs) >= 1 and tiffs[0]["name"].endswith("_16bit"), str([x["line"] for x in s]))
if tiffs:
    seen.append("stack TIFF %s %.1f MB (%s)" % (tiffs[0]["size"], tiffs[0]["mb"], tiff_lines[-1] if tiff_lines else "?"))
# 5. Gating on a phone without ProRAW / 48 MP: the start lines in any window.
allw = [ev for t, ev in events if a.windows[0] <= t < a.windows[4]]
formats = [ev for ev in allw if ev.startswith("raw formats [RAW_PLAN]")]
check("gating: ProRAW none on this phone", len(formats) >= 1 and all("ProRAW none" in ev for ev in formats), str(formats[-1:]))
res = [ev for ev in allw if "[PHOTO_RESOLUTION]" in ev and "full=" in ev]
check("gating: Full resolution not offered", len(res) >= 1 and all("full=not offered" in ev for ev in res), str(res[-1:]))
crash = [ev for ev in allw if "NOT DELIVERED" in ev or "NOT put back" in ev]
check("no undelivered capture, zoom always put back", not crash, str(crash[:3]))

print(("rawcapture: all passed; " if failures == 0 else "rawcapture: %d failed; " % failures) + "; ".join(seen))
sys.exit(0 if failures == 0 else 1)
