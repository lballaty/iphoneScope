#!/usr/bin/env python3
# File: Tools/DeviceTests/check-holds-themes-logs.py
# Description: Oracle for holds-themes.sh: reads the camera phone's app log (JSON lines) from a start time and checks
#              the press-and-hold and theme lines: hold.livePicture with a lock plan, hold.more night on/off, no
#              hold.lastPhoto delete (the tests never delete), no "ERROR" layout line, and theme lines when themes were
#              used. Prints one summary line last. Usage: check-holds-themes-logs.py app-log.jsonl 2026-12-25T10:00:00
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
# Created: 2026-12-25
import json
import sys

path, since = sys.argv[1], sys.argv[2]
lines = []
for raw in open(path, encoding="utf-8"):
    try:
        x = json.loads(raw)
    except ValueError:
        continue
    if x.get("t", "") >= since:
        lines.append(x.get("ev", ""))
problems = []
lock = [l for l in lines if l.startswith("hold.livePicture: ") and " at " in l]
night = [l for l in lines if l.startswith("hold.more: night ")]
deletes = [l for l in lines if l.startswith("hold.lastPhoto: delete") and "done" in l]
layout = [l for l in lines if "layout ERROR" in l]
themes = [l for l in lines if l.startswith("theme.")]
# The menus (HoldMenuButton.swift, build9-fixes): "menu shown" is logged only once iOS displays a menu, so the
# last-photo hold must show one and close it, ⋯ must show one after a tap and never after a hold, none may fail.
last_shown = [l for l in lines if l.startswith("hold.lastPhoto: menu shown")]
last_closed = [l for l in lines if l.startswith("hold.lastPhoto: menu closed")]
more_tap = [l for l in lines if l.startswith("⋯ menu shown (after a tap)")]
more_hold = [l for l in lines if l.startswith("⋯ menu shown (after a hold)")]
failed = [l for l in lines if "menu FAILED" in l]
if not last_shown or not last_closed:
    problems.append(f"last-photo menu: {len(last_shown)} shown, {len(last_closed)} closed lines (1+ each expected)")
if not more_tap:
    problems.append("no '⋯ menu shown (after a tap)' line")
if more_hold:
    problems.append(f"the ⋯ menu opened on a hold: {more_hold[0]}")
if failed:
    problems.append(f"a menu failed to appear: {failed[0]}")
if not lock:
    problems.append("no hold.livePicture lock line")
if len(night) < 2:
    problems.append(f"{len(night)} hold.more night lines (2 expected)")
if deletes:
    problems.append(f"a photo was deleted: {deletes[0]}")
if layout:
    problems.append(f"{len(layout)} layout ERROR line(s): {layout[0]}")
for l in lock + night + themes + last_shown + last_closed + more_tap:
    print(l)
print(("FAIL " + "; ".join(problems)) if problems else
      f"PASS {len(lock)} lock, {len(night)} night, {len(themes)} theme line(s), last-photo menu shown and closed, "
      f"⋯ menu on tap only, no delete, no layout error")
sys.exit(1 if problems else 0)
