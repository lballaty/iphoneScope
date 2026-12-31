#!/usr/bin/env python3
# File: android/tools/layout_matrix.py
# Description: The Android layout matrix (operator 2026-12-25: "I hate to find the same things over and over again").
#              Walks every screen, sheet, card, menu, dialog and notable state of justScope Android that adb can reach
#              (ENTRIES below; the inventory is Design/Layout-Matrix.md) at each Android form factor (a 320 dp phone,
#              a 411 dp phone, a 1600 x 2560 tablet at density 320) in English and Czech, on a running emulator.
#              For each one: a uiautomator dump and a screenshot, then these checks:
#                (a) overlap: two visible controls or texts overlap (not parent and child; intended overlays in
#                    layout_matrix_allowlist.json with their reasons)                                       FAIL
#                (b) clipped: a text or control reaches outside its parent or the screen, or a text is cut short
#                    (its full width, measured with the device's own Roboto at the size seen on screen, does not
#                    fit and the ink runs to the edge)                                                     FAIL
#                (c) tiny scroll box: a scrolling area shows under 40 % of its content while at least 40 % of the
#                    screen is free (content measured by scrolling it slowly and following the items)      FAIL
#                (d) a control smaller than 44 dp                                                           WARN
#                (e) Czech text cut short where the same text in English fits                               FAIL
#                (f) text contrast (screenshot pixels) under 3:1 FAIL, under 4.5:1 WARN
#                (g) fits: a menu's rows do not all show without scrolling (a row out of view or cut by the menu's
#                    edge, or the list scrolls; exemptions in the allowlist's "menu_scroll_ok")             FAIL
#                (h) preview kept: a card entry (the More… and Repeat cards) measures the picture before the card
#                    opens and with it open; the picture moved or changed size by more than 1 px           FAIL
#              Overlap (a) does not count occlusion: a control drawn before an opaque cover ("covering" in the
#              allowlist, such as the More… cards over the bottom of the picture) and a control on that cover are
#              not two overlapping controls; the cover hides the first one there.
#              Writes an HTML report with annotated screenshots and a PASS/FAIL list, results.json, and
#              result.json (commit, complete or partial, PASS/FAIL) which android/tools/make_tester_folder.sh reads.
#              Restores wm size, density and the app's language afterwards (also on Ctrl-C).
#              The emulator is a throwaway test device: by default the app is installed from this checkout
#              (installDebug) and its data cleared once at the start, as emulator_ui_test.py does.
#              Usage: layout_matrix.py [--serial emulator-5554] [--out DIR] [--only AND-REVIEW-GRID,AND-MENU]
#                                      [--forms phone320,phone411,tablet] [--langs en,cs] [--no-install] [--no-clear]
#                                      [--list]   (prints the inventory as a Markdown table and exits)
#              Exit 0 = every check passed, 1 = a FAIL, 2 = the run could not be made (no device, build failed).
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, layout-matrix)
# Created: 2026-12-25
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               send-feedback): AND-FEEDBACK and AND-ABOUT-FEEDBACK (the Send feedback dialog from the menu and About)
# Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               android-menu-groups): check (g) fits FAIL (a menu that needs scrolling), the ⋯ menu's pages
#               (AND-MENU-SCREEN, AND-MENU-ABOUT-DIAGNOSTICS) and every menu entry going through them
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               scopemodeandroid): E23 Scope / No scope entries (AND-NOSCOPE-*, AND-SCOPE-MOUNTING-PRESETS), steps
#               noscope / scope (through the visible switch), profile (lens buttons from a camera profile) and hold_long
#               (mounting's Done); the restore between entries also puts back the level and drift switches and removes a
#               loaded profile
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               morecardoverlay): check (h) preview kept (operator 2026-12-29: a More… card that shrank the picture was
#               "useless"; the cards now slide out over it), step "mark_picture", and occlusion by a cover is not overlap
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               b12 check): step "scroll_to" (swipe the sheet until a control shows); AND-SETUPS-NEW-CONFIG scrolls to
#               Save as new first (with Meteors and Aurora, seven configurations push it below the fold at 320 dp)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/scopeui): AND-NOSCOPE-MENU-SCREEN also expects the Front/back tilt row (menu-level-pitch)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 13 J1): AND-REVIEW-SELECT-MENU (select mode from ⋮ → Select photos)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               android-rawgaps): step "relaunch" (extra launch switches) and AND-CARD-SHOOT-MORE-FULL-NOSCOPE / -SCOPE
#               (the Full resolution choice and switch, shown by diagFakeFullResolution on the emulator)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               morecard411): check (h) allows the picture's reported bottom inside the open card (Compose's covered-part
#               clipping, not a resize) and also compares the app's layout.more_card_open sizes
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               b13 leftovers): dump, screenshot, dump again (taken again while the texts changed; a pixel verdict on a
#               changing text is a WARN), AND-STATE-TRIGGER-SAVED (badge and banner, diagMessageSeconds)
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 13 Android hold): AND-NOSCOPE-HOLD-SIDEWAYS / -UPSIDE-DOWN (No scope with diagFakeHold 0 / 270:
#               the top bar's icons and the thumbnail turned, layout unchanged) and AND-CARD-SHOOT-MORE expects the Auto
#               aspect ratio choice (aspect-ratio-0) in Scope; AND-STATE-HOLD-HINT (the one-time hold hint shown on
#               purpose with diagResetHoldHints, so check (a) catches it covering the drift arrow badge)

import argparse
import datetime
import html
import json
import os
import re
import signal
import subprocess
import sys
import time
import unicodedata
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from emulator_ui_test import ADB, PKG, Device, scroll_to, tap_text  # noqa: E402  (shared adb helpers and test names)

ANDROID = os.path.dirname(HERE)
ALLOWLIST = os.path.join(HERE, "layout_matrix_allowlist.json")

# ---------------------------------------------------------------------------------------------------------------
# Form factors and languages
# ---------------------------------------------------------------------------------------------------------------
FORMS = {
    # name: (description, wm size or None for the device's own, density rule)
    "phone320": ("phone 320 dp wide (the narrowest Android phones; Czech is the long language)", None, 320),
    "phone411": ("phone 411 dp wide (Pixel-class)", None, 411),
    "tablet": ("tablet 1600 x 2560 px at density 320 (800 dp wide)", "1600x2560", None),
}
LANGS = {"en": "en-US", "cs": "cs-CZ"}

# ---------------------------------------------------------------------------------------------------------------
# The inventory reachable by adb. Steps run from a freshly started camera screen:
#   ("tap", tag) ("hold", tag) ("long", tag) ("sleep", s) ("shell", cmd) ("key", KEYCODE) ("setups",)
#   ("allow",)  — answers the system's photo-access question if it is shown
#   ("ensure_photos", n) — takes Single photos until Review has at least n (once per form factor)
# "cleanup" runs after the capture (the app is restarted for the next entry anyway; cleanup is for device state
# outside the app: battery, thermal, a running remote).
# ---------------------------------------------------------------------------------------------------------------
E = []


def entry(eid, title, steps, cleanup=(), wait=0.8):
    E.append({"id": eid, "title": title, "steps": list(steps), "cleanup": list(cleanup), "wait": wait})


# Camera screen: each tab.
for t in ("Focus", "Exposure", "Colour", "Zoom", "Shoot"):
    entry(f"AND-TAB-{t.upper()}", f"Camera screen, {t} tab", [("tap", f"tab-{t}")])
# More… cards and the Repeat card.
# ("mark_picture",) measures the picture just before the card opens: check (h) FAILs if the open card moved or resized
# it (2026-12-29: the cards slide out over the picture, never shrink it).
entry("AND-CARD-COLOUR-MORE", "Colour tab, More… card open",
      [("tap", "tab-Colour"), ("tap", "colour-view-1"), ("mark_picture",), ("tap", "adjust-more")])
# White-balance presets (plan J7): the "Light" menu open, and Tungsten chosen (Manual sliders with the menu's label);
# put back to Auto afterwards. Shown only on cameras with a preset (manual white balance or their own AWB modes).
entry("AND-WB-PRESET-MENU", "Colour tab, white-balance Light menu open",
      [("tap", "tab-Colour"), ("tap", "colour-view-0"), ("tap", "wb-preset"), ("expect", "wb-preset-auto")],
      cleanup=[("key", "KEYCODE_BACK"), ("sleep", 0.5)])
entry("AND-WB-PRESET-TUNGSTEN", "Colour tab, white balance Tungsten chosen from the Light menu",
      [("tap", "tab-Colour"), ("tap", "colour-view-0"), ("tap", "wb-preset"), ("tap", "wb-preset-tungsten"), ("expect", "wb-preset")],
      cleanup=[("tap_if", "wb-preset"), ("tap_if", "wb-preset-auto"), ("sleep", 0.5)])
entry("AND-CARD-SHOOT-MORE", "Shoot tab, More… card open (Scope: Aspect ratio Auto first, build 13)",
      [("tap", "tab-Shoot"), ("mark_picture",), ("tap", "shoot-more"), ("expect", "aspect-ratio-0")])
# Build 13 leftovers: the one-time "Tip: hold …" line over the picture, shown on purpose (diagResetHoldHints) with the
# Shoot tab open, as on the first screen after the app's data is cleared, where it had covered the drift arrow badge
# (check (a) overlap, AND-TAB-SHOOT 320 dp EN). The emulator's moving scene shows the drift badge in Scope.
entry("AND-STATE-HOLD-HINT", "The one-time hold hint over the picture, with the drift arrow badge (Shoot tab)",
      [("relaunch", "--ez diagResetHoldHints true"), ("tap", "tab-Shoot"), ("expect", "hold-hint")])
# Build 13 phone hold: No scope with the phone held sideways / upside down (diagFakeHold, debug builds): the top bar's
# icons, AF/AE/WB and the last-photo thumbnail turn to stay readable; the layout must not change (nothing overlaps).
entry("AND-NOSCOPE-HOLD-SIDEWAYS", "No scope held sideways (diagFakeHold 0): icons turned, layout unchanged",
      [("relaunch", "--ei diagFakeHold 0"), ("noscope",), ("tap", "tab-Shoot")])
entry("AND-NOSCOPE-HOLD-UPSIDE-DOWN", "No scope held upside down (diagFakeHold 270): icons turned, layout unchanged",
      [("relaunch", "--ei diagFakeHold 270"), ("noscope",), ("tap", "tab-Shoot")])
entry("AND-CARD-REPEAT", "Shoot tab, Repeat card open", [("tap", "tab-Shoot"), ("mark_picture",), ("tap", "repeat")])
# Build 13 Full resolution (Single only, on cameras with a maximum-resolution mode): the emulator has none, so the app is
# started with diagFakeFullResolution (debug builds), which shows the choice as a 50 MP sensor would. No scope: the
# "Resolution: Standard / Full" choice; Scope: the switch with the "adds size, not detail" note.
FULL_FAKE = [("relaunch", "--ez diagFakeFullResolution true")]
entry("AND-CARD-SHOOT-MORE-FULL-NOSCOPE", "No scope: Shoot More… card with the Full resolution size choice (fake 50 MP)",
      FULL_FAKE + [("noscope",), ("tap", "tab-Shoot"), ("mark_picture",), ("tap", "shoot-more"), ("expect", "resolution-1")])
entry("AND-CARD-SHOOT-MORE-FULL-SCOPE", "Scope: Shoot More… card with the Full resolution switch and its note (fake 50 MP)",
      FULL_FAKE + [("tap", "tab-Shoot"), ("mark_picture",), ("tap", "shoot-more"), ("expect", "full-resolution")])
entry("AND-CARD-SHOOT-MORE-WARNINGS", "Exposure warnings (histogram) on with the Shoot More… card open",
      [("tap", "menu"), ("tap", "menu-warnings"), ("tap", "tab-Shoot"), ("mark_picture",), ("tap", "shoot-more")])
entry("AND-CARD-COLOUR-MORE-WARNINGS", "Exposure warnings (histogram) on with the Colour More… card open",
      [("tap", "menu"), ("tap", "menu-warnings"), ("tap", "tab-Colour"), ("tap", "colour-view-1"), ("mark_picture",),
       ("tap", "adjust-more")])
# The ⋯ menu and its pages (MenuGroups.kt): every page must show whole, check (g).
SCREEN_POWER = [("tap", "menu"), ("tap", "menu-screen-power")]
ABOUT_DIAG = [("tap", "menu"), ("tap", "menu-about-diagnostics")]
entry("AND-MENU", "⋯ menu open", [("tap", "menu"), ("expect", "menu-about-diagnostics")])
entry("AND-MENU-SCREEN", "⋯ → Screen and power", SCREEN_POWER + [("expect", "menu-back")])
entry("AND-MENU-ABOUT-DIAGNOSTICS", "⋯ → About and diagnostics", ABOUT_DIAG + [("expect", "menu-remote")])
entry("AND-MENU-BRIGHT", "⋯ → Screen and power → Bright view choices", SCREEN_POWER + [("tap", "menu-bright"), ("expect", "bright-4")])
entry("AND-MENU-LANGUAGE", "⋯ → Language choices", [("tap", "menu"), ("tap", "menu-language"), ("expect", "language-cs")])
entry("AND-MENU-POWER-AUTO", "⋯ → Screen and power → Power saver setting (Off / Automatic / Always on)",
      SCREEN_POWER + [("tap", "menu-power-auto"), ("expect", "power-mode-automatic")])
# States of the camera screen.
entry("AND-STATE-NIGHT", "Night mode (red) on, Focus tab", [("tap", "menu"), ("tap", "menu-night"), ("tap", "tab-Focus")])
entry("AND-STATE-WARNINGS", "Exposure warnings on (histogram), Exposure tab",
      [("tap", "menu"), ("tap", "menu-warnings"), ("tap", "tab-Exposure")])
entry("AND-STATE-LOUPE", "Loupe on (frame, label, overview)", [("tap", "loupe")])
entry("AND-STATE-FULLSCREEN", "Full screen (shutter, loupe, leave)", [("tap", "fullscreen")])
entry("AND-STATE-BRIGHT", "Bright view +2 (chip shown)", SCREEN_POWER + [("tap", "menu-bright"), ("tap", "bright-2")])
entry("AND-STATE-POWER-SAVER", "Field power saver on (chip shown)", SCREEN_POWER + [("tap", "menu-power-saver")])
entry("AND-STATE-PHONE-WARNINGS", "Phone warnings shown: battery 8 % and heat",
      # The system's own "8% battery left" heads-up notice would cover the app's top bar: off while this runs.
      [("shell", "settings put global heads_up_notifications_enabled 0"),
       ("shell", "dumpsys battery unplug"), ("shell", "dumpsys battery set level 8"),
       ("shell", "cmd thermalservice override-status 2"), ("sleep", 1.5), ("shell", "cmd statusbar collapse")],
      cleanup=[("shell", "dumpsys battery reset"), ("shell", "cmd thermalservice reset"),
               ("shell", "settings put global heads_up_notifications_enabled 1")])
entry("AND-STATE-SCOPE-FOCUS", "Scope focus assistant running (strip, bar, hint)", [("tap", "tab-Focus"), ("tap", "scope-focus"), ("sleep", 1.5)])
entry("AND-STATE-RECORDING", "Video recording (REC, stop square)", [("tap", "tab-Shoot"), ("tap", "mode-3"), ("sleep", 1.0),
                                                                   ("tap", "shutter"), ("sleep", 2.0)],
      cleanup=[("tap_if", "shutter"), ("sleep", 2.0)])
entry("AND-STATE-TRIGGER-ARMED", "Motion trigger armed (ARMED badge)", [("tap", "tab-Shoot"), ("tap", "trigger"), ("tap", "trigger"),
                                                                      ("tap", "armed"), ("sleep", 1.5)])
# Armed and a photo just saved (the 2 s timer the entries start with): the trigger badge and the "Photo saved" banner
# together at the top of the picture (build 13 layout matrix 2026-12-31: that state came by chance in the armed entry).
entry("AND-STATE-TRIGGER-SAVED", "Motion trigger armed, a photo just saved (badge and banner)",
      [("relaunch", "--ei diagMessageSeconds 20"), ("tap", "tab-Shoot"), ("tap", "trigger"), ("tap", "trigger"),
       ("tap", "armed"), ("sleep", 1.0), ("tap", "shutter"), ("sleep", 3.0), ("expect", "banner")], wait=0.5)
entry("AND-DIALOG-START-ANYWAY", "“Start anyway?” before a video on a red battery",
      [("shell", "settings put global heads_up_notifications_enabled 0"),
       ("tap", "tab-Shoot"), ("tap", "mode-3"), ("shell", "dumpsys battery unplug"), ("shell", "dumpsys battery set level 3"),
       ("sleep", 1.5), ("shell", "cmd statusbar collapse"), ("tap", "shutter"), ("sleep", 1.0)],
      cleanup=[("tap_if", "preflight-cancel"), ("shell", "dumpsys battery reset"),
               ("shell", "settings put global heads_up_notifications_enabled 1")])
# E23 Scope / No scope: every new screen state. The lens buttons need a phone with several lenses: the Pixel 8 Pro
# profile (android/profiles) gives the screen 0.5x / 1x / 5x; without it the emulator's one lens shows the note.
NOSCOPE = [("noscope",)]
LENSES = [("profile", "profiles/pixel-8-pro-estimate.json")]
entry("AND-NOSCOPE-FOCUS", "No scope: top bar switch, Focus tab (no scope focus assistant), level line",
      NOSCOPE + [("tap", "tab-Focus"), ("sleep", 1.0)])
entry("AND-NOSCOPE-ZOOM-LENSES", "No scope: Zoom tab with the lens buttons (Pixel 8 Pro profile: 0.5x 1x 5x)",
      LENSES + NOSCOPE + [("tap", "tab-Zoom"), ("expect", "lens-telephoto-5")])
entry("AND-NOSCOPE-ZOOM-ONE-LENS", "No scope: Zoom tab on a one-lens camera (note, no lens buttons)",
      NOSCOPE + [("tap", "tab-Zoom")])
entry("AND-NOSCOPE-PRESETS", "No scope: shutter held, the No scope presets", NOSCOPE + [("hold", "shutter"), ("expect", "presets-menu")])
entry("AND-NOSCOPE-QUICK", "No scope: Settings button's quick choice", NOSCOPE + [("tap", "setups-open")])
entry("AND-NOSCOPE-SETUPS", "No scope: Settings screen (two headings, framings with their mode, no scope aim)",
      NOSCOPE + [("setups",), ("expect", "configs-heading-noScope")])
entry("AND-NOSCOPE-MENU-SCREEN", "No scope: ⋯ → Screen and power with the Level and Front/back tilt switches",
      NOSCOPE + SCREEN_POWER + [("expect", "menu-level"), ("expect", "menu-level-pitch")])
entry("AND-NOSCOPE-MOUNTING-PRESETS", "No scope: mounting finished, the preset list opens (Q9)",
      NOSCOPE + [("tap", "mounting-on"), ("sleep", 1.0), ("hold_long", "mounting-done"), ("expect", "presets-menu")])
entry("AND-SCOPE-MOUNTING-PRESETS", "Scope: mounting finished, the preset list opens (Q9)",
      [("tap", "mounting-on"), ("sleep", 1.0), ("hold_long", "mounting-done"), ("expect", "presets-menu")])
# Settings (Setups), its quick choice and dialogs.
entry("AND-SETUPS-QUICK", "Settings button: quick choice list", [("tap", "setups-open")])
entry("AND-SETUPS", "Settings screen (framings, configurations, fields)", [("setups",)])
entry("AND-SETUPS-BOTTOM", "Settings screen scrolled to the end (location, scope aim)", [("setups",), ("scroll_end",)])
entry("AND-SETUPS-NEW-CONFIG", "Settings: Save as new configuration dialog", [("setups",), ("scroll_to", "config-new"),
                                                                                    ("tap", "config-new")])
entry("AND-SETUPS-FRAMING-EDITOR", "Settings: New framing editor", [("setups",), ("tap", "framing-new")])
# Other screens from the menu.
entry("AND-ABOUT", "About (version, revision, release notes)", ABOUT_DIAG + [("tap", "menu-about"), ("expect", "about")])
entry("AND-MANUAL", "Manual (in-app, offline)", ABOUT_DIAG + [("tap", "menu-manual"), ("sleep", 1.5)])
entry("AND-LOG", "View the log", ABOUT_DIAG + [("tap", "menu-log"), ("sleep", 1.0)])
entry("AND-DIAGNOSTICS-NOTE", "Send diagnostics: the note first", ABOUT_DIAG + [("tap", "menu-diagnostics")])
entry("AND-FEEDBACK", "Send feedback: kind (Problem chosen) and note", ABOUT_DIAG + [("tap", "menu-feedback"),
                                                                      ("tap", "feedback-kind-problem"), ("expect", "feedback-screen")])
entry("AND-ABOUT-FEEDBACK", "Send feedback from About", ABOUT_DIAG + [("tap", "menu-about"), ("expect", "about"), ("scroll_end",),
                                                                ("tap", "about-feedback"), ("expect", "feedback-screen")])
entry("AND-PHOTO-NAMES", "Photo names and albums dialog", [("tap", "menu"), ("tap", "menu-names")])
entry("AND-REMOTE-SHEET", "Remote from a computer sheet (off)", ABOUT_DIAG + [("tap", "menu-remote")])
entry("AND-REMOTE-SHEET-ON", "Remote from a computer sheet (on: code, QR, address)",
      ABOUT_DIAG + [("tap", "menu-remote"), ("tap", "remote-switch"), ("sleep", 2.0)],
      cleanup=[("tap_if", "remote-switch"), ("sleep", 0.5)])
# Last photo (press and hold) and Review.
entry("AND-LAST-PHOTO-MENU", "Last photo held: its menu", [("ensure_photos", 3), ("hold", "last-photo")])
entry("AND-LAST-TRASH-DIALOG", "Last photo held, Delete…: the app's question",
      [("ensure_photos", 3), ("hold", "last-photo"), ("tap", "last-menu-delete")], cleanup=[("tap_if", "last-trash-no")])
entry("AND-REVIEW-PHOTO", "Review: one photo", [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5)])
entry("AND-REVIEW-PHOTO-MORE", "Review: one photo, its ⋮ menu", [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5),
                                                              ("tap", "review-photo-more")])
entry("AND-REVIEW-INFO", "Review: Details sheet", [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5),
                                                  ("tap", "review-info"), ("sleep", 1.0)])
entry("AND-REVIEW-100", "Review: photo at 100 %", [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5),
                                                  ("tap", "review-zoom"), ("sleep", 1.0)])
entry("AND-REVIEW-EDIT", "Review: Edit", [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5),
                                         ("tap", "review-edit"), ("sleep", 2.0)])
entry("AND-REVIEW-GRID", "Review: grid", [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5), ("tap", "review-back"),
                                         ("sleep", 1.0)])
entry("AND-REVIEW-MORE", "Review: grid, ⋮ menu", [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5),
                                                ("tap", "review-back"), ("sleep", 1.0), ("tap", "review-more")])
entry("AND-REVIEW-SELECT", "Review: select mode, two chosen (bar with every action)",
      [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5), ("tap", "review-back"), ("sleep", 1.0),
       ("long", "review-cell-0"), ("tap", "review-cell-1")])
# J1 (build 13): select mode entered from ⋮ → Select photos, then two ticked by taps.
entry("AND-REVIEW-SELECT-MENU", "Review: select mode from ⋮ → Select photos, two chosen",
      [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5), ("tap", "review-back"), ("sleep", 1.0),
       ("tap", "review-more"), ("sleep", 0.6), ("tap", "review-select-photos"), ("sleep", 0.6),
       ("tap", "review-cell-0"), ("tap", "review-cell-1")])
entry("AND-REVIEW-FILTER", "Review: Search and filter panel",
      [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5), ("tap", "review-back"), ("sleep", 1.0),
       ("tap", "review-more"), ("tap", "review-search-filter"), ("sleep", 0.8)])
entry("AND-REVIEW-COMPARE", "Review: two photos compared",
      [("ensure_photos", 3), ("tap", "last-photo"), ("allow",), ("sleep", 1.5), ("tap", "review-back"), ("sleep", 1.0),
       ("long", "review-cell-0"), ("tap", "review-cell-1"), ("tap", "review-sel-compare"), ("sleep", 1.5)])
ENTRIES = E

# Checks that apply everywhere (listed in the inventory).
CHECKS_ALL = "a b c d f g" + " e(cs)" + " h(cards)"


# ---------------------------------------------------------------------------------------------------------------
# Screen model
# ---------------------------------------------------------------------------------------------------------------
class Node:
    __slots__ = ("i", "parent", "children", "layer", "id", "text", "desc", "cls", "pkg", "clickable", "scrollable",
                 "enabled", "bounds", "tag", "hidden")

    def __init__(self):
        self.children = []
        self.hidden = False

    @property
    def w(self):
        return self.bounds[2] - self.bounds[0]

    @property
    def h(self):
        return self.bounds[3] - self.bounds[1]

    def label(self):
        t = self.tag or ""
        s = (self.text or self.desc or "").replace("\n", " ")
        return (t + (" " if t and s else "") + (f"“{s[:40]}”" if s else "")) or self.cls.split(".")[-1]

    def ancestors(self):
        p = self.parent
        while p is not None:
            yield p
            p = p.parent


def screen_texts(nodes):
    """The visible texts that must not change between the dump and the screenshot. Texts with a digit (the readout's
    shutter time, the level's degrees, a clock) change on their own every moment and are left out."""
    return {n.text for n in nodes if n.text and not n.hidden and not any(ch.isdigit() for ch in n.text)}


def changed_texts(before, after):
    """Texts in one dump and not the other: the screen changed while it was captured (AND-STATE-TRIGGER-ARMED,
    2026-12-31: the trigger fired between the dump and the screenshot, so the dump had PAUSED and "Photo saved" while the
    screenshot showed ARMED and no banner, and the checks measured the wrong pixels: cut short 970 %, contrast 1.51:1)."""
    return sorted(screen_texts(before) ^ screen_texts(after))


TRIGGER_WORDS = {"ARMED", "PAUSED", "AKTIVNÍ", "PAUZA"}   # strings armed_badge / paused_badge, English and Czech


def unjudged_changing(findings, moved):
    """Pixel-based verdicts (b cut short, e Czech cut short, f contrast) on a text that changed during the capture become
    WARN: the dump's box was measured on a screenshot showing something else (AKTIVNÍ "needs 201 %" while the screenshot
    showed PAUZA, 2026-12-31). Overlap (a) and the rest read the dump alone and stay as they are."""
    out = []
    moved = set(moved)
    # The motion trigger's badge flips between ARMED and PAUSED several times a second on the emulator's moving scene,
    # faster than a dump: the two dumps can agree while the screenshot between them shows the other word (tablet cs,
    # 2026-12-31: dump AKTIVNÍ, screenshot PAUZA, "needs 200 %"). So on a screen that changed at all, both count as changing
    # (a steady screen still judges them: this is called only when a capture try saw the screen change).
    if moved:
        moved |= TRIGGER_WORDS
    for f in findings:
        if f["check"] in ("b", "e", "f") and f["level"] == "FAIL" and any(f"“{t}”" in f["detail"] for t in moved):
            f = dict(f, level="WARN", detail=f["detail"] + " (the text changed while the screen was captured: not judged)")
        out.append(f)
    return out


def parse_dump(xml_text):
    root = ET.fromstring(xml_text[xml_text.index("<"):])
    nodes = []

    def walk(el, parent, layer):
        n = Node()
        n.i = len(nodes)
        n.parent = parent
        n.layer = layer
        n.id = el.get("resource-id", "")
        # Compose test tags (testTagsAsResourceId) arrive as the bare tag; Android views as "package:id/name".
        n.tag = n.id if n.id and ":id/" not in n.id else ""
        n.text = el.get("text", "")
        n.desc = el.get("content-desc", "")
        n.cls = el.get("class", "")
        n.pkg = el.get("package", "")
        n.clickable = el.get("clickable") == "true" or el.get("long-clickable") == "true"
        n.scrollable = el.get("scrollable") == "true"
        n.enabled = el.get("enabled", "true") == "true"
        b = re.findall(r"-?\d+", el.get("bounds", ""))
        n.bounds = tuple(map(int, b)) if len(b) == 4 else (0, 0, 0, 0)
        if el.get("visible-to-user") == "false":
            n.hidden = True
        nodes.append(n)
        if parent is not None:
            parent.children.append(n)
        for c in el.findall("node"):
            walk(c, n, layer)

    for layer, top in enumerate(root.findall("node")):
        walk(top, None, layer)
    return nodes


def inter(a, b):
    x0, y0 = max(a[0], b[0]), max(a[1], b[1])
    x1, y1 = min(a[2], b[2]), min(a[3], b[3])
    return (x0, y0, x1, y1) if x1 > x0 and y1 > y0 else None


def area(r):
    return max(0, r[2] - r[0]) * max(0, r[3] - r[1])


def luminance(rgb):
    def ch(c):
        c = c / 255.0
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = rgb
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def contrast(a, b):
    la, lb = luminance(a), luminance(b)
    hi, lo = max(la, lb), min(la, lb)
    return (hi + 0.05) / (lo + 0.05)


# ---------------------------------------------------------------------------------------------------------------
# The device
# ---------------------------------------------------------------------------------------------------------------
class Matrix(Device):
    def __init__(self, serial, out):
        super().__init__(serial, out)
        self.findings = []      # dicts: form, lang, entry, check, level, detail, boxes
        self.captures = []      # dicts: form, lang, entry, screenshot, status
        self.font_path = None
        self.photos_ready = set()
        self.picture_before = None   # the picture's bounds before a card opened ("mark_picture", check h)
        self.picture_seq = 0         # the app log's last seq at that moment

    # Richer dump than Device.nodes(): every attribute the checks need.
    def dump(self):
        for attempt in range(4):
            try:
                self.shell("uiautomator dump /sdcard/justscope-layout.xml >/dev/null")
                break
            except RuntimeError:
                if attempt == 3:
                    raise
                time.sleep(1.5)
        xml = self.adb("exec-out", "cat /sdcard/justscope-layout.xml")
        return xml, parse_dump(xml)

    # The camera settings (night theme, full screen, loupe, warnings, bright view, shoot mode, …) and the power saver
    # persist across restarts, so an entry that turns one on changed every entry after it (run 2026-12-25: after
    # AND-STATE-FULLSCREEN 220 screens could not be reached). They are saved once after the first clean start and put
    # back, with the app stopped, before every entry: each entry starts from the same camera screen.
    # E23: the mode lives in camera-settings; the level and drift switches per mode; a camera profile an entry loaded
    # (files/camera-profile.json, absent at the baseline) is removed again by the restore.
    # E23 Q9: the matrix asks for the preset list after mounting (the other device suites do not).
    LAUNCH_EXTRAS = "--ez diagTestLaunch true --ez diagPresetsAfterMounting true"

    SETTINGS_FILES = ("shared_prefs/camera-settings.xml", "shared_prefs/field_power.xml", "shared_prefs/level.xml",
                      "shared_prefs/drift_arrow.xml", "files/camera-profile.json")

    def save_settings_baseline(self):
        files = " ".join(self.SETTINGS_FILES)
        self.shell(f"run-as {PKG} sh -c 'rm -rf lm-baseline; mkdir -p lm-baseline; "
                   f"for f in {files}; do [ -f $f ] && cp $f lm-baseline/; done; true'")

    def restore_settings_baseline(self):
        self.shell(f"am force-stop {PKG}")
        cmds = "; ".join(f"rm -f {f}; [ -f lm-baseline/{os.path.basename(f)} ] && cp lm-baseline/{os.path.basename(f)} {f}"
                         for f in self.SETTINGS_FILES)
        self.shell(f"run-as {PKG} sh -c '[ -d lm-baseline ] && {{ {cmds}; }}; true'")

    def screen(self):
        size = self.shell("wm size").strip().splitlines()[-1].split()[-1]
        w, h = map(int, size.split("x"))
        dens = int(self.shell("wm density").strip().splitlines()[-1].split()[-1])
        return w, h, dens

    def device_font(self, out_dir):
        """The emulator's own Roboto, so text widths are measured with the font the app draws with."""
        if self.font_path:
            return self.font_path
        local = os.path.join(out_dir, "Roboto-Regular.ttf")
        for remote in ("/system/fonts/Roboto-Regular.ttf", "/system/fonts/RobotoStatic-Regular.ttf"):
            r = subprocess.run([ADB] + (["-s", self.serial] if self.serial else []) + ["pull", remote, local],
                               capture_output=True, timeout=30)
            if r.returncode == 0 and os.path.getsize(local) > 1000:
                self.font_path = local
                return local
        return None


# ---------------------------------------------------------------------------------------------------------------
# Steps
# ---------------------------------------------------------------------------------------------------------------
def run_steps(d, steps):
    for st in steps:
        op = st[0]
        if op == "tap":
            # A row scrolled out of its list (the ⋯ menu below the fold at 320 dp) is scrolled into view first.
            n = wait_find(d, st[1]) or d.scroll_into_view(st[1])
            if not n:
                raise RuntimeError(f"control '{st[1]}' not on screen")
            d.tap(st[1])
        elif op == "expect":
            # The screen the entry is about really opened (a tap that missed once captured the menu as "About").
            if not wait_find(d, st[1]):
                raise RuntimeError(f"expected '{st[1]}' after the steps; it is not on screen")
        elif op == "tap_if":
            if d.find(st[1]):
                d.tap(st[1])
        elif op in ("hold", "long"):
            n = wait_find(d, st[1])
            if not n:
                raise RuntimeError(f"control '{st[1]}' not on screen")
            x0, y0, x1, y1 = n["bounds"]
            d.shell(f"input swipe {(x0 + x1) // 2} {(y0 + y1) // 2} {(x0 + x1) // 2} {(y0 + y1) // 2} 800")
            time.sleep(0.8)
        elif op == "sleep":
            time.sleep(st[1])
        elif op == "shell":
            d.shell(st[1])
        elif op == "key":
            d.shell(f"input keyevent {st[1]}")
        elif op == "allow":
            time.sleep(1.0)
            tap_text(d, "Allow all", "Allow", "ALLOW")
        elif op == "setups":
            d.tap("setups-open"); time.sleep(0.6)
            if d.find("quick-all"):
                d.tap("quick-all"); time.sleep(0.8)
        elif op == "scroll_end":
            w, h, _ = d.screen()
            for _ in range(8):
                d.shell(f"input swipe {w // 2} {h * 7 // 10} {w // 2} {h * 3 // 10} 900"); time.sleep(0.6)
        elif op == "scroll_to":
            # A control below the fold of a scrolling sheet is not in the dump at all, so "tap" cannot find its list.
            # 14 slow swipes: since J4 each configuration has a Mount row, and nine configurations put Save as new
            # beyond the six swipes emulator_ui_test uses (2026-12-31, every form factor).
            if not scroll_to(d, st[1], tries=14):
                raise RuntimeError(f"control '{st[1]}' not reached by scrolling")
        elif op == "ensure_photos":
            ensure_photos(d, st[1])
        elif op in ("noscope", "scope"):
            set_scope_mode(d, op == "noscope")
        elif op == "profile":
            load_profile(d, st[1])
        elif op == "relaunch":
            # Restart the app with extra launch switches (debug builds only), e.g. diagFakeFullResolution.
            d.shell(f"am force-stop {PKG}")
            d.shell(f"am start -n {PKG}/.MainActivity {d.LAUNCH_EXTRAS} {st[1]}")
            if not wait_find(d, "shutter", timeout=8.0):
                raise RuntimeError("camera screen not back after the relaunch")
            time.sleep(2.0)
        elif op == "hold_long":
            # Mounting mode's Done needs a 1.5 s hold.
            n = wait_find(d, st[1])
            if not n:
                raise RuntimeError(f"control '{st[1]}' not on screen")
            x0, y0, x1, y1 = n["bounds"]
            d.shell(f"input swipe {(x0 + x1) // 2} {(y0 + y1) // 2} {(x0 + x1) // 2} {(y0 + y1) // 2} 2200")
            time.sleep(1.0)
        elif op == "mark_picture":
            time.sleep(0.4)   # the tab's panel has settled
            n = wait_find(d, "picture")
            d.picture_before = tuple(n["bounds"]) if n and n.get("bounds") else None
            d.picture_seq = d.last_seq()   # the app's layout.more_card_open after this is the card's own measurement
        else:
            raise ValueError(op)


def set_scope_mode(d, no_scope):
    """E23: puts the camera in No scope (or Scope) through the visible switch: the tablet's two parts (mode-scope,
    mode-noscope), else the phone's one button, whose tag names the mode it shows (mode-switch-scope / -noscope; tapped
    only when it shows the other mode). The settings restore between entries puts Scope back."""
    want, other_button, same_button = ("mode-noscope", "mode-switch-scope", "mode-switch-noscope") if no_scope \
        else ("mode-scope", "mode-switch-noscope", "mode-switch-scope")
    end = time.time() + 4.0
    while time.time() < end:
        if d.find(want):
            d.tap(want); break
        if d.find(other_button):
            d.tap(other_button); break
        if d.find(same_button):
            break
        time.sleep(0.4)
    else:
        raise RuntimeError("the Scope / No scope switch is not on screen")
    time.sleep(1.2)


def load_profile(d, rel):
    """Loads a camera profile (android/profiles/…, CameraProfile.kt) and restarts the app, as load_camera_profile.sh does;
    the restore before the next entry removes it (SETTINGS_FILES)."""
    path = os.path.join(ANDROID, rel)
    d.adb("push", path, "/data/local/tmp/justscope-camera-profile.json")
    d.shell(f"run-as {PKG} cp /data/local/tmp/justscope-camera-profile.json files/camera-profile.json")
    d.shell("rm /data/local/tmp/justscope-camera-profile.json")
    d.shell(f"am force-stop {PKG}")
    d.shell(f"am start -n {PKG}/.MainActivity {d.LAUNCH_EXTRAS}")
    if not wait_find(d, "shutter", timeout=8.0):
        raise RuntimeError("camera screen not back after loading the profile")
    time.sleep(2.0)


def wait_find(d, tag, timeout=4.0):
    end = time.time() + timeout
    while True:
        n = d.find(tag)
        if n or time.time() > end:
            return n
        time.sleep(0.4)


def ensure_photos(d, n):
    """Review needs photos: Single photos are taken once per run (the emulator is a throwaway test device)."""
    if "done" in d.photos_ready:
        return
    d.tap("tab-Shoot"); d.tap("mode-0"); d.tap("timer-0"); time.sleep(0.3)
    for _ in range(n):
        s = d.last_seq(); d.tap("shutter"); d.wait_event("photo.saved", 15, after_seq=s); time.sleep(0.6)
    d.photos_ready.add("done")


# ---------------------------------------------------------------------------------------------------------------
# Checks
# ---------------------------------------------------------------------------------------------------------------
def analyse(d, ctx, nodes, shot_path, allow, scr):
    """Runs checks a, b, d, f on one dump + screenshot; returns findings and per-text measurements for (e)."""
    sw, sh, dens = scr
    dp = dens / 160.0
    tol = 2 * dp
    out = []
    texts = {}

    def add(check, level, detail, boxes):
        out.append({"check": check, "level": level, "detail": detail, "boxes": boxes})

    app = [n for n in nodes if n.pkg == PKG and area(n.bounds) > 0 and not n.hidden]
    # Compose reports a clickable smaller than 48 dp with bounds widened to the 48 dp touch target (its accessibility
    # bounds), so neighbouring chips seemed to overlap, to reach outside their row and their text to be cut short
    # (run 2026-12-25: hundreds of such findings on screens that look right). The checks use what is drawn.
    touch = {n.i: n.bounds for n in app}   # (d) judges the touch target, which is the reported bounds
    try:
        from PIL import Image
        _img = Image.open(shot_path).convert("RGB")
        for n in app:
            if n.clickable:
                n.bounds = drawn_bounds(_img, n.bounds, dp)
    except Exception:
        pass   # the text checks below report an unreadable screenshot
    # Background layers (the picture) take part in no overlap; opaque covers hide what was drawn before them.
    covers = [n for n in app if n.tag in allow["covering"]]
    for n in app:
        for c in covers:
            if c.i > n.i and c.layer == n.layer and c not in n.ancestors() and n not in c.ancestors():
                ov = inter(n.bounds, c.bounds)
                if ov and area(ov) >= 0.5 * area(n.bounds):
                    n.hidden = True
                    break
    # A higher window (dialog, popup) hides the windows under it where it lies.
    layers = sorted({n.layer for n in app})
    if len(layers) > 1:
        tops = {L: [n for n in app if n.layer == L and n.parent is None] for L in layers}
        for n in app:
            for L in layers:
                if L > n.layer and any(inter(n.bounds, t.bounds) for t in tops[L]):
                    n.hidden = True
    vis = [n for n in app if not n.hidden]
    bg = set(allow["background"])

    def in_bg(n):
        return n.tag in bg or any(a.tag in bg for a in n.ancestors())

    def meaningful(n):
        return (n.clickable or n.text or n.desc) and n.w >= dp and n.h >= dp

    # Web content (the manual) is laid out by the browser engine: an inline link or bold run reports a box that
    # spans the lines it wraps over, so overlap and outside-parent are not judged inside it (allowlist).
    web = set(allow.get("background_classes", {}))

    def in_web(n):
        return any(a.cls in web for a in n.ancestors())

    cand = [n for n in vis if meaningful(n) and n.tag not in bg and not in_web(n)
            and not (n.w >= sw * 0.95 and n.h >= sh * 0.9)]
    pairs_ok = {tuple(sorted(p[:2])) for p in allow.get("overlap_pairs", [])}

    def cover_of(n):
        """The opaque cover [n] is drawn on (itself or an ancestor), or None."""
        return next((c for c in [n] + list(n.ancestors()) if c in covers), None)

    def occluded(x, y):
        """[x] lies on a cover drawn after [y] (and [y] is not part of it): the cover hides [y] where they meet, so this is
        occlusion, not two controls overlapping (2026-12-29: the More… cards over the bottom of the picture)."""
        c = cover_of(x)
        return c is not None and cover_of(y) is None and y.i < c.i and c.layer == y.layer and c not in y.ancestors()
    # (a) overlap
    for i, a in enumerate(cand):
        anc_a = set(x.i for x in a.ancestors())
        for b in cand[i + 1:]:
            if b.layer != a.layer or b.i in anc_a or a.i in {x.i for x in b.ancestors()}:
                continue
            ov = inter(a.bounds, b.bounds)
            if not ov or ov[2] - ov[0] <= tol or ov[3] - ov[1] <= tol:
                continue
            if tuple(sorted((a.tag, b.tag))) in pairs_ok and a.tag and b.tag:
                continue
            if occluded(a, b) or occluded(b, a):
                continue
            # A clickable whose touch target could not be trimmed (rows drawn tight on both sides of it) may overlap
            # its neighbours by its widening: at most 12 dp, across the side that is at most 48 dp.
            if touch_overlap(a, b, ov, touch, dp):
                continue
            # Siblings drawn inside one clickable (a merged button's icon and text) are one control.
            if a.parent is b.parent and a.parent is not None and a.parent.clickable and not (a.clickable or b.clickable):
                continue
            add("a", "FAIL", f"{a.label()} overlaps {b.label()} by {ov[2] - ov[0]}x{ov[3] - ov[1]} px", [a.bounds, b.bounds])
    # (b) outside the parent or the screen
    for n in cand:
        b = n.bounds
        if b[0] < -tol or b[1] < -tol or b[2] > sw + tol or b[3] > sh + tol:
            add("b", "FAIL", f"{n.label()} reaches outside the screen {b}", [b])
            continue
        p = next((x for x in n.ancestors() if area(x.bounds) > 0), None)
        # A button's own icon and label are judged with the button (its bounds are the drawn part, see drawn_bounds).
        if p is not None and not p.scrollable and not p.clickable:
            pb = p.bounds
            tb = touch.get(n.i, b)
            wide = n.clickable   # the trim may have stopped early: allow the touch widening (see touch_overlap)
            ty = 12 * dp if wide and tb[3] - tb[1] <= 49.5 * dp else tol
            tx = 12 * dp if wide and tb[2] - tb[0] <= 49.5 * dp else tol
            if b[0] < pb[0] - tx or b[1] < pb[1] - ty or b[2] > pb[2] + tx or b[3] > pb[3] + ty:
                add("b", "FAIL", f"{n.label()} {b} reaches outside its parent {p.label()} {pb}", [b, pb])
    # (d) small controls
    for n in cand:
        tb = touch.get(n.i, n.bounds)
        tw, th_ = tb[2] - tb[0], tb[3] - tb[1]
        if n.clickable and n.enabled and (tw < 44 * dp - 1 or th_ < 44 * dp - 1):
            add("d", "WARN", f"{n.label()} is {tw / dp:.0f} x {th_ / dp:.0f} dp (under 44 dp)", [tb])
    # Text measurement: cut-short text (b) and contrast (f), from the screenshot.
    try:
        from PIL import Image, ImageFont
        img = Image.open(shot_path).convert("RGB")
    except Exception as e:  # Pillow missing: report, do not pass silently
        add("f", "FAIL", f"screenshot not readable for text checks ({type(e).__name__}: {e})", [])
        return out, texts
    font_path = d.font_path
    relaxed = ctx["entry"] in allow.get("contrast_relaxed_entries", {})
    for n in vis:
        s = n.text
        if not s or in_bg(n) or n.w < 4 * dp or n.h < 4 * dp:
            continue
        if any(c.text for c in n.children):
            continue
        mb = n.bounds
        if n.clickable and n.i in touch:
            # Across, the laid-out width (a tab cell's flat sides are its room, not a widening); down, the drawn part.
            tb = touch[n.i]
            mb = (tb[0], n.bounds[1], tb[2], n.bounds[3])
        if partly_hidden(n, mb, sh, dp):
            continue
        m = measure_text(img, mb, s, font_path, dp, framed=n.clickable)
        key = text_key(n)
        if m is None:
            continue
        texts[key] = {"label": n.label(), "ratio": m.get("ratio"), "bounds": n.bounds}
        # An emoji alone (📌) is drawn in its own colours, not a text colour: no contrast to judge.
        only_symbols = all(unicodedata.category(ch) in ("So", "Sk", "Zs", "Mn", "Cf") for ch in s.strip())
        if m.get("contrast") is not None and n.enabled and not only_symbols:
            c = m["contrast"]
            if c < 3.0:
                add("f", "WARN" if relaxed else "FAIL", f"{n.label()} contrast {c:.2f}:1 (text {m['fg']} on {m['bg']})", [n.bounds])
            elif c < 4.5:
                add("f", "WARN", f"{n.label()} contrast {c:.2f}:1 (under 4.5:1)", [n.bounds])
        r = m.get("ratio")
        if n.tag in allow.get("cut_short_ok", {}):
            r = None   # checked by eye on every form factor; the pixel estimate cannot read it (allowlist reason)
        if r is not None and m.get("edge"):
            texts[key]["cut"] = r >= 1.12
            if r >= 1.12:
                add("b", "FAIL", f"{n.label()} cut short: needs {r * 100:.0f} % of its {n.w / dp:.0f} dp", [n.bounds])
            elif r >= 1.04:
                add("b", "WARN", f"{n.label()} may be cut short: needs {r * 100:.0f} % of its {n.w / dp:.0f} dp", [n.bounds])
    return out, texts


CARD_TAGS = ("shoot-card", "adjust-card", "focus-card", "repeat-card")


def preview_kept(before, nodes, entry_id, app_line=None):
    """(h) preview kept: the picture ("picture" tag) with the card open has the bounds it had just before the card
    opened ([before], from the "mark_picture" step), within 1 px each way. A card that shrinks or moves the picture
    FAILs (operator 2026-12-29: "it reduces the display image too tiny, which is useless of course").
    The bottom edge is the exception: Compose reports a node's bounds less the parts that controls drawn over it cover
    (its accessibility "uncovered region"), so with a card over the bottom of the picture the reported picture ends
    somewhere inside the card although the picture itself is unchanged (build 13, 411 dp: 8 px; the lead's run 60-79 px;
    the app's own layout.more_card_open line said 411x493 dp before and open). The bottom may therefore come up as long
    as it stays inside the open card (card top <= new bottom); left, top and right must stay within 1 px, and a picture
    that really shrank shows there (it is fitted 3:4, so a shorter picture is also narrower) or it moved.
    [app_line]: the app's layout.more_card_open details (onSizeChanged sizes, not accessibility bounds) when the entry
    opens a More… card: previewDp must equal previewBeforeDp."""
    after = next((n.bounds for n in nodes if n.tag == "picture" and area(n.bounds) > 0), None)
    if before is None:
        return [{"check": "h", "level": "FAIL", "detail": f"preview kept: the picture was not on screen before the card opened ({entry_id})",
                 "boxes": []}]
    if after is None:
        return [{"check": "h", "level": "FAIL", "detail": "preview kept: the picture is not on screen with the card open", "boxes": [before]}]
    out = []
    card = next((n.bounds for n in nodes if n.tag in CARD_TAGS and area(n.bounds) > 0), None)
    bottom_covered = (card is not None and after[3] < before[3] and card[1] <= after[3] + 1
                      and card[0] <= after[0] + 1 and card[2] >= after[2] - 1)
    edges = [0, 1, 2] if bottom_covered else [0, 1, 2, 3]
    moved = max(abs(before[i] - after[i]) for i in edges)
    if moved > 1:
        out.append({"check": "h", "level": "FAIL", "boxes": [before, after],
                    "detail": f"preview kept: the card moved or resized the picture by {moved} px: {before} -> {after} "
                              f"({before[2] - before[0]}x{before[3] - before[1]} -> {after[2] - after[0]}x{after[3] - after[1]} px)"})
    if app_line is not None:
        was, now = app_line.get("previewBeforeDp"), app_line.get("previewDp")
        if was and now and was != now:
            out.append({"check": "h", "level": "FAIL", "boxes": [before],
                        "detail": f"preview kept: the app measured the picture area {was} dp before the card and {now} dp with it open"})
    return out


def partly_hidden(n, b, sh, dp):
    """Text not fully on show, so its width and colour cannot be read from the screenshot: an item partly scrolled
    out of its scrolling row or list (the next chip at the edge of a sideways row), or one reaching into the bottom
    24 dp, where the system draws its gesture handle over the app."""
    if b[3] > sh - 24 * dp:
        return True
    sc = next((a for a in n.ancestors() if a.scrollable), None)
    if sc is not None:
        sb = sc.bounds
        if b[0] < sb[0] - 1 or b[2] > sb[2] + 1 or b[1] < sb[1] - 1 or b[3] > sb[3] + 1:
            return True
    return False


def touch_overlap(a, b, ov, touch, dp):
    """The overlap [ov] of [a] and [b] is no more than the touch widening of the two (each a clickable whose touch
    target is at most 48 dp across that side widens by up to 12 dp; drawn_bounds may have trimmed only part of it
    when the rows around it are drawn tight)."""
    oh, ow = ov[3] - ov[1], ov[2] - ov[0]
    allow_h = allow_w = 0.0
    for n in (a, b):
        tb = touch.get(n.i)
        if not n.clickable or tb is None:
            continue
        if tb[3] - tb[1] <= 49.5 * dp:
            allow_h += 12 * dp
        if tb[2] - tb[0] <= 49.5 * dp:
            allow_w += 12 * dp
    return (allow_h > 0 and oh <= allow_h) or (allow_w > 0 and ow <= allow_w)


def drawn_bounds(img, b, dp):
    """The drawn part of a clickable whose reported bounds may be widened to the 48 dp touch target: along a side
    that measures 48 dp, rows (columns) at the ends that are one flat colour, the same as the outermost one, are the
    widening and are trimmed (at most 16 dp per end). Anything else is returned unchanged."""
    x0, y0, x1, y1 = b
    x0c, y0c, x1c, y1c = max(0, x0), max(0, y0), min(img.width, x1), min(img.height, y1)
    if x1c - x0c < 4 or y1c - y0c < 4:
        return b
    # Up to 48 dp (the touch target; a parent may clip it a little below that).
    limit, cap = 48 * dp + 1.5 * dp, int(16 * dp)
    pix = img.load()

    def flat(pixels, _ref):
        # One colour across (the widening may lie over two backgrounds, e.g. the panel and the black below it).
        ref = pixels[0]
        return all(abs(p[0] - ref[0]) + abs(p[1] - ref[1]) + abs(p[2] - ref[2]) <= 24 for p in pixels)

    def row(y):
        step = max(1, (x1c - x0c) // 40)
        return [pix[x, y] for x in range(x0c, x1c, step)]

    def col(x):
        step = max(1, (y1c - y0c) // 40)
        return [pix[x, y] for y in range(y0c, y1c, step)]

    if (y1 - y0) <= limit:
        ref = pix[(x0c + x1c) // 2, y0c]
        t = 0
        while t < cap and y0c + t < y1c - 1 and flat(row(y0c + t), ref):
            t += 1
        ref = pix[(x0c + x1c) // 2, y1c - 1]
        u = 0
        while u < cap and y1c - 1 - u > y0c + t and flat(row(y1c - 1 - u), ref):
            u += 1
        # The widening is the same on both ends (the drawn part is centred in the touch target): one end may show a
        # neighbour drawn in it, so the larger flat end gives both.
        t = u = max(t, u)
        if y0c + t < y1c - u - 2:
            y0, y1 = y0c + t, y1c - u
    if (x1 - x0) <= limit:
        ym = min(max((y0 + y1) // 2, y0c), y1c - 1)
        ref = pix[x0c, ym]
        t = 0
        while t < cap and x0c + t < x1c - 1 and flat(col(x0c + t), ref):
            t += 1
        ref = pix[x1c - 1, ym]
        u = 0
        while u < cap and x1c - 1 - u > x0c + t and flat(col(x1c - 1 - u), ref):
            u += 1
        t = u = max(t, u)
        if x0c + t < x1c - u - 2:
            x0, x1 = x0c + t, x1c - u
    return (x0, y0, x1, y1)


def text_key(n):
    """The same text in English and Czech: nearest tagged ancestor + the path of child indexes below it."""
    path = []
    x = n
    while x is not None and not x.tag:
        p = x.parent
        path.append(str(p.children.index(x)) if p is not None else "r")
        x = p
    return (x.tag if x is not None else "") + "/" + ".".join(reversed(path))


def measure_text(img, bounds, s, font_path, dp, framed=False):
    """Ink of the text in the screenshot: background colour, the text colour, contrast, and (with the device font)
    how wide the whole text would be at the size seen on screen compared with the room it has.
    [framed]: the text is a button drawn with a border or a filled, rounded box. The frame is not text: ink within
    3 dp of the box's edge is left out (it made a 13 sp label measure as tall as its button: "needs 388 %"), and the
    text is compared with the width its ink takes (padding inside the box is not room for the text), so text cut or
    ellipsised inside its button still shows as needing more than it has."""
    x0, y0, x1, y1 = bounds
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(img.width, x1), min(img.height, y1)
    if x1 - x0 < 4 or y1 - y0 < 4:
        return None
    crop = img.crop((x0, y0, x1, y1))
    px = list(crop.get_flattened_data() if hasattr(crop, "get_flattened_data") else crop.getdata())
    q = {}
    for p in px:
        k = (p[0] >> 4, p[1] >> 4, p[2] >> 4)
        q[k] = q.get(k, 0) + 1
    k, cnt = max(q.items(), key=lambda kv: kv[1])
    if cnt < 0.45 * len(px):
        return None   # busy background (the live picture): not measurable
    bgs = [p for p in px if (p[0] >> 4, p[1] >> 4, p[2] >> 4) == k]
    bg = tuple(sum(c[i] for c in bgs) // len(bgs) for i in range(3))

    def dist(p):
        return ((p[0] - bg[0]) ** 2 + (p[1] - bg[1]) ** 2 + (p[2] - bg[2]) ** 2) ** 0.5

    w = x1 - x0
    hh = y1 - y0
    alld = [(i % w, i // w, dist(p), p) for i, p in enumerate(px)]
    if framed:
        # 3 dp top and bottom (the border); 5 dp at the sides, where a neighbouring segment's fill can reach in.
        m3, m5 = 3 * dp, 5 * dp
        alld = [t for t in alld if m5 <= t[0] < w - m5 and m3 <= t[1] < hh - m3]
        if not alld:
            return None
    # Ink: clearly apart from the background, relative to the strongest pixel, so dim text is still found.
    top = max(t[2] for t in alld)
    ink = [t for t in alld if t[2] > max(14.0, 0.4 * top)]
    if top < 14.0 or len(ink) < 12:
        return None
    ds = sorted(ink, key=lambda t: t[2])
    fg = ds[int(len(ds) * 0.95)][3]
    res = {"bg": "#%02x%02x%02x" % bg, "fg": "#%02x%02x%02x" % fg, "contrast": contrast(fg, bg)}
    if not font_path:
        return res
    rows = sorted({t[1] for t in ink})
    bands, start, prev = [], rows[0], rows[0]
    for r in rows[1:]:
        if r - prev > max(2, 0.6 * dp):
            bands.append((start, prev)); start = r
        prev = r
    bands.append((start, prev))
    if len(bands) != 1:
        return res    # several lines: wrapped text is fine
    ink_h = bands[0][1] - bands[0][0] + 1
    cols = [t[0] for t in ink]
    ink_l, ink_r = min(cols), max(cols)
    try:
        from PIL import ImageFont
        f = ImageFont.truetype(font_path, 100)
        bb = f.getbbox(s.strip())
    except Exception:
        return res
    rh, rw = bb[3] - bb[1], bb[2] - bb[0]
    if rh <= 0 or rw <= 0:
        return res
    need = rw * ink_h / rh
    import unicodedata
    if any(unicodedata.category(ch) == "So" for ch in s):
        return res    # a symbol or emoji the measuring font lacks (🕘, ✋): its width is not known
    if framed and len(s.strip()) <= 4:
        return res    # "5 s", "1×": a few pixels of padding or a divider decide the estimate; not measurable
    if framed:
        res["ratio"] = need / max(1, ink_r - ink_l + 1)
        res["edge"] = True
        return res
    res["ratio"] = need / w
    res["edge"] = ink_r >= w - 3 * dp or ink_l <= 3 * dp and ink_r >= w - 6 * dp
    return res


def tiny_scroll(d, nodes, scr, allow, ctx):
    """(c): a scrolling area showing under 40 % of its content while 40 % of the screen is free."""
    sw, sh, dens = scr
    dp = dens / 160.0
    out = []
    bg = set(allow["background"])
    app = [n for n in nodes if n.pkg == PKG and area(n.bounds) > 0 and not n.hidden]
    for sc in [n for n in app if n.scrollable]:
        if sc.tag in allow.get("tiny_scroll_ok", {}):
            continue
        H = sc.h
        if H < 24 * dp or H >= 0.6 * sh:
            continue
        inside = {x.i for x in app if sc in x.ancestors()}
        spans = [(sc.bounds[1], sc.bounds[3])]
        for n in app:
            if n.i in inside or n is sc or n.tag in bg or any(a.tag in bg for a in n.ancestors()):
                continue
            if (n.clickable or n.text or n.desc) and not (n.w >= sw * 0.95 and n.h >= sh * 0.9):
                spans.append((max(0, n.bounds[1]), min(sh, n.bounds[3])))
        spans.sort()
        used, cur = 0, None
        for a, b in spans:
            if cur is None or a > cur[1]:
                if cur:
                    used += cur[1] - cur[0]
                cur = [a, b]
            else:
                cur[1] = max(cur[1], b)
        if cur:
            used += cur[1] - cur[0]
        free = 1 - used / sh
        if free < 0.4:
            continue
        content = H + scroll_extent(d, sc)
        if H < 0.4 * content:
            out.append({"check": "c", "level": "FAIL",
                        "detail": f"{sc.label()} shows {H / dp:.0f} dp of {content / dp:.0f} dp ({H / content * 100:.0f} %) while "
                                  f"{free * 100:.0f} % of the screen is free", "boxes": [sc.bounds]})
    return out


def menu_fits(nodes, scr, allow):
    """(g) fits: a menu must show every row without scrolling (the ⋯ menu ran below the fold at 320 dp, 2026-12-26;
    the iPhone matrix's "fits" check). A menu is a list whose every item is a clickable row as wide as the list
    (Compose's DropdownMenu: a ScrollView of full-width rows). FAIL when a row is scrolled out of view (uiautomator lists
    it with empty bounds), a row is cut by the menu's edge or runs past the screen's bottom, or the list can scroll.
    Exemptions: layout_matrix_allowlist.json "menu_scroll_ok", by the tag of the list or of any of its rows, each
    with its reason."""
    sw, sh, dens = scr
    dp = dens / 160.0
    tol = 2 * dp
    ok = allow.get("menu_scroll_ok", {})
    out = []
    for m in nodes:
        if m.pkg != PKG or area(m.bounds) == 0 or m.hidden or not (m.scrollable or m.cls.endswith("ScrollView")):
            continue
        rows = m.children
        if len(rows) < 2 or not all(r.clickable for r in rows):
            continue
        shown = [r for r in rows if area(r.bounds) > 0 and not r.hidden]
        if not shown or any(abs(r.bounds[0] - m.bounds[0]) > tol or abs(r.bounds[2] - m.bounds[2]) > tol for r in shown):
            continue
        if m.tag in ok or any(r.tag in ok for r in rows):
            continue
        problems, boxes = [], [m.bounds]
        hidden = [r for r in rows if r not in shown]
        if hidden:
            problems.append(f"{len(hidden)} of {len(rows)} rows out of view ({', '.join(r.label() for r in hidden[:4])})")
        heights = sorted(r.h for r in shown)
        full = heights[len(heights) // 2]
        cut = [r for r in shown if r.h < full - tol and (r.bounds[3] >= m.bounds[3] - tol or r.bounds[1] <= m.bounds[1] + tol)]
        if cut:
            problems.append(f"{', '.join(r.label() for r in cut)} cut by the menu's edge")
            boxes += [r.bounds for r in cut]
        below = [r for r in shown if r.bounds[3] > sh + tol]
        if below:
            problems.append(f"{', '.join(r.label() for r in below)} below the screen")
        if m.scrollable and not hidden:
            problems.append("the list scrolls")
        if problems:
            name = m.tag or (rows[0].tag and f"with {rows[0].label()}") or "menu"
            out.append({"check": "g", "level": "FAIL", "boxes": boxes,
                        "detail": f"menu {name} does not fit without scrolling: " + "; ".join(problems)})
    return out


def scroll_extent(d, sc):
    """Scrolls the area down in slow drags (no fling), following items that stay visible, then back up."""
    x = (sc.bounds[0] + sc.bounds[2]) // 2
    # Short drags (a third of the area), so items are seen in two dumps running; 14 drags measure ~4.5 heights, past
    # the 2.5 heights where the check fails.
    y0 = sc.bounds[1] + sc.h * 2 // 3
    y1 = sc.bounds[1] + sc.h // 3
    _, before = d.dump()
    moved_total, steps = 0, 0
    for _ in range(14):
        d.shell(f"input swipe {x} {y0} {x} {y1} 1500"); time.sleep(0.5)
        _, after = d.dump()
        delta = follow(before, after, sc.bounds)
        if delta is None:   # the whole screen moved (an outer scroller took the drag): not this area's content
            moved_total = 0
            break
        steps += 1
        if delta < 3:
            break
        moved_total += delta
        before = after
    for _ in range(steps + 2):
        d.shell(f"input swipe {x} {y1} {x} {y0} 600"); time.sleep(0.3)
    return moved_total


def follow(a, b, box):
    """Median upward move of the items inside [box] between two dumps; None when the items outside moved as well."""
    def keyed(nodes, inside):
        m = {}
        for n in nodes:
            if n.pkg == PKG and (n.text or n.tag) and bool(inter(n.bounds, box)) == inside:
                m.setdefault((n.tag, n.text), []).append(n.bounds)
        return {k: v[0] for k, v in m.items() if len(v) == 1}

    def median_move(inside):
        ka, kb = keyed(a, inside), keyed(b, inside)
        deltas = []
        for k in ka.keys() & kb.keys():
            ba, bb = ka[k], kb[k]
            # Items cut by the area's edge are reported cut (uiautomator clips): follow the edge that is not cut.
            if ba[1] > box[1] and bb[1] > box[1]:
                deltas.append(ba[1] - bb[1])
            elif ba[3] < box[3] and bb[3] < box[3]:
                deltas.append(ba[3] - bb[3])
        deltas.sort()
        return deltas[len(deltas) // 2] if deltas else 0
    if abs(median_move(False)) >= 3:
        return None
    return median_move(True)


# ---------------------------------------------------------------------------------------------------------------
# Report
# ---------------------------------------------------------------------------------------------------------------
def annotate(shot, findings, path):
    try:
        from PIL import Image, ImageDraw
        img = Image.open(shot).convert("RGB")
        dr = ImageDraw.Draw(img)
        for f in findings:
            col = (255, 40, 40) if f["level"] == "FAIL" else (255, 200, 0)
            for b in f["boxes"]:
                dr.rectangle(b, outline=col, width=6)
        img.save(path)
        return path
    except Exception:
        return shot


def write_report(out, meta, captures, findings):
    rows = []
    for c in captures:
        fs = [f for f in findings if f["form"] == c["form"] and f["lang"] == c["lang"] and f["entry"] == c["entry"]]
        status = "FAIL" if any(f["level"] == "FAIL" for f in fs) else ("WARN" if fs else "PASS")
        if c.get("error"):
            status = "FAIL"
        items = "".join(f"<li class='{f['level']}'><b>{f['level']} ({f['check']})</b> {html.escape(f['detail'])}</li>" for f in fs
                        if f["level"] == "FAIL") + "".join(
            f"<li class='{f['level']}'>{f['level']} ({f['check']}) {html.escape(f['detail'])}</li>" for f in fs if f["level"] != "FAIL")
        if c.get("error"):
            items = f"<li class='FAIL'><b>FAIL</b> could not reach: {html.escape(c['error'])}</li>" + items
        img = os.path.relpath(c["annotated"], out) if c.get("annotated") else ""
        rows.append(f"<tr class='{status}'><td>{c['form']}<br>{c['lang']}</td><td><b>{c['entry']}</b><br>{html.escape(c['title'])}"
                    f"<br><span class='st {status}'>{status}</span></td><td><ul>{items}</ul></td>"
                    f"<td>{f'<a href={chr(34)}{img}{chr(34)}><img src={chr(34)}{img}{chr(34)}></a>' if img else ''}</td></tr>")
    doc = f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>justScope Android layout matrix</title>
<style>body{{font:14px system-ui;margin:16px}} table{{border-collapse:collapse;width:100%}} td{{border-top:1px solid #ccc;vertical-align:top;padding:6px}}
img{{max-height:360px}} .st{{font-weight:700;padding:1px 6px;border-radius:4px}} .st.PASS{{background:#30d158}} .st.FAIL{{background:#ff3b30;color:#fff}}
.st.WARN{{background:#ffcc00}} li.FAIL{{color:#b00020}} li.WARN{{color:#8a6d00}} ul{{margin:0;padding-left:18px}}</style></head><body>
<h1>justScope Android layout matrix: {meta['result']}</h1>
<p>Commit {meta['commit']}{' (Android sources changed since)' if meta['tree_dirty'] else ''}, app {html.escape(meta.get('app_version') or '?')},
{meta['finished']}. {'Complete matrix.' if meta['complete'] else 'Partial run (not valid for a tester build).'}
{meta['counts']['FAIL']} FAIL, {meta['counts']['WARN']} WARN in {len(captures)} screens. Checks: (a) overlap, (b) clipped or cut short, (c) tiny scroll box,
(d) under 44 dp (warn), (e) Czech cut short where English fits, (f) contrast, (g) a menu that needs scrolling, (h) a card that moved or resized the picture.</p>
<table>{''.join(rows)}</table></body></html>"""
    with open(os.path.join(out, "index.html"), "w") as f:
        f.write(doc)


# ---------------------------------------------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------------------------------------------
def git(*args):
    r = subprocess.run(["git", "-C", ANDROID] + list(args), capture_output=True, text=True)
    return r.stdout.strip()


def self_test():
    """Checks the checks without a device: a drawn screen with one known defect of each kind and one clean text,
    and a scripted scrolling area that shows a fifth of its content. Exit 0 only if each check fires where it must
    and nowhere else."""
    from PIL import Image, ImageDraw, ImageFont
    font = next((f for f in ("/System/Library/Fonts/Supplemental/Arial.ttf", "/Library/Fonts/Arial.ttf",
                             "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf") if os.path.exists(f)), None)
    if not font:
        print("self-test: no font to draw with"); return 2
    tmp = os.path.join("/tmp", f"justscope-layout-matrix-selftest-{os.getpid()}")
    os.makedirs(tmp, exist_ok=True)
    img = Image.new("RGB", (1080, 2400), (28, 28, 30))
    dr = ImageDraw.Draw(img)
    f42 = ImageFont.truetype(font, 42)
    dr.text((40, 40), "Focus", font=f42, fill=(255, 255, 255))                       # fits
    long = "Přizpůsobit okuláru a ještě mnohem delší text"
    cut = long
    while f42.getbbox(cut + "…")[2] > 300 - 12:
        cut = cut[:-1]
    dr.text((35, 130), cut + "…", font=f42, fill=(255, 255, 255))                   # cut short, ink to the edge
    dr.text((40, 220), "Dim", font=f42, fill=(52, 52, 56))                          # low contrast
    dr.text((420, 330), "Outside the parent", font=f42, fill=(255, 255, 255))
    # The two overlapping buttons are drawn (outlined boxes, 50 dp tall: no touch widening): the checks judge what
    # is drawn (drawn_bounds), and a widened target's overlap of up to 12 dp per side is allowed (touch_overlap).
    dr.rectangle((400, 30, 699, 179), outline=(150, 150, 155), width=3)
    dr.rectangle((600, 150, 899, 299), outline=(150, 150, 155), width=3)
    path = os.path.join(tmp, "screen.png")
    img.save(path)
    nodes_xml = [
        ("focus-label", "Focus", "false", (30, 30, 330, 100)),
        ("long-label", long, "false", (30, 120, 330, 190)),
        ("dim-label", "Dim", "false", (30, 210, 330, 280)),
        ("btn-1", "One", "true", (400, 30, 700, 180)),
        ("btn-2", "Two", "true", (600, 150, 900, 300)),
        ("small", "", "true", (900, 500, 960, 560)),
    ]
    xml = ['<?xml version="1.0"?><hierarchy rotation="0"><node index="0" text="" resource-id="" class="android.widget.FrameLayout" '
           f'package="{PKG}" clickable="false" scrollable="false" bounds="[0,0][1080,2400]">']
    for tag, text, click, b in nodes_xml:
        xml.append(f'<node text="{html.escape(text)}" resource-id="{tag}" class="android.widget.TextView" package="{PKG}" '
                   f'clickable="{click}" scrollable="false" bounds="[{b[0]},{b[1]}][{b[2]},{b[3]}]"/>')
    xml.append(f'<node text="" resource-id="parent-box" class="android.view.View" package="{PKG}" clickable="false" '
               f'scrollable="false" bounds="[400,300][700,400]"><node text="Outside the parent" resource-id="child" '
               f'class="android.widget.TextView" package="{PKG}" clickable="false" scrollable="false" bounds="[400,300][800,400]"/></node>')
    xml.append("</node></hierarchy>")
    nodes = parse_dump("".join(xml))
    allow = {"background": {}, "covering": {}, "overlap_pairs": [], "contrast_relaxed_entries": {}}

    class Stub:
        font_path = font
    fs, texts = analyse(Stub(), {"entry": "SELF"}, nodes, path, allow, (1080, 2400, 480))
    got = {(f["check"], f["level"], f["detail"].split(" ")[0]) for f in fs}
    ok = True

    def expect(cond, what):
        nonlocal ok
        print(("PASS " if cond else "FAIL ") + what)
        ok &= bool(cond)
    expect(("a", "FAIL", "btn-1") in got, "(a) two overlapping buttons are reported")
    expect(any(c == "b" and l == "FAIL" and w == "long-label" for c, l, w in got), "(b) a text cut short with … is reported")
    expect(any(c == "b" and l == "FAIL" and w == "child" for c, l, w in got), "(b) a text reaching outside its parent is reported")
    expect(("f", "FAIL", "dim-label") in got, "(f) dim text on a dark panel is reported")
    expect(("d", "WARN", "small") in got, "(d) a 20 dp control is a warning")
    expect(not any(w == "focus-label" for _, _, w in got), "a text that fits, white on the panel, has no finding")

    # The capture is taken again when the screen changed between the dump and the screenshot (the trigger fired).
    def texts_dump(*texts):
        body = "".join(f'<node text="{t}" resource-id="" class="android.widget.TextView" package="{PKG}" clickable="false" '
                       f'scrollable="false" bounds="[0,{i * 60}][300,{i * 60 + 50}]"/>' for i, t in enumerate(texts))
        return parse_dump(f'<hierarchy><node text="" resource-id="" class="android.widget.FrameLayout" package="{PKG}" '
                          f'clickable="false" scrollable="false" bounds="[0,0][1080,2400]">{body}</node></hierarchy>')
    expect(changed_texts(texts_dump("ARMED", "ISO 100"), texts_dump("PAUSED", "Photo saved", "ISO 100")) ==
           ["ARMED", "PAUSED", "Photo saved"], "a state change between dump and screenshot is seen (ARMED → PAUSED + banner)")
    expect(changed_texts(texts_dump("ARMED", "1/234 s"), texts_dump("ARMED", "1/240 s")) == [],
           "the readout's numbers changing alone is not a changed screen")
    judged = unjudged_changing([{"check": "e", "level": "FAIL", "detail": "“AKTIVNÍ” cut short: needs 201 % of its 50 dp"},
                                {"check": "a", "level": "FAIL", "detail": "“AKTIVNÍ” overlaps banner"},
                                {"check": "b", "level": "FAIL", "detail": "“Burst” cut short: needs 120 % of its 40 dp"}],
                               ["AKTIVNÍ", "PAUZA"])
    expect([f["level"] for f in judged] == ["WARN", "FAIL", "FAIL"],
           "a cut-short verdict on a text that changed during the capture is a warning; overlap and other texts stay FAIL")
    flick = unjudged_changing([{"check": "e", "level": "FAIL", "detail": "“AKTIVNÍ” cut short: needs 200 % of its 50 dp"}], ["!"])
    expect(flick[0]["level"] == "WARN", "on a changing screen the trigger badge's words are not judged (they flip faster than a dump)")
    steady = unjudged_changing([{"check": "e", "level": "FAIL", "detail": "“AKTIVNÍ” cut short: needs 200 % of its 50 dp"}], [])
    expect(steady[0]["level"] == "FAIL", "on a steady screen the trigger badge is judged as any text")

    # (c): a 33 dp area holding 167 dp of items, the rest of the screen free.
    class Scroller:
        def __init__(self, items=10):
            self.offset, self.n = 0, items

        def items(self):
            box = (30, 600, 1050, 700)
            parts = [f'<node text="" resource-id="list" class="android.view.View" package="{PKG}" clickable="false" '
                     f'scrollable="true" bounds="[{box[0]},{box[1]}][{box[2]},{box[3]}]">']
            for i in range(self.n):
                y = 600 + i * 50 - self.offset
                if y + 50 <= box[1] or y >= box[3]:
                    continue
                parts.append(f'<node text="Item {i}" resource-id="" class="android.widget.TextView" package="{PKG}" '
                             f'clickable="true" scrollable="false" bounds="[30,{max(y, box[1])}][1050,{min(y + 50, box[3])}]"/>')
            parts.append("</node>")
            return ('<?xml version="1.0"?><hierarchy><node text="" resource-id="" class="android.widget.FrameLayout" '
                    f'package="{PKG}" clickable="false" scrollable="false" bounds="[0,0][1080,2400]">'
                    f'<node text="Title" resource-id="title" class="android.widget.TextView" package="{PKG}" clickable="false" '
                    f'scrollable="false" bounds="[30,500][600,560]"/>{"".join(parts)}</node></hierarchy>')

        def dump(self):
            x = self.items()
            return x, parse_dump(x)

        def shell(self, cmd):
            m = re.match(r"input swipe \d+ (\d+) \d+ (\d+)", cmd)
            if m:
                y0, y1 = int(m.group(1)), int(m.group(2))
                self.offset = max(0, min(max(0, self.n * 50 - 100), self.offset + (y0 - y1)))
            return ""
    sc, fits = Scroller(), Scroller(items=2)
    import time as _t
    sleep, _t.sleep = _t.sleep, (lambda s: None)
    try:
        found = tiny_scroll(sc, sc.dump()[1], (1080, 2400, 480), allow, {"entry": "SELF"})
        not_found = tiny_scroll(fits, fits.dump()[1], (1080, 2400, 480), allow, {"entry": "SELF"})
    finally:
        _t.sleep = sleep
    expect(not not_found, "(c) the same area whose content fits is not reported")
    expect(found and "shows 33 dp of 167 dp" in found[0]["detail"], "(c) a small scrolling area showing a fifth of its content "
           f"is reported ({found[0]['detail'] if found else 'nothing'})")
    expect(sc.offset == 0, "(c) the area is scrolled back to where it was")

    # (g): menus as uiautomator lists them (a ScrollView of full-width clickable rows, 202 px each at density 672).
    def menu_dump(rows, scrollable=False, box=(389, 328, 1302, 2012), extra=""):
        parts = [f'<node text="" resource-id="" class="android.widget.ScrollView" package="{PKG}" clickable="false" '
                 f'scrollable="{str(scrollable).lower()}" bounds="[{box[0]},{box[1]}][{box[2]},{box[3]}]">']
        for tag, b in rows:
            parts.append(f'<node text="" resource-id="{tag}" class="android.view.View" package="{PKG}" clickable="true" '
                         f'scrollable="false" bounds="[{b[0]},{b[1]}][{b[2]},{b[3]}]"/>')
        parts.append(extra + "</node>")
        return parse_dump(f'<?xml version="1.0"?><hierarchy><node text="" resource-id="" class="android.view.ViewGroup" '
                          f'package="{PKG}" clickable="false" scrollable="false" bounds="[389,328][1302,2012]">'
                          f'{"".join(parts)}</node></hierarchy>')
    scr672 = (1344, 2992, 672)
    whole = [(f"menu-{i}", (389, 362 + i * 202, 1302, 564 + i * 202)) for i in range(8)]
    expect(not menu_fits(menu_dump(whole), scr672, allow), "(g) a menu whose eight rows all show is not reported")
    over = whole[:7] + [("menu-7", (389, 1776, 1302, 2012))] + [(f"menu-{i}", (0, 0, 0, 0)) for i in (8, 9, 10)]
    got_g = menu_fits(menu_dump(over, scrollable=True), scr672, allow)
    expect(got_g and "3 of 11 rows out of view" in got_g[0]["detail"] and got_g[0]["level"] == "FAIL",
           f"(g) a menu with rows below the fold FAILs ({got_g[0]['detail'] if got_g else 'nothing'})")
    cut = whole[:7] + [("menu-7", (389, 1776, 1302, 1900))]
    got_g = menu_fits(menu_dump(cut, box=(389, 328, 1302, 1900)), scr672, allow)
    expect(got_g and "cut by the menu's edge" in got_g[0]["detail"], "(g) a row cut by the menu's edge FAILs")
    expect(not menu_fits(menu_dump(over, scrollable=True), scr672, dict(allow, menu_scroll_ok={"menu-0": "test"})),
           "(g) an allowlisted menu is not reported")
    # A scrolling screen (a dialog or About) is not a menu: a text that is not a row.
    text = (f'<node text="Title" resource-id="" class="android.widget.TextView" package="{PKG}" clickable="false" '
            f'scrollable="false" bounds="[400,340][900,400]"/>')
    expect(not menu_fits(menu_dump(over, scrollable=True, extra=text), scr672, allow), "(g) a scrolling page that is not a menu is not judged")

    # (a) occlusion: a chip drawn over the picture, a third of it under the More… card (an opaque cover drawn after
    # it), and a slider label on the card meeting it. Not an overlap with the cover listed; an overlap without it.
    occ_xml = ('<?xml version="1.0"?><hierarchy><node text="" resource-id="" class="android.widget.FrameLayout" '
               f'package="{PKG}" clickable="false" scrollable="false" bounds="[0,0][1080,2400]">'
               f'<node text="Bright +2" resource-id="bright-chip" class="android.widget.TextView" package="{PKG}" '
               'clickable="false" scrollable="false" bounds="[40,1380][400,1560]"/>'
               f'<node text="" resource-id="adjust-card" class="android.view.View" package="{PKG}" clickable="false" '
               'scrollable="false" bounds="[0,1500][1080,2300]">'
               f'<node text="Detail" resource-id="detail-label" class="android.widget.TextView" package="{PKG}" '
               'clickable="false" scrollable="false" bounds="[40,1520][500,1650]"/></node></node></hierarchy>')
    blank = os.path.join(tmp, "blank.png")
    Image.new("RGB", (1080, 2400), (28, 28, 30)).save(blank)
    occ_cover = dict(allow, covering={"adjust-card": "test"})
    fa, _ = analyse(Stub(), {"entry": "SELF"}, parse_dump(occ_xml), blank, occ_cover, (1080, 2400, 480))
    fb, _ = analyse(Stub(), {"entry": "SELF"}, parse_dump(occ_xml), blank, allow, (1080, 2400, 480))
    expect(not [f for f in fa if f["check"] == "a"], "(a) a control partly under an opaque card is occluded, not overlapping "
           f"({[f['detail'] for f in fa if f['check'] == 'a']})")
    expect([f for f in fb if f["check"] == "a" and "bright-chip" in f["detail"]],
           "(a) the same two controls without a cover between them are reported")

    # (h) preview kept.
    pic = lambda b: parse_dump('<?xml version="1.0"?><hierarchy><node text="" resource-id="picture" class="android.view.View" '
                               f'package="{PKG}" clickable="false" scrollable="false" bounds="[{b[0]},{b[1]}][{b[2]},{b[3]}]"/></hierarchy>')
    expect(not preview_kept((0, 132, 1080, 1572), pic((0, 132, 1080, 1572)), "SELF"), "(h) a card over the picture keeps it: no finding")
    expect(not preview_kept((0, 132, 1080, 1572), pic((0, 132, 1080, 1573)), "SELF"), "(h) 1 px of rounding is allowed")
    got_h = preview_kept((0, 132, 1080, 1572), pic((216, 132, 864, 996)), "SELF")
    expect(got_h and got_h[0]["level"] == "FAIL" and "resized the picture" in got_h[0]["detail"],
           f"(h) a card that shrank the picture FAILs ({got_h[0]['detail'] if got_h else 'nothing'})")
    expect(preview_kept(None, pic((0, 132, 1080, 1572)), "SELF"), "(h) a picture not measured before the card FAILs")
    # Build 13 regression (411 dp): Compose reports the picture less what the card's controls cover, so its bottom comes
    # up inside the open card although the picture is unchanged; that is not a resize. Real dumps' numbers.
    pic_card = lambda b, c: parse_dump(
        '<?xml version="1.0"?><hierarchy>'
        f'<node text="" resource-id="picture" class="android.view.View" package="{PKG}" clickable="false" scrollable="false" bounds="[{b[0]},{b[1]}][{b[2]},{b[3]}]"/>'
        f'<node text="" resource-id="shoot-card" class="android.view.View" package="{PKG}" clickable="false" scrollable="false" bounds="[{c[0]},{c[1]}][{c[2]},{c[3]}]"/>'
        '</hierarchy>')
    card411 = (34, 1838, 1311, 2881)
    expect(not preview_kept((68, 295, 1276, 1905), pic_card((68, 295, 1276, 1897), card411), "SELF"),
           "(h) the picture's bottom reported inside the open card (covered, not resized): no finding")
    expect(preview_kept((68, 295, 1276, 1905), pic_card((68, 295, 1276, 1897), (34, 1900, 1311, 2881)), "SELF"),
           "(h) the picture's bottom came up above the card: FAILs")
    expect(preview_kept((68, 295, 1276, 1905), pic_card((74, 295, 1270, 1897), card411), "SELF"),
           "(h) a picture narrower with the card open (really shrank) FAILs even with its bottom under the card")
    expect(preview_kept((68, 295, 1276, 1905), pic_card((68, 290, 1276, 1897), card411), "SELF"),
           "(h) a picture that moved up FAILs")
    expect(preview_kept((68, 295, 1276, 1905), pic_card((68, 295, 1276, 1897), card411), "SELF",
                        {"previewBeforeDp": "411x493", "previewDp": "411x470"}),
           "(h) the app's own sizes differing (layout.more_card_open) FAILs")
    expect(not preview_kept((68, 295, 1276, 1905), pic_card((68, 295, 1276, 1897), card411), "SELF",
                            {"previewBeforeDp": "411x493", "previewDp": "411x493"}),
           "(h) the app's own sizes equal: no finding")
    print("self-test " + ("PASS" if ok else "FAIL"))
    return 0 if ok else 1


def inventory_markdown():
    lines = ["| ID | Screen or state | adb steps (from a fresh camera screen) | Checks |", "|---|---|---|---|"]
    for e in ENTRIES:
        steps = " → ".join(
            (f"tap `{s[1]}`" if s[0] == "tap" else f"`{s[1]}` shown" if s[0] == "expect" else
             f"hold `{s[1]}`" if s[0] in ("hold", "long") else
             "allow photo access" if s[0] == "allow" else "Settings (quick choice → All settings)" if s[0] == "setups" else
             "scroll to the end" if s[0] == "scroll_end" else f"{s[1]} photos taken once" if s[0] == "ensure_photos" else
             f"`{s[1]}`" if s[0] == "shell" else f"wait {s[1]} s" if s[0] == "sleep" else
             "picture measured" if s[0] == "mark_picture" else s[0])
            for s in e["steps"] if s[0] != "sleep")
        checks = "a b c d e f g" + (" h" if any(s[0] == "mark_picture" for s in e["steps"]) else "")
        lines.append(f"| {e['id']} | {e['title']} | {steps} | {checks} |")
    return "\n".join(lines)


def main():
    p = argparse.ArgumentParser(description="justScope Android layout matrix")
    p.add_argument("--serial", default=os.environ.get("ANDROID_SERIAL", ""))
    p.add_argument("--out", default="")
    p.add_argument("--only", default="", help="comma-separated entry IDs")
    p.add_argument("--forms", default=",".join(FORMS))
    p.add_argument("--langs", default=",".join(LANGS))
    p.add_argument("--no-install", action="store_true", help="test the app already installed")
    p.add_argument("--no-clear", action="store_true", help="keep the app's data (default: cleared once at the start)")
    p.add_argument("--list", action="store_true", help="print the inventory as Markdown and exit")
    p.add_argument("--self-test", action="store_true", help="check the checks on drawn screens (no device) and exit")
    a = p.parse_args()
    if a.list:
        print(inventory_markdown())
        return 0
    if a.self_test:
        return self_test()
    with open(ALLOWLIST) as f:
        allow = json.load(f)
    forms = [x for x in a.forms.split(",") if x]
    langs = [x for x in a.langs.split(",") if x]
    only = [x for x in a.only.split(",") if x]
    bad = [x for x in forms if x not in FORMS] + [x for x in langs if x not in LANGS] + [x for x in only if x not in {e["id"] for e in ENTRIES}]
    if bad:
        print(f"unknown: {', '.join(bad)}", file=sys.stderr)
        return 2
    entries = [e for e in ENTRIES if not only or e["id"] in only]
    commit = git("rev-parse", "HEAD")
    dirty = bool(git("status", "--porcelain", "--", "app", "build.gradle.kts", "settings.gradle.kts"))
    stamp = datetime.datetime.now(datetime.timezone.utc).strftime("%Y%m%dT%H%M%SZ")
    out = a.out or os.path.join(ANDROID, "build", "layout-matrix", f"{commit[:12]}-{stamp}")
    os.makedirs(out, exist_ok=True)
    d = Matrix(a.serial, out)
    try:
        d.shell("echo ok")
    except Exception as e:
        print(f"no device: {e}", file=sys.stderr)
        return 2
    if not a.no_install:
        env = dict(os.environ)
        env.setdefault("JAVA_HOME", "/Applications/Android Studio.app/Contents/jbr/Contents/Home")
        if a.serial:
            env["ANDROID_SERIAL"] = a.serial
        print("installing the debug build of this checkout…", flush=True)
        r = subprocess.run([os.path.join(ANDROID, "gradlew"), "-q", "-p", ANDROID, "installDebug"], env=env,
                           capture_output=True, text=True)
        if r.returncode != 0:
            print("installDebug failed (a release build signed with another key installed? the emulator is a test device:\n"
                  f"  {ADB} uninstall {PKG}\nthen run again):\n{r.stdout[-2000:]}{r.stderr[-2000:]}", file=sys.stderr)
            return 2
    ver = re.search(r"versionName=(\S+)", d.shell(f"dumpsys package {PKG}"))
    app_version = ver.group(1) if ver else None
    found_locale = d.shell(f"cmd locale get-app-locales {PKG}").strip()
    m = re.search(r"\[(.*?)\]", found_locale)
    found_locale = m.group(1) if m else ""

    def restore(*_):
        for cmd in ("wm size reset", "wm density reset", "dumpsys battery reset", "cmd thermalservice reset",
                    f"cmd locale set-app-locales {PKG} --locales {found_locale or 'en-US'}"):
            try:
                d.shell(cmd)
            except Exception as ex:   # keep restoring the rest; say what was left
                print(f"RESTORE FAILED: adb shell {cmd}: {ex}", file=sys.stderr)

    def on_term(*_):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, on_term)
    t0 = time.time()
    interrupted = False
    try:
        d.device_font(out)
        if not d.font_path:
            print("NOTE: the device's Roboto could not be read: the cut-short text check (b, e) is not made", flush=True)
        first = True
        for form in forms:
            desc, size, width_dp = FORMS[form]
            d.shell("wm size reset"); d.shell("wm density reset")
            if size:
                d.shell(f"wm size {size}"); d.shell("wm density 320")
            else:
                w = int(d.shell("wm size").strip().splitlines()[-1].split()[-1].split("x")[0])
                d.shell(f"wm density {w * 160 // width_dp}")
            time.sleep(1.5)
            texts_by_lang = {}
            for lang in langs:
                texts_by_lang[lang] = {}
                for e in entries:
                    ctx = {"form": form, "lang": lang, "entry": e["id"]}
                    print(f"[{form} {lang}] {e['id']} …", flush=True)
                    cap = {"form": form, "lang": lang, "entry": e["id"], "title": e["title"]}
                    d.captures.append(cap)
                    try:
                        if not first:
                            d.restore_settings_baseline()
                        ready = d.launch(clear=first and not a.no_clear, locale=LANGS[lang])
                        if first and not a.no_clear:
                            time.sleep(2.0)   # first launch after clearing: the night configurations are added
                        if first:
                            d.save_settings_baseline()
                        first = False
                        if not ready:
                            raise RuntimeError("camera did not start")
                        time.sleep(1.0)
                        d.picture_before = None
                        run_steps(d, e["steps"])
                        time.sleep(e["wait"])
                        scr = d.screen()
                        name = f"{form}-{lang}-{e['id']}"
                        # Dump, screenshot, dump again: the checks read the dump's boxes on the screenshot's pixels, so
                        # both must show the same screen. Taken again (at most 3 times) while the texts changed.
                        unsteady = set()   # texts seen changing in any try: the screen is not steady
                        for attempt in range(3):
                            xml, nodes = d.dump()
                            shot = d.screenshot(name)
                            _, again = d.dump()
                            moved = changed_texts(nodes, again)
                            unsteady |= set(moved)
                            if not moved:
                                break
                            print(f"  screen changed while captured (try {attempt + 1}): {moved[:4]}", flush=True)
                            time.sleep(1.5)
                        else:
                            d.findings.append(dict(ctx, check="b", level="WARN", boxes=[],
                                                   detail=f"screen kept changing while captured (texts {moved[:4]}): "
                                                          "the last capture is checked"))
                        with open(os.path.join(out, name + ".xml"), "w") as f:
                            f.write(xml)
                        fs, texts = analyse(d, ctx, nodes, shot, allow, scr)
                        # A screen seen changing (the emulator's moving scene keeps firing the trigger): a cut-short
                        # or contrast verdict on a text that changes may have read the dump's box on other pixels.
                        if unsteady:
                            fs = unjudged_changing(fs, sorted(unsteady))
                        fs += tiny_scroll(d, nodes, scr, allow, ctx)
                        fs += menu_fits(nodes, scr, allow)
                        if any(st[0] == "mark_picture" for st in e["steps"]):
                            line = None
                            if "-MORE" in e["id"]:   # More… cards log layout.more_card_open (the Repeat card does not)
                                ev = d.wait_event("layout.more_card_open", 3, after_seq=d.picture_seq)
                                line = ev.get("details", {}) if ev else None
                                if ev is None:
                                    fs.append({"check": "h", "level": "WARN", "boxes": [],
                                               "detail": "preview kept: the app's layout.more_card_open line was not found"})
                            fs += preview_kept(d.picture_before, nodes, e["id"], line)
                        texts_by_lang[lang][e["id"]] = texts
                        if lang == "cs" and "en" in texts_by_lang:
                            en = texts_by_lang["en"].get(e["id"], {})
                            for f_ in fs:
                                if f_["check"] == "b" and f_["level"] == "FAIL" and "cut short" in f_["detail"]:
                                    k = next((k for k, v in texts.items() if v["bounds"] == f_["boxes"][0]), None)
                                    if k is not None and k in en and not en[k].get("cut"):
                                        f_["check"] = "e"
                                        f_["detail"] += " (fits in English)"
                        for f_ in fs:
                            f_.update(ctx)
                            d.findings.append(f_)
                            if f_["level"] == "FAIL":
                                print(f"  FAIL ({f_['check']}) {f_['detail']}", flush=True)
                        cap["annotated"] = annotate(shot, fs, os.path.join(out, name + "-checked.png"))
                    except KeyboardInterrupt:
                        raise
                    except Exception as ex:
                        cap["error"] = f"{type(ex).__name__}: {ex}"
                        print(f"  FAIL could not reach: {cap['error']}", flush=True)
                        try:
                            cap["annotated"] = d.screenshot(f"{form}-{lang}-{e['id']}-error")
                        except Exception:
                            pass
                    finally:
                        try:
                            run_steps(d, e["cleanup"])
                        except Exception as ex:
                            print(f"  note: cleanup of {e['id']}: {ex}", flush=True)
    except KeyboardInterrupt:
        interrupted = True
        print("interrupted: restoring the device", flush=True)
    finally:
        restore()
    fails = [f for f in d.findings if f["level"] == "FAIL"] + [c for c in d.captures if c.get("error")]
    counts = {"FAIL": len(fails), "WARN": len([f for f in d.findings if f["level"] == "WARN"])}
    complete = not interrupted and not only and set(forms) == set(FORMS) and set(langs) == set(LANGS)
    meta = {"commit": commit, "tree_dirty": dirty, "app_version": app_version, "complete": complete,
            "result": "FAIL" if fails or interrupted else "PASS", "counts": counts, "screens": len(d.captures),
            "forms": forms, "langs": langs, "entries": [e["id"] for e in entries], "seconds": round(time.time() - t0),
            "finished": datetime.datetime.now(datetime.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"), "report": os.path.join(out, "index.html")}
    with open(os.path.join(out, "results.json"), "w") as f:
        json.dump({"meta": meta, "findings": d.findings, "captures": d.captures}, f, indent=1, default=str)
    with open(os.path.join(out, "result.json"), "w") as f:
        json.dump(meta, f, indent=1)
    # The record make_tester_folder.sh reads: the newest run for this commit.
    latest = os.path.join(ANDROID, "build", "layout-matrix", f"latest-{commit}.json")
    os.makedirs(os.path.dirname(latest), exist_ok=True)
    with open(latest, "w") as f:
        json.dump(meta, f, indent=1)
    write_report(out, meta, d.captures, d.findings)
    print(f"\nlayout matrix {meta['result']}: {counts['FAIL']} FAIL, {counts['WARN']} WARN in {len(d.captures)} screens "
          f"({meta['seconds']} s, {'complete' if complete else 'partial'}); report {meta['report']}")
    return 1 if meta["result"] == "FAIL" else 0


if __name__ == "__main__":
    sys.exit(main())
