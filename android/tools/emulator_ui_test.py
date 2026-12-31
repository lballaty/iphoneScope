#!/usr/bin/env python3
# File: android/tools/emulator_ui_test.py
# Description: End-to-end check of justScope Android on a running emulator (or a test phone), driven over adb.
#              Finds controls by their test names (Compose testTags exposed as resource ids), taps them, and checks
#              the result in the app's own diagnostics log (Logcat tag "justScope") and on screen. Covers: camera
#              start, exposure warnings / histogram, peaking, Tap setting, tap to focus, loupe (on, drag, double-tap
#              re-centre, overview), full screen, Steady shutter with photo saved, zoom, night mode, screen off,
#              settings kept after a restart, Czech, and no crash; also (2026-12-25) zoom buttons, Bright view,
#              Edge protection, More… dots, Repeat custom values, live-picture notes, start anyway, View the log,
#              "?" buttons, the Review module (flag, reject, 100 %, edit-save-revert, compare), video XMP, and the
#              browser remote (sheet, pairing over adb forward, round-2 commands), shutter delay (shot.timing
#              after a Single shot, with the timer off and after Steady), and Fit to eyepiece (button, finder running,
#              no-ring result logged, remote fitZoomToEyepiece, Czech label), and the iPhone feat/photonaming screens
#              (screens_parity_checks: Settings quick choice and pins, night-mode message on loading, Focus mode row
#              and MF badge, Scope focus assistant, AE lock beside EV 0, loupe frame and label).
#              Also (android-play) Bluetooth shutter clicker keys (Camera, Enter, D-pad centre, Play/pause, headset
#              hook → a photo; nothing with Setups open), Back closing Setups / About / full screen (API 36), and the
#              remote's "picture seen in the browser" photo.
#              Also (android-photos) photo names, session and album folder, caption, Review's every-album source,
#              the note before Send diagnostics, About's revision and release notes, and the field power saver
#              (menu, chip, Bright view hidden, battery switch, remote). Photos are found newest-first by time.
#              Also (android-hold) press and hold (press_hold_checks, remote_hold_checks): hint, picture lock, thumbnail
#              menu, tab and slider resets, 1×, Settings, quick-choice pin, ⋯ night mode, Review details, and the
#              browser remote's hold commands; held with `input swipe x y x y 800`. Nothing of the gallery is deleted
#              (Delete is cancelled at the app's own question).
#              Screenshots go to --out.
#              Starts from a clean app (pm clear) so the run does not depend on earlier state; the emulator is a
#              throwaway test device. Exit code 0 only if every check passed.
#              Also (morecard) the Colour and Shoot More… cards at 320 dp in Czech and at tablet size (more_card_size_checks:
#              "more card 320dp cs: …", "more card tablet: …"); alone with --only more-card.
#              Also (android-themes) theme_checks: each ready-made theme at 320 dp Czech and tablet (screenshots 80-81),
#              the editor refusing a low-contrast pair and naming it (82), hold ⋯ Night and back; remote_theme_checks:
#              the page's state follows the phone's theme and the page can choose one; alone with --only themes.
#              Also (android-menu-groups) menu_groups_checks: the ⋯ menu's pages at 320 dp in English and Czech (every
#              row on screen, menu.page_fits PASS, back row, menu.submenu / menu.closed logs; screenshots 90-93); alone
#              with --only menu-groups. tap() reaches a row on a ⋯ menu page through that page (MENU_ROW_PAGE).
#              Usage: emulator_ui_test.py [--serial emulator-5554] [--out /tmp/justscope-ui-test]
#                                         [--only more-card|themes|clicker|panel|menu-groups|trigger]
#              Also (motiondrift) trigger_checks: no false fire on the drifting still scene, trigger.check logged with
#              the shift, score, threshold and decision; alone with --only trigger (30 s watch).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
# Created: 2026-12-24
# Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard): More…
#               card checks at 320 dp Czech and tablet size, and --only more-card
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               send-feedback): a control with empty bounds (a menu row scrolled out of view) is not "on screen"; tap()
#               scrolls its list until it shows (the ⋯ menu's About went below the fold at 320 dp; the tap hit 0,0)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               android-menu-groups): rows on the ⋯ menu's pages are reached through them (MENU_ROW_PAGE,
#               open_menu_pages); menu_groups_checks
# Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               motiondrift): trigger_checks (drift does not fire Armed; trigger.check values), --only trigger
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               morecardoverlay): the More… cards slide out over the picture: the picture must be unchanged while one
#               is open (not just no larger), the open line is required, and a tap outside and a swipe down close it
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30):
#               lucky_checks: the target hint is shown; the photo's record says "Lucky (whole picture)"
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               b12 check): the ready-made configurations offered at first launch include Meteors and Aurora (plan E10);
#               the clicker name-field check scrolls to Save as new (seven configurations push it to the edge); the
#               Lucky stop-early check waits out the battery package's cool-down on a warm phone (the emulator is); the
#               remote power-saver check asks for frames first (the screen goes dark only while the page shows the picture); the
#               main Setups check scrolls to Save as new at 411 dp too
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               geofix): location checks read location.written (what went into the photo) and check location.shot_fix agrees
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 13
#               integration): Burst is chosen before High-speed burst (the switch now shows in Burst only, as on the iPhone)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               worktree-agent-a13a9803975018289, E29): Tips and Suggestions on Screen and power's "Tips and suggestions ›"
#               page (menu-hints) in MENU_ROW_PAGE and the menu-groups pages

import argparse
import json
import os
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as ET

PKG = "com.searchingfool.justscope"
ADB = os.path.join(os.environ.get("ANDROID_HOME", os.path.expanduser("~/Library/Android/sdk")), "platform-tools", "adb")

# The ⋯ menu's pages (app/src/main/java/com/searchingfool/justscope/MenuGroups.kt; MenuGroupsTest checks this table
# against it): a row not on the first page → the row that opens its page. Device.tap() goes through these pages when
# the menu is open and the row is on a page not shown yet, and says so in the output.
MENU_ROW_PAGE = {
    "menu-screen-off": "menu-screen-power",
    "menu-power-saver": "menu-screen-power",
    "menu-power-auto": "menu-screen-power",
    "menu-drift": "menu-screen-power",
    "menu-hints": "menu-screen-power",
    "menu-tips": "menu-hints",
    "menu-suggestions": "menu-hints",
    "menu-flip": "menu-screen-power",
    "menu-bright": "menu-screen-power",
    "menu-about": "menu-about-diagnostics",
    "menu-manual": "menu-about-diagnostics",
    "menu-diagnostics": "menu-about-diagnostics",
    "menu-feedback": "menu-about-diagnostics",
    "menu-log": "menu-about-diagnostics",
    "menu-remote": "menu-about-diagnostics",
}
MENU_PREFIX_PAGE = {"power-mode-": "menu-power-auto", "bright-": "menu-bright", "language-": "menu-language", "flip-": "menu-flip"}


def menu_openers(tag):
    """The rows to tap, after ⋯, to show `tag`'s page: [] for a row on the first page or not in the ⋯ menu."""
    chain = []
    while True:
        # Choice rows only (power-mode-automatic, bright-2, language-cs), not look-alikes such as the bright-chip.
        page = MENU_ROW_PAGE.get(tag) or next((p for pre, p in MENU_PREFIX_PAGE.items() if tag.startswith(pre)
                                               and (tag[len(pre):].isdigit() or pre in ("language-", "flip-", "power-mode-"))), None)
        if not page:
            return chain
        chain.insert(0, page)
        tag = page


def unplug_battery(d):
    """Unplugged and discharging. `dumpsys battery unplug` alone leaves the status CHARGING on the API 36 emulator
    (2026-12-27), and the app treats a charging phone as having no battery warning."""
    d.shell("dumpsys battery unplug"); d.shell("dumpsys battery set status 3")


class Device:
    def __init__(self, serial, out):
        self.serial, self.out = serial, out
        self.results = []
        os.makedirs(out, exist_ok=True)

    def adb(self, *args, check=True, binary=False):
        cmd = [ADB] + (["-s", self.serial] if self.serial else []) + list(args)
        r = subprocess.run(cmd, capture_output=True, timeout=60)
        if check and r.returncode != 0:
            raise RuntimeError(f"adb {' '.join(args)} failed: {r.stderr.decode(errors='replace')}")
        return r.stdout if binary else r.stdout.decode(errors="replace")

    def shell(self, cmd):
        return self.adb("shell", cmd)

    # ---- screen ----
    def nodes(self):
        # uiautomator is sometimes killed by the system mid-dump (seen 2026-12-25 right after the manual's WebView
        # closed): try again rather than fail the run on a test-tool hiccup.
        for attempt in range(4):
            try:
                self.shell("uiautomator dump /sdcard/justscope-ui.xml >/dev/null")
                break
            except RuntimeError:
                if attempt == 3:
                    raise
                time.sleep(1.5)
        xml = self.adb("exec-out", "cat /sdcard/justscope-ui.xml")
        root = ET.fromstring(xml[xml.index("<"):])
        out = []
        for n in root.iter("node"):
            b = re.findall(r"\d+", n.get("bounds", ""))
            out.append({"id": n.get("resource-id", ""), "text": n.get("text", ""), "bounds": tuple(map(int, b)) if len(b) == 4 else None})
        return out

    @staticmethod
    def visible(bounds):
        """A node uiautomator lists with empty bounds ([0,0][0,0]: scrolled out of its list) is not on screen."""
        return bool(bounds) and bounds[2] > bounds[0] and bounds[3] > bounds[1]

    def find(self, tag):
        return next((n for n in self.nodes() if n["id"] == tag and self.visible(n["bounds"])), None)

    def has_text(self, text):
        return any(text in n["text"] for n in self.nodes())

    def scroll_into_view(self, tag, tries=4):
        """When `tag` is listed but scrolled out of view (e.g. a ⋯ menu row below the fold at 320 dp), swipe its list
        up (inside the visible siblings with the same tag prefix, e.g. "menu-") until it shows. Returns the node or None."""
        for i in range(tries):
            nodes = self.nodes()
            if not any(n["id"] == tag for n in nodes):
                return None
            n = next((n for n in nodes if n["id"] == tag and self.visible(n["bounds"])), None)
            if n:
                return n
            prefix = tag.split("-")[0] + "-"
            sib = [n["bounds"] for n in nodes if n["id"].startswith(prefix) and self.visible(n["bounds"])]
            if not sib:
                return None
            x = (min(b[0] for b in sib) + max(b[2] for b in sib)) // 2
            # Inside the list, clear of its edges: a list reaching the screen's bottom would start the swipe in the
            # system gesture area, which closes the menu instead of scrolling it.
            top, bottom = min(b[1] for b in sib), max(b[3] for b in sib)
            y0, y1 = top + (bottom - top) * 3 // 4, top + (bottom - top) // 4
            print(f"   '{tag}' is out of view; scrolling its list (try {i + 1})", flush=True)
            self.shell(f"input swipe {x} {y0} {x} {y1} 900")
            time.sleep(0.6)
        return None

    def open_menu_pages(self, tag):
        """With the ⋯ menu open, taps the rows that open `tag`'s page (⋯ → Screen and power → Auto power saver at …),
        skipping any page already shown. Returns the node once it shows, or None."""
        for opener in menu_openers(tag):
            if self.find(tag):
                break
            if self.find(opener):
                print(f"   '{tag}' is on a ⋯ menu page: opening '{opener}'", flush=True)
                self.tap(opener)
        return self.find(tag)

    def tap(self, tag):
        n = self.find(tag) or (menu_openers(tag) and self.open_menu_pages(tag)) or self.scroll_into_view(tag)
        if not n:
            raise RuntimeError(f"control '{tag}' not on screen")
        x0, y0, x1, y1 = n["bounds"]
        self.shell(f"input tap {(x0 + x1) // 2} {(y0 + y1) // 2}")
        time.sleep(0.6)
        return n

    def screenshot(self, name):
        path = os.path.join(self.out, f"{name}.png")
        with open(path, "wb") as f:
            f.write(self.adb("exec-out", "screencap -p", binary=True))
        return path

    # ---- app log ----
    def events(self):
        lines = self.adb("logcat", "-d", "-s", "justScope:*").splitlines()
        evs = []
        for l in lines:
            i = l.find("{")
            if i >= 0:
                try:
                    evs.append(json.loads(l[i:]))
                except json.JSONDecodeError:
                    pass
        return evs

    def wait_event(self, name, timeout=10, where=lambda d: True, after_seq=0):
        end = time.time() + timeout
        while time.time() < end:
            for e in self.events():
                if e.get("event") == name and e.get("seq", 0) > after_seq and where(e.get("details", {})):
                    return e
            time.sleep(0.4)
        return None

    def last_seq(self):
        evs = self.events()
        return max((e.get("seq", 0) for e in evs), default=0)

    def check(self, name, ok, detail=""):
        self.results.append((name, bool(ok), detail))
        print(("PASS " if ok else "FAIL ") + name + (f"  ({detail})" if detail else ""), flush=True)

    def launch(self, clear=False, locale="en-US"):
        self.shell(f"am force-stop {PKG}")
        if clear:
            self.shell(f"pm clear {PKG}")
            self.shell(f"pm grant {PKG} android.permission.CAMERA")
        self.shell(f"cmd locale set-app-locales {PKG} --locales {locale}")
        self.shell(f"am force-stop {PKG}")
        self.adb("logcat", "-c")
        self.shell(f"am start -n {PKG}/.MainActivity {self.LAUNCH_EXTRAS}")
        return self.wait_event("camera.ready", 15)

    # E23 Q9: a test launch (debug builds read it): finishing mounting does not open the preset list unless a test
    # asks (the layout matrix adds --ez diagPresetsAfterMounting true), as iOS's -diagPresetsAfterMounting.
    LAUNCH_EXTRAS = "--ez diagTestLaunch true"


def run(d):
    # A run stopped part-way can leave the emulator on a forced battery (3 %) or heat level: every later run then
    # stopped its long stack and Repeat for the battery (2026-12-27). Start from the emulator's own readings.
    d.shell("dumpsys battery reset"); d.shell("cmd thermalservice reset")
    ready = d.launch(clear=True)
    d.check("camera starts", ready)
    if not ready:
        return
    night = [e["details"] for e in d.events() if e.get("event") == "setups.night_added"]
    d.check("night configurations offered once at first launch, read back the same",
            sorted(n["name"] for n in night) == sorted(["Moon", "Planets", "Stars", "Night scene", "Meteors", "Aurora"]) and all(n["selfCheck"] == "PASS" for n in night),
            json.dumps(night))
    time.sleep(1.5)
    d.screenshot("01-start")

    # Exposure warnings: histogram appears.
    d.tap("menu"); d.tap("menu-warnings"); time.sleep(1.2)
    d.check("exposure warnings show the histogram", d.find("histogram"))
    d.screenshot("02-warnings")

    # Focus tab: peaking, Tap setting, tap to focus.
    d.tap("tab-Focus")
    s = d.last_seq(); d.tap("peaking")
    d.check("peaking turns on", d.wait_event("settings.change", 5, lambda x: x.get("peaking") is True, s))
    s = d.last_seq(); d.tap("tap-1")
    d.check("Tap setting: Focus only", d.wait_event("settings.change", 5, lambda x: x.get("tapMode") == "FOCUS", s))
    s = d.last_seq(); d.tap("picture")
    d.check("tap focuses (focus only)", d.wait_event("tap.focus", 5, lambda x: x.get("mode") == "FOCUS" and x.get("exposure") is False, s))
    d.check("tap locks focus", d.wait_event("tap.locked", 5, lambda x: x.get("af") is True, s))
    d.screenshot("03-focus-peaking")
    d.tap("tap-0")
    s = d.last_seq(); d.tap("af-centre")
    d.check("AF centre focuses on the centre", d.wait_event("tap.focus", 5, lambda x: abs(x.get("x", 0) - 0.5) < 0.01, s))
    s = d.last_seq(); d.tap("all-auto")
    d.check("Auto clears the locks", d.wait_event("tap.unlock", 5, after_seq=s))
    focus_helper_checks(d)

    # Loupe: on, overview box, drag moves the area, double-tap re-centres.
    s = d.last_seq(); d.tap("loupe")
    d.check("loupe turns on", d.wait_event("settings.change", 5, lambda x: x.get("loupe") is True, s))
    time.sleep(1.0)
    d.check("loupe overview box shows", d.find("loupe-overview"))
    p = d.find("picture")["bounds"]; cx, cy = (p[0] + p[2]) // 2, (p[1] + p[3]) // 2
    s = d.last_seq(); d.shell(f"input swipe {cx} {cy} {cx + 300} {cy + 200} 400"); time.sleep(0.8)
    # The area must really have moved (left and up: the picture follows the finger), not just twitched.
    # A 300 x 200 px drag at 4x moves it by 300/(width*4) ≈ 0.056 and 200/(height*4) ≈ 0.028 of the frame.
    exp_x = 0.5 - 300 / ((p[2] - p[0]) * 4); exp_y = 0.5 - 200 / ((p[3] - p[1]) * 4)
    moved = d.wait_event("settings.change", 5,
                         lambda x: abs(x.get("loupeX", 9) - exp_x) < 0.02 and abs(x.get("loupeY", 9) - exp_y) < 0.02, s)
    d.check("dragging moves the loupe area", moved, json.dumps(moved.get("details")) if moved else "")
    d.screenshot("04-loupe-moved")
    s = d.last_seq(); d.shell(f"input tap {cx} {cy}"); time.sleep(0.08); d.shell(f"input tap {cx} {cy}")
    d.check("double-tap re-centres the loupe", d.wait_event("settings.change", 5, lambda x: x.get("loupeX") == 0.5, s))
    d.tap("loupe")

    # Full screen: panels go, three buttons stay.
    d.tap("fullscreen"); time.sleep(0.8)
    d.check("full screen hides the tabs", not d.find("tab-Focus"))
    d.check("full screen keeps shutter and loupe", d.find("shutter") and d.find("loupe-fs") and d.find("leave-fullscreen"))
    d.screenshot("05-fullscreen")
    d.tap("leave-fullscreen"); time.sleep(0.8)
    d.check("leaving full screen brings the tabs back", d.find("tab-Focus"))

    # Zoom (in-app on the emulator), then Steady shutter, photo saved.
    d.tap("tab-Zoom")
    z = d.find("slider-zoom")
    if z:
        x0, y0, x1, y1 = z["bounds"]
        s = d.last_seq(); d.shell(f"input tap {x0 + (x1 - x0) * 2 // 3} {(y0 + y1) // 2}")
        d.check("zoom slider zooms", d.wait_event("settings.change", 5, lambda x: x.get("zoom", 1) > 1.5, s))
    else:
        d.check("zoom slider present", False)
    d.tap("tab-Shoot")
    s = d.last_seq(); d.tap(STEADY)
    d.check("Steady selected", d.wait_event("settings.change", 5, lambda x: x.get("timerSeconds") == -1, s))
    s = d.last_seq(); d.tap("shutter")
    d.check("Steady waits for stillness", d.wait_event("steady.wait", 5, after_seq=s))
    done = d.wait_event("steady.done", 20, after_seq=s)
    d.check("Steady fires", done, json.dumps(done.get("details")) if done else "")
    saved = d.wait_event("photo.saved", 10, after_seq=s)
    d.check("photo saved", saved, json.dumps(saved.get("details")) if saved else "")
    shot_timing_check(d, s, "shot start")
    d.screenshot("06-after-photo")

    # Burst (10 taken, 3 kept) and Stack (12 taken, 9 combined).
    d.tap("timer-0"); d.tap("mode-1")
    s = d.last_seq(); d.tap("shutter")
    r = d.wait_event("burst.saved", 40, after_seq=s)
    d.check("Burst saves the 3 sharpest of 10", r and r["details"].get("saved") == 3, json.dumps(r.get("details")) if r else "")
    d.tap("mode-2")
    s = d.last_seq(); d.tap("shutter")
    a = d.wait_event("stack.aligned", 60, after_seq=s)
    st = d.wait_event("stack.saved", 60, after_seq=s)
    d.check("Stack combines 9 of 12", st and st["details"].get("used") == 9 and a, json.dumps(st.get("details")) if st else "")
    lucky_checks(d)
    long_stack_checks(d)
    # Video: start, REC shows, stop, saved, camera back to photos.
    d.tap("mode-3")
    s = d.last_seq(); d.tap("shutter")
    d.check("video starts", d.wait_event("video.start", 10, after_seq=s))
    time.sleep(2)
    d.check("REC and the stop square show", d.find("rec") and d.find("shutter-recording"))
    d.tap("shutter")
    v = d.wait_event("video.saved", 15, after_seq=s)
    d.check("video saved", v, json.dumps(v.get("details")) if v else "")
    d.check("camera back to photo outputs", d.wait_event("camera.ready", 8, lambda x: x.get("video") is False, s))
    # Repeat: every 1 s, stop after 10, timelapse at 10 photos/s.
    d.tap("mode-0"); d.tap("timer-0"); d.tap("repeat"); time.sleep(0.5)
    # Stop after 10 photos: the count is a free value now (iPhone stepper), 30 by default.
    d.tap("repeat-on"); d.tap("every-0"); tap_repeat(d, "shots-minus", 20); time.sleep(0.3)
    if not d.find("fps-0"):
        d.shell("input swipe 500 1500 500 900 400"); time.sleep(0.5)   # the card scrolls on a small screen
    d.tap("fps-0")   # timelapse is on by default (iPhone)
    d.tap("repeat-done")
    s = d.last_seq(); d.tap("shutter"); time.sleep(2.5)
    d.check("Repeat status line shows", d.find("repeat-line"))
    st = d.wait_event("repeat.stop", 40, after_seq=s)
    d.check("Repeat stops after 10 photos", st and st["details"].get("reason") == "SHOTS" and st["details"].get("taken") == 10,
            json.dumps(st.get("details")) if st else "")
    tl = d.wait_event("timelapse.saved", 60, after_seq=s)
    d.check("timelapse made from the 10 photos", tl and tl["details"].get("photos") == 10, json.dumps(tl.get("details")) if tl else "")
    # Star trails: the same series lightened into one more photo; the timelapse shows the trail growing.
    d.tap("repeat"); time.sleep(0.5); s = d.last_seq(); d.tap("trails")
    d.check("Star trails on", d.wait_event("settings.change", 5, lambda x: x.get("repeatTrails") is True, s))
    d.screenshot("23-repeat-trails")
    d.tap("repeat-done")
    s = d.last_seq(); d.tap("shutter")
    d.wait_event("repeat.stop", 40, after_seq=s)
    tr = d.wait_event("trails.saved", 60, after_seq=s)
    d.check("Star trails photo saved from the 10 photos", tr and tr["details"].get("photos") == 10, json.dumps(tr.get("details")) if tr else "")
    sc = d.wait_event("trails.self_check", 5, after_seq=s)
    d.check("Star trails self-check passes", sc and sc["details"].get("result") == "PASS", json.dumps(sc.get("details")) if sc else "")
    tl = d.wait_event("timelapse.saved", 60, after_seq=s)
    d.check("trail timelapse made (the trail growing)", tl and tl["details"].get("trail") is True and tl["details"].get("photos") == 10,
            json.dumps(tl.get("details")) if tl else "")
    time.sleep(1.0)
    path = pull_newest(d, "", "trails.jpg")   # saved after the run's photos, so the newest photo
    x = exif_of(path, "ImageDescription") if path else {}
    d.check("Star trails photo carries its record", str(x.get("ImageDescription", "")).startswith("justScope Star trails of 10"),
            str(x.get("ImageDescription")))
    d.tap("repeat"); time.sleep(0.4); d.tap("trails"); d.tap("repeat-on"); d.tap("repeat-done")

    trigger_checks(d)
    d.tap(STEADY)

    # Night mode and screen off.
    d.tap("menu"); s = d.last_seq(); d.tap("menu-night")
    d.check("night mode on", d.wait_event("settings.change", 5, lambda x: x.get("nightMode") is True, s))
    time.sleep(0.5)
    d.screenshot("07-night")
    d.tap("menu"); d.tap("menu-night")
    d.tap("menu"); d.tap("menu-screen-off"); time.sleep(0.5)
    d.check("screen off covers the screen", d.find("screen-off"))
    d.tap("screen-off")
    d.check("tap shows the screen again", not d.find("screen-off"))

    # Camera report written for diagnostics.
    d.check("camera report written", d.wait_event("camera.report_written", 2) or any(
        e.get("event") == "camera.report_written" for e in d.events()))

    # Colour tab: picture adjustments (Haze, More… card), then a photo is saved adjusted.
    d.tap("tab-Colour"); d.tap("colour-view-1")
    s = d.last_seq(); d.tap("haze-2")
    d.check("Haze High", d.wait_event("settings.change", 5, lambda x: x.get("haze") == 2, s))
    d.tap("adjust-more"); time.sleep(0.5)
    d.check("More… card opens", d.find("adjust-card"))
    sl = d.find("slider-detail")
    if sl:
        x0, y0, x1, y1 = sl["bounds"]
        # A drag, not a plain tap (a tap was ignored under load, 2026-12-27; tap_slider's note from 2026-12-25).
        s = d.last_seq(); tap_slider(d, "slider-detail", 0.6)
        d.check("Detail slider sets a value", d.wait_event("settings.change", 5, lambda x: x.get("detail", 0) >= 4, s))
    d.screenshot("12-adjust-card")
    d.tap("adjust-done")
    d.check("More… card closes", not d.find("adjust-card"))
    d.tap("tab-Shoot"); d.tap("timer-0")
    s = d.last_seq(); d.tap("shutter")
    saved = d.wait_event("photo.saved", 20, lambda x: x.get("adjusted") is True, s)
    d.check("photo saved with adjustments", saved, json.dumps(saved.get("details")) if saved else "")
    time.sleep(1.0)

    # Last-photo thumbnail opens the Review module at that photo (details in review_checks).
    d.tap("last-photo"); time.sleep(2.0)
    # Review asks once for access to all photos (as the iPhone when Review first opens): allow all.
    asked = tap_text(d, "Allow all", "Allow")
    d.check("Review asks once for photo access", asked)
    time.sleep(1.5)
    d.check("review opens with the photo", d.find("review-photo"))
    d.screenshot("13-review-photo")
    d.tap("review-back"); time.sleep(0.6); d.tap("review-close"); time.sleep(0.6)
    d.check("review closes", not d.find("review-root"))

    # Phone warnings: forced low battery and heat, then restored.
    unplug_battery(d); d.shell("dumpsys battery set level 8"); time.sleep(1.5)
    d.check("battery warning (red under 10 %)", d.find("warn-BATTERY"))
    d.shell("cmd thermalservice override-status 2"); time.sleep(1.5)
    d.check("heat warning", d.find("warn-HEAT"))
    d.screenshot("14-warnings")
    d.shell("dumpsys battery reset"); d.shell("cmd thermalservice reset"); time.sleep(1.5)
    d.check("warnings clear when restored", not d.find("warn-BATTERY") and not d.find("warn-HEAT"))

    # Send diagnostics: the note screen first (2026-12-25), then the share sheet opens with the files.
    d.tap("menu"); s = d.last_seq(); d.tap("menu-diagnostics"); time.sleep(0.6)
    d.check("Send diagnostics asks for a note first", d.find("diagnostics-note") and d.find("diagnostics-send"))
    d.tap("diagnostics-send")
    sent = d.wait_event("diagnostics.send", 5, after_seq=s)
    d.check("Send diagnostics offers the log and camera report", sent and "camera-report.json" in sent["details"].get("files", ""),
            json.dumps(sent.get("details")) if sent else "")
    time.sleep(1.5); d.screenshot("15-share-sheet")
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(1.0)

    # Setups: save a configuration, change a setting (dot), load it back (cleared), photo caption, no names in the log.
    open_setups(d)
    d.check("Setups opens with the Action preset", d.find("setups") and d.has_text("Action"))
    d.check("Setups has the night configurations", d.has_text("Moon") and d.has_text("Planets"))
    # Seven configurations (Meteors and Aurora) push Save as new to the bottom edge even at 411 dp.
    d.check("Save as new reachable", scroll_to(d, "config-new"))
    d.tap("config-new"); time.sleep(0.6); d.tap("name-field"); d.shell("input text TestConfigA"); d.tap("name-ok"); time.sleep(0.5)
    close_setups(d)
    d.tap("menu"); d.tap("menu-night"); time.sleep(0.6)
    d.check("changed setting shows the orange dot", d.find("setups-dot"))
    d.tap("menu"); d.tap("menu-night"); time.sleep(0.6)
    d.check("dot clears when back to the configuration", not d.find("setups-dot"))
    s = d.last_seq(); d.tap("shutter")
    d.wait_event("photo.saved", 20, after_seq=s); time.sleep(1.0)
    d.check("typed names never in the log", "TestConfigA" not in json.dumps(d.events()))

    # High-speed burst and pre-capture (1 s): live frames saved, and they are real pictures (not blank).
    # Burst first: High-speed burst shows in Burst only (build 13, as on the iPhone).
    d.tap("tab-Shoot"); d.tap("timer-0"); d.tap("mode-1"); time.sleep(0.4)
    d.tap("shoot-more"); time.sleep(0.4); d.tap("high-speed"); d.tap("pre-2"); d.tap("shoot-done"); time.sleep(2.0)
    s = d.last_seq(); d.tap("shutter")
    p = d.wait_event("precapture.saved", 20, after_seq=s)
    h = d.wait_event("burst.high_speed_saved", 30, after_seq=s)
    d.check("pre-capture saves the second before the press", p and p["details"]["frames"] >= 8, json.dumps(p.get("details")) if p else "")
    d.check("high-speed burst takes live frames fast", h and h["details"]["spanMs"] < 1000, json.dumps(h.get("details")) if h else "")
    time.sleep(1)
    local = pull_newest(d, "_Burst_", "hs-burst1.jpg")
    try:
        from PIL import Image, ImageStat
        st = ImageStat.Stat(Image.open(local).convert("L"))
        d.check("live-frame photo is a real picture", st.mean[0] > 40 and st.stddev[0] > 15, f"mean {st.mean[0]:.0f} stddev {st.stddev[0]:.0f}")
    except ImportError:
        d.check("live-frame photo is a real picture (Pillow missing: not checked)", False)
    d.tap("shoot-more"); time.sleep(0.4); d.tap("high-speed"); d.tap("pre-0"); d.tap("shoot-done"); d.tap("mode-0")

    # About, and Fast shutter.
    d.tap("menu"); d.tap("menu-about"); time.sleep(0.6)
    d.check("About shows the version", d.find("about") and d.find("about-version"))
    d.tap("about-done")

    # Manual: opens offline in the app's language, switches language, closes.
    d.tap("menu"); s = d.last_seq(); d.tap("menu-manual"); time.sleep(1.5)
    opened = d.wait_event("manual.open", 5, after_seq=s)
    d.check("Manual opens in the app's language", d.find("manual") and opened and opened["details"].get("language") == "en",
            json.dumps(opened.get("details")) if opened else "")
    s = d.last_seq(); d.tap("manual-language"); time.sleep(1.0)
    cs = d.wait_event("manual.open", 5, lambda x: x.get("language") == "cs", s)
    d.check("Manual switches to Czech", cs and d.has_text("Návod") is not None)
    d.screenshot("22-manual-cs")
    d.check("Manual loads without errors", not [e for e in d.events() if e.get("event") == "manual.load_failed"])
    d.tap("manual-done"); time.sleep(0.4)
    d.tap("tab-Shoot"); d.tap("shoot-more"); time.sleep(0.4); d.tap("fast-shutter"); d.tap("shoot-done")
    s = d.last_seq(); d.tap("timer-0"); d.tap("shutter")
    d.check("photo with Fast shutter", d.wait_event("photo.saved", 15, after_seq=s))
    shot_timing_check(d, s, "press")
    d.tap("shoot-more"); time.sleep(0.4); d.tap("fast-shutter"); d.tap("shoot-done"); d.tap(STEADY)

    location_checks(d)

    # Restart: settings kept.
    ready = d.launch(clear=False)
    time.sleep(1.5)
    d.check("restart: camera starts again", ready)
    d.check("restart: night configurations not offered again", not [e for e in d.events() if e.get("event") == "setups.night_added"])
    opened = d.wait_event("camera.open", 5)
    d.check("restart: Steady and warnings kept", d.find("histogram") is not None and d.has_text("Steady"))
    # The thumbnail shows the newest justScope photo again, so Review opens without taking a photo first.
    rs = d.wait_event("last_photo.restored", 5)
    d.check("restart: last-photo thumbnail restored", rs and rs["details"].get("found") is True and d.find("last-photo"),
            json.dumps(rs.get("details")) if rs else "no last_photo.restored")

    parity_checks(d)
    screens_parity_checks(d)
    review_checks(d)
    review_select_filter_checks(d)
    review_czech_checks(d)
    panel_fit_checks(d)
    more_card_size_checks(d)
    menu_groups_checks(d)
    theme_checks(d)
    video_xmp_checks(d)
    clicker_and_back_checks(d)
    remote_checks(d)
    remote_photos_checks(d)
    photos_power_checks(d)
    press_hold_checks(d)

    # Czech.
    d.launch(clear=False, locale="cs-CZ"); time.sleep(1.5)
    d.check("Czech labels", d.has_text("Ostření") and d.has_text("Expozice"))
    d.screenshot("08-czech")
    d.launch(clear=False, locale="en-US")
    language_checks(d)

    # No crash anywhere in the run.
    crash = d.adb("logcat", "-d", "-s", "AndroidRuntime:E")
    d.check("no crash", "FATAL" not in crash)
    errors = [e for e in d.events() if e.get("level") == "ERROR"]
    d.check("no errors in the app log", not errors, json.dumps(errors[:2]))


def shot_timing_check(d, after_seq, reference):
    """Shutter delay (2026-12-25): a Single shot logs shot.timing with numeric press-to-sensor and press-to-saved
    times, the reference ("press" with the timer off, "shot start" after Steady), and the ZSL decision with a reason
    when it is off."""
    t = d.wait_event("shot.timing", 10, after_seq=after_seq)
    x = t.get("details", {}) if t else {}
    num = lambda v: isinstance(v, (int, float)) and not isinstance(v, bool)
    ok = (t and x.get("mode") == "SINGLE" and x.get("reference") == reference and num(x.get("pressToSensorMs"))
          and num(x.get("pressToSavedMs")) and x.get("pressToSavedMs") >= x.get("pressToSensorMs")
          and isinstance(x.get("zsl"), bool) and (x.get("zsl") or x.get("zslOff"))
          and x.get("timestampSource") and x.get("sensorBasis") in ("sensor", "callback") and x.get("source"))
    d.check(f"shot.timing logged ({reference})", ok, json.dumps(x))


def tap_repeat(d, tag, n):
    """Taps a control n times (found once: the steppers stay where they are)."""
    node = d.find(tag)
    if not node:
        raise RuntimeError(f"control '{tag}' not on screen")
    x0, y0, x1, y1 = node["bounds"]
    for _ in range(n):
        d.shell(f"input tap {(x0 + x1) // 2} {(y0 + y1) // 2}")
        time.sleep(0.15)
    time.sleep(0.5)


def tap_slider(d, tag, fraction):
    """Taps a slider at a fraction of its width."""
    node = d.find(tag)
    if not node:
        raise RuntimeError(f"slider '{tag}' not on screen")
    x0, y0, x1, y1 = node["bounds"]
    y = (y0 + y1) // 2
    # A drag from the middle (a plain tap near the end was ignored, found 2026-12-25).
    d.shell(f"input swipe {(x0 + x1) // 2} {y} {int(x0 + (x1 - x0) * fraction)} {y} 300")
    time.sleep(0.6)
    # At an end, drag once more along that end: under load the last move events of the first drag can be dropped and
    # the slider stopped one step short (2026-12-27: Detail, Highlights and Edge protection stayed at 1, not 0).
    if fraction <= 0.02 or fraction >= 0.98:
        end = int(x0 + (x1 - x0) * fraction)
        start = int(x0 + (x1 - x0) * (0.2 if fraction <= 0.02 else 0.8))
        d.shell(f"input swipe {start} {y} {end} {y} 300")
        time.sleep(0.6)


def tap_text(d, *texts):
    """Taps the first node showing one of the texts (system dialogs: Allow, OK); returns whether one was found."""
    for n in d.nodes():
        if n["bounds"] and n["text"] in texts:
            x0, y0, x1, y1 = n["bounds"]
            d.shell(f"input tap {(x0 + x1) // 2} {(y0 + y1) // 2}")
            time.sleep(1.0)
            return True
    return False


def help_check(d, tag, section, name):
    s = d.last_seq(); d.tap(tag)
    ev = d.wait_event("manual.open", 5, lambda x: x.get("section") == section, s)
    d.check(f"\"?\" {name} opens the manual at {section}", ev, json.dumps(ev.get("details")) if ev else "")
    if d.find("manual-done"):
        d.tap("manual-done")
    time.sleep(0.5)


def parity_checks(d):
    """iPhone-parity additions (task 6): zoom buttons, Bright view, Edge protection, More… dot, notes, start anyway,
    View the log, Repeat custom values, "?" buttons."""
    # Zoom buttons.
    d.tap("tab-Zoom"); time.sleep(0.4)
    s = d.last_seq(); d.tap("zoom-btn-2")
    d.check("zoom button 2x", d.wait_event("settings.change", 5, lambda x: abs(float(x.get("zoom", 0)) - 2.0) < 0.01, s))
    d.screenshot("30-zoom-buttons")
    d.tap("zoom-btn-1")
    # Fit to eyepiece (EyepieceRing.kt): the emulator's scene has no eyepiece ring, so a tap must log "no ring seen",
    # leave the zoom alone and say so on screen; the finder must have logged its first reading ("none (why)").
    time.sleep(1.2)
    d.check("Fit to eyepiece button on the Zoom tab", d.find("fit-eyepiece"))
    d.check("ring finder runs on the live picture", d.wait_event("eyepiece.ring", 5,
            lambda x: str(x.get("line", "")).startswith("eyepiece ring: ")))
    s = d.last_seq(); d.tap("fit-eyepiece")
    d.check("Fit to eyepiece logs its result", d.wait_event("eyepiece.fit", 5,
            lambda x: str(x.get("line", "")).startswith("eyepiece ring: Fit to eyepiece") and x.get("source") == "screen", s))
    time.sleep(0.4)
    d.check("no ring: the zoom is left alone", not d.wait_event("settings.change", 1, lambda x: "zoom" in x, s))
    d.screenshot("30b-fit-eyepiece")
    help_check(d, "help-tab", "ref-zoom", "Zoom tab")

    # Bright view: menu choice, chip, chip turns it off.
    d.tap("menu"); d.tap("menu-bright"); s = d.last_seq(); d.tap("bright-2")
    d.check("Bright view +2 from the menu", d.wait_event("bright_view", 5, lambda x: x.get("stops") == 2 and x.get("source") == "menu", s))
    time.sleep(0.8)
    d.check("Bright +2 chip shows", d.find("bright-chip"))
    d.screenshot("31-bright-view")
    s = d.last_seq(); d.tap("bright-chip")
    d.check("chip turns Bright view off", d.wait_event("bright_view", 5, lambda x: x.get("stops") == 0 and x.get("source") == "chip", s))

    # Edge protection slider in the picture More… card, and the yellow dot.
    d.tap("tab-Colour"); d.tap("colour-view-1"); time.sleep(0.3)
    # Earlier steps left Detail on, so the dot may already show; set the card to usual values first.
    d.tap("adjust-more"); time.sleep(0.6)
    for sl in ("slider-detail", "slider-shadows", "slider-highlights", "slider-edge"):
        tap_slider(d, sl, 0.01)
    tap_slider(d, "slider-contrast", 0.5)
    d.tap("adjust-done"); time.sleep(0.4)
    d.check("no dot on More… at usual values", not d.find("adjust-more-dot"))
    d.tap("adjust-more"); time.sleep(0.6)
    s = d.last_seq(); tap_slider(d, "slider-edge", 0.6)
    ep = d.wait_event("settings.change", 5, lambda x: int(x.get("edgeProtection", 0)) > 0, s)
    d.check("Edge protection slider sets a strength", ep, json.dumps(ep.get("details")) if ep else "")
    d.screenshot("32-edge-protection")
    help_check(d, "help-adjust", "ref-barva", "picture More… card")
    d.tap("adjust-done"); time.sleep(0.4)
    d.check("yellow dot on More… while a setting inside is changed", d.find("adjust-more-dot"))
    d.tap("adjust-more"); time.sleep(0.6); tap_slider(d, "slider-edge", 0.01); d.tap("adjust-done"); time.sleep(0.4)
    d.check("dot gone back at usual values", not d.find("adjust-more-dot"))
    d.tap("colour-view-0")

    # Shoot More…: dot for a hidden change (Fast shutter), "?".
    d.tap("tab-Shoot"); d.tap("mode-0"); time.sleep(0.3)
    d.tap("shoot-more"); time.sleep(0.5); d.tap("fast-shutter"); d.tap("shoot-done"); time.sleep(0.4)
    d.check("yellow dot on Shoot More… (fast shutter on)", d.find("shoot-more-dot"))
    d.tap("shoot-more"); time.sleep(0.5)
    help_check(d, "help-shoot", "ref-foceni", "Shoot More… card")
    d.tap("fast-shutter"); d.tap("shoot-done"); time.sleep(0.4)
    d.check("Shoot More… dot gone", not d.find("shoot-more-dot"))

    # Repeat: Custom interval and free count/time.
    d.tap("repeat"); time.sleep(0.6)
    # Custom, on its own line under the presets. Inside the scrolling card uiautomator reports its bounds about
    # 40 px higher than drawn, so the centre landed on "2 s": tap near the reported bottom edge instead.
    cn = d.find("every-custom")
    d.shell(f"input tap {(cn['bounds'][0] + cn['bounds'][2]) // 2} {cn['bounds'][3] - 6}"); time.sleep(0.8)
    d.check("Repeat Custom shows its stepper", d.find("every-custom-value"))
    s = d.last_seq(); tap_repeat(d, "every-custom-plus", 3)
    ev = None
    for e in d.events():
        if e.get("event") == "settings.change" and e.get("seq", 0) > s:
            ev = e
    d.check("Repeat custom interval changes in 1 s steps", ev and int(ev["details"].get("repeatEvery", 0)) not in (1, 2, 5, 10, 30, 60, 300, 900),
            json.dumps(ev.get("details", {}).get("repeatEvery")) if ev else "")
    d.screenshot("33-repeat-custom")
    help_check(d, "help-repeat", "p-serie", "Repeat card")
    d.tap("repeat") if not d.find("repeat-card") else None
    if d.find("shots-value"):
        s = d.last_seq(); tap_repeat(d, "shots-plus", 2)
        d.check("Repeat photo count is a free value", d.wait_event("settings.change", 5, lambda x: int(x.get("repeatShots", 0)) not in (0, 10, 30, 100, 300), s))
    d.tap("every-0"); d.tap("repeat-done"); time.sleep(0.4)

    # Live-picture notes: manual exposure at the longest shutter gives the long-shutter note (when the camera has it).
    d.tap("tab-Exposure"); time.sleep(0.3)
    if d.find("exposure-1"):
        d.tap("exposure-1"); time.sleep(0.4)
        tap_slider(d, "slider-shutter", 0.98); time.sleep(3.0)
        d.check("long-shutter note shows", d.find("note-long") or d.wait_event("picture.long_shutter", 5))
        tap_slider(d, "slider-shutter", 0.02); tap_slider(d, "slider-iso", 0.02); time.sleep(4.0)
        d.screenshot("34-notes")
        notes = [e["event"] for e in d.events() if e.get("event", "").startswith("picture.")]
        d.check("picture notes logged", notes, ",".join(notes[-5:]))
        d.tap("exposure-0"); time.sleep(0.5)
    else:
        d.check("live-picture checks running (no manual exposure on this camera)", True, "notes need manual exposure: checked by unit tests")
    help_check(d, "help-tab", "ref-expozice", "Exposure tab")

    # "… start anyway?" before a video while the battery warning is red.
    d.tap("tab-Shoot"); d.tap("mode-3"); time.sleep(0.4)
    unplug_battery(d); d.shell("dumpsys battery set level 3"); time.sleep(1.5)
    s = d.last_seq(); d.tap("shutter"); time.sleep(1.0)
    d.check("start anyway? asked before a video on a red battery", d.find("preflight-question") and d.wait_event("preflight.asked", 3, after_seq=s))
    d.screenshot("35-start-anyway")
    d.tap("preflight-cancel"); time.sleep(1.0)
    d.check("Cancel: no video", not d.wait_event("video.start", 2, after_seq=s))
    s = d.last_seq(); d.tap("shutter"); time.sleep(1.0); d.tap("preflight-start")
    d.check("Start anyway records", d.wait_event("video.start", 8, after_seq=s))
    time.sleep(2.0); d.tap("shutter")
    d.wait_event("video.saved", 10, after_seq=s)
    d.shell("dumpsys battery reset"); time.sleep(1.0)
    d.tap("mode-0"); time.sleep(0.5)

    # View the log.
    d.tap("menu"); s = d.last_seq(); d.tap("menu-log"); time.sleep(1.5)
    shown = d.wait_event("diagnostics.view_log", 5, lambda x: x.get("action") == "shown", s)
    d.check("View the log shows the log", shown and d.find("log-lines"), json.dumps(shown.get("details")) if shown else "")
    d.screenshot("36-view-log")
    d.tap("log-close"); time.sleep(0.5)

    # "?" in Setups and on the Remote sheet.
    open_setups(d)
    help_check(d, "help-setups", "p-sestavy", "Setups")
    close_setups(d)
    d.tap("menu"); d.tap("menu-remote"); time.sleep(0.8)
    help_check(d, "help-remote", "p-pocitac", "Remote sheet")
    d.tap("remote-done"); time.sleep(0.5)
    d.tap("tab-Focus")
    help_check(d, "help-tab", "ref-ostreni", "Focus tab")


def review_checks(d):
    """Review module from the last-photo thumbnail: open, flag, reject, 100 %, compare, edit-save-revert."""
    d.tap("tab-Shoot"); d.tap("mode-0"); d.tap("timer-0"); time.sleep(0.3)
    for _ in range(2):   # two fresh photos to compare
        s = d.last_seq(); d.tap("shutter"); d.wait_event("photo.saved", 10, after_seq=s); time.sleep(0.8)
    jt = d.wait_event("review.just_taken", 12, lambda x: x.get("result") == "found")
    d.check("just-taken check finds the saved photo", jt, json.dumps(jt.get("details")) if jt else "")
    s = d.last_seq(); d.tap("last-photo"); time.sleep(2.0)
    d.check("thumbnail opens the Review module at the photo", d.find("review-photo") and d.wait_event("review.module_opened", 3, after_seq=s))
    s = d.last_seq(); d.tap("review-flag"); time.sleep(1.0)
    tap_text(d, "Allow", "ALLOW", "OK")
    d.check("Flag", d.wait_event("review.flag", 6, after_seq=s) or d.wait_event("review.flag_request", 2, after_seq=s))
    s = d.last_seq(); d.tap("review-reject")
    d.check("Reject", d.wait_event("review.reject", 4, after_seq=s))
    d.tap("review-reject")   # Keep again
    s = d.last_seq(); d.tap("review-zoom")
    d.check("100% view", d.wait_event("review.zoom", 4, lambda x: x.get("full_size") is True, s))
    d.screenshot("37-review-100")
    d.tap("review-zoom")
    # Edit: exposure up, Save (the system may ask to allow changing the photo), then Revert to Original.
    s = d.last_seq(); d.tap("review-edit"); time.sleep(2.0)
    d.check("Edit opens", d.wait_event("review.edit_open", 5, after_seq=s))
    tap_slider(d, "edit-exposure", 0.8); time.sleep(1.0)
    d.screenshot("38-review-edit")
    s = d.last_seq(); d.tap("edit-save"); time.sleep(2.0)
    tap_text(d, "Allow", "ALLOW")
    sv = d.wait_event("review.save_check", 12, after_seq=s)
    d.check("Edit saved and self-checked", sv and sv.get("level") != "ERROR", json.dumps(sv.get("details")) if sv else "")
    time.sleep(1.0)
    if d.find("review-photo-more"):
        d.tap("review-photo-more"); time.sleep(0.5)
        s = d.last_seq()
        if d.find("review-revert"):
            d.tap("review-revert"); time.sleep(0.6); d.tap("review-revert-confirm"); time.sleep(2.0)
            tap_text(d, "Allow", "ALLOW")
            rv = d.wait_event("review.revert", 12, after_seq=s)
            d.check("Revert to Original", rv, json.dumps(rv.get("details")) if rv else "")
        else:
            d.shell("input keyevent KEYCODE_BACK"); d.check("Revert to Original offered after an edit", False)
    # Compare (2026-12-25: inside the selection): back to the grid, long-press one, tick another, Compare.
    d.tap("review-back"); time.sleep(1.0)
    d.check("no Compare button on the grid any more", not d.find("review-compare"))
    s = d.last_seq(); long_press(d, "review-cell-0"); d.tap("review-cell-1"); d.tap("review-sel-compare"); time.sleep(1.5)
    cmp = d.wait_event("review.compare_shown", 6, after_seq=s)
    d.check("Compare shows two photos side by side", cmp and d.find("review-compare-view"), json.dumps(cmp.get("details")) if cmp else "")
    d.screenshot("39-review-compare")
    d.tap("review-back"); time.sleep(0.6)
    if d.find("review-select-done"):
        d.tap("review-select-done")
    s = d.last_seq(); d.tap("review-close"); time.sleep(0.8)
    d.check("Review closes", d.wait_event("review.module_closed", 4, after_seq=s) and not d.find("review-root"))


def long_press(d, tag, ms=800):
    """Long-press (touch and hold) a control: a swipe that does not move."""
    n = d.find(tag)
    if not n:
        raise RuntimeError(f"control '{tag}' not on screen")
    x0, y0, x1, y1 = n["bounds"]
    x, y = (x0 + x1) // 2, (y0 + y1) // 2
    d.shell(f"input swipe {x} {y} {x} {y} {ms}")
    time.sleep(0.8)
    return n


def accept_system_dialog(d):
    """The system's trash / delete / favourite confirmation: its button by text, else by resource id."""
    if tap_text(d, "Allow", "ALLOW", "Move to trash", "MOVE TO TRASH", "Delete", "DELETE", "OK"):
        return True
    for n in d.nodes():
        if n["bounds"] and (n["id"].endswith(":id/button1") or n["id"].endswith("allow") or n["id"].endswith("button_allow")):
            x0, y0, x1, y1 = n["bounds"]
            d.shell(f"input tap {(x0 + x1) // 2} {(y0 + y1) // 2}"); time.sleep(1.0)
            return True
    return False


def review_select_filter_checks(d):
    """Review: choose several, search and filter (Design/Review-Select-And-Filter.md). Takes three photos of its own
    and deletes only those (controller condition 2026-12-25): long-press starts select mode, Select all/none, Flag the
    three, filter by Kind + Marked + Search, "Filtered: X of Y", Clear all (panel and the line's ✕), then Delete the
    three with one system confirmation (trash) and check the counts."""
    d.tap("tab-Shoot"); d.tap("mode-0"); d.tap("timer-0"); time.sleep(0.3)
    mine = set()
    for _ in range(3):
        s = d.last_seq(); d.tap("shutter")
        ev = d.wait_event("photo.saved", 10, after_seq=s)
        if ev:
            mine.add("#" + ev["details"].get("uri", "").rstrip("/").split("/")[-1])
        time.sleep(0.8)
    d.check("three test photos taken", len(mine) == 3, ",".join(sorted(mine)))
    d.wait_event("review.just_taken", 12, lambda x: x.get("result") == "found")
    d.tap("last-photo"); time.sleep(2.0)
    d.tap("review-back"); time.sleep(1.0)
    if d.find("review-filtered-clear"):   # a filter left from an earlier run
        d.tap("review-filtered-clear"); time.sleep(0.5)
    d.check("grid has nothing new: no Select or Filter button", not d.find("review-select") and not d.find("review-filter") and not d.find("review-filtered"))
    # The three newest cells must be the test's own photos before anything is deleted.
    shown = set()
    for i in range(3):
        s = d.last_seq(); d.tap(f"review-cell-{i}"); time.sleep(1.0)
        ev = d.wait_event("review.photo_shown", 4, after_seq=s)
        if ev:
            shown.add(ev["details"].get("photo"))
        d.tap("review-back"); time.sleep(0.8)
    ours = shown == mine
    d.check("the three newest cells are the test's photos", ours, f"cells {sorted(shown)} vs taken {sorted(mine)}")

    # Long-press starts select mode with that photo ticked; tap ticks more.
    s = d.last_seq(); long_press(d, "review-cell-0")
    d.check("long-press starts select mode", d.find("review-select-bar") and d.wait_event("review.select_mode", 3, lambda x: x.get("on") is True, s))
    d.check("that photo is ticked", d.find("review-cell-tick-0"))
    d.tap("review-cell-1"); d.tap("review-cell-2")
    cnt = d.find("review-selected-count")
    d.check("3 selected", cnt and cnt["text"].startswith("3"), cnt["text"] if cnt else "")
    d.screenshot("52-review-select-3")
    d.tap("review-select-none"); cnt = d.find("review-selected-count")
    d.check("Select none", cnt and cnt["text"].startswith("0"), cnt["text"] if cnt else "")
    for i in range(3):
        d.tap(f"review-cell-{i}")
    # Flag the three (own photos: no system question).
    s = d.last_seq(); d.tap("review-sel-flag"); time.sleep(1.5)
    if not d.find("review-select-bar"):   # a system question covers the screen
        accept_system_dialog(d)
    fl =d.wait_event("review.flag_many", 6, lambda x: x.get("photos") == 3, s)
    d.check("Flag on 3 selected", fl, json.dumps(fl.get("details")) if fl else "")
    time.sleep(1.0)
    d.tap("review-select-done")
    d.check("Done ends select mode", not d.find("review-select-bar"))

    # Search and filter from the ⋯ menu: Kind Single + Marked Flagged + Search "single".
    d.tap("review-more"); time.sleep(0.4)
    s = d.last_seq(); d.tap("review-search-filter"); time.sleep(1.0)
    d.check("⋯ → Search and filter opens the panel", d.find("review-filter-panel") and d.wait_event("review.filter_open", 3, after_seq=s))
    d.wait_event("review.index", 10, after_seq=s)
    if d.find("review-filter-kind-single"):
        d.tap("review-filter-kind-single")
    d.check("Kind offers Single", d.find("review-filter-kind-single"))
    d.tap("review-filter-mark-flagged")
    d.tap("review-filter-search"); d.shell("input text single"); time.sleep(0.8)
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.4)   # hide the keyboard only
    sh = d.find("review-filter-showing")
    d.check("panel shows Showing X of Y", sh and re.match(r"Showing \d+ of \d+", sh["text"]), sh["text"] if sh else "")
    d.screenshot("53-review-filter-panel")
    s = d.last_seq(); d.tap("review-filter-done"); time.sleep(0.8)
    fe = d.wait_event("review.filter", 4, after_seq=s)
    d.check("filter logged with sections only (no search text)", fe and "single" not in json.dumps(fe.get("details")).lower().replace("search", ""),
            json.dumps(fe.get("details")) if fe else "")
    line = d.find("review-filtered-text")
    m = re.match(r"Filtered: (\d+) of (\d+)", line["text"]) if line else None
    d.check("Filtered: X of Y line with the 3 flagged singles", m and int(m.group(1)) >= 3 and int(m.group(1)) <= int(m.group(2)),
            line["text"] if line else "")
    d.screenshot("54-review-filtered")
    # The filter is kept across a restart.
    d.tap("review-close"); time.sleep(0.6)
    d.launch()
    d.tap("last-photo"); time.sleep(2.0); d.tap("review-back"); time.sleep(1.0)
    d.check("filter kept across a restart", d.find("review-filtered"))
    # Clear all from the panel, then again from the line's ✕.
    d.tap("review-filtered"); time.sleep(0.8)
    d.tap("review-filter-clear"); time.sleep(0.4); d.tap("review-filter-done"); time.sleep(0.6)
    d.check("Clear all (panel) removes the line", not d.find("review-filtered"))
    d.tap("review-more"); d.tap("review-search-filter"); time.sleep(0.8)
    d.tap("review-filter-mark-flagged"); d.tap("review-filter-done"); time.sleep(0.6)
    s = d.last_seq(); d.tap("review-filtered-clear"); time.sleep(0.6)
    d.check("✕ on the line clears all", not d.find("review-filtered") and d.wait_event("review.filter_cleared", 3, after_seq=s))

    # Delete the three test photos: one system confirmation (trash), counts update.
    if not ours:
        d.check("delete skipped: the newest cells were not the test's photos", False)
        d.tap("review-close"); return
    long_press(d, "review-cell-0"); d.tap("review-cell-1"); d.tap("review-cell-2")
    s = d.last_seq(); d.tap("review-sel-delete"); time.sleep(1.5)
    rq = d.wait_event("review.delete_request", 4, after_seq=s)
    ids = set((rq or {}).get("details", {}).get("ids", "").split(","))
    d.check("one trash request for exactly the 3 test photos", rq and ids == mine and rq["details"].get("how") == "trash",
            json.dumps(rq.get("details")) if rq else "")
    d.screenshot("55-review-trash-dialog")
    d.check("system confirmation accepted", accept_system_dialog(d))
    ok = d.wait_event("review.delete_confirmed", 8, after_seq=s)
    d.check("3 moved to the trash", ok and ok["details"].get("moved") == 3 and ok["details"].get("left") == 0,
            json.dumps(ok.get("details")) if ok else "")
    msg = d.find("review-message")
    d.check("message says moved to the trash", msg and "trash" in msg["text"], msg["text"] if msg else "")
    d.check("select mode ended after the delete", not d.find("review-select-bar"))
    d.tap("review-close"); time.sleep(0.6)


def trigger_checks(d, watch_s=6):
    """Motion trigger: armed shows, no false fire from the drifting room, pauses while the phone turns. The emulator's
    scene drifts about 12.5 px/s at 3x (photo pixels); trigger.check logs the shift it takes out, the score left, the
    threshold, the decision and where the change is (2026-12-27, Design/Motion-Trigger.md). The room also holds a TV
    whose block jumps every second: fires located on it are correct, any other fire fails.
    The trigger is Off by default (iPhone): Armed appears once a sensitivity is chosen (Off → Low → Med). Alone with
    --only trigger (30 s watch, from a cleared app on the Shoot tab)."""
    d.check("trigger Off by default, no Armed switch", not d.find("armed"))
    d.tap("trigger"); d.tap("trigger")
    s = d.last_seq(); d.tap("armed"); time.sleep(2)
    d.check("trigger armed shows ARMED", d.has_text("ARMED"))
    time.sleep(watch_s)
    checks = [e["details"] for e in d.events() if e.get("event") == "trigger.check" and e["seq"] > s]
    # The emulator's virtual room is not still: the TV on the right shows a checkerboard with a coloured block that
    # jumps every second (screenshots 2026-12-27), a real moving object the trigger is right to fire on. Its picture
    # sits at about x 0.55-0.92, y 0.25-0.55 of the upright frame (the analysis frame is never zoomed in the app).
    # A false fire from the room drifting would show a change elsewhere (edges spread over the picture).
    def on_tv(c):
        return c.get("changeX") is not None and 0.5 <= c["changeX"] <= 0.95 and 0.2 <= c["changeY"] <= 0.6
    fired = [c for c in checks if c.get("fired")]
    away = [c for c in fired if not on_tv(c)]
    d.check(f"no false fire from the drifting room ({watch_s} s; fires on the TV's moving block: {len(fired) - len(away)})",
            not away, json.dumps(away[:2]))
    d.check("trigger.check logs shift, score, threshold and decision",
            checks and all(k in checks[-1] for k in ("shiftX", "shiftY", "score", "threshold", "fired")), json.dumps(checks[-1:]))
    if checks:
        print("  trigger.check last: " + json.dumps(checks[-1]) + f"; max score {max(c.get('score', 0) for c in checks)}")
    subprocess.run([ADB, "emu", "sensor", "set", "gyroscope", "0.6:0:0"], capture_output=True); time.sleep(1.0)
    d.check("trigger pauses while the phone turns", d.has_text("PAUSED"))
    subprocess.run([ADB, "emu", "sensor", "set", "gyroscope", "0:0:0"], capture_output=True); time.sleep(2.5)
    d.check("trigger re-arms when still", d.has_text("ARMED"))
    d.tap("armed")
    d.tap("trigger"); d.tap("trigger")   # Med → High → Off, as found


def trigger_only_checks(d):
    """--only trigger: a cleared app (trigger Off by default), the Shoot tab, then trigger_checks with a 30 s watch."""
    d.check("camera starts from a cleared app", d.launch(clear=True))
    time.sleep(1.5)
    d.tap("tab-Shoot")
    trigger_checks(d, watch_s=30)


def panel_fit_checks(d):
    """The control panel grows to fit its tab (layout matrix 2026-12-25: at a fixed 136 dp the Focus tab's rows ran
    under the tab row and its Tap row was cut off). At 320 dp wide in Czech, each tab's last row lies inside the
    panel, the panel ends above the shutter row, and its first row starts below the tabs."""
    size = d.shell("wm size").strip().split()[-1]
    width_px = int(size.split("x")[0])
    last_rows = {"Focus": "tap-0", "Exposure": "exposure-0", "Colour": "wb-0", "Zoom": "fit-eyepiece", "Shoot": "trigger"}
    first_rows = {"Focus": "focus-0", "Shoot": "mode-0"}
    try:
        d.shell(f"wm density {width_px * 160 // 320}")
        d.launch(locale="cs-CZ"); time.sleep(1.5)
        for tab, tag in last_rows.items():
            d.tap(f"tab-{tab}"); time.sleep(0.5)
            nodes = d.nodes()
            get = lambda t: next((n for n in nodes if n["id"] == t and n["bounds"]), None)
            panel, last, shutter, tabn = get("control-panel"), get(tag), get("shutter"), get(f"tab-{tab}")
            ok = panel and last and shutter and tabn
            if ok:
                py0, py1 = panel["bounds"][1], panel["bounds"][3]
                cy = (last["bounds"][1] + last["bounds"][3]) // 2
                ok = py0 <= cy <= py1 and py1 <= shutter["bounds"][1] and py0 >= tabn["bounds"][3] - 2
                first = get(first_rows[tab]) if tab in first_rows else None
                if ok and first:
                    ok = (first["bounds"][1] + first["bounds"][3]) // 2 > tabn["bounds"][3]
            d.check(f"panel 320dp cs: {tab} tab fits its panel", ok,
                    f"panel {panel['bounds'] if panel else None} {tag} {last['bounds'] if last else None}")
        d.screenshot("57-panel-focus-320-cs")
    finally:
        d.shell("wm density reset")
        d.launch(locale="en-US")


def review_czech_checks(d):
    """Review's new labels in Czech at 320 dp wide (density raised so the screen is 320 dp across)."""
    size = d.shell("wm size").strip().split()[-1]
    width_px = int(size.split("x")[0])
    d.shell(f"wm density {width_px * 160 // 320}")
    try:
        d.launch(locale="cs-CZ"); time.sleep(1.0)
        d.tap("last-photo"); time.sleep(2.0); d.tap("review-back"); time.sleep(1.0)
        long_press(d, "review-cell-0")
        d.check("Czech select bar: Vybrat vše, Zrušit výběr, Hotovo", d.has_text("Vybrat vše") and d.has_text("Zrušit výběr") and d.has_text("Hotovo"))
        d.check("Czech actions: Smazat, Označit, Odmítnout, Sdílet, Porovnat",
                all(d.has_text(t) for t in ("Smazat", "Označit", "Odmítnout", "Sdílet", "Porovnat")))
        d.screenshot("56-review-select-cs-320")
        d.tap("review-select-done")
        d.tap("review-more"); time.sleep(0.4)
        d.check("Czech menu: Hledat a filtrovat…", d.has_text("Hledat a filtrovat…"))
        d.tap("review-search-filter"); time.sleep(0.8)
        d.check("Czech panel: Zrušit vše, HLEDAT, DRUH, ZNAČKY", all(d.has_text(t) for t in ("Zrušit vše", "HLEDAT", "DRUH", "ZNAČKY")))
        d.screenshot("57-review-filter-cs-320")
        d.tap("review-filter-done"); d.tap("review-close")
    finally:
        d.shell("wm density reset")
        d.launch(locale="en-US")


def more_card_checks(d, name, expect_no_scroll):
    """The Colour and Shoot More… cards (operator 2026-12-25: "compressed into a tiny window that scrolls"; 2026-12-29:
    "it reduces the display image too tiny, which is useless of course"; Android has no Focus More… card). Each card
    slides out over the picture: opened, measured ("layout.more_card") with its open line ("layout.more_card_open"),
    no "layout.self_check" FAILED for it, Done on screen, the picture exactly as before (within 2 px) while it is open
    and after Done; then opened again and closed by a tap outside it, and again by a swipe down, each logged in
    "layout.more_card_closed". `expect_no_scroll`: the cards must not scroll at all (a tablet)."""
    def picture():
        n = d.find("picture")
        return n["bounds"] if n else None

    def one(tab, open_steps, more_tag, done_tag, shot):
        d.tap(f"tab-{tab}")
        for t in open_steps:
            d.tap(t)
        time.sleep(0.4)
        before = picture()
        s = d.last_seq(); d.tap(more_tag); time.sleep(1.4)
        e = d.wait_event("layout.more_card", 6, lambda x: x.get("tab") == tab and x.get("scrolls") in ("yes", "no"), s)
        info = e.get("details", {}) if e else {}
        d.check(f"more card {name}: {tab} card opened and measured", e, json.dumps(info) if e else "no layout.more_card line")
        fails = [x for x in d.events() if x.get("event") == "layout.self_check" and x.get("seq", 0) > s
                 and x.get("details", {}).get("check") == "More… card"]
        d.check(f"more card {name}: {tab} card self-check", not fails, json.dumps(fails[:1]))
        if expect_no_scroll:
            d.check(f"more card {name}: {tab} card does not scroll", info.get("scrolls") == "no", json.dumps(info))
        opened = d.wait_event("layout.more_card_open", 4, lambda x: x.get("tab") == tab, s)
        d.check(f"more card {name}: {tab} open line (picture and card sizes)", opened,
                json.dumps(opened.get("details", {})) if opened else "no layout.more_card_open line")
        d.check(f"more card {name}: {tab} Done on screen", d.find(done_tag))
        during = picture()
        same = lambda a, b: a and b and all(abs(x - y) <= 2 for x, y in zip(a, b))
        d.check(f"more card {name}: {tab} picture unchanged with the card open", same(before, during), f"{before} -> {during}")
        d.screenshot(shot)
        d.tap(done_tag); time.sleep(0.8)
        after = picture()
        d.check(f"more card {name}: {tab} picture unchanged after Done", same(before, after), f"{before} -> {after}")
        # Closed by a tap outside it (on the picture's top part, above any card) and by a swipe down there.
        for how in ("tap outside", "swipe down"):
            s2 = d.last_seq(); d.tap(more_tag); time.sleep(1.0)
            if before:
                x, y = (before[0] + before[2]) // 2, before[1] + max(10, (before[3] - before[1]) // 6)
                if how == "tap outside":
                    d.shell(f"input tap {x} {y}")
                else:
                    d.shell(f"input swipe {x} {y} {x} {y + 200} 250")
            time.sleep(0.8)
            closed = d.wait_event("layout.more_card_closed", 4, lambda e2: e2.get("tab") == tab, s2)
            got = closed.get("details", {}).get("closedBy") if closed else None
            d.check(f"more card {name}: {tab} closed by a {how}", got == how and not d.find(done_tag),
                    f"closedBy {got!r}, Done {'still on screen' if d.find(done_tag) else 'gone'}")

    one("Colour", ["colour-view-1"], "adjust-more", "adjust-done", f"70-more-colour-{name}")
    d.tap("colour-view-0")
    one("Shoot", ["mode-0"], "shoot-more", "shoot-done", f"71-more-shoot-{name}")


def more_card_size_checks(d):
    """"more card 320dp cs": a 320 dp wide phone in Czech; "more card tablet": 800 x 1280 dp (wm size 1600x2560,
    density 320). The screen size and density are put back afterwards, also when a step fails."""
    size = d.shell("wm size").strip().split()[-1]
    width_px = int(size.split("x")[0])
    try:
        d.shell(f"wm density {width_px * 160 // 320}")
        d.launch(locale="cs-CZ"); time.sleep(1.5)
        more_card_checks(d, "320dp cs", expect_no_scroll=False)
        d.shell("wm density reset")
        d.shell("wm size 1600x2560"); d.shell("wm density 320")
        d.launch(locale="en-US"); time.sleep(1.5)
        more_card_checks(d, "tablet", expect_no_scroll=True)
    finally:
        d.shell("wm size reset")
        d.shell("wm density reset")
        d.launch(locale="en-US")


THEMES = ["standard", "highContrast", "daylight", "night"]


def theme_screens(d, name):
    """Each ready-made theme chosen in ⋯ → Appearance, then the camera screen and the Appearance list screenshotted;
    "theme.chosen" logged with that theme, and no layout self-check FAILED."""
    for tid in THEMES:
        d.tap("menu"); d.tap("menu-appearance"); time.sleep(0.6)
        d.check(f"themes {name}: Appearance opens", d.find("appearance-screen"))
        s = d.last_seq(); d.tap(f"theme-{tid}")
        e = d.wait_event("theme.chosen", 5, lambda x: x.get("theme") == tid, s)
        d.check(f"themes {name}: {tid} chosen and logged", e, json.dumps(e.get("details")) if e else "no theme.chosen")
        d.check(f"themes {name}: {tid} marked in use", d.find(f"theme-{tid}-in-use"))
        d.screenshot(f"80-appearance-{tid}-{name}")
        d.tap("appearance-done"); time.sleep(0.6)
        d.screenshot(f"81-camera-{tid}-{name}")
        fails = [x for x in d.events() if x.get("event") == "layout.self_check" and x.get("seq", 0) > s
                 and x.get("details", {}).get("result") == "FAILED"]
        d.check(f"themes {name}: {tid} no layout self-check failed", not fails, json.dumps(fails[:1]))
    d.tap("menu"); d.tap("menu-appearance"); time.sleep(0.4); d.tap("theme-standard"); d.tap("appearance-done")


def theme_checks(d):
    """Themes (Design/Themes.md): every ready-made theme at 320 dp in Czech and at tablet size (800 x 1280 dp), the
    editor refusing a low-contrast pair (Action = the panel's colour) and naming it, and the hold on ⋯ going to Night
    and back. Screen size and density are put back afterwards, also when a step fails."""
    size = d.shell("wm size").strip().split()[-1]
    width_px = int(size.split("x")[0])
    try:
        d.shell(f"wm density {width_px * 160 // 320}")
        d.launch(locale="cs-CZ"); time.sleep(1.5)
        theme_screens(d, "320dp cs")
        # The editor refuses an unreadable pair and names it.
        d.tap("menu"); d.tap("menu-appearance"); time.sleep(0.5)
        d.tap("theme-new"); time.sleep(0.6)
        d.check("themes: editor opens", d.find("theme-editor"))
        # The colour rows come after the preview and the readability list: below the fold at 320 dp.
        d.check("themes: Action colour row reachable", scroll_to(d, "theme-role-action"))
        d.tap("theme-role-action"); time.sleep(0.5)
        set_field(d, "colour-hex", "1C1C1E")   # the Standard panel's own colour
        d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.4)   # keyboard away (with it up, Done is not reached)
        if d.find("colour-done"):
            d.tap("colour-done"); time.sleep(0.4)
        s = d.last_seq(); d.tap("theme-save"); time.sleep(0.6)
        e = d.wait_event("theme.refused", 5, after_seq=s)
        pairs = (e or {}).get("details", {}).get("pairs", "")
        d.check("themes: low-contrast Action refused and logged with the pair", e and "Action on panel" in pairs, pairs)
        d.check("themes: the refusal is shown, naming the pair", d.find("theme-refusal") and d.has_text("Akce na panelu"))
        d.screenshot("82-theme-refused-320dp-cs")
        d.tap("theme-cancel"); time.sleep(0.4); d.tap("appearance-done")
        # Hold ⋯: Night, and back to the theme before.
        s = d.last_seq(); hold(d, "menu")
        e = d.wait_event("theme.chosen", 5, lambda x: x.get("theme") == "night", s)
        d.check("themes: hold ⋯ switches to Night", e, json.dumps(e.get("details")) if e else "")
        s = d.last_seq(); hold(d, "menu")
        e = d.wait_event("theme.chosen", 5, lambda x: x.get("theme") == "standard", s)
        d.check("themes: hold ⋯ again goes back to the theme before", e, json.dumps(e.get("details")) if e else "")
        d.shell("wm density reset")
        d.shell("wm size 1600x2560"); d.shell("wm density 320")
        d.launch(locale="en-US"); time.sleep(1.5)
        theme_screens(d, "tablet")
    finally:
        d.shell("wm size reset")
        d.shell("wm density reset")
        d.launch(locale="en-US")


def remote_theme_checks(d, post, get):
    """The browser remote follows the phone's theme (state.theme) and chooses one (command "theme")."""
    s = d.last_seq()
    st, body = post("/api/cmd", {"cmd": "theme", "id": "daylight"})
    e = d.wait_event("theme.chosen", 5, lambda x: x.get("theme") == "daylight" and str(x.get("source", "")).startswith("remote"), s)
    d.check("remote theme: Daylight chosen from the page", st == 200 and e, f"{st} {body[:120]}")
    stt, sbody = get("/api/state")
    th = (json.loads(sbody) if stt == 200 else {}).get("theme", {})
    d.check("remote theme: the state carries the phone's theme and its colours",
            th.get("id") == "daylight" and th.get("roles", {}).get("background") == "#F2F2F7" and len(th.get("list", [])) >= 4,
            json.dumps(th)[:200])
    st, body = post("/api/cmd", {"cmd": "theme", "id": "<b>"})
    d.check("remote theme: a bad theme id is refused", st == 409 and "BAD_VALUE" in body, f"{st} {body[:120]}")
    post("/api/cmd", {"cmd": "theme", "id": "standard"})


def video_xmp_checks(d):
    """Video with Haze on: adjusted on the GPU, setup record and aim as MP4 XMP, upright."""
    d.tap("tab-Colour"); d.tap("colour-view-1"); d.tap("haze-2"); d.tap("colour-view-0")
    d.tap("tab-Shoot"); d.tap("mode-3"); time.sleep(0.4)
    s = d.last_seq(); d.tap("shutter")
    d.check("video starts with Haze on", d.wait_event("video.start", 8, after_seq=s))
    time.sleep(5.0); d.tap("shutter")
    v = d.wait_event("video.saved", 15, after_seq=s)
    path_ev = d.wait_event("video.path", 2, after_seq=s)
    d.check("video goes through the GPU adjustments", path_ev and path_ev["details"].get("path") == "gpu",
            json.dumps(path_ev.get("details")) if path_ev else "")
    gpu = d.wait_event("video.gpu_frames", 3, after_seq=s)
    d.check("GPU frame statistics logged", gpu, json.dumps(gpu.get("details")) if gpu else "")
    time.sleep(1.0)
    path = None
    if v:   # videos are in Movies/justScope
        vids = newest_files(d, "Movies/justScope", "_Video_", ".mp4")   # the recording just made is the newest
        if vids:
            path = os.path.join(d.out, "video.mp4")
            with open(path, "wb") as fh:
                fh.write(d.adb("exec-out", f"cat /sdcard/Movies/justScope/{vids[0]}", binary=True))
    xmp = ""
    if path:
        r = subprocess.run(["exiftool", "-XMP:all", "-s", path], capture_output=True, text=True, timeout=30)
        xmp = r.stdout
    d.check("video carries the setup record as XMP", "Setup" in xmp or "setup" in xmp, xmp[:300].replace("\n", " | "))
    if path:
        r = subprocess.run(["exiftool", "-Rotation", "-ImageSize", "-s", path], capture_output=True, text=True, timeout=30)
        d.check("video picture size and rotation recorded (not sideways)", "Rotation" in r.stdout, r.stdout.replace("\n", " | "))
    d.tap("mode-0"); d.tap("tab-Colour"); d.tap("colour-view-1"); d.tap("haze-0"); d.tap("colour-view-0")


def remote_checks(d):
    """Remote from a computer: switch on in the sheet (address, code), pair from the Mac through adb forward, a few
    commands, then off. The full security check is the helper's curl script (run separately)."""
    import http.cookiejar
    import urllib.request
    d.tap("menu"); s = d.last_seq(); d.tap("menu-remote"); time.sleep(0.8)
    d.check("Remote sheet opens", d.find("remote-sheet"))
    d.tap("remote-switch"); time.sleep(2.0)
    code_node = d.find("remote-code")
    listening = d.wait_event("remote.listening", 5, after_seq=s)
    d.check("remote listening with a code", code_node and listening, json.dumps(listening.get("details")) if listening else "")
    d.screenshot("40-remote-sheet")
    if not code_node:
        return
    code = code_node["text"].replace(" ", "")
    d.adb("forward", "tcp:8766", "tcp:8766")
    base = "http://127.0.0.1:8766"
    jar = http.cookiejar.CookieJar()
    op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))

    def post(path, body):
        req = urllib.request.Request(base + path, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
        try:
            with op.open(req, timeout=10) as r:
                return r.status, r.read().decode(errors="replace")
        except urllib.error.HTTPError as e:
            return e.code, e.read().decode(errors="replace")

    def get(path):
        try:
            with op.open(base + path, timeout=10) as r:
                return r.status, r.read()
        except urllib.error.HTTPError as e:
            return e.code, e.read()

    # How the computer connects is shown (0.2.1: Wi-Fi / phone hotspot / USB / Bluetooth) and logged.
    via = listening.get("details", {}).get("via") if listening else None
    d.check("remote says how the computer connects", via in ("WIFI", "HOTSPOT", "USB", "BLUETOOTH", "loopback")
            and (via == "loopback" or d.find("remote-via")), str(via))
    # The manual is readable on the computer: linked from the page, served before pairing (operator 2026-12-25).
    st, page = get("/")
    d.check("remote page links the manual", st == 200 and b"manualLink" in page and b"/manual-${lang}.html" in page, str(st))
    for lang, needle in (("en", "Outdoors, where there is no Wi-Fi"), ("cs", "Venku, kde není Wi-Fi")):
        st, body = get(f"/manual-{lang}.html")
        d.check(f"manual ({lang}) served to the computer with the outdoor steps", st == 200 and needle in body.decode("utf-8", "replace"), str(st))
    st, _ = post("/api/pair", {"code": code})
    d.check("browser pairs with the code", st == 200, str(st))
    st, body = get("/api/state")
    d.check("state readable after pairing", st == 200, body[:120].decode(errors="replace") if isinstance(body, bytes) else "")
    st, body = get("/api/frame?after=0")
    d.check("live frame is a JPEG", st == 200 and body[:2] == b"\xff\xd8", str(st))
    s2 = d.last_seq()
    st, body = post("/api/cmd", {"cmd": "zoom", "value": 2.0})
    d.check("remote zoom command", st == 200 and d.wait_event("settings.change", 5, lambda x: abs(float(x.get("zoom", 0)) - 2.0) < 0.01, s2), f"{st} {body[:120]}")
    for cmd in REMOTE_ROUND2_COMMANDS:
        s2 = d.last_seq()
        st, body = post("/api/cmd", cmd)
        d.check(f"remote {cmd.get('cmd')} command accepted", st == 200, f"{st} {body[:160]}")
    post("/api/cmd", {"cmd": "zoom", "value": 1.0})
    # Fit to eyepiece from the remote (the iPhone's command name): accepted, logged with source remote; the state
    # carries eyepieceRing (null on the emulator: no ring in its scene).
    s2 = d.last_seq()
    st, body = post("/api/cmd", {"cmd": "fitZoomToEyepiece"})
    d.check("remote fitZoomToEyepiece accepted and logged", st == 200 and d.wait_event("eyepiece.fit", 5,
            lambda x: x.get("source") == "remote", s2), f"{st} {body[:160]}")
    st, body = get("/api/state")
    try:
        has_ring_key = "eyepieceRing" in json.loads(body)
    except (ValueError, TypeError):
        has_ring_key = False
    d.check("remote state carries eyepieceRing", st == 200 and has_ring_key)
    # A photo from the remote, and its thumbnail upright (regression 2026-12-25: 1x photos carry a rotation tag
    # and the thumbnail came out sideways).
    post("/api/cmd", {"cmd": "mode", "value": "SINGLE"}); post("/api/cmd", {"cmd": "timer", "value": 0})
    s2 = d.last_seq()
    st, _ = post("/api/cmd", {"cmd": "shutter", "expectRunning": False})
    d.wait_event("photo.saved", 10, after_seq=s2); time.sleep(1.0)
    st, body = get("/api/photo?n=1&size=thumb")
    thumb = os.path.join(d.out, "remote-thumb.jpg")
    with open(thumb, "wb") as fh:
        fh.write(body)
    r = subprocess.run(["exiftool", "-s3", "-ImageWidth", "-ImageHeight", thumb], capture_output=True, text=True)
    wh = [int(x) for x in r.stdout.split()] if st == 200 else []
    d.check("remote photo thumbnail is upright (portrait)", len(wh) == 2 and wh[1] > wh[0], f"{st} {wh}")
    seen_frame_checks(d, op, base, post)
    remote_power_saver_checks(d, post, get)
    remote_hold_checks(d, post, get)
    remote_theme_checks(d, post, get)
    remote_remembered_checks(d, jar, base)
    st, _ = post("/api/logout", {})
    remote_sheet_top(d)
    d.tap("remote-switch"); time.sleep(1.0)
    d.check("remote switched off", d.wait_event("remote.stopped", 5, after_seq=s))
    d.tap("remote-done"); time.sleep(0.4)
    d.adb("forward", "--remove", "tcp:8766", check=False)


RememberedMax = 8  # RememberedComputers.MAX


def remote_remembered_checks(d, jar, base):
    """Remembered computers (pairing, operator 2026-12-27): pairing set a js_paired cookie; after the remote is
    switched off and on (new code), a browser with only that cookie gets in without the code; a made-up one does not;
    the sheet lists the computer, and Forget ends its session and makes the cookie useless."""
    import urllib.request
    paired = next((c.value for c in jar if c.name == "js_paired"), None)
    d.check("pairing sets the remembered-computer cookie", bool(paired))
    if not paired:
        return

    def state_with(cookie):
        req = urllib.request.Request(base + "/api/state", headers={"Cookie": cookie})
        try:
            with urllib.request.urlopen(req, timeout=10) as r:
                return r.status, r.headers.get_all("Set-Cookie") or []
        except urllib.error.HTTPError as e:
            return e.code, []

    s = d.last_seq()
    remote_sheet_top(d)
    d.tap("remote-switch"); time.sleep(1.0); d.tap("remote-switch"); time.sleep(2.0)
    d.check("remote back on after off/on", d.wait_event("remote.listening", 5, after_seq=s))
    st, cookies = state_with(f"js_paired={paired}")
    d.check("remembered computer gets in without the code after off/on", st == 200 and any(c.startswith("js_session=") for c in cookies), str(st))
    d.check("resume logged as a remembered computer", d.wait_event("remote.pair", 5, lambda x: x.get("by") == "remembered computer", s))
    st, _ = state_with("js_paired=made-up-token")
    d.check("a made-up remembered cookie is refused", st == 401, str(st))
    d.check("sheet lists the remembered computer", scroll_to(d, "remote-forget-0"))
    d.screenshot("41-remote-remembered")
    s = d.last_seq()
    d.tap("remote-forget-0"); time.sleep(0.8)
    d.check("Forget logged and ends the session", d.wait_event("remote.forget", 5, lambda x: x.get("session_ended") is True, s))
    st, _ = state_with(f"js_paired={paired}")
    d.check("forgotten computer needs the code again", st == 401, str(st))
    # Computers left from earlier runs (the photos check pairs too): forget them, so the run leaves none behind.
    for _ in range(RememberedMax):
        if not scroll_to(d, "remote-forget-0", tries=2):
            break
        d.tap("remote-forget-0"); time.sleep(0.6)
    d.check("sheet shows no remembered computer", scroll_to(d, "remote-remembered-none"))
    remote_sheet_top(d)


def hold(d, tag, ms=800):
    """Press and hold a control (adb's swipe that does not move); returns the control's node."""
    n = d.find(tag)
    if not n:
        raise RuntimeError(f"control '{tag}' not on screen")
    x0, y0, x1, y1 = n["bounds"]
    x, y = (x0 + x1) // 2, (y0 + y1) // 2
    d.shell(f"input swipe {x} {y} {x} {y} {ms}")
    time.sleep(0.6)
    return n


def press_hold_checks(d):
    """Press and hold (Design/Press-And-Hold.md, android-hold 2026-12-25): the one-time hint, picture → AE/AF lock with
    its label, last-photo thumbnail → menu → Flag (Delete only as far as the questions, cancelled: nothing of the
    gallery is deleted), Exposure tab → automatic, EV slider → 0, 1× → Fit to eyepiece, Settings → full list,
    quick-choice item → pin, ⋯ → night mode on and off, a short tap still a tap, Review photo → setup details while held."""
    d.launch(clear=True); time.sleep(2.0)
    hint = d.wait_event("hold.hint_shown", 8, lambda x: x.get("hold") == "picture")
    d.check("hold: one-time hint for the picture shown and logged", hint and d.find("hold-hint"),
            json.dumps(hint.get("details")) if hint else "")
    d.screenshot("60-hold-hint")

    # Picture: lock at the point, yellow label; a tap afterwards is an ordinary tap again (label gone).
    s = d.last_seq(); hold(d, "picture")
    held = d.wait_event("hold.picture", 5, after_seq=s)
    locked = d.wait_event("tap.locked", 5, after_seq=s)
    d.check("hold: picture lock logged (focus and exposure)", held and held["details"].get("source") == "screen",
            json.dumps(held.get("details")) if held else "")
    d.check("hold: picture shows the lock label", locked and d.find("hold-lock-label"))
    # The hold focuses once (its own tap.focus); a plain tap on release would log a second one.
    taps = [e for e in d.events() if e.get("event") == "tap.focus" and e.get("seq", 0) > s]
    d.check("hold: no plain tap on release as well", len(taps) == 1, f"{len(taps)} tap.focus")
    d.screenshot("61-hold-picture-lock")
    s = d.last_seq(); d.tap("picture"); time.sleep(1.5)
    d.check("hold: a short tap afterwards is a tap (label gone)", d.wait_event("tap.focus", 5, after_seq=s) and not d.find("hold-lock-label"))

    # A photo of the test's own, for the thumbnail.
    d.tap("tab-Shoot"); d.tap("timer-0")
    s = d.last_seq(); d.tap("shutter"); d.wait_event("photo.saved", 10, after_seq=s); time.sleep(1.5)
    s = d.last_seq(); hold(d, "last-photo")
    d.check("hold: thumbnail opens its menu", d.wait_event("hold.thumbnail", 5, lambda x: x.get("action") == "menu", s)
            and d.find("last-menu-flag") and d.find("last-menu-delete"))
    d.screenshot("62-hold-thumbnail-menu")
    s = d.last_seq(); d.tap("last-menu-flag")
    flag = d.wait_event("hold.thumbnail", 8, lambda x: x.get("action") == "flag", s)
    d.check("hold: Flag from the thumbnail menu logged", flag and flag["details"].get("result") == "done",
            json.dumps(flag.get("details")) if flag else "")
    # Delete asks in the app, naming the photo; Cancel deletes nothing.
    hold(d, "last-photo"); d.tap("last-menu-delete"); time.sleep(0.6)
    d.check("hold: Delete asks first", d.find("last-trash-dialog") or d.find("last-trash-yes"))
    s = d.last_seq(); d.tap("last-trash-no")
    d.check("hold: Delete cancelled in the app, logged", d.wait_event("hold.thumbnail", 5, lambda x: x.get("result") == "cancelled in the app", s))

    # Exposure tab back to automatic (EV moved first).
    d.tap("tab-Exposure"); tap_slider(d, "slider-ev", 0.85)
    s = d.last_seq(); hold(d, "tab-Exposure")
    tab = d.wait_event("hold.tab", 5, lambda x: x.get("tab") == "exposure", s)
    d.check("hold: Exposure tab reset logged (EV back)", tab and "evIndex" in str(tab["details"].get("changed")),
            json.dumps(tab.get("details")) if tab else "")
    # EV slider (its name) back to 0.
    tap_slider(d, "slider-ev", 0.85)
    s = d.last_seq(); hold(d, "slider-ev-label")
    ev = d.wait_event("hold.slider", 5, lambda x: x.get("slider") == "ev", s)
    d.check("hold: EV slider back to 0", ev and ev["details"].get("evIndex") == 0, json.dumps(ev.get("details")) if ev else "")

    # 1× → Fit to eyepiece (the emulator has no ring: "No eyepiece ring seen").
    d.tap("tab-Zoom")
    if d.find("zoom-btn-1"):
        s = d.last_seq(); hold(d, "zoom-btn-1")
        d.check("hold: 1× runs Fit to eyepiece", d.wait_event("hold.zoom_1x", 5, after_seq=s) and d.wait_event("eyepiece.fit", 5, after_seq=s))
    # Settings → the full list; a quick-choice item → pin.
    s = d.last_seq(); hold(d, "setups-open")
    d.check("hold: Settings opens the full list", d.wait_event("hold.settings", 5, after_seq=s) and d.find("setups"))
    close_setups(d)
    d.tap("setups-open"); time.sleep(0.6)
    if d.find("quick-0"):
        s = d.last_seq(); hold(d, "quick-0")
        d.check("hold: quick-choice item pinned or unpinned", d.wait_event("hold.quick_item", 5, after_seq=s)
                and d.wait_event("setups.pin", 5, after_seq=s))
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.6)
    # ⋯ → night mode on, and off again.
    s = d.last_seq(); hold(d, "menu")
    on = d.wait_event("hold.more", 5, lambda x: x.get("nightMode") is True, s)
    d.check("hold: ⋯ turns night mode on, menu not opened", on and not d.find("menu-night"))
    s = d.last_seq(); hold(d, "menu")
    d.check("hold: ⋯ again turns night mode off", d.wait_event("hold.more", 5, lambda x: x.get("nightMode") is False, s))
    # A short tap on ⋯ still opens the menu.
    d.tap("menu"); d.check("hold: a short tap on ⋯ still opens the menu", d.find("menu-night"))
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.4)

    # Review: hold the photo → its setup details while held, gone on release.
    d.tap("last-photo"); time.sleep(2.0)
    # This section starts from a cleared app (launch(clear=True) above), so Review asks for photo access again.
    if tap_text(d, "Allow all", "Allow"):
        time.sleep(1.5)
    root = d.find("review-root")
    d.check("hold: Review opened from the thumbnail", root)
    if root:
        x0, y0, x1, y1 = root["bounds"]
        x, y = (x0 + x1) // 2, (y0 + y1) // 2
        s = d.last_seq()
        p = subprocess.Popen([ADB] + (["-s", d.serial] if d.serial else []) + ["shell", f"input swipe {x} {y} {x} {y} 4000"])
        time.sleep(1.8)
        shown = d.find("review-hold-details")
        d.screenshot("63-hold-review-details")
        p.wait(timeout=15); time.sleep(0.8)
        d.check("hold: Review photo shows its setup details while held", shown and d.wait_event("hold.review_photo", 5, after_seq=s))
        d.check("hold: details gone on release", not d.find("review-hold-details"))
        d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.6)
        d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.6)


def remote_hold_checks(d, post, get):
    """The browser remote's holds (right-click / touch hold on the page), as commands: picture lock, Exposure reset,
    EV default, 1×, ⋯ night mode, Settings, last photo Flag (the remote's own last photo only; a wrong number refused).
    Delete is not posted: it would put the trash question on the phone, covered on the phone's screen above."""
    def logged(event, cmd, where=lambda x: True):
        s = d.last_seq()
        st, body = post("/api/cmd", cmd)
        e = d.wait_event(event, 5, lambda x: str(x.get("source", "")).startswith("remote") and where(x), s)
        return st == 200 and e, f"{st} {body[:120]}"
    ok, info = logged("hold.picture", {"cmd": "tap", "x": 0.5, "y": 0.5, "lock": True})
    d.check("remote hold: picture lock", ok, info)
    post("/api/cmd", {"cmd": "ev", "value": 2})
    ok, info = logged("hold.tab", {"cmd": "resetTab", "value": "EXPOSURE"}, lambda x: x.get("tab") == "exposure")
    d.check("remote hold: Exposure tab back to automatic", ok, info)
    post("/api/cmd", {"cmd": "ev", "value": 2})
    ok, info = logged("hold.slider", {"cmd": "resetControl", "value": "ev"}, lambda x: x.get("evIndex") == 0)
    d.check("remote hold: EV back to 0", ok, info)
    ok, info = logged("hold.zoom_1x", {"cmd": "hold", "value": "zoom_1x"})
    d.check("remote hold: 1× Fit to eyepiece", ok, info)
    ok, info = logged("hold.more", {"cmd": "hold", "value": "more"}, lambda x: x.get("nightMode") is True)
    d.check("remote hold: ⋯ night mode on", ok, info)
    post("/api/cmd", {"cmd": "hold", "value": "more"})
    ok, info = logged("hold.settings", {"cmd": "hold", "value": "settings"})
    d.check("remote hold: Settings logged", ok, info)
    st, body = get("/api/state")
    try:
        n = json.loads(body).get("photo")
    except (ValueError, TypeError):
        n = None
    if n:
        ok, info = logged("hold.thumbnail", {"cmd": "lastPhoto", "action": "FLAG", "photo": n}, lambda x: x.get("action") == "flag")
        d.check("remote hold: last photo Flag", ok, info)
        st, body = post("/api/cmd", {"cmd": "lastPhoto", "action": "FLAG", "photo": n + 1})
        d.check("remote hold: another photo refused", st == 409 and "NOT_LAST_PHOTO" in body, f"{st} {body[:120]}")
    else:
        d.check("remote hold: a photo taken while the remote is on", False, "state has no photo")


CLICKER_KEYS = [("KEYCODE_CAMERA", "camera"), ("KEYCODE_ENTER", "enter"), ("KEYCODE_DPAD_CENTER", "dpad_center"),
                ("KEYCODE_MEDIA_PLAY_PAUSE", "media_play_pause"), ("KEYCODE_HEADSETHOOK", "headsethook")]


def remote_photos_checks(d):
    """The browser remote's Photos view, phone side (RemotePhotos.kt; operator 2026-12-25, controller safeguards):
    paired session only (no cookie, a made-up cookie and the cookie after Disconnect are refused and logged with the
    reason); only justScope photos (a foreign gallery item the test adds and a path-like id are refused); list,
    thumbnail, download; delete of one photo the test itself took, as a trash request confirmed on the phone."""
    import http.cookiejar
    import urllib.request
    # A photo of the test's own, and a foreign gallery item (not justScope) the test adds and removes again.
    d.tap("tab-Shoot"); d.tap("mode-0"); d.tap("timer-0"); time.sleep(0.3)
    s = d.last_seq(); d.tap("shutter"); ev = d.wait_event("photo.saved", 10, after_seq=s)
    mine = ev["details"].get("uri", "").rstrip("/").split("/")[-1] if ev else None
    d.check("remote photos: test photo taken", mine and mine.isdigit(), str(mine))
    foreign = "/sdcard/DCIM/test-repo-remote-photos-foreign.png"
    d.shell(f"screencap -p {foreign}")   # a real picture outside the justScope folders
    d.shell(f"am broadcast -a android.intent.action.MEDIA_SCANNER_SCAN_FILE -d file://{foreign} >/dev/null"); time.sleep(2.0)
    out = d.shell("content query --uri content://media/external/images/media --projection _id:_display_name "
                  "--where \"_display_name='test-repo-remote-photos-foreign.png'\"")
    m = re.search(r"_id=(\d+)", out)
    foreign_id = m.group(1) if m else "999999999"

    d.tap("menu"); s = d.last_seq(); d.tap("menu-remote"); time.sleep(0.8)
    d.tap("remote-switch"); time.sleep(2.0)
    code_node = d.find("remote-code")
    if not code_node:
        d.check("remote photos: remote listening", False); return
    code = code_node["text"].replace(" ", "")
    d.adb("forward", "tcp:8766", "tcp:8766")
    base = "http://127.0.0.1:8766"

    def opener(cookie=None):
        jar = http.cookiejar.CookieJar()
        op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
        if cookie:
            op.addheaders = [("Cookie", f"js_session={cookie}")]
        return op, jar

    def call(op, path, body=None):
        data = json.dumps(body).encode() if body is not None else None
        req = urllib.request.Request(base + path, data=data, headers={"Content-Type": "application/json"} if data else {})
        try:
            with op.open(req, timeout=15) as r:
                return r.status, r.read(), dict(r.headers)
        except urllib.error.HTTPError as e:
            return e.code, e.read(), dict(e.headers)

    def refused(name, op, path, reason, body=None):
        s2 = d.last_seq()
        st, _, _ = call(op, path, body)
        ev = d.wait_event("remote.photos_refused", 4, lambda x: reason in str(x.get("reason", "")), s2)
        d.check(f"refused: {name}", st in (401, 404) and ev, f"{st} {json.dumps(ev.get('details')) if ev else 'no log line'}")

    anon, _ = opener()
    st, page, _ = call(anon, "/")
    d.check("page has the Photos view and the not-encrypted note", st == 200 and b'id="photos"' in page and b"not encrypted" in page
            and "není šifrované".encode() in page, str(st))
    refused("direct URL with no session", anon, "/api/photos", "no session cookie")
    refused("thumbnail with no session", anon, f"/api/photos/thumb?id={mine}", "no session cookie")
    refused("a cookie that was never paired (no browser paired yet)", opener("made-up-token")[0], "/api/photos", "not paired")
    op, jar = opener()
    st, _, _ = call(op, "/api/pair", {"code": "000000" if code != "000000" else "111111"})
    d.check("wrong code does not pair", st == 401, str(st))
    refused("after a wrong code", op, "/api/photos", "no session cookie")
    st, _, _ = call(op, "/api/pair", {"code": code})
    d.check("browser pairs for Photos", st == 200, str(st))
    refused("a second browser's made-up cookie", opener("another-browser-token")[0], "/api/photos", "not the paired browser")

    s2 = d.last_seq()
    st, body, _ = call(op, "/api/photos")
    lst = json.loads(body) if st == 200 else {}
    ids = [str(p["id"]) for p in lst.get("photos", [])]
    d.check("list of justScope photos", st == 200 and mine in ids and d.wait_event("remote.photos_list", 4, after_seq=s2),
            f"{st} {len(ids)} photos")
    d.check("the foreign gallery item is not listed", foreign_id not in ids, foreign_id)
    d.check("the list carries no coordinates", b"latitude" not in body and b'"lat"' not in body)
    st, body, _ = call(op, f"/api/photos/thumb?id={mine}")
    d.check("thumbnail is a JPEG", st == 200 and body[:2] == b"\xff\xd8", str(st))
    s2 = d.last_seq()
    st, body, hdr = call(op, f"/api/photos/file?id={mine}&download=1")
    disp = hdr.get("Content-Disposition", "")
    d.check("download one: the photo as a justScope file", st == 200 and body[:2] == b"\xff\xd8" and "justScope" in disp
            and d.wait_event("remote.photos_file", 4, lambda x: x.get("download") is True, s2), disp)
    refused("an id of another app's gallery item", op, f"/api/photos/file?id={foreign_id}", "not a justScope photo")
    refused("a path instead of an id", op, "/api/photos/file?id=../../sdcard/DCIM/x.jpg", "not a justScope photo")
    refused("delete of another app's item", op, "/api/photos/delete", "not a justScope photo", {"ids": [int(foreign_id)]})
    refused("delete with a path", op, "/api/photos/delete", "not plain numbers", {"ids": ["/sdcard/DCIM/x.jpg"]})

    # Delete the test's own photo: one trash request on the phone, accepted there.
    s2 = d.last_seq()
    st, body, _ = call(op, "/api/photos/delete", {"ids": [int(mine)]})
    d.check("delete asks on the phone", st == 202 and d.wait_event("remote.photos_delete", 4,
            lambda x: x.get("step") == "asked on the phone" and x.get("ids") == f"#{mine}", s2), f"{st} {body[:80]}")
    time.sleep(1.5)
    d.screenshot("58-remote-photos-trash-dialog")
    d.check("phone's trash confirmation accepted", accept_system_dialog(d))
    done = d.wait_event("remote.photos_delete", 8, lambda x: x.get("step") == "confirmed on the phone", s2)
    d.check("one photo moved to the trash, logged with id and browser", done and done["details"].get("moved") == 1
            and done["details"].get("ip"), json.dumps(done.get("details")) if done else "")
    st, body, _ = call(op, "/api/photos")
    d.check("deleted photo no longer listed", st == 200 and mine not in [str(p["id"]) for p in json.loads(body).get("photos", [])])

    # After Disconnect (the browser's own here) the old cookie no longer works.
    cookie = next((c.value for c in jar if c.name == "js_session"), None)
    call(op, "/api/logout", {})
    refused("the old cookie after Disconnect", opener(cookie)[0], "/api/photos", "not paired")
    d.adb("forward", "--remove", "tcp:8766", check=False)
    if d.find("remote-switch"):
        d.tap("remote-switch"); time.sleep(0.6)
    if d.find("remote-done"):
        d.tap("remote-done")
    d.shell(f"rm -f {foreign}")
    d.shell(f"content delete --uri content://media/external/images/media/{foreign_id} 2>/dev/null; true")


def clicker_and_back_checks(d):
    """android-play: Bluetooth shutter clicker keys and Back on Android 16. Each clicker key, sent right after a tap
    (the screen is in touch mode, as after real use), takes one Single photo logged as shutter source "key:<name>";
    with Setups open Enter takes no photo (shutter.key_ignored). Back (adb KEYCODE_BACK goes through predictive
    back) closes Setups, About and full screen and leaves the app running."""
    d.tap("tab-Shoot"); d.tap("mode-0"); d.tap("timer-0"); time.sleep(0.6)
    for key, name in CLICKER_KEYS:
        d.tap("tab-Shoot"); time.sleep(0.3)   # touch mode first: a first Enter must not only leave touch mode
        s = d.last_seq()
        d.shell(f"input keyevent {key}")
        sh = d.wait_event("shutter", 5, lambda x, n=name: x.get("source") == f"key:{n}", s)
        st = d.wait_event("shot.start", 10, after_seq=s)
        saved = d.wait_event("photo.saved", 20, after_seq=s)
        d.check(f"clicker {name} takes a photo", sh and st and saved, json.dumps(sh.get("details")) if sh else "no shutter event")
        time.sleep(1.0)
    # Held key: one photo only (repeatCount > 0 ignored).
    s = d.last_seq()
    d.shell("input keyevent --longpress KEYCODE_CAMERA"); time.sleep(3.0)
    shots = [e for e in d.events() if e.get("event") == "shutter" and e.get("seq", 0) > s
             and e.get("details", {}).get("source") == "key:camera"]
    d.check("held clicker key takes one photo", len(shots) == 1, str(len(shots)))
    # With Setups open the key is not a shutter.
    open_setups(d)
    s = d.last_seq(); d.shell("input keyevent KEYCODE_ENTER"); time.sleep(1.5)
    took = d.wait_event("shutter", 1, lambda x: x.get("source", "").startswith("key:"), s)
    d.check("clicker key with Setups open takes no photo", not took and d.wait_event("shutter.key_ignored", 3, after_seq=s))
    # Typing a name still works with the clicker's keys: Space and Enter go to the text field (MainActivity's focus
    # holder for the clicker keys must not take focus from it). Not saved: Back hides the keyboard, Back closes it.
    scroll_to(d, "config-new"); d.tap("config-new"); time.sleep(0.6); d.tap("name-field")
    s = d.last_seq()
    d.shell("input text Clk"); d.shell("input keyevent KEYCODE_SPACE"); d.shell("input text Two"); time.sleep(0.6)
    took = d.wait_event("shutter", 1, lambda x: x.get("source", "").startswith("key:"), s)
    d.check("Space types into a Settings name (no photo)", d.has_text("Clk Two") and not took)
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.4)
    if d.find("name-field"):
        d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.6)
    # Back closes Setups (it has no Done-only exit any more), About and full screen; the camera stays.
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.8)
    d.check("Back closes Setups", not d.find("setups") and d.find("shutter"))
    # After a text field had focus, the first Enter after a tap takes a photo again.
    d.tap("tab-Shoot"); time.sleep(0.3)
    s = d.last_seq(); d.shell("input keyevent KEYCODE_ENTER")
    d.check("clicker enter takes a photo after Settings closed",
            d.wait_event("shutter", 5, lambda x: x.get("source") == "key:enter", s) and d.wait_event("photo.saved", 20, after_seq=s))
    time.sleep(1.0)
    d.tap("menu"); d.tap("menu-about"); time.sleep(0.6)
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.8)
    d.check("Back closes About", not d.find("about") and d.find("shutter"))
    d.tap("fullscreen"); time.sleep(0.6)
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.8)
    d.check("Back leaves full screen", d.find("menu") and d.find("shutter"))
    d.check("app still in front after Back", PKG in d.shell("dumpsys activity activities | grep -m1 ResumedActivity"))
    d.tap(STEADY)


def seen_frame_checks(d, op, base, post):
    """android-play: "Also save the picture seen in the browser". With the switch on and the browser watching, a
    remote shutter click carrying the frame number it showed saves an extra photo "_remote.jpg" (logged
    remote.seen_frame_saved with the frame's age at the click), next to the normal photo. Off again afterwards."""
    if not scroll_to(d, "remote-seen-frame"):
        d.check("seen-frame switch on the Remote sheet", False)
        return
    d.tap("remote-seen-frame")

    def frame_seq():
        with op.open(base + "/api/frame?after=0", timeout=10) as r:
            r.read()
            return int(r.headers.get("X-Frame-Seq", "0"))

    frame_seq(); time.sleep(1.5)            # watching: the phone keeps the frames it sends
    seq = frame_seq()
    s = d.last_seq()
    st, body = post("/api/cmd", {"cmd": "shutter", "expectRunning": False, "seenSeq": seq, "shownForMs": 120})
    ev = d.wait_event("remote.seen_frame_saved", 10, after_seq=s)
    x = ev.get("details", {}) if ev else {}
    num = lambda v: isinstance(v, (int, float)) and not isinstance(v, bool)
    d.check("remote shutter saves the picture seen in the browser", st == 200 and ev and x.get("seq") == seq
            and num(x.get("frameAgeMs")) and x.get("shownForMs") == 120, json.dumps(x) or f"{st} {body[:120]}")
    d.check("normal photo too, after the seen frame", d.wait_event("photo.saved", 15, after_seq=s))
    time.sleep(1.0)
    d.check("seen-frame photo in the gallery", any(l.endswith("_remote.jpg") for l in d.shell("ls /sdcard/Pictures/justScope/").split()))
    scroll_to(d, "remote-seen-frame"); d.tap("remote-seen-frame")
    for _ in range(6):   # back to the top of the sheet, where the remote's own switch is
        if d.find("remote-switch"):
            break
        d.shell("input swipe 540 700 540 1900 250"); time.sleep(0.4)


# Round-2 remote commands exercised end to end (shapes from RemoteCommands.parse); each must be accepted.
REMOTE_ROUND2_COMMANDS = [
    {"cmd": "picture", "haze": 1, "edge": 2},
    {"cmd": "picture", "haze": 0, "edge": 0},
    {"cmd": "wbMode", "value": "AUTO"},
    {"cmd": "options", "brightView": 1},
    {"cmd": "options", "brightView": 0},
    {"cmd": "shootOptions", "burstShots": 12},
    {"cmd": "shootOptions", "burstShots": 10},
    {"cmd": "repeatSettings", "every": 45},
    {"cmd": "repeatSettings", "every": 1},
    {"cmd": "config", "name": "Action"},
    {"cmd": "exposureMode", "value": "AUTO"},
]


def remote_power_saver_checks(d, post, get):
    """Field power saver from the browser (iPhone 3d966a3): on → the phone's screen goes dark while the browser is
    connected, the state says so, the live picture slows to at most 6 frames a second; off again → screen back."""
    s = d.last_seq()
    st, body = post("/api/cmd", {"cmd": "options", "powerSaver": True})
    d.check("remote: field power saver on", st == 200 and d.wait_event("power_saver.change", 5, lambda x: x.get("on") is True, s),
            f"{st} {body[:120]}")
    # "Watching" means showing the picture (battery package, review 2026-12-27): a frame asked for in the last 3 s, not
    # just paired. The phone notices within a second, so ask for frames as the page does while it is shown.
    for _ in range(4):
        get("/api/frame?after=0"); time.sleep(0.5)
    st, body = get("/api/state")
    try:
        op = json.loads(body).get("options", {})
    except (ValueError, TypeError):
        op = {}
    d.check("remote state: power saver on, phone screen dark", op.get("powerSaver") is True and op.get("screenDark") is True, json.dumps(op))
    d.check("phone screen dark while the remote is connected", d.find("screen-off"))
    d.screenshot("52-power-saver-remote-dark")
    # The frame cap itself (at most 6 a second) is covered by FieldPowerSaverTest; here: frames still arrive.
    st, _ = get("/api/frame?after=0")
    d.check("remote still gets live frames while saving power", st == 200, str(st))
    st, body = post("/api/cmd", {"cmd": "options", "powerThreshold": 20})
    d.check("remote: Auto power saver at 20 %", st == 200 and d.wait_event("power_saver.threshold", 5, lambda x: x.get("percent") == 20, s))
    st, body = post("/api/cmd", {"cmd": "options", "powerSaver": False})
    d.check("remote: field power saver off", st == 200 and d.wait_event("power_saver.change", 5, lambda x: x.get("on") is False, s))
    time.sleep(0.8)
    d.check("phone screen back on", not d.find("screen-off"))
    post("/api/cmd", {"cmd": "options", "powerMode": "automatic"})   # back to the default setting


def photos_power_checks(d):
    """iPhone feat/photonaming ports (2026-12-25): photo names, session name and albums, Review's album; the optional
    note before Send diagnostics; About's revision and release notes; the field power saver on the phone and its
    battery switch. Leaves the session empty and the saver off."""
    import re as _re
    d.tap("tab-Shoot"); d.tap("mode-0"); d.tap("timer-0")
    # A photo without a session: justScope_<date>_<time>_Single_<nnn>.jpg in Pictures/justScope.
    s = d.last_seq(); d.tap("shutter")
    saved = d.wait_event("photo.saved", 15, after_seq=s)
    name = saved["details"].get("name", "") if saved else ""
    d.check("photo named justScope_<date>_<time>_Single_<nnn>", _re.fullmatch(r"justScope_\d{4}-\d\d-\d\d_\d{4}_Single_\d{3}\.jpg", name), name)
    d.check("photo.name logged with the album", d.wait_event("photo.name", 3, lambda x: x.get("album") == "justScope", s))
    time.sleep(1.0)
    d.check("photo in Pictures/justScope under that name", name in newest_files(d, "Pictures/justScope")[:3])
    # Session name and its album.
    d.tap("menu"); d.tap("menu-names"); time.sleep(0.6)
    d.check("Names and albums opens", d.find("names-dialog") and d.find("names-session") and d.find("names-albums"))
    d.tap("names-session"); d.shell("input text TestSession"); time.sleep(0.5)
    d.check("the example name shows the session", d.has_text("_TestSession_"))
    d.screenshot("50-names-dialog")
    s = d.last_seq(); d.tap("names-done")
    d.check("session saved, only its length logged",
            d.wait_event("photo_names.settings", 3, lambda x: "11 characters" in x.get("summary", ""), s))
    s = d.last_seq(); d.tap("shutter")
    saved = d.wait_event("photo.saved", 15, after_seq=s); time.sleep(1.5)
    logged = saved["details"].get("name", "") if saved else ""
    d.check("photo.saved shows the session as ‹session›", "_‹session›_Single_" in logged, logged)
    files = newest_files(d, "Pictures/justScope – TestSession")
    d.check("photo saved in the session's album folder with the session in its name",
            files and "_TestSession_Single_" in files[0], str(files[:1]))
    local = pull_newest(d, "_TestSession_", "session-photo.jpg", "Pictures/justScope – TestSession")
    cap = str(exif_of(local, "ImageDescription").get("ImageDescription", "")) if local else ""
    d.check("caption carries the session and the photo name", 'Session "TestSession"' in cap and "_TestSession_Single_" in cap, cap)
    d.check("typed session never in the log", "TestSession" not in json.dumps(d.events()))
    # Review's justScope album: Pictures/justScope and the session folder together.
    s = d.last_seq(); d.tap("last-photo"); time.sleep(2.0)
    d.tap("review-back"); time.sleep(0.8); d.tap("review-source-album"); time.sleep(1.5)
    al = d.wait_event("review.albums", 5, after_seq=s)
    d.check("Review's justScope album shows every justScope album", al and al["details"].get("folders", 0) >= 2,
            json.dumps(al.get("details")) if al else "")
    d.screenshot("51-review-albums")
    d.tap("review-close"); time.sleep(0.8)
    # Clear the session again (the next tests expect Pictures/justScope).
    d.tap("menu"); d.tap("menu-names"); time.sleep(0.6)
    set_field(d, "names-session", "")
    for _ in range(12):
        d.shell("input keyevent KEYCODE_DEL")
    d.tap("names-done")
    # Send diagnostics with a note: note.txt attached, only the note's length logged.
    d.tap("menu"); s = d.last_seq(); d.tap("menu-diagnostics"); time.sleep(0.6)
    d.tap("diagnostics-note"); d.shell("input text FocusJumpedNote"); time.sleep(0.3)
    d.screenshot("53-diagnostics-note")
    d.tap("diagnostics-send")
    sent = d.wait_event("diagnostics.send", 5, after_seq=s)
    det = sent["details"] if sent else {}
    d.check("diagnostics attach note.txt, log only its length", "note.txt" in det.get("files", "") and det.get("noteCharacters") == 15,
            json.dumps(det))
    d.check("the note's words never in the log", "FocusJumpedNote" not in json.dumps(d.events()))
    time.sleep(1.2); d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.8)
    d.tap("menu"); s = d.last_seq(); d.tap("menu-diagnostics"); time.sleep(0.6); d.tap("diagnostics-cancel")
    d.check("Cancel sends nothing", d.wait_event("diagnostics.note_screen", 3, lambda x: x.get("action") == "cancelled", s)
            and not d.wait_event("diagnostics.send", 1, after_seq=s))
    # About: revision and release notes.
    d.tap("menu"); d.tap("menu-about"); time.sleep(0.6)
    rev = d.find("about-revision")
    d.check("About shows the build revision", rev and _re.search(r"[0-9a-f]{7,}", rev["text"]), rev["text"] if rev else "")
    d.tap("about-release-notes"); time.sleep(0.6)
    d.screenshot("54-about-release-notes")
    # Scrolled to each in turn: the newer entries (0.4.0) push the old ones below the screen.
    d.check("Release notes list 0.2.1, 0.2.0 and 0.1.0", all(scroll_to(d, f"release-{v}", tries=10) for v in ("0.2.1", "0.2.0", "0.1.0")))
    d.tap("about-done")
    # Field power saver on the phone: chip, Bright view hidden, log; then the battery switch.
    d.tap("menu"); s = d.last_seq(); d.tap("menu-power-saver"); time.sleep(0.6)
    d.check("power saver on: chip shown, logged", d.find("power-saver-chip") and d.wait_event("power_saver.change", 3, lambda x: x.get("on") is True, s))
    d.check("power saver on: screen stays on in direct use", not d.find("screen-off"))
    d.tap("menu"); d.tap("menu-screen-power"); time.sleep(0.4)
    d.check("power saver on: Bright view hidden in ⋯ → Screen and power", d.find("menu-power-saver") and not d.find("menu-bright"))
    d.screenshot("55-power-saver-menu")
    d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.4)
    s = d.last_seq(); d.tap("power-saver-chip"); time.sleep(0.5)
    d.check("tap on the chip switches it off", not d.find("power-saver-chip") and d.wait_event("power_saver.change", 3, lambda x: x.get("on") is False, s))
    d.tap("menu"); d.tap("menu-power-auto"); time.sleep(0.4); d.tap("power-mode-automatic"); time.sleep(0.4)
    s = d.last_seq()
    unplug_battery(d); d.shell("dumpsys battery set level 15"); time.sleep(2.0)
    d.check("battery 15 % unplugged with Automatic (50 %): power saver switches on",
            d.wait_event("power_saver.change", 5, lambda x: x.get("on") is True, s) and d.find("power-saver-chip"))
    s = d.last_seq(); d.shell("dumpsys battery set level 60"); d.shell("dumpsys battery set ac 1"); time.sleep(2.0)
    d.check("charged above the level: power saver off again", d.wait_event("power_saver.change", 5, lambda x: x.get("on") is False, s))
    d.shell("dumpsys battery reset")
    d.tap("menu"); d.tap("menu-power-auto"); time.sleep(0.4); d.tap("power-mode-automatic")   # the default
    # Czech labels fit (320 dp is checked by the lead's narrow-screen run).
    d.launch(clear=False, locale="cs-CZ"); time.sleep(1.5)
    d.tap("menu"); time.sleep(0.4)
    d.check("Czech: Názvy a alba and Displej a napájení in the menu", d.has_text("Názvy a alba") and d.has_text("Displej a napájení"))
    d.screenshot("56-menu-czech")
    d.tap("menu-screen-power"); time.sleep(0.4)
    d.check("Czech: Úspora energie v terénu in ⋯ → Displej a napájení", d.has_text("Úspora energie v terénu"))
    d.shell("input keyevent KEYCODE_BACK")
    d.launch(clear=False, locale="en-US"); time.sleep(1.0)


STEADY = "timer-3"   # timer choices are the iPhone's: Off, 2 s, 5 s, Steady

TEST_LAT, TEST_LON, TEST_ALT = 50.0755, 14.4378, 245   # a test position (Prague), set as the emulator's GPS


def language_checks(d):
    """One language choice for everything (operator 2026-12-25): ⋯ → Language → Čeština turns the app Czech without
    restarting the camera, and the remote page then starts in Czech, says so in every state, and links the Czech
    manual. Back to English at the end."""
    import urllib.request
    s = d.last_seq()
    d.tap("menu"); d.tap("menu-language"); d.tap("language-cs"); time.sleep(2.5)
    d.check("Language → Čeština turns the app Czech", d.has_text("Ostření") and d.wait_event("language.chosen", 5, after_seq=s))
    d.check("the camera keeps running when the language changes", not d.wait_event("camera.open", 1, after_seq=s))
    d.screenshot("41-language-czech")
    # Fit to eyepiece in Czech, whole on the Zoom tab (the label must not be cut at narrow widths).
    d.tap("tab-Zoom"); time.sleep(0.4)
    d.check("Fit to eyepiece in Czech (Přizpůsobit okuláru)", d.has_text("Přizpůsobit okuláru"))
    d.screenshot("41b-zoom-czech")
    d.tap("tab-Focus")
    d.tap("menu"); time.sleep(0.4)
    d.check("menu shows Czech (Jazyk)", d.has_text("Jazyk"))
    d.tap("menu-remote"); time.sleep(0.8)
    d.tap("remote-switch"); time.sleep(2.0)
    code_node = d.find("remote-code")
    d.check("remote sheet in Czech", d.has_text("Ovládání z počítače") or d.has_text("Párovací kód"))
    if code_node:
        d.adb("forward", "tcp:8766", "tcp:8766")
        base = "http://127.0.0.1:8766"
        with urllib.request.urlopen(base + "/", timeout=10) as r:
            page = r.read().decode("utf-8", "replace")
        d.check("remote page starts in the phone's language (Czech)", '<html lang="cs">' in page and 'class="lang"' not in page)
        import http.cookiejar
        op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(http.cookiejar.CookieJar()))
        req = urllib.request.Request(base + "/api/pair", data=json.dumps({"code": code_node["text"].replace(" ", "")}).encode(),
                                     headers={"Content-Type": "application/json"})
        op.open(req, timeout=10).read()
        with op.open(base + "/api/state", timeout=10) as r:
            st = json.loads(r.read())
        d.check("remote state carries the phone's language", st.get("lang") == "cs", str(st.get("lang")))
        op.open(urllib.request.Request(base + "/api/logout", data=b"{}", headers={"Content-Type": "application/json"}), timeout=10).read()
        d.adb("forward", "--remove", "tcp:8766", check=False)
    d.tap("remote-switch"); time.sleep(0.6); d.tap("remote-done"); time.sleep(0.4)
    d.tap("menu"); d.tap("menu-language"); d.tap("language-en"); time.sleep(2.5)
    d.check("Language → English turns the app back", d.has_text("Focus") and not d.has_text("Ostření"))


def remote_sheet_top(d):
    """Scrolls the remote sheet back to its top, where the on/off switch is. The sheet is longer since the remembered
    computers list (2026-12-27): three drags did not reach the top, and a switch clipped under the status bar was found
    but not tappable, so the off/on and switch-off steps tapped nothing."""
    def visible():
        n = d.find("remote-switch")
        return n and n["bounds"][1] > 150 and n["bounds"][3] - n["bounds"][1] > 30
    for _ in range(8):
        if visible():
            return True
        d.shell("input swipe 540 900 540 1700 900"); time.sleep(0.6)
    return bool(visible())


def scroll_to(d, tag, tries=6):
    """Swipes the open sheet up until [tag] is on screen."""
    def visible():
        # Clear of the bottom edge and gesture bar (a clipped node at the edge is not tappable).
        n = d.find(tag)
        return n and n["bounds"][3] - n["bounds"][1] > 30 and n["bounds"][3] < 2750
    for _ in range(tries):
        if visible():
            return True
        # Slow drag, not a fling: the list must stop where it was checked.
        d.shell("input swipe 540 1700 540 900 900"); time.sleep(0.8)
    return bool(visible())


def open_setups(d):
    """The Settings button (called Setups until 2026-12-25; tags keep "setups"): with configurations saved it shows the
    quick choice first, whose All settings… opens the Settings screen."""
    d.tap("setups-open"); time.sleep(0.6)
    if d.find("quick-all"):
        d.tap("quick-all"); time.sleep(0.8)


def screens_parity_checks(d):
    """iPhone feat/photonaming screens (Android 2026-12-25): Settings name and quick choice with pins, loading a
    configuration says when night mode changes, Focus mode in the button row with the MF badge, the scope focus
    assistant named in full, AE lock beside EV 0, loupe frame and "Loupe 4×" label (also in night mode). Pinch with two
    or three fingers cannot be driven by adb's one-finger input: PinchMappingTest covers it; try it by hand."""
    d.tap("setups-open"); time.sleep(0.6)
    d.check("Settings button shows the quick choice (five at most) and All settings…",
            d.find("quick-0") and d.find("quick-all") and not d.find("quick-5"))
    d.screenshot("40-quick-choice")
    d.tap("quick-all"); time.sleep(0.8)
    d.check("the screen is called Settings", d.find("setups") and d.has_text("Settings"))
    s = d.last_seq(); d.tap("config-pin-2")
    pin = d.wait_event("setups.pin", 5, lambda x: x.get("on") is True and x.get("index") == 2, s)
    d.check("pin logged with positions only", pin, json.dumps(pin.get("details")) if pin else "")
    # Stars (index 3) turns night mode on: the message and the log say so.
    s = d.last_seq(); d.tap("config-3")
    night = d.wait_event("setups.load_config", 5, lambda x: x.get("index") == 3, s)
    d.check("loading Stars says night mode turned on", night and night["details"].get("nightMode") == "turned on",
            json.dumps(night.get("details")) if night else "")
    close_setups(d)
    d.check("the Settings button shows the configuration in use", d.has_text("Stars"))
    d.tap("setups-open"); time.sleep(0.6)
    # The menu row's name is in a child node of the tagged row (uiautomator gives the row itself no text): the pinned
    # one is checked on screen by its words and in the log by its row.
    d.check("the pinned configuration is in the quick choice with its pin", d.has_text("📌  Planets"))
    s = d.last_seq(); d.tap("quick-0")
    q = d.wait_event("setups.quick_choice", 5, lambda x: x.get("why") == "pinned" and x.get("index") == 2, s)
    d.check("the pinned configuration leads the quick choice (row 0)", q and q["details"].get("row") == 0,
            json.dumps(q.get("details")) if q else "")
    off = d.wait_event("setups.load_config", 5, lambda x: x.get("index") == 2, s)
    d.check("a quick choice loads it; night mode off is said", q and off and off["details"].get("nightMode") == "turned off",
            json.dumps(off.get("details")) if off else "")
    open_setups(d); s = d.last_seq(); d.tap("config-pin-2")
    d.check("unpinned again", d.wait_event("setups.pin", 5, lambda x: x.get("on") is False, s))
    close_setups(d)
    # Planets left Lucky mode and manual exposure on: back to Single and auto exposure for the checks after this.
    d.tap("tab-Shoot"); d.tap("mode-0"); d.tap("tab-Exposure"); d.tap("exposure-0"); time.sleep(0.3)
    # Focus tab: Auto | Manual in the button row, MF badge while manual, assistant named in full.
    d.tap("tab-Focus"); time.sleep(0.3)
    d.check("scope focus assistant named in full", (d.find("scope-focus") or {}).get("text") == "Scope focus assistant")
    d.check("AF badge in Auto", (d.find("ind-AF") or {}).get("text") == "AF")
    if d.find("focus-1"):
        d.tap("focus-1"); time.sleep(0.5)
        d.check("Manual: MF badge, − + ∞ in the row, AF centre gone",
                (d.find("ind-AF") or {}).get("text") == "MF" and d.find("focus-minus") and not d.find("af-centre"))
        d.screenshot("41-focus-manual")
        d.tap("focus-0"); time.sleep(0.5)
        d.check("Auto: AF badge and AF centre back", (d.find("ind-AF") or {}).get("text") == "AF" and d.find("af-centre"))
    # Exposure tab: AE lock shaped like EV 0, right beside it.
    d.tap("tab-Exposure"); time.sleep(0.3)
    ev, ae = d.find("ev-zero"), d.find("ae-lock")
    # The emulator's camera has no AE lock (camera.open aeLock=false): controls a camera lacks are not shown.
    opened = [e for e in d.events() if e.get("event") == "camera.open"]
    can_lock = bool(opened) and opened[-1]["details"].get("aeLock") is True
    if can_lock:
        d.check("AE lock beside EV 0", ev and ae and "AE" in ae.get("text", "") and ae["bounds"][0] > ev["bounds"][0]
                and abs(ae["bounds"][1] - ev["bounds"][1]) < 20, f"{ev} {ae}")
        s = d.last_seq(); d.tap("ae-lock")
        d.check("AE lock locks", d.wait_event("exposure.lock", 3, lambda x: x.get("locked") is True, s))
        d.tap("ae-lock"); time.sleep(0.3)
    else:
        d.check("no AE lock on a camera without one; EV 0 shown", ev and not ae, f"{ev} {ae}")
    # Loupe: frame and label, in night mode too.
    d.tap("menu"); d.tap("menu-night"); time.sleep(0.4)
    d.tap("loupe"); time.sleep(1.0)
    d.check("loupe has a frame and says Loupe 4×", d.find("loupe-frame") and (d.find("loupe-label") or {}).get("text") == "Loupe 4×")
    d.screenshot("42-night-loupe")
    d.tap("loupe"); d.tap("menu"); d.tap("menu-night"); time.sleep(0.4)
    d.tap("tab-Focus")


def close_setups(d, tries=8):
    """Scrolls the Setups sheet back to the top (its Done scrolls away with a long list) and taps Done."""
    for _ in range(tries):
        if d.find("setups-done"):
            break
        d.shell("input swipe 540 700 540 1900 250"); time.sleep(0.4)
    d.tap("setups-done"); time.sleep(0.5)


def latest_photo_exif(d, name):
    """Pulls the newest photo and reads its GPS and justScope XMP fields with exiftool (numbers, not text)."""
    local = pull_newest(d, "", name)
    if not local:
        return {}
    r = subprocess.run(["exiftool", "-j", "-n", "-GPS:all", "-XMP-justscope:all", local], capture_output=True, text=True)
    return json.loads(r.stdout)[0] if r.returncode == 0 else {}


def location_checks(d):
    """Record location and direction: the real permission question, a fix, GPS in the photo, then revoked."""
    d.adb("emu", "geo", "fix", str(TEST_LON), str(TEST_LAT), str(TEST_ALT))
    open_setups(d)
    d.check("Location switch in Setups", scroll_to(d, "record-location"))
    d.screenshot("16-location-off")
    s = d.last_seq(); d.tap("record-location"); time.sleep(1.5)
    allow = next((n for n in d.nodes() if n["id"].endswith("permission_allow_foreground_only_button")), None)
    d.check("turning it on asks for location", allow is not None)
    if allow:
        x0, y0, x1, y1 = allow["bounds"]; d.shell(f"input tap {(x0 + x1) // 2} {(y0 + y1) // 2}")
    perm = d.wait_event("permission.location", 10, after_seq=s)
    d.check("location permission given (precise)", perm and perm["details"].get("ACCESS_FINE_LOCATION") is True,
            json.dumps(perm.get("details")) if perm else "")
    d.adb("emu", "geo", "fix", str(TEST_LON), str(TEST_LAT), str(TEST_ALT))
    fix = d.wait_event("location.first_fix", 20, after_seq=s)
    d.check("a position fix arrives", fix, json.dumps(fix.get("details")) if fix else "")
    time.sleep(1.0); scroll_to(d, "location-status")
    d.check("status says recording", d.has_text("Recording location, direction and elevation"))
    d.screenshot("17-location-recording")
    close_setups(d)

    s = d.last_seq(); d.tap("timer-0"); d.tap("shutter")
    # location.written says what went into the photo (2026-12-29: the press line said "recorded" for a fix later left out).
    snap = d.wait_event("location.written", 15, after_seq=s)
    saved = d.wait_event("photo.saved", 20, after_seq=s); time.sleep(1.0)
    text = snap["details"].get("recorded", "") if snap else ""
    d.check("photo records the location", "location recorded" in text, text)
    shot = d.wait_event("location.shot_fix", 1, after_seq=s)
    if shot:   # the press waited for a fresh fix: its line agrees with what was written
        res = shot["details"].get("result", "")
        d.check("location.shot_fix agrees with what was written", res.startswith("location recorded") == ("location recorded" in text), res)
    # Without the time stamps: a log time such as 15:54:14.437 contains "14.43" (false FAIL 2026-12-27).
    logged = json.dumps([{k: v for k, v in e.items() if k != "time"} for e in d.events()])
    d.check("coordinates never in the log", str(TEST_LAT)[:5] not in logged and str(TEST_LON)[:5] not in logged)
    exif = latest_photo_exif(d, "location-photo.jpg") if saved else {}
    lat, lon = exif.get("GPSLatitude"), exif.get("GPSLongitude")
    d.check("photo's EXIF GPS is the emulator's position",
            lat is not None and lon is not None and abs(lat - TEST_LAT) < 1e-4 and abs(lon - TEST_LON) < 1e-4,
            f"lat {lat} lon {lon} accuracy {exif.get('GPSHPositioningError')}")
    # Regression (2026-12-24): the fix time and accuracy were silently dropped by the EXIF writer.
    d.check("photo's EXIF has the fix time, accuracy and direction",
            all(exif.get(k) is not None for k in ("GPSTimeStamp", "GPSDateStamp", "GPSHPositioningError", "GPSImgDirection")),
            ", ".join(f"{k}={exif.get(k)}" for k in ("GPSTimeStamp", "GPSHPositioningError", "GPSImgDirection", "GPSImgDirectionRef")))
    d.check("photo's XMP has the location detail", "GpsHorizontalAccuracyM" in exif or "GpsFixTime" in exif,
            ", ".join(k for k in exif if k[:3] in ("Gps", "Aim")))
    print("   aim recorded:", "aim" in text, "| direction:", exif.get("GPSImgDirection"), exif.get("GPSImgDirectionRef"), flush=True)
    d.check("uncalibrated: the phone camera's aim is recorded", exif.get("AimSource") == "phone camera", str(exif.get("AimSource")))
    aim_checks(d, camera_bearing=exif.get("GPSImgDirection"), camera_elevation=exif.get("AimElevationDeg"))

    # Revoked (the system restarts the app): no position, the photo is still saved, the status says why.
    d.shell(f"pm revoke {PKG} android.permission.ACCESS_FINE_LOCATION")
    d.shell(f"pm revoke {PKG} android.permission.ACCESS_COARSE_LOCATION")
    d.launch(clear=False); time.sleep(1.0)
    s = d.last_seq(); d.tap("shutter")
    snap = d.wait_event("location.written", 15, after_seq=s)
    saved = d.wait_event("photo.saved", 20, after_seq=s); time.sleep(1.0)
    text = snap["details"].get("recorded", "") if snap else ""
    d.check("revoked: photo saved without position", saved and "location: not allowed" in text, text)
    exif = latest_photo_exif(d, "location-revoked.jpg") if saved else {}
    d.check("revoked: no GPS position in the file", saved and exif.get("GPSLatitude") is None)
    open_setups(d); scroll_to(d, "location-status")
    d.check("revoked: status says not allowed, with a settings button", d.has_text("Location not allowed") and d.find("location-settings"))
    d.screenshot("18-location-denied")
    s = d.last_seq(); d.tap("record-location"); d.wait_event("setups.record_location", 5, after_seq=s)
    close_setups(d)
    d.tap(STEADY)


def newest_files(d, folder, marker="", ext=".jpg"):
    """Names in /sdcard/<folder>/ containing [marker] and ending in [ext], newest first (by time: since 2026-12-25 names
    are justScope_<date>_<time>_<session>_<mode>_<number>, so sorting by name no longer gives the newest)."""
    return [l for l in d.shell(f"ls -t '/sdcard/{folder}/'").split() if marker in l and l.endswith(ext)]


def pull_newest(d, marker, name, folder="Pictures/justScope"):
    """Pulls the newest photo whose name contains [marker] (e.g. "_Lucky_"); returns the local path or None."""
    photos = newest_files(d, folder, marker)
    if not photos:
        return None
    local = os.path.join(d.out, name)
    with open(local, "wb") as fh:
        fh.write(d.adb("exec-out", f"cat '/sdcard/{folder}/{photos[0]}'", binary=True))
    return local


def exif_of(path, *tags):
    r = subprocess.run(["exiftool", "-j", "-n"] + [f"-{t}" for t in tags] + [path], capture_output=True, text=True)
    return json.loads(r.stdout)[0] if r.returncode == 0 else {}


def focus_helper_checks(d):
    """Scope focus helper (Focus tab): lens held, loupe on, strip with bar and hint, Sound/Haptic, shutter refused,
    Done puts the loupe back; then the loupe's focus number and tap-to-reset. The emulator's scene does not change
    focus, so the hint text itself cannot be steered; readings arriving and the controls working are checked."""
    # Regression (2026-12-24): the tab labels were in the old order (the Focus tab read "Zoom").
    labels = {t: (d.find(f"tab-{t}") or {}).get("text") for t in ("Focus", "Exposure", "Colour", "Zoom", "Shoot")}
    d.check("each tab shows its own name", all(labels[t] == t for t in labels), json.dumps(labels))
    d.tap("tab-Focus")
    s = d.last_seq(); d.tap("scope-focus")
    st = d.wait_event("focus.helper_start", 5, after_seq=s)
    d.check("Scope focus starts and holds the lens", st, json.dumps(st.get("details")) if st else "")
    d.check("Scope focus opens the loupe", d.wait_event("settings.change", 5, lambda x: x.get("loupe") is True, s))
    sc = d.wait_event("focus.aid_self_check", 5, after_seq=s)
    d.check("first focus reading within 3 s", sc and sc["details"].get("result") == "PASS", json.dumps(sc.get("details")) if sc else "")
    time.sleep(1.5)
    d.check("helper strip with bar and hint shows", d.find("scope-focus-strip") and d.find("scope-focus-bar") and d.find("scope-focus-hint"))
    s2 = d.last_seq(); d.tap("focus-sound"); d.tap("focus-haptic")
    d.check("Sound and Haptic switch on", d.wait_event("focus.helper_sound", 3, lambda x: x.get("on") is True, s2)
            and d.wait_event("focus.helper_haptic", 3, lambda x: x.get("on") is True, s2))
    rd = d.wait_event("focus.reading", 7, lambda x: x.get("helper") is not None, s)
    d.check("helper readings arrive (focus number and hint)", rd, json.dumps(rd.get("details")) if rd else "")
    d.screenshot("03b-scope-focus")
    s2 = d.last_seq(); d.tap("shutter")
    d.check("shutter refused while Scope focus runs", d.wait_event("shutter.refused", 3, after_seq=s2))
    d.tap("focus-sound"); d.tap("focus-haptic")
    s2 = d.last_seq(); d.tap("scope-focus-done")
    d.check("Done ends the helper", d.wait_event("focus.helper_stop", 3, after_seq=s2))
    d.check("Done puts the loupe back off", d.wait_event("settings.change", 5, lambda x: x.get("loupe") is False, s2))
    time.sleep(0.6)
    d.check("strip gone after Done", not d.find("scope-focus-strip"))
    # The loupe's focus number: shows with the loupe, a tap starts the best again.
    s2 = d.last_seq(); d.tap("loupe"); time.sleep(1.5)
    d.check("focus number in the loupe", d.find("focus-number"))
    d.tap("focus-number")
    d.check("tapping the number resets the best", d.wait_event("focus.best_reset", 3, lambda x: x.get("source") == "tap", s2))
    d.tap("loupe"); time.sleep(0.5)


def lucky_checks(d):
    """Lucky (Moon): live frames scored, the sharpest kept, lined up, averaged, saved with the record; Stop ends early.
    The emulator's camera is a virtual room, so only "runs, saves, logs sensibly" can be checked, not sharpness."""
    d.tap("timer-0"); d.tap("mode-4"); time.sleep(0.3)
    s = d.last_seq(); d.tap("shoot-more"); time.sleep(0.5)
    d.check("Lucky: target Whole picture / Small bright object in More…", d.find("lucky-target-0") and d.find("lucky-target-1")
            and d.find("lucky-target-hint"))
    d.tap("lucky-target-1")
    d.check("Lucky target Planet", d.wait_event("settings.change", 5, lambda x: x.get("luckyTarget") == "PLANET", s))
    d.screenshot("09-lucky-more")
    s = d.last_seq(); d.tap("lucky-target-0")
    d.check("Lucky target back to Moon", d.wait_event("settings.change", 5, lambda x: x.get("luckyTarget") == "MOON", s))
    d.tap("shoot-done")
    s = d.last_seq(); d.tap("shutter")
    st = d.wait_event("lucky.start", 5, lambda x: x.get("target") == "MOON" and x.get("frames") == 200, s)
    d.check("Lucky starts: Moon, 200 frames", st, json.dumps(st.get("details")) if st else "")
    time.sleep(1.0)
    d.check("Lucky: shutter shows Stop and n/N", d.find("shutter-recording") and d.find("shot-progress"))
    d.check("Lucky holds the camera settings", d.wait_event("camera.hold", 3, after_seq=s))
    fr = d.wait_event("lucky.frames", 40, after_seq=s)
    d.check("Lucky scores the live frames", fr and fr["details"].get("scored", 0) >= 20, json.dumps(fr.get("details")) if fr else "")
    sv = d.wait_event("lucky.saved", 60, after_seq=s)
    d.check("Lucky saves the combined photo", sv and sv["details"].get("used", 0) >= 3, json.dumps(sv.get("details")) if sv else "")
    bc = d.wait_event("lucky.self_check_brightness", 5, after_seq=s)
    d.check("Lucky brightness self-check passes", bc and bc["details"].get("result") == "PASS", json.dumps(bc.get("details")) if bc else "")
    d.check("Lucky releases the camera settings", d.wait_event("camera.hold_released", 3, after_seq=s))
    time.sleep(1.0)
    path = pull_newest(d, "_Lucky_", "lucky.jpg")
    x = exif_of(path, "ImageDescription", "Orientation") if path else {}
    d.check("Lucky photo carries its record and is upright",
            # E30: the record names the target as "whole picture", never the Moon.
            str(x.get("ImageDescription", "")).startswith("justScope Lucky (whole picture): best") and x.get("Orientation") in (1, 3, 6, 8),
            f"{x.get('ImageDescription')} orientation {x.get('Orientation')}")
    # A press during the run stops it; the frames so far are combined.
    # A warm phone (the emulator reports thermal headroom 0.90, over 0.85) waits out the 30 s cool-down first (battery
    # package); a press during that countdown cancels it, so the stopping press comes after the run has started.
    s = d.last_seq(); d.tap("shutter")
    cool = d.wait_event("battery.cool_down", 2, after_seq=s)
    if cool:
        time.sleep(cool["details"].get("waitS", 30) + 1.0)
    time.sleep(2.0); d.tap("shutter")
    fr = d.wait_event("lucky.frames", 10, after_seq=s)
    d.check("Lucky: a press stops the run early", fr and fr["details"].get("stop") == "stopped", json.dumps(fr.get("details")) if fr else "")
    sv = d.wait_event("lucky.saved", 40, after_seq=s)
    d.check("Lucky stopped early still saves", sv, json.dumps(sv.get("details")) if sv else "")
    d.screenshot("10-lucky-saved")


def long_stack_checks(d):
    """Long stack (50 frames): photos combined as they arrive, the shutter stops it and keeps what was combined.
    Dark frames: refused with auto exposure (the emulator's camera has no manual exposure, so taking a master is
    covered by unit tests and the real phone)."""
    d.tap("timer-0"); d.tap("mode-2"); time.sleep(0.3); d.tap("shoot-more"); time.sleep(0.5)
    d.check("Stack: frame counts 12/50/100/200/300 and dark frames in More…",
            all(d.find(f"stack-frames-{i}") for i in range(5)) and d.find("take-dark") and d.find("dark-summary"))
    s = d.last_seq(); d.tap("stack-frames-1")
    d.check("Stack frames 50", d.wait_event("settings.change", 5, lambda x: x.get("stackFrames") == 50, s))
    d.screenshot("11-stack-more")
    s = d.last_seq(); d.tap("take-dark")
    nt = d.wait_event("dark.not_taken", 5, after_seq=s)
    d.check("Dark frames refused without manual exposure, with the reason",
            nt and "manual" in nt["details"].get("why", "") and d.has_text("manual shutter and ISO"), json.dumps(nt.get("details")) if nt else "")
    d.tap("shoot-done")
    s = d.last_seq(); d.tap("shutter")
    st = d.wait_event("longstack.start", 5, lambda x: x.get("frames") == 50, s)
    d.check("Long stack starts with 50 frames", st, json.dumps(st.get("details")) if st else "")
    fr = d.wait_event("longstack.frame", 20, lambda x: "first frame" in x.get("line", ""), s)
    d.check("Long stack: first frame decides the alignment", fr, json.dumps(fr.get("details")) if fr else "")
    time.sleep(3.0)
    d.check("Long stack: shutter shows Stop", d.find("shutter-recording"))
    d.tap("shutter")
    stop = d.wait_event("longstack.stopped", 30, after_seq=s)
    d.check("Long stack: the shutter stops it", stop and stop["details"].get("reason") == "stopped with the shutter"
            and stop["details"].get("combined", 0) >= 2, json.dumps(stop.get("details")) if stop else "")
    cnt = d.wait_event("longstack.self_check_count", 5, after_seq=s)
    d.check("Long stack self-check: combined + skipped = taken", cnt and cnt["details"].get("result") == "PASS",
            json.dumps(cnt.get("details")) if cnt else "")
    br = d.wait_event("longstack.self_check_brightness", 30, after_seq=s)
    d.check("Long stack self-check: brightness kept", br and br["details"].get("result") == "PASS", json.dumps(br.get("details")) if br else "")
    sv = d.wait_event("longstack.saved", 60, after_seq=s)
    d.check("Long stack saved", sv, json.dumps(sv.get("details")) if sv else "")
    time.sleep(1.0)
    path = pull_newest(d, "_Stack_", "longstack.jpg")
    x = exif_of(path, "ImageDescription") if path else {}
    d.check("Long stack photo carries its record", str(x.get("ImageDescription", "")).startswith("justScope Long stack"),
            str(x.get("ImageDescription")))
    d.tap("shoot-more"); time.sleep(0.4); d.tap("stack-frames-0"); d.tap("shoot-done")
    dark_checks(d)


PROFILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "profiles", "pixel-8-pro-estimate.json")
LOADER = os.path.join(os.path.dirname(os.path.abspath(__file__)), "load_camera_profile.sh")


def dark_checks(d):
    """Dark frames taken: with a camera profile the screen offers manual exposure (the emulator's camera itself
    stays automatic), so the 8 frames are taken and averaged; the virtual room is bright, so the master must be
    refused with the reason (the "scope not capped" case). The profile is removed afterwards."""
    d.adb("logcat", "-c")   # the loader restarts the app: wait for the new session's camera, not the old one's
    subprocess.run(["bash", LOADER, PROFILE], capture_output=True)
    d.check("camera starts with the profile", d.wait_event("camera.ready", 15)); time.sleep(1.5)
    d.tap("tab-Exposure"); d.tap("exposure-1"); d.tap("tab-Shoot"); d.tap("shoot-more"); time.sleep(0.5)
    s = d.last_seq(); d.tap("take-dark")
    st = d.wait_event("dark.start", 5, after_seq=s)
    d.check("Dark frames start: 8 frames at the manual shutter and ISO", st and st["details"].get("frames") == 8,
            json.dumps(st.get("details")) if st else "")
    sc = d.wait_event("dark.self_check", 30, after_seq=s)
    d.check("Dark frames: a bright master is refused with the reason",
            sc and sc["details"].get("result") == "FAIL" and "too bright" in sc["details"].get("why", ""),
            json.dumps(sc.get("details")) if sc else "")
    time.sleep(0.5)
    d.check("Dark frames: none kept after the refusal", d.has_text("None kept"))
    d.screenshot("11b-dark-refused")
    d.tap("shoot-done"); d.tap("tab-Exposure"); d.tap("exposure-0"); d.tap("tab-Shoot")
    subprocess.run(["bash", LOADER, "--clear"], capture_output=True)
    d.launch(clear=False); time.sleep(1.5); d.tap("tab-Shoot")


def set_field(d, tag, text):
    """Replaces the text of a dialog field."""
    d.tap(tag); d.shell("input keyevent KEYCODE_MOVE_END")
    for _ in range(6):
        d.shell("input keyevent KEYCODE_DEL")
    if text:
        d.shell(f"input text {text}")


def angle_diff(a, b):
    return abs((a - b + 180) % 360 - 180)


def aim_checks(d, camera_bearing, camera_elevation):
    """Scope-aim calibration, phone held still: on a landmark (bearing 120°, 5° up), then level (tilt only), then cleared."""
    def calibrate(bearing, elevation):
        open_setups(d); scroll_to(d, "aim-calibrate")
        s = d.last_seq(); d.tap("aim-calibrate"); time.sleep(0.6)
        set_field(d, "aim-bearing", bearing); set_field(d, "aim-elevation", elevation)
        d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.3)   # keyboard away
        if not d.find("aim-ok"):
            d.check("calibration dialog still open", False)
        d.tap("aim-ok")
        ev = d.wait_event("aim.calibrated", 5, after_seq=s)
        time.sleep(0.5); scroll_to(d, "aim-status")
        return ev

    def photo():
        s = d.last_seq(); d.tap("shutter")
        d.wait_event("photo.saved", 20, after_seq=s); time.sleep(1.0)
        return latest_photo_exif(d, "aim-photo.jpg")

    ev = calibrate("120", "5")
    d.check("calibrating on a landmark", ev and ev["details"].get("method") == "landmark", json.dumps(ev.get("details")) if ev else "")
    d.check("status says the aim is calibrated", d.has_text("Scope aim calibrated"))
    d.screenshot("21-aim-calibrated")
    close_setups(d)
    x = photo()
    d.check("calibrated: the scope's direction and angle are recorded",
            x.get("AimSource") == "scope" and x.get("GPSImgDirection") is not None and angle_diff(x["GPSImgDirection"], 120) < 1.0
            and abs(x.get("AimElevationDeg", 99) - 5) < 1.0,
            f"source {x.get('AimSource')} direction {x.get('GPSImgDirection')} elevation {x.get('AimElevationDeg')} "
            f"camera→scope {x.get('AimCameraToScopeDeg')}°")

    ev = calibrate("", "0")
    d.check("calibrating level (tilt only)", ev and ev["details"].get("method") == "level", json.dumps(ev.get("details")) if ev else "")
    close_setups(d)
    x = photo()
    d.check("level: scope level, direction from the phone camera",
            x.get("AimSource") == "scope" and abs(x.get("AimElevationDeg", 99)) < 1.0
            and camera_bearing is not None and angle_diff(x.get("GPSImgDirection", 999), camera_bearing) < 2.0,
            f"elevation {x.get('AimElevationDeg')} (camera {camera_elevation}) direction {x.get('GPSImgDirection')} (camera {camera_bearing})")

    open_setups(d); scroll_to(d, "aim-clear"); d.tap("aim-clear"); time.sleep(0.4)
    d.check("cleared: back to the phone camera", d.has_text("Scope aim not calibrated"))
    close_setups(d)


def menu_groups_checks(d):
    """The ⋯ menu in pages (MenuGroups.kt) on a 320 dp wide phone in English and Czech: every page shows all its rows
    without scrolling (on screen, and the app's own menu.page_fits PASS), the back row returns, every former row is
    reached through its page, and opening, paging and closing are logged. Screenshots 90-93. The density is put back
    afterwards, also when a step fails."""
    size = d.shell("wm size").strip().split()[-1]
    width_px = int(size.split("x")[0])
    pages = [  # (opener taps after ⋯, page logName, rows expected on it, screenshot)
        ([], "main", ["menu-grid", "menu-warnings", "menu-night", "menu-appearance", "menu-screen-power", "menu-names",
                      "menu-language", "menu-about-diagnostics"], "90-menu"),
        (["menu-screen-power"], "screen_power", ["menu-back", "menu-screen-off", "menu-power-saver", "menu-power-auto", "menu-drift", "menu-hints", "menu-flip", "menu-bright"],
         "91-menu-screen-power"),
        (["menu-screen-power", "menu-hints"], "hints", ["menu-back", "menu-tips", "menu-suggestions"], "92e-menu-hints"),
        (["menu-screen-power", "menu-flip"], "flip", ["menu-back", "flip-off", "flip-mirror", "flip-upsideDown", "flip-turnedRound"],
         "92d-menu-flip"),
        (["menu-screen-power", "menu-power-auto"], "power_auto",
         ["menu-back"] + [f"power-mode-{m}" for m in ("off", "automatic", "on")], "92-menu-power-auto"),
        (["menu-screen-power", "menu-bright"], "bright", ["menu-back"] + [f"bright-{n}" for n in range(5)], "92b-menu-bright"),
        (["menu-language"], "language", ["menu-back", "language-phone", "language-en", "language-cs"], "92c-menu-language"),
        (["menu-about-diagnostics"], "about_diagnostics", ["menu-back", "menu-about", "menu-manual", "menu-diagnostics",
                                                           "menu-feedback", "menu-log", "menu-remote"], "93-menu-about-diagnostics"),
    ]
    try:
        d.shell(f"wm density {width_px * 160 // 320}")
        for lang, locale in (("en", "en-US"), ("cs", "cs-CZ")):
            d.launch(locale=locale); time.sleep(1.5)
            for openers, page, rows, shot in pages:
                s = d.last_seq()
                d.tap("menu"); time.sleep(0.4)
                for o in openers:
                    d.tap(o); time.sleep(0.4)
                nodes = d.nodes()
                h = max((n["bounds"][3] for n in nodes if n["bounds"]), default=0)
                shown = {n["id"]: n["bounds"] for n in nodes if n["id"] in rows}
                missing = [r for r in rows if not Device.visible(shown.get(r))]
                d.check(f"menu 320dp {lang}: {page} shows every row", not missing, f"not on screen: {missing}")
                below = [r for r, b in shown.items() if Device.visible(b) and b[3] > h - 2]
                d.check(f"menu 320dp {lang}: {page} has no row at the bottom edge", not below, str(below))
                fit = d.wait_event("menu.page_fits", 5, lambda x, p=page: x.get("page") == p, s)
                d.check(f"menu 320dp {lang}: {page} app self-check fits PASS", fit and fit["details"].get("fits") == "PASS",
                        json.dumps(fit["details"]) if fit else "not logged")
                if openers:
                    d.check(f"menu 320dp {lang}: {page} opening logged",
                            d.wait_event("menu.submenu", 3, lambda x, p=page: x.get("action") == "open" and x.get("page") == p, s))
                d.screenshot(f"{shot}-320-{lang}")
                if openers:
                    s2 = d.last_seq(); d.tap("menu-back"); time.sleep(0.4)
                    d.check(f"menu 320dp {lang}: {page} back row returns",
                            d.wait_event("menu.submenu", 3, lambda x, p=page: x.get("action") == "back" and x.get("page") == p, s2)
                            and d.find(openers[-1]))
                s3 = d.last_seq(); d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.5)
                d.check(f"menu 320dp {lang}: {page} closing logged", d.wait_event("menu.closed", 3, after_seq=s3)
                        and not d.find("menu-grid"))
        # A row reached through its page acts and closes the menu with its name logged.
        d.launch(locale="en-US"); time.sleep(1.0)
        s = d.last_seq(); d.tap("menu"); d.tap("menu-about"); time.sleep(0.6)
        d.check("menu: About reached through About and diagnostics", d.find("about")
                and d.wait_event("menu.closed", 3, lambda x: x.get("how") == "chosen" and x.get("item") == "menu-about", s))
        d.shell("input keyevent KEYCODE_BACK"); time.sleep(0.5)
    finally:
        d.shell("wm density reset")


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--serial", default=os.environ.get("ANDROID_SERIAL", ""))
    p.add_argument("--out", default="/tmp/justscope-ui-test")
    only = {"more-card": more_card_size_checks, "themes": theme_checks, "clicker": clicker_and_back_checks,
            "panel": panel_fit_checks, "menu-groups": menu_groups_checks, "trigger": trigger_only_checks}
    p.add_argument("--only", choices=list(only), help="run only these checks (on the app as installed)")
    a = p.parse_args()
    d = Device(a.serial, a.out)
    try:
        if a.only:
            d.check("camera starts", d.launch(clear=False))
            only[a.only](d)
            errors = [e for e in d.events() if e.get("level") == "ERROR"]
            d.check("no errors in the app log", not errors, json.dumps(errors[:2]))
        else:
            run(d)
    except Exception as e:  # report the failing step instead of a bare traceback
        d.check("run completed", False, f"{type(e).__name__}: {e}")
    failed = [r for r in d.results if not r[1]]
    print(f"\n{len(d.results) - len(failed)}/{len(d.results)} checks passed; screenshots in {a.out}")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main()
