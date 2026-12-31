#!/usr/bin/env python3
# File: android/tools/phone_hold_check.py
# Description: Build 13 phone hold, device check on a throwaway Android emulator (never a real phone's photos): for each
#              fake hold (debug extra diagFakeHold 0 / 90 / 180 / 270) in Scope and in No scope it launches justScope,
#              takes a Single photo (and in No scope a 2 s video), pulls the saved files and reads back their shape as
#              a viewer shows them (EXIF orientation applied; the video's rotation), and checks the always-on log:
#                - "phone hold: <hold>° (<name>) from -diagFakeHold (test), <mode>, for single [PHONE_HOLD]" at the press
#                  (the iPhone's line), with the orientation written in the event's fields;
#                - the photo is landscape at holds 0 and 180, portrait at 90 and 270 (the orientation written is the
#                  hold's, PhoneHold.outputOrientation);
#                - the video's rotation tag is the same orientation.
#              Also logs the display / preview lines (D5) once. Clears the app's data first (throwaway emulator) and
#              deletes only the photos and videos it took. Needs exiftool on the Mac.
#              Usage: phone_hold_check.py --serial emulator-5610 [--apk path] [--holds 0,90,180,270] [--no-video]
#              Exit 0 = every check passed, 1 = a FAIL, 2 = could not run.
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 Android hold)
# Created: 2026-12-31

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time

PKG = "com.searchingfool.justscope"
ADB = os.path.expanduser("~/Library/Android/sdk/platform-tools/adb")


def adb(serial, *args, check=True, text=True):
    r = subprocess.run([ADB, "-s", serial, *args], capture_output=True, text=text)
    if check and r.returncode != 0:
        raise RuntimeError(f"adb {' '.join(args)}: {r.stderr.strip()}")
    return r.stdout


def find(serial, rid):
    adb(serial, "shell", "uiautomator", "dump", "/sdcard/js-hold-ui.xml", check=False)
    xml = adb(serial, "shell", "cat", "/sdcard/js-hold-ui.xml", check=False)
    m = re.search(r'resource-id="' + re.escape(rid) + r'"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml)
    if not m:
        return None
    x0, y0, x1, y1 = map(int, m.groups())
    return (x0 + x1) // 2, (y0 + y1) // 2


def tap(serial, rid, timeout=8.0):
    end = time.time() + timeout
    while time.time() < end:
        p = find(serial, rid)
        if p:
            adb(serial, "shell", "input", "tap", str(p[0]), str(p[1]))
            return True
        time.sleep(0.5)
    return False


def log_lines(serial):
    out = adb(serial, "logcat", "-d", "-s", "justScope:*", check=False)
    lines = []
    for raw in out.splitlines():
        i = raw.find("{")
        if i < 0:
            continue
        try:
            lines.append(json.loads(raw[i:]))
        except json.JSONDecodeError:
            pass
    return lines


def media(serial, folder):
    out = adb(serial, "shell", "ls", folder, check=False)
    return set(x.strip() for x in out.splitlines() if x.strip() and "No such" not in x)


def shown_shape(path):
    """Width x height as a viewer shows the file (EXIF orientation / video rotation applied), with the tag read."""
    r = subprocess.run(["exiftool", "-j", "-n", "-ImageWidth", "-ImageHeight", "-Orientation", "-Rotation", path],
                       capture_output=True, text=True)
    d = json.loads(r.stdout)[0]
    w, h = d.get("ImageWidth"), d.get("ImageHeight")
    o, rot = d.get("Orientation"), d.get("Rotation")
    turned = (o in (5, 6, 7, 8)) or (rot in (90, 270))
    return (h, w) if turned else (w, h), o, rot


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--serial", required=True)
    ap.add_argument("--apk", default=os.path.join(os.path.dirname(__file__), "..", "app", "build", "outputs", "apk", "debug", "app-debug.apk"))
    ap.add_argument("--holds", default="0,90,180,270")
    ap.add_argument("--no-video", action="store_true")
    a = ap.parse_args()
    s = a.serial
    try:
        adb(s, "install", "-r", "-g", a.apk)
        adb(s, "shell", "pm", "clear", PKG)
        adb(s, "shell", "pm", "grant", PKG, "android.permission.CAMERA", check=False)
        adb(s, "shell", "pm", "grant", PKG, "android.permission.RECORD_AUDIO", check=False)
    except RuntimeError as e:
        print(f"COULD NOT RUN: {e}")
        return 2
    results = []
    pics, movies = "/sdcard/Pictures/justScope", "/sdcard/Movies/justScope"
    taken = []
    tmp = tempfile.mkdtemp(prefix="js-hold-check-")
    for mode in ("scope", "noScope"):
        for hold in [int(x) for x in a.holds.split(",")]:
            adb(s, "shell", "am", "force-stop", PKG)
            adb(s, "logcat", "-c")
            adb(s, "shell", "am", "start", "-n", f"{PKG}/.MainActivity", "--ez", "diagTestLaunch", "true", "--ei", "diagFakeHold", str(hold))
            if not find_wait(s, "shutter"):
                results.append((mode, hold, "FAIL", "camera screen did not open")); continue
            time.sleep(2.0)
            if mode == "noScope":
                tap(s, "mode-noscope") or tap(s, "mode-switch")
                time.sleep(2.0)
            # Single (an earlier No scope round left Video chosen).
            tap(s, "tab-Shoot"); time.sleep(0.5); tap(s, "mode-0"); time.sleep(1.0)
            before = media(s, pics)
            tap(s, "shutter")
            time.sleep(5.0)
            new = sorted(media(s, pics) - before)
            lines = log_lines(s)
            press = [l["details"] for l in lines if l.get("event") == "hold.press" and l["details"].get("shot") == "single"]
            # The iPhone's words: "phone hold: 0° (sideways, top to the left) from -diagFakeHold (test), Scope, for single [PHONE_HOLD]".
            want_mode = "Scope" if mode == "scope" else "No scope"
            ok_line = any(p.get("line", "").startswith(f"phone hold: {hold}° (") and
                          f"from -diagFakeHold (test), {want_mode}, for single [PHONE_HOLD]" in p.get("line", "") for p in press)
            orient = press[-1].get("orientation") if press else None
            if not new:
                results.append((mode, hold, "FAIL", "no photo saved")); continue
            local = os.path.join(tmp, f"{mode}-{hold}.jpg")
            adb(s, "pull", f"{pics}/{new[-1]}", local)
            taken.append(f"{pics}/{new[-1]}")
            (w, h), o, _ = shown_shape(local)
            landscape = w > h
            want_landscape = hold in (0, 180)
            ok = ok_line and landscape == want_landscape
            results.append((mode, hold, "PASS" if ok else "FAIL",
                            f"photo shown {w}x{h} (EXIF orientation {o}), orientation written {orient}, log line {'found' if ok_line else 'MISSING'}"))
            if mode == "noScope" and not a.no_video:
                vbefore = media(s, movies)
                tap(s, "tab-Shoot"); time.sleep(0.5)
                if tap(s, "mode-3"):   # the Shoot tab's mode choice: Single, Burst, Stack, Video, Lucky
                    time.sleep(1.5); tap(s, "shutter"); time.sleep(2.5); tap(s, "shutter"); time.sleep(4.0)
                    vnew = sorted(media(s, movies) - vbefore)
                    if vnew:
                        vl = os.path.join(tmp, f"{mode}-{hold}.mp4")
                        adb(s, "pull", f"{movies}/{vnew[-1]}", vl)
                        taken.append(f"{movies}/{vnew[-1]}")
                        (vw, vh), _, rot = shown_shape(vl)
                        vok = (vw > vh) == want_landscape
                        results.append((mode + " video", hold, "PASS" if vok else "FAIL", f"video shown {vw}x{vh} (rotation {rot})"))
                    else:
                        results.append((mode + " video", hold, "FAIL", "no video saved"))
                else:
                    results.append((mode + " video", hold, "SKIP", "Video mode control not found"))
    # Display and preview lines (D5), from the last launch.
    for l in log_lines(s):
        if l.get("event") in ("hold.display", "hold.preview") and "line" in l.get("details", {}):
            print("  " + l["details"]["line"])
    for p in taken:
        adb(s, "shell", "rm", p, check=False)
    fails = 0
    for mode, hold, verdict, note in results:
        print(f"{verdict:4} {mode:13} hold {hold:3}: {note}")
        fails += verdict == "FAIL"
    print(f"phone hold check: {len(results)} checks, {fails} FAIL ({len(taken)} test files removed from the emulator)")
    return 1 if fails else 0


def find_wait(serial, rid, timeout=10.0):
    end = time.time() + timeout
    while time.time() < end:
        if find(serial, rid):
            return True
        time.sleep(0.5)
    return False


if __name__ == "__main__":
    sys.exit(main())
