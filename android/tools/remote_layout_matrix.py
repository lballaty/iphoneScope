#!/usr/bin/env python3
# File: android/tools/remote_layout_matrix.py
# Description: Layout matrix for the Android app's browser remote (android/app/src/main/assets/remote/index.html),
#              Design/Layout-Matrix.md section "Browser remote". Opens the page in headless Chrome (Playwright) with
#              no phone: every request to http://justscope-fixture.test/ is answered inside this script (page.route,
#              no port is bound): the page itself, /api/state from a fixture with the shape of RemoteBridge.state(),
#              /api/frame (a generated picture), /api/photos (24 photos, the shape of RemotePhotos.kt), thumbnails,
#              /api/cmd, /api/pair. Each entry (a panel or state, WEB-…) is opened at 1366x768, 1920x1080 and
#              820x1180 (tablet), in English and Czech, screenshotted, and checked from DOM boxes and computed styles:
#                a-overlap     two visible controls or texts overlap (ancestor/descendant pairs, layers above each
#                              other and the allowlist excepted)
#                b-clip        text cut by its box (scrollWidth > clientWidth), by a clipping ancestor or by the
#                              window's side, or a page that scrolls sideways
#                c-tiny-scroll a scroll box showing under 40 % of its content while 40 % of the window is free
#                d-small       controls under 44 px (WARN; under 24 px also WARN, named separately)
#                e-czech-only  text cut in Czech where the same element is whole in English (FAIL)
#                f-contrast    text against its background under 4.5:1 (3:1 for large text); disabled controls and
#                              text on a see-through background over the live picture are not measured
#              Writes report.html (screenshots, PASS/FAIL/WARN per entry) and results.json to --out.
#              Exit 0 only when nothing FAILed.
#              Also runs (and fails on) a self-test first: each check must fire on a page made with its defect.
#              Usage: remote_layout_matrix.py [--out DIR] [--only WEB-…[,WEB-…]] [--sizes 1366x768,1920x1080,820x1180]
#                                             [--langs en,cs] [--self-test]
# Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, layout-matrix)
# Created: 2026-12-25
# Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               scopemodeandroid): E23 Scope / No scope: the fixture carries scopeMode (the header switch shows in every
#               entry) and WEB-NOSCOPE-* entries (lens buttons, locked during a run, one lens, the mode's presets, two
#               headings in Settings)
# Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               feat/scopeui): the fixture theme carries roles.good (ThemeGood), the switch's green outline
# Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
#               build 13 Android hold): WEB-NOSCOPE-HOLD-SIDEWAYS / -UPSIDE-DOWN (state hold 0 / 270: the picture turned
#               upright, the box in the turned shape) and WEB-SCOPE-AUTO (Aspect ratio Auto first in Scope)

import argparse
import asyncio
import copy
import html
import io
import json
import os
import random
import sys
import time
from urllib.parse import urlparse, parse_qs

from PIL import Image, ImageDraw
from playwright.async_api import async_playwright

HERE = os.path.dirname(os.path.abspath(__file__))
PAGE = os.path.join(HERE, "..", "app", "src", "main", "assets", "remote", "index.html")
BASE = "http://justscope-fixture.test"
SIZES = ["1366x768", "1920x1080", "820x1180"]
LANGS = ["en", "cs"]

# Overlaps that are the design, each with its reason. Matched on the two elements' keys (see JS key()): a rule
# applies when one key starts with a and the other with b (either order).
ALLOWLIST = [
    ("#picbox", "#picbox", "Badges, countdown, loupe tag, overview box and the phone's banner are drawn over the live "
                           "picture on purpose (as on the phone); they are pointer-events:none, the picture keeps its clicks."),
]

# ------------------------------------------------------------------------------------------------- fixture -------

LONG = {
    "en": {"framings": ["Moon 8SE", "Celestron NexStar 8SE + 25 mm Plössl, Moon terminator close-up", "Birding 20-60x spotting scope"],
           "configs": ["Night sky", "Jupiter with 2x Barlow and moons", "Deep-sky stacking 300 frames, dark frames on"],
           "message": "Hold still: Steady waits until the scope stops shaking",
           "error": "Storage almost full: 120 MB left. Photos may not be saved."},
    "cs": {"framings": ["Měsíc 8SE", "Celestron NexStar 8SE + okulár 25 mm Plössl, terminátor Měsíce zblízka", "Pozorování ptáků 20–60×"],
           "configs": ["Noční obloha", "Jupiter s 2× Barlowovou čočkou a měsíci", "Skládání hlubokého nebe 300 snímků, tmavé snímky zapnuté"],
           "message": "Držte v klidu: Klid čeká, až se dalekohled přestane chvět",
           "error": "Úložiště je téměř plné: zbývá 120 MB. Fotky se nemusí uložit."},
}


def base_state(lang):
    L = LONG[lang]
    return {
        "ready": True, "camera": True, "mode": "SINGLE", "timer": 0, "zoom": 1.0, "zoomMax": 10.0, "eyepieceRing": None,
        # E23 (RemoteBridge.state): a current phone always sends its mode, so every entry shows the header's switch.
        "scopeMode": "scope", "minZoom": 1.0, "lensZooms": None, "activeLens": "wide", "lensLocked": False,
        "focus": {"mode": "AUTO", "locked": False, "manualAvailable": True, "assistant": False, "position": 0.35, "text": "2.4 m"},
        "exposure": {"mode": "AUTO", "locked": False, "aeLocked": False, "lockAvailable": True, "ev": 0, "evMin": -12, "evMax": 12,
                     "evStep": 1 / 6, "manualAvailable": True, "iso": 400, "isoMin": 50, "isoMax": 3200, "ns": 8_000_000,
                     "nsMin": 100_000, "nsMax": 1_000_000_000, "shutterText": "1/125 s", "slowestNs": 0},
        "wb": {"locked": False, "manual": False, "mode": "AUTO", "lockAvailable": True, "manualAvailable": True, "kelvin": 5200,
               "temp": 5200, "tint": 0},
        "picture": {"haze": 0, "detail": 0, "edge": 0, "contrast": 0, "shadows": 0, "highlights": 0, "enhanced": True, "moreChanged": False},
        "shoot": {"burstShots": 10, "burstKeep": 3, "stackFrames": 12, "luckyTarget": "MOON", "raw": False, "rawAvailable": True,
                  "videoStabilization": False, "fastShutter": False, "highSpeedBurst": False, "preCapture": 0.0, "moreChanged": False},
        "options": {"peaking": False, "exposureWarnings": False, "nightMode": False, "tapMode": "FOCUS_EXPOSURE", "screenOff": False,
                    "brightView": 0, "powerSaver": False, "powerThreshold": 50, "powerMode": "automatic", "screenDark": False},
        "choices": {"slowest": [0, 4_000_000, 2_000_000, 1_000_000], "stackFrames": [12, 50, 100, 200, 300],
                    # preRoll (J11): the phone sends it since 2026-12-30; without it the page's render threw and every
                    # entry showed the pairing screen (found 2026-12-31).
                    "preCapture": [0.0, 0.5, 1.0, 1.5, 2.0], "preRoll": [0, 5, 10, 20, 30], "fps": [10, 15, 30], "burstShots": [5, 30], "brightMax": 4,
                    "powerThresholds": [0, 10, 15, 20, 25, 30, 40, 50], "powerLevel": 50, "kelvin": [2500, 10000], "tint": 50},
        "setups": {"framings": L["framings"], "configs": L["configs"], "framingInUse": None, "configInUse": None,
                   "quick": L["configs"], "pinned": [], "changed": False, "scopeMode": "scope",
                   "modes": {n: "scope" for n in L["configs"]}},
        "readout": {"iso": 400, "shutter": "1/125 s"},
        "repeat": {"on": False, "every": 10, "shots": 30, "minutes": 0, "battery": 0, "timelapse": True, "trails": False, "fps": 30},
        "trigger": {"sensitivity": "OFF", "armed": False},
        "running": False, "waitingSteady": False, "capturing": False, "pendingSaves": 0, "shake": "STILL", "battery": 78,
        "warnings": [], "loupe": {"on": False, "x": 0.5, "y": 0.5}, "lang": lang,
        **({"theme": THEME_STATE} if THEME_STATE else {}),
    }


# ------------------------------------------------------------------------------------------------- themes --------
# The ready-made themes (Design/Themes.md; the values of Themes.kt ThemeCatalog), for --theme: the state then carries
# "theme" in the shape of ThemeRemote.json, and the page applies it as CSS variables. None = the page's own default.
READY_THEMES = {
    "standard": ("Standard", ["#000000", "#1C1C1E", "#FFFFFF", "#B8B8C0", "#7CB4FF", "#FFCC00", "#FF9F0A", "#FF6961"], 100, False),
    "highContrast": ("High contrast", ["#000000", "#000000", "#FFFFFF", "#FFFFFF", "#FFFFFF", "#FFE000", "#FF9F0A", "#FF6961"], 115, True),
    "daylight": ("Daylight", ["#F2F2F7", "#FFFFFF", "#000000", "#3A3A3C", "#0040C0", "#B85C00", "#A04000", "#C00000"], 100, False),
    "night": ("Night", ["#000000", "#000000", "#FF3B30", "#E0564A", "#FF453A", "#FF6A50", "#FF453A", "#FF453A"], 100, False),
}
THEME_STATE = None


def _lum(hexc):
    def ch(v):
        c = v / 255
        return c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = (int(hexc[i:i + 2], 16) for i in (1, 3, 5))
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def _contrast(a, b):
    la, lb = _lum(a), _lum(b)
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def theme_state(tid):
    """The state's "theme" for a ready-made theme, as ThemeRemote.json builds it on the phone."""
    name, roles, size, bold = READY_THEMES[tid]
    keys = ["background", "panel", "text", "dimText", "action", "on", "warning", "error"]
    r = dict(zip(keys, roles))
    on = lambda fill: "#000000" if _contrast("#000000", fill) >= _contrast("#FFFFFF", fill) else "#FFFFFF"
    p, t = r["panel"], r["text"]
    mix = "#" + "".join("%02X" % round(int(p[i:i + 2], 16) + (int(t[i:i + 2], 16) - int(p[i:i + 2], 16)) * 0.12) for i in (1, 3, 5))
    r.update(onAction=on(r["action"]), onOn=on(r["on"]), onError=on(r["error"]), onWarning=on(r["warning"]), panel2=mix)
    # "good" (Themes.kt ThemeGood): the outline of the Scope / No scope part that is on; Night and a green that would not
    # stand out (under 3:1 on panel or background) use On.
    green = "#1E7B34" if _lum(r["background"]) > 0.5 else "#30D158"
    stands = _contrast(green, r["panel"]) >= 3.0 and _contrast(green, r["background"]) >= 3.0
    r["good"] = r["on"] if tid == "night" or not stands else green
    return {"id": tid, "name": name, "roles": r, "textSize": size, "bold": bold, "light": _lum(r["background"]) > 0.5,
            "list": [{"id": k, "name": v[0]} for k, v in READY_THEMES.items()]}


def merge(d, ch):
    for k, v in ch.items():
        if isinstance(v, dict) and isinstance(d.get(k), dict):
            merge(d[k], v)
        else:
            d[k] = v
    return d


def photos_json(lang):
    rnd = random.Random(20261225)
    kinds = ["Single", "Single", "Burst", "Stack", "Lucky", "StarTrails", "Video", "Timelapse"]
    sessions = ["Moon 2026-12-24", "Jupiter and moons, back garden", "Pozorování z chaty Kvilda"]
    now = int(time.time() * 1000)
    out = []
    for i in range(24):
        k = kinds[i % len(kinds)]
        p = {"id": 1000 + i, "name": f"justScope_2026-12-{24 - i // 12:02d}_21{i:02d}_{sessions[i % 3].split()[0]}_{k}_{i + 1:03d}",
             "taken": now - i * 3_600_000, "w": 3000, "h": 4000, "raw": i % 9 == 4, "flagged": i % 5 == 0, "rejected": i % 7 == 3,
             "edited": i % 6 == 2, "hasRaw": i % 4 == 1, "kind": k, "indexed": True, "session": sessions[i % 3],
             "framing": LONG[lang]["framings"][i % 3], "config": LONG[lang]["configs"][i % 3],
             "exposureNs": rnd.choice([1_000_000, 8_000_000, 125_000_000, 2_000_000_000]), "iso": rnd.choice([100, 400, 1600]),
             "zoom": rnd.choice([1.0, 2.5, 6.0]), "hasLocation": i % 3 != 2}
        if p["hasLocation"]:
            p["km"] = round(rnd.random() * 20, 1)
            p["heading"] = rnd.randrange(360)
            p["elevation"] = rnd.randrange(-10, 60)
            p["aimScope"] = i % 2 == 0
        if i % 4 == 0:
            p["text"] = "Seeing 3/5, slight haze" if lang == "en" else "Seeing 3/5, mírný opar"
        out.append(p)
    return {"photos": out, "total": len(out), "hereKnown": True, "indexing": {"done": 24, "total": 24}}


def make_jpeg(w, h, seed):
    rnd = random.Random(seed)
    im = Image.new("RGB", (w, h), (18, 20, 28))
    d = ImageDraw.Draw(im)
    d.ellipse((w * .2, h * .25, w * .8, h * .25 + w * .6), fill=(200, 196, 180))  # a moon
    for _ in range(60):
        x, y = rnd.randrange(w), rnd.randrange(h)
        d.point((x, y), fill=(255, 255, 255))
    b = io.BytesIO()
    im.save(b, "JPEG", quality=70)
    return b.getvalue()


FRAME = make_jpeg(600, 800, 1)
THUMB = make_jpeg(160, 160, 2)


# ------------------------------------------------------------------------------------------------- entries -------
# Each entry: id, what it is, how it is reached (for the report and Design/Layout-Matrix.md), the state change,
# the browser storage it starts with, and the page actions after loading.

def tab(t):
    return {"js-tab": t}


ENTRIES = [
    dict(id="WEB-PAIR", what="Pairing screen (6-digit code form)", reach="/api/state answers 401", paired=False),
    dict(id="WEB-PAIR-WRONG", what="Pairing screen after a wrong code", reach="type 123456, Connect; /api/pair answers WRONG_CODE",
         paired=False, actions=[("fill", "#code", "123456"), ("click", "#pairbtn")]),
    dict(id="WEB-TAB-FOCUS", what="Main screen, Focus tab", reach="tab Focus", storage=tab("focus")),
    dict(id="WEB-TAB-EXPOSURE", what="Exposure tab, Auto", reach="tab Exposure", storage=tab("exposure")),
    dict(id="WEB-TAB-EXPOSURE-MANUAL", what="Exposure tab, Manual (ISO and shutter sliders)", reach="tab Exposure, phone in Manual",
         storage=tab("exposure"), state={"exposure": {"mode": "MANUAL", "locked": True}}),
    dict(id="WEB-TAB-COLOUR", what="Colour tab, white balance Manual (Temp, Tint) and picture sliders", reach="tab Colour, WB Manual",
         storage=tab("colour"), state={"wb": {"mode": "MANUAL", "manual": True, "locked": True}, "picture": {"moreChanged": True, "haze": 2}}),
    dict(id="WEB-TAB-ZOOM", what="Zoom tab with an eyepiece ring seen off-centre", reach="tab Zoom, eyepieceRing with side",
         storage=tab("zoom"), state={"zoom": 3.4, "eyepieceRing": {"fitZoom": 2.3, "offsetX": 0.1, "offsetY": 0.0,
                                                                 "meteringCorrection": 0.5, "side": "RIGHT"}}),
    dict(id="WEB-TAB-SHOOT", what="Shoot tab, Repeat running (status line), motion trigger armed", reach="tab Shoot, repeat.status",
         storage=tab("shoot"), state={"repeat": {"on": True, "every": 7, "shots": 120, "status": {"taken": 4, "total": 120, "next": 7, "battery": 64}},
                                     "running": True, "trigger": {"sensitivity": "MED", "armed": True, "state": "ARMED"}}),
    dict(id="WEB-TAB-MORE", what="More… tab (Lucky, Stack, Burst, RAW, options, screen, power saver)", reach="tab More…",
         storage=tab("more"), state={"shoot": {"moreChanged": True, "rawAvailable": False}}),
    dict(id="WEB-TAB-SETUPS", what="Settings tab: quick choice with pins, framings, configurations (long names)", reach="tab Settings",
         storage=tab("setups"), state="setups"),
    # E23 Scope / No scope: the header switch in No scope, the lens buttons, a one-lens phone, the mode's presets and
    # All settings under two headings.
    dict(id="WEB-NOSCOPE-ZOOM", what="No scope: switch, Zoom tab with lens buttons 0.5× 1× 5×, no Fit to eyepiece",
         reach="tab Zoom, state scopeMode noScope, lensZooms", storage=tab("zoom"),
         state={"scopeMode": "noScope", "minZoom": 0.5, "zoomMax": 30.0, "zoom": 5.0, "lensZooms": [0.5, 1.0, 5.0],
                "activeLens": "telephoto"}),
    dict(id="WEB-NOSCOPE-ZOOM-LOCKED", what="No scope: lens buttons greyed during a run", reach="state noScope, running, lensLocked",
         storage=tab("zoom"), state={"scopeMode": "noScope", "minZoom": 0.5, "zoomMax": 30.0, "lensZooms": [0.5, 1.0, 5.0],
                                     "running": True, "lensLocked": True, "mode": "STACK", "progress": "4/12"}),
    # Build 13 phone hold: the camera phone held sideways / upside down in No scope (state hold): the picture and its
    # overlay turn upright and the box takes the turned shape; nothing else moves.
    dict(id="WEB-NOSCOPE-HOLD-SIDEWAYS", what="No scope, camera phone held sideways (hold 0): picture turned upright, box 4:3",
         reach="state noScope, hold 0", storage=tab("shoot"), state={"scopeMode": "noScope", "hold": 0}),
    dict(id="WEB-NOSCOPE-HOLD-UPSIDE-DOWN", what="No scope, camera phone upside down (hold 270): picture turned round",
         reach="state noScope, hold 270", storage=tab("shoot"), state={"scopeMode": "noScope", "hold": 270}),
    dict(id="WEB-SCOPE-AUTO", what="Scope: More… with Aspect ratio Auto (Scope's default) first", reach="tab More…, aspectRatio auto",
         storage=tab("more"), state={"aspectRatio": "auto"}),
    dict(id="WEB-NOSCOPE-ONE-LENS", what="No scope on a one-lens phone: the note, no lens buttons", reach="state noScope, lensZooms null",
         storage=tab("zoom"), state={"scopeMode": "noScope", "zoomMax": 8.0}),
    dict(id="WEB-NOSCOPE-PRESETS", what="No scope: the shutter's preset list (title names the mode)", reach="state noScope, right-click the shutter",
         storage=tab("focus"), state="noscope-setups", actions=[("rclick", "#shutter")]),
    dict(id="WEB-NOSCOPE-SETUPS", what="No scope: Settings tab, configurations under two headings", reach="tab Settings, state noScope",
         storage=tab("setups"), state="noscope-setups"),
    dict(id="WEB-STATE-BUSY", what="Video recording, trigger armed, heat/storage/battery warnings, phone error banner",
         reach="state: VIDEO, recordingSeconds, warnings, error", storage=tab("focus"), state="busy"),
    dict(id="WEB-STATE-COUNTDOWN", what="Timer countdown over the picture, Steady waiting badge", reach="state: countdown 5, waitingSteady",
         storage=tab("focus"), state={"countdown": 5, "timer": 5, "waitingSteady": True, "shake": "SETTLING"}),
    dict(id="WEB-STATE-LOUPE", what="Loupe on (yellow frame, Loupe 4× tag, overview box), focus locked (Unlock)",
         reach="state: loupe.on, focus.locked", storage=tab("focus"),
         state={"loupe": {"on": True, "x": 0.8, "y": 0.2}, "focus": {"locked": True}}),
    dict(id="WEB-STATE-NOCAMERA", what="Camera not open on the phone (banner, shutter disabled)", reach="state: camera false",
         storage=tab("focus"), state={"camera": False, "ready": False}),
    dict(id="WEB-STATE-HOLDHINT", what="First connection: press-and-hold hint line", reach="fresh browser storage (js-hold-hint unset)",
         storage={"js-tab": "focus", "js-hold-hint": None}),
    dict(id="WEB-STATE-LASTPHOTO", what="Last photo thumbnail and Open/Download row", reach="state: photo 7", storage=tab("shoot"),
         state={"photo": 7}),
    dict(id="WEB-STATE-HOLDMENU", what="Last photo's hold menu (Delete, Flag, Reject, Download)", reach="state photo 7, right-click the thumbnail",
         storage=tab("shoot"), state={"photo": 7}, actions=[("rclick", "#thumb")]),
    dict(id="WEB-STATE-TOAST", what="Toast message (phone refused a command)", reach="click the shutter; /api/cmd answers 409 BUSY",
         storage=tab("focus"), cmd_status=409, actions=[("click", "#shutter")]),
    dict(id="WEB-PHOTOVIEW", what="Last photo opened (Whole photo / 100 % / Download)", reach="state photo 7, click Open",
         storage=tab("shoot"), state={"photo": 7}, actions=[("click", "#openPhoto")]),
    dict(id="WEB-PHOTOS-GRID", what="Photos view: grid of the phone's justScope photos", reach="click Photos", storage=tab("focus"),
         actions=[("click", "#photosBtn")]),
    dict(id="WEB-PHOTOS-SELECT", what="Photos view, select mode with 3 chosen (bar with all actions)",
         reach="Photos, right-click a tile, click two more", storage=tab("focus"),
         actions=[("click", "#photosBtn"), ("rclick", ".phTile:nth-child(1)"), ("click", ".phTile:nth-child(2)"), ("click", ".phTile:nth-child(3)")]),
    dict(id="WEB-PHOTOS-FILTER", what="Photos view, Search and filter panel open (scrim)", reach="Photos, Search and filter…",
         storage=tab("focus"), actions=[("click", "#photosBtn"), ("click", "#phFilterBtn")]),
    dict(id="WEB-PHOTOS-FILTER-ALL", what="Filter panel with every section opened", reach="Photos, Search and filter…, open each closed section",
         storage=tab("focus"), actions=[("click", "#photosBtn"), ("click", "#phFilterBtn"), ("openSections",)]),
    dict(id="WEB-PHOTOS-FILTERED", what="Photos view filtered (Filtered: x of y bar)", reach="saved filter: Flagged",
         storage={"js-tab": "focus", "js-photos-filter": json.dumps({"marks": ["FLAGGED"]})}, actions=[("click", "#photosBtn")]),
    dict(id="WEB-PHOTOS-VIEW", what="Photos view, one photo opened", reach="Photos, click a tile", storage=tab("focus"),
         actions=[("click", "#photosBtn"), ("click", ".phTile:nth-child(2)")]),
    dict(id="WEB-PHOTOS-COMPARE", what="Photos compare, 3 photos", reach="Photos, choose 3, Compare", storage=tab("focus"),
         actions=[("click", "#photosBtn"), ("rclick", ".phTile:nth-child(1)"), ("click", ".phTile:nth-child(2)"),
                  ("click", ".phTile:nth-child(3)"), ("click", "#phCmpBtn")]),
    dict(id="WEB-PHOTOS-COMPARE4", what="Photos compare, 4 photos (2 x 2)", reach="Photos, choose 4, Compare", storage=tab("focus"),
         actions=[("click", "#photosBtn"), ("rclick", ".phTile:nth-child(1)"), ("click", ".phTile:nth-child(2)"),
                  ("click", ".phTile:nth-child(3)"), ("click", ".phTile:nth-child(4)"), ("click", "#phCmpBtn")]),
]


def entry_state(e, lang):
    s = base_state(lang)
    ch = e.get("state")
    L = LONG[lang]
    if ch == "setups":
        merge(s, {"setups": {"framingInUse": L["framings"][1], "configInUse": L["configs"][2], "pinned": [L["configs"][0], L["configs"][2]],
                             "changed": True}})
    elif ch == "noscope-setups":
        # Two configurations of each mode (the long names), No scope current; ready-made No scope scenes in the list.
        modes = {n: ("noScope" if i % 2 else "scope") for i, n in enumerate(L["configs"])}
        modes.update({"Portrait": "noScope", "Night (no scope)": "noScope"})
        merge(s, {"scopeMode": "noScope", "minZoom": 0.5, "zoomMax": 30.0, "lensZooms": [0.5, 1.0, 5.0],
                  "setups": {"scopeMode": "noScope", "modes": modes, "configs": L["configs"] + ["Portrait", "Night (no scope)"],
                             "readyMade": {"Portrait": "nsPortrait", "Night (no scope)": "nsNight"},
                             "quick": ["Portrait", "Night (no scope)", L["configs"][1]],
                             "presets": [{"name": "Portrait", "source": "readyMade"}, {"name": "Night (no scope)", "source": "readyMade"},
                                         {"name": L["configs"][1], "source": "recent"}]}})
    elif ch == "busy":
        merge(s, {"mode": "VIDEO", "running": True, "recordingSeconds": 75, "pendingSaves": 2, "shake": "SHAKING", "battery": 9,
                  "trigger": {"sensitivity": "HIGH", "armed": True, "state": "ARMED"}, "error": L["error"],
                  "warnings": [{"kind": "HEAT", "level": "RED"}, {"kind": "STORAGE", "level": "YELLOW"},
                               {"kind": "BATTERY", "level": "RED", "value": 9}],
                  "options": {"exposureWarnings": True}, "exposure": {"aeLocked": True, "locked": True}})
    elif isinstance(ch, dict):
        merge(s, copy.deepcopy(ch))
    return s


# ---------------------------------------------------------------------------------------------- page checks -------

CHECK_JS = r"""
(allow) => {
  const vw = innerWidth, vh = innerHeight, out = [];
  const cs = el => getComputedStyle(el);
  const pathKey = el => {
    const parts = [];
    for (let e = el; e && e !== document.body; e = e.parentElement) {
      if (e.id) { parts.unshift("#" + e.id); break; }
      const sib = e.parentElement ? [...e.parentElement.children].filter(c => c.tagName === e.tagName) : [e];
      parts.unshift(e.tagName.toLowerCase() + (sib.length > 1 ? ":nth-of-type(" + (sib.indexOf(e) + 1) + ")" : ""));
    }
    return parts.join(" > ");
  };
  const shown = el => {
    for (let a = el; a && a !== document.documentElement; a = a.parentElement) {
      const s = cs(a);
      if (s.display === "none" || s.visibility === "hidden" || s.visibility === "collapse" || +s.opacity < 0.05) return false;
      if (a.getAttribute("aria-hidden") === "true") return false;   // e.g. the closed filter panel, slid off screen
    }
    return true;
  };
  const clipsX = s => s.overflowX !== "visible", clipsY = s => s.overflowY !== "visible";
  const scrolls = v => v === "auto" || v === "scroll";
  // The part of r inside every clipping ancestor. throughScroll: boxes that scroll that way do not count (what they
  // hide can be scrolled into view), so the result is where the content is, not only what shows now. The page itself
  // scrolls vertically, so the window's bottom never clips.
  const visibleRect = (el, r, throughScroll) => {
    let x0 = r.left, y0 = r.top, x1 = r.right, y1 = r.bottom;
    for (let a = el.parentElement; a && a !== document.documentElement && a !== document.body; a = a.parentElement) {
      const s = cs(a); if (!clipsX(s) && !clipsY(s)) continue;
      const q = a.getBoundingClientRect();
      if (clipsX(s) && !(throughScroll && scrolls(s.overflowX))) { x0 = Math.max(x0, q.left); x1 = Math.min(x1, q.right); }
      if (clipsY(s) && !(throughScroll && scrolls(s.overflowY))) { y0 = Math.max(y0, q.top); y1 = Math.min(y1, q.bottom); }
    }
    return { left: x0, top: y0, right: x1, bottom: y1, width: x1 - x0, height: y1 - y0 };
  };
  // Layers: the nearest fixed-position ancestor (an overlay) or the page. Order = z-index, then document order.
  const order = [...document.querySelectorAll("*")];
  const idx = new Map(order.map((e, i) => [e, i]));
  const layerOf = el => { for (let a = el; a; a = a.parentElement) if (a !== document.documentElement && cs(a).position === "fixed") return a; return document.body; };
  const zOf = l => l === document.body ? -1 : (parseInt(cs(l).zIndex) || 0);
  const above = (l1, l2) => zOf(l1) > zOf(l2) || (zOf(l1) === zOf(l2) && idx.get(l1) > idx.get(l2));
  const layers = order.filter(e => e !== document.documentElement && cs(e).position === "fixed" && shown(e)).map(l => [l, l.getBoundingClientRect()])
    .filter(([l, r]) => r.width > 1 && r.height > 1);
  const scrollBoxOf = el => { for (let a = el.parentElement; a && a !== document.body; a = a.parentElement) { const s = cs(a); if (scrolls(s.overflowY) || scrolls(s.overflowX)) return a; } return document.body; };
  // Covered by an overlay above the element's layer (tested at its centre; content scrolled out of view is tested
  // where its scroll box is, kept inside the window).
  const covered = (el, r) => {
    if (!(r.width >= 1 && r.height >= 1)) { const sb = scrollBoxOf(el); r = sb === document.body ? { left: 0, top: 0, right: vw, bottom: vh } : sb.getBoundingClientRect(); }
    const L = layerOf(el), cx = Math.min(vw - 1, Math.max(1, (r.left + r.right) / 2)), cy = Math.min(vh - 1, Math.max(1, (r.top + r.bottom) / 2));
    return layers.some(([l, q]) => l !== L && !l.contains(el) && above(l, L) && cx >= q.left && cx <= q.right && cy >= q.top && cy <= q.bottom);
  };
  // The boxes of an element's own text, one per line (a wrapped inline span's union box would cover its neighbours).
  const lineRects = el => {
    const out = [];
    for (const n of el.childNodes) {
      if (n.nodeType !== 3 || !n.textContent.trim()) continue;
      const rg = document.createRange(); rg.selectNodeContents(n);
      for (const q of rg.getClientRects()) if (q.width >= 0.5 && q.height >= 0.5) out.push(q);
    }
    return out;
  };
  const textRect = el => {
    const ls = lineRects(el); if (!ls.length) return null;
    const x0 = Math.min(...ls.map(q => q.left)), y0 = Math.min(...ls.map(q => q.top)), x1 = Math.max(...ls.map(q => q.right)), y1 = Math.max(...ls.map(q => q.bottom));
    return { left: x0, top: y0, right: x1, bottom: y1, width: x1 - x0, height: y1 - y0 };
  };
  const INTER = "button, input:not([type=hidden]), select, textarea, a[href], .phTile, #picbox, #thumb";
  const isInter = el => el.matches(INTER);
  const disabledOf = el => { for (let a = el; a; a = a.parentElement) if (a.disabled) return true; return false; };
  // Items: controls (their box) and elements with their own text (the text's box).
  const items = [];
  for (const el of order) {
    if (el === document.documentElement || el === document.body || ["SCRIPT", "STYLE", "OPTION", "HEAD", "TITLE", "META"].includes(el.tagName)) continue;
    if (!shown(el)) continue;
    const inter = isInter(el);
    const tr = inter ? null : textRect(el);
    if (!inter && !tr) continue;
    const r = inter ? el.getBoundingClientRect() : tr;
    if (r.width < 0.5 || r.height < 0.5) continue;
    const v = visibleRect(el, r, true), sv = visibleRect(el, r, false);
    if (v.width < 1 || v.height < 1) continue;
    if (Math.min(v.right, vw) - Math.max(v.left, 0) < 1) continue;   // wholly off the window's side (slid away)
    if (covered(el, sv)) continue;
    const ok = q => q.width >= 1 && q.height >= 1;
    const lines = inter ? [r] : lineRects(el);
    items.push({ el, inter, r, v, sv, sc: scrollBoxOf(el), parts: lines.map(q => visibleRect(el, q, true)).filter(ok),
                 sparts: lines.map(q => visibleRect(el, q, false)).filter(ok), key: pathKey(el), text: (el.innerText || el.value || el.title || el.getAttribute("aria-label") || "").trim().slice(0, 60), layer: layerOf(el) });
  }
  const allowed = (a, b) => allow.some(([p, q]) => (a.startsWith(p) && b.startsWith(q)) || (a.startsWith(q) && b.startsWith(p)));
  const name = it => it.key + (it.text ? " “" + it.text + "”" : "");
  const box = r => [Math.round(r.left), Math.round(r.top), Math.round(r.width), Math.round(r.height)];
  const mbox = it => box(it.sv.width >= 1 && it.sv.height >= 1 ? it.sv : it.v);
  // a: overlap
  for (let i = 0; i < items.length; i++) for (let j = i + 1; j < items.length; j++) {
    const A = items[i], B = items[j];
    if (A.layer !== B.layer || A.el.contains(B.el) || B.el.contains(A.el)) continue;
    let w = 0, h = 0;
    // In the same scroll box: wherever they are in it; otherwise only where both show now.
    const same = A.sc === B.sc, PA = same ? A.parts : A.sparts, PB = same ? B.parts : B.sparts;
    for (const p of PA) for (const q of PB) {
      const ww = Math.min(p.right, q.right) - Math.max(p.left, q.left), hh = Math.min(p.bottom, q.bottom) - Math.max(p.top, q.top);
      if (ww >= 2 && hh >= 2 && ww * hh > w * h) { w = ww; h = hh; }
    }
    if (w < 2 || h < 2) continue;
    if (allowed(A.key, B.key)) continue;
    out.push({ check: "a-overlap", level: "FAIL", key: A.key + " ⟷ " + B.key, detail: `${name(A)} overlaps ${name(B)} by ${Math.round(w)}×${Math.round(h)} px`, boxes: [mbox(A), mbox(B)] });
  }
  // b: clipped text
  const clipped = new Set();
  for (const it of items) {
    const el = it.el, s = cs(el);
    if (["INPUT", "SELECT", "TEXTAREA", "IMG", "CANVAS"].includes(el.tagName) || el.matches(".phTile, #picbox")) continue;
    const hasText = (el.innerText || "").trim().length > 0;
    if (!hasText) continue;
    let why = null;
    const ownClipX = s.overflowX !== "visible" || s.textOverflow === "ellipsis";
    if (ownClipX && !scrolls(s.overflowX) && el.scrollWidth > el.clientWidth + 1) why = `text ${el.scrollWidth} px wide in a ${el.clientWidth} px box (${s.textOverflow === "ellipsis" ? "ends in …" : "cut"})`;
    else if (clipsY(s) && !scrolls(s.overflowY) && el.scrollHeight > el.clientHeight + 1) why = `text ${el.scrollHeight} px tall in a ${el.clientHeight} px box`;
    else {
      const tr = it.inter ? textRect(el) || it.r : it.r;
      const v = visibleRect(el, tr, true);   // scroll boxes only hide what scrolls into view
      if (tr.right > vw + 1 || tr.left < -1) why = `text reaches ${Math.round(tr.left)}–${Math.round(tr.right)} px, outside the ${vw} px window`;
      else if (v.width < tr.width - 1 || v.height < tr.height - 1)
        why = `text ${Math.round(tr.width)}×${Math.round(tr.height)} px, ${Math.round(Math.max(0, v.width))}×${Math.round(Math.max(0, v.height))} px of it visible (cut by a parent)`;
    }
    if (!why) continue;
    // A name cut with … whose full text is in the tooltip (user-chosen names of any length): noted, not failed.
    const titled = s.textOverflow === "ellipsis" && el.title && el.innerText && el.title.length >= el.title.trim().length && (el.innerText.includes(el.title) || el.title.includes(el.innerText.replace(/[\s·].*$/, "")));
    clipped.add(it.key);
    out.push({ check: "b-clip", level: titled ? "WARN" : "FAIL", key: it.key, detail: name(it) + ": " + why + (titled ? " (full name in the tooltip)" : ""), boxes: [mbox(it)] });
  }
  const dw = document.documentElement.scrollWidth;
  if (dw > vw + 1) out.push({ check: "b-clip", level: "FAIL", key: "document", detail: `the page is ${dw} px wide in a ${vw} px window: it scrolls sideways`, boxes: [] });
  // c: tiny scroll box
  const ints = []; items.forEach(it => { if (it.sv.width >= 1 && it.sv.height >= 1) ints.push([Math.max(0, it.sv.top), Math.min(vh, it.sv.bottom)]); });
  document.querySelectorAll("img, canvas").forEach(e => { if (!shown(e)) return; const r = e.getBoundingClientRect(); if (r.width > 1 && r.height > 1 && !covered(e, r)) ints.push([Math.max(0, r.top), Math.min(vh, r.bottom)]); });
  const used = iv => { const s = iv.filter(([a, b]) => b > a).sort((x, y) => x[0] - y[0]); let tot = 0, cur = null; for (const [a, b] of s) { if (!cur || a > cur[1]) { if (cur) tot += cur[1] - cur[0]; cur = [a, b]; } else cur[1] = Math.max(cur[1], b); } if (cur) tot += cur[1] - cur[0]; return tot; };
  const free = 1 - used(ints) / vh;
  for (const el of order) {
    if (el === document.documentElement || el === document.body || !shown(el)) continue;
    const s = cs(el);
    if (!scrolls(s.overflowY) && !scrolls(s.overflowX)) continue;
    const r = el.getBoundingClientRect(); if (r.height < 1 || r.width < 1 || covered(el, r)) continue;
    // A panel that scrolls sideways hides the ends of its rows (b, as text cut).
    if (scrolls(s.overflowX) && el.scrollWidth > el.clientWidth + 1 && el.tagName !== "IMG" && !el.matches("#photoview .scroll, #phView .scroll"))
      out.push({ check: "b-clip", level: "FAIL", key: pathKey(el), detail: `${pathKey(el)} scrolls sideways: content ${el.scrollWidth} px in ${el.clientWidth} px`, boxes: [box(r)] });
    if (!scrolls(s.overflowY) || el.scrollHeight <= el.clientHeight + 1) continue;
    const share = el.clientHeight / el.scrollHeight;
    const line = `${pathKey(el)}: shows ${el.clientHeight} of ${el.scrollHeight} px (${Math.round(share * 100)} %), window ${Math.round(free * 100)} % free`;
    if (share < 0.4 && free >= 0.4) out.push({ check: "c-tiny-scroll", level: "FAIL", key: pathKey(el), detail: line, boxes: [box(r)] });
  }
  // d: small controls
  const small = [], tiny = [];
  for (const it of items) {
    if (!it.inter || disabledOf(it.el) || it.el.matches("#picbox")) continue;
    const m = Math.min(it.r.width, it.r.height);
    if (m < 24) tiny.push(`${name(it)} ${Math.round(it.r.width)}×${Math.round(it.r.height)}`);
    else if (m < 44) small.push(`${name(it)} ${Math.round(it.r.width)}×${Math.round(it.r.height)}`);
  }
  if (tiny.length) out.push({ check: "d-small", level: "WARN", key: "controls<24", detail: `${tiny.length} controls under 24 px: ` + tiny.slice(0, 8).join("; ") + (tiny.length > 8 ? "; …" : ""), boxes: [] });
  if (small.length) out.push({ check: "d-small", level: "WARN", key: "controls<44", detail: `${small.length} controls under 44 px (over 24): ` + small.slice(0, 8).join("; ") + (small.length > 8 ? "; …" : ""), boxes: [] });
  // f: contrast
  const parse = c => { const m = c.match(/rgba?\(([^)]+)\)/); if (!m) return null; const p = m[1].split(/[ ,\/]+/).filter(Boolean).map(Number); return [p[0], p[1], p[2], p.length > 3 ? p[3] : 1]; };
  const lum = ([r, g, b]) => { const f = v => { v /= 255; return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4); }; return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b); };
  const blend = (top, bot) => { const a = top[3]; return [top[0] * a + bot[0] * (1 - a), top[1] * a + bot[1] * (1 - a), top[2] * a + bot[2] * (1 - a), 1]; };
  for (const it of items) {
    const el = it.el;
    if (disabledOf(el) || ["INPUT", "SELECT", "TEXTAREA", "IMG"].includes(el.tagName) || el.matches(".phTile, #picbox")) continue;
    if (!textRect(el)) continue;
    const s = cs(el); let fg = parse(s.color); if (!fg) continue;
    let alpha = fg[3], bgs = [], overPicture = false, opaque = null;
    for (let a = el; a; a = a.parentElement) {
      const q = cs(a);
      if (q.backgroundImage && q.backgroundImage !== "none") { overPicture = true; break; }
      const bg = parse(q.backgroundColor);
      if (bg && bg[3] > 0) { bgs.push(bg); if (bg[3] >= 0.999) { opaque = bg; break; } }
      if (a.id === "picbox" || a.id === "picwrap") { overPicture = true; break; }
      if (a === document.documentElement) break;
    }
    // Opacity between the text and the background that is drawn under it fades the text.
    for (let a = el; a && a !== document.documentElement; a = a.parentElement) { alpha *= +cs(a).opacity; if (opaque && cs(a).backgroundColor === `rgb(${opaque[0]}, ${opaque[1]}, ${opaque[2]})`) break; }
    if (overPicture && !opaque) continue;
    let bg = opaque || [0, 0, 0, 1];
    for (let k = bgs.length - 1; k >= 0; k--) if (bgs[k] !== opaque) bg = blend(bgs[k], bg);
    const fgc = blend([fg[0], fg[1], fg[2], alpha], bg);
    const L1 = lum(fgc), L2 = lum(bg), ratio = (Math.max(L1, L2) + 0.05) / (Math.min(L1, L2) + 0.05);
    const px = parseFloat(s.fontSize), bold = parseInt(s.fontWeight) >= 700, large = px >= 24 || (px >= 18.66 && bold);
    const need = large ? 3 : 4.5;
    if (ratio + 1e-6 < need) out.push({ check: "f-contrast", level: "FAIL", key: it.key, detail: `${name(it)}: contrast ${ratio.toFixed(2)}:1, needs ${need}:1 (text ${s.color} on rgb(${bg.slice(0, 3).map(Math.round).join(", ")}), ${px}px${bold ? " bold" : ""})`, boxes: [mbox(it)] });
  }
  return { findings: out, clipped: [...clipped], items: items.length, free: Math.round(free * 100) };
}
"""

MARK_JS = r"""
(boxes) => {
  document.querySelectorAll(".lmx-mark").forEach(e => e.remove());
  boxes.forEach(([x, y, w, h]) => { const d = document.createElement("div"); d.className = "lmx-mark";
    d.style.cssText = `position:fixed;left:${x - 2}px;top:${y - 2}px;width:${w + 4}px;height:${h + 4}px;border:2px dashed #ff2d55;z-index:2147483647;pointer-events:none;box-sizing:border-box`;
    document.body.appendChild(d); });
}
"""


# ------------------------------------------------------------------------------------------------- running -------

async def run_entry(browser, e, size, lang, out_dir):
    w, h = map(int, size.split("x"))
    ctx = await browser.new_context(viewport={"width": w, "height": h}, locale="cs-CZ" if lang == "cs" else "en-US")
    st = {"state": entry_state(e, lang), "paired": e.get("paired", True), "frames": 0}
    page_html = open(PAGE, encoding="utf-8").read()
    if lang == "cs":
        page_html = page_html.replace('<html lang="en">', '<html lang="cs">', 1)
    photos = photos_json(lang)

    async def handle(route):
        u = urlparse(route.request.url)
        p, q = u.path, parse_qs(u.query)
        js = lambda obj, status=200: route.fulfill(status=status, content_type="application/json", body=json.dumps(obj))
        if p in ("/", "/index.html"):
            return await route.fulfill(status=200, content_type="text/html; charset=utf-8", body=page_html)
        if p == "/api/state":
            return await (js(st["state"]) if st["paired"] else js({"error": "UNPAIRED"}, 401))
        if p == "/api/pair":
            return await js({"error": "WRONG_CODE", "triesLeft": 2}, 401)
        if p == "/api/cmd":
            if e.get("cmd_status") == 409:
                return await js({"error": "BUSY"}, 409)
            return await js(st["state"])
        if p == "/api/logout":
            return await js({})
        if p == "/api/frame":
            st["frames"] += 1
            if st["frames"] == 1:
                return await route.fulfill(status=200, content_type="image/jpeg", body=FRAME,
                                           headers={"X-Frame-Seq": "1", "X-Region": "0,0,1,1"})
            await asyncio.sleep(1.5)   # as the phone's long poll: no new frame
            return await route.fulfill(status=204, body="")
        if p == "/api/photos":
            return await js(photos)
        if p == "/api/photos/thumb":
            return await route.fulfill(status=200, content_type="image/jpeg", body=THUMB)
        if p in ("/api/photos/file", "/api/photo"):
            return await route.fulfill(status=200, content_type="image/jpeg", body=FRAME)
        return await route.fulfill(status=404, body="")

    async def guarded(route):
        try:
            await handle(route)
        except Exception:
            pass   # the entry's page was closed while a long-poll answer was waiting: nothing to answer
    await ctx.route(BASE + "/**", guarded)
    storage = {"js-hold-hint": "1"}
    storage.update(e.get("storage", {}))
    await ctx.add_init_script("(() => { if (sessionStorage.getItem('lmx')) return; sessionStorage.setItem('lmx', '1'); const s = %s;"
                              " for (const [k, v] of Object.entries(s)) { if (v === null) localStorage.removeItem(k); else localStorage.setItem(k, v); } })();"
                              % json.dumps(storage))
    page = await ctx.new_page()
    errors = []
    page.on("pageerror", lambda ex: errors.append(str(ex)))
    findings = []
    try:
        await page.goto(BASE + "/", wait_until="domcontentloaded")
        sel = "#app:not(.hidden)" if st["paired"] else "#pair:not(.hidden)"
        await page.wait_for_selector(sel, timeout=8000)
        await page.wait_for_timeout(700)   # state applied, first frame shown
        for a in e.get("actions", []):
            if a[0] == "fill":
                await page.fill(a[1], a[2])
            elif a[0] == "click":
                await page.click(a[1], timeout=5000)
            elif a[0] == "rclick":
                await page.click(a[1], button="right", timeout=5000)
            elif a[0] == "openSections":
                for _ in range(20):
                    n = await page.evaluate("""() => { const h = [...document.querySelectorAll('#phPanelBody h4')].find(x => x.textContent.endsWith('▸'));
                                               if (!h) return 0; h.click(); return 1; }""")
                    if not n:
                        break
            await page.wait_for_timeout(350)
        await page.wait_for_timeout(400)   # transitions (filter panel slides in 0.2 s)
        res = await page.evaluate(CHECK_JS, [list(x[:2]) for x in ALLOWLIST])
        findings = res["findings"]
        boxes = [b for f in findings if f["level"] == "FAIL" for b in f["boxes"]]
        if boxes:
            await page.evaluate(MARK_JS, boxes)
        shot = f"{e['id']}_{size}_{lang}.png"
        # The whole page when it scrolls and no overlay is open (a full-page shot draws fixed overlays only one window
        # tall, which would show the page under them); otherwise what the window shows.
        full = await page.evaluate("""() => document.documentElement.scrollHeight > innerHeight + 1 &&
            ![...document.querySelectorAll('#photos, #photoview, #phView, #phCmp, #phPanel.open')].some(e => getComputedStyle(e).display !== 'none' && !e.classList.contains('hidden'))""")
        await page.screenshot(path=os.path.join(out_dir, shot), full_page=full)
        meta = {"items": res["items"], "free": res["free"], "clipped": res["clipped"]}
    except Exception as ex:
        shot = f"{e['id']}_{size}_{lang}.png"
        try:
            await page.screenshot(path=os.path.join(out_dir, shot))
        except Exception:
            shot = None
        findings = [{"check": "run", "level": "FAIL", "key": "run", "detail": f"could not open the entry: {type(ex).__name__}: {ex}", "boxes": []}]
        meta = {"clipped": []}
    for er in errors:
        findings.append({"check": "page-error", "level": "FAIL", "key": "js", "detail": "JavaScript error on the page: " + er[:300], "boxes": []})
    await ctx.close()
    return {"entry": e["id"], "size": size, "lang": lang, "shot": shot, "findings": findings, **meta}


async def run_all(entries, sizes, langs, out_dir):
    async with async_playwright() as pw:
        browser = await pw.chromium.launch(channel="chrome", headless=True)
        sem = asyncio.Semaphore(6)

        async def one(e, size, lang):
            async with sem:
                return await run_entry(browser, e, size, lang, out_dir)
        results = await asyncio.gather(*[one(e, s, l) for e in entries for s in sizes for l in langs])
        await browser.close()
    return results


def czech_only(results):
    """e: text cut in Czech where the same element is whole in English (same entry and size)."""
    by = {(r["entry"], r["size"], r["lang"]): r for r in results}
    for r in results:
        if r["lang"] != "cs":
            continue
        en = by.get((r["entry"], r["size"], "en"))
        if not en:
            continue
        en_cut = set(en.get("clipped", []))
        for f in r["findings"]:
            if f["check"] == "b-clip" and f["key"] not in en_cut and f["key"] != "document":
                f["check"] = "e-czech-only"
                f["detail"] += " (whole in English)"


def write_report(results, entries, out_dir, seconds):
    fails = sum(1 for r in results for f in r["findings"] if f["level"] == "FAIL")
    warns = sum(1 for r in results for f in r["findings"] if f["level"] == "WARN")
    with open(os.path.join(out_dir, "results.json"), "w") as f:
        json.dump({"fails": fails, "warns": warns, "seconds": round(seconds, 1), "allowlist": ALLOWLIST,
                   "entries": [{k: e[k] for k in ("id", "what", "reach")} for e in entries],
                   "results": [{k: v for k, v in r.items() if k != "clipped"} for r in results]}, f, indent=1, ensure_ascii=False)
    E = html.escape
    rows = []
    for e in entries:
        rs = [r for r in results if r["entry"] == e["id"]]
        nf = sum(1 for r in rs for f in r["findings"] if f["level"] == "FAIL")
        verdict = "FAIL" if nf else "PASS"
        rows.append(f'<h2 id="{e["id"]}" class="{verdict}">{verdict} {E(e["id"])} – {E(e["what"])}</h2><p class="reach">Reached by: {E(e["reach"])}</p>')
        for r in rs:
            fl = "".join(f'<li class="{f["level"]}"><b>{f["level"]}</b> {E(f["check"])}: {E(f["detail"])}</li>'
                         for f in sorted(r["findings"], key=lambda f: (f["level"] != "FAIL", f["check"])))
            img = f'<a href="{E(r["shot"])}"><img src="{E(r["shot"])}" loading="lazy"></a>' if r["shot"] else ""
            v = "FAIL" if any(f["level"] == "FAIL" for f in r["findings"]) else "PASS"
            rows.append(f'<div class="cell"><h3 class="{v}">{v} {E(r["size"])} {E(r["lang"])}</h3>{img}<ul>{fl or "<li>no findings</li>"}</ul></div>')
    allow = "".join(f"<li><code>{E(a)}</code> ⟷ <code>{E(b)}</code>: {E(why)}</li>" for a, b, why in ALLOWLIST)
    toc = "".join(f'<li><a href="#{e["id"]}">{E(e["id"])}</a></li>' for e in entries)
    doc = f"""<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>Browser remote layout matrix</title><style>
body{{font:14px system-ui,sans-serif;margin:20px;background:#fafafa;color:#111}} .FAIL{{color:#b00020}} .PASS{{color:#0a7d27}} .WARN{{color:#8a5a00}}
.cell{{display:inline-block;vertical-align:top;width:31%;margin:0 1% 16px 0;background:#fff;border:1px solid #ddd;padding:8px}}
.cell img{{max-width:100%;max-height:420px;border:1px solid #ccc}} .reach{{color:#555}} li{{margin:2px 0}} ul{{padding-left:18px}}
</style></head><body><h1>Browser remote layout matrix: {"FAIL" if fails else "PASS"}</h1>
<p>{len(results)} screens ({len(entries)} entries × sizes × languages), {fails} FAIL, {warns} WARN, {seconds:.0f} s.
Checks: a-overlap, b-clip, c-tiny-scroll, d-small (warn), e-czech-only, f-contrast, page-error. Red dashed boxes in the screenshots mark FAILs.</p>
<h3>Allowlist</h3><ul>{allow}</ul><h3>Entries</h3><ul>{toc}</ul>{"".join(rows)}</body></html>"""
    with open(os.path.join(out_dir, "report.html"), "w", encoding="utf-8") as f:
        f.write(doc)
    return fails, warns


SELF_TEST_BAD = """<!DOCTYPE html><html><body style="margin:0;background:#000;color:#fff;font:14px sans-serif">
<button style="position:absolute;left:10px;top:10px;width:100px;height:50px">First</button>
<button style="position:absolute;left:60px;top:30px;width:100px;height:50px">Second</button>
<div style="position:absolute;left:10px;top:100px;width:60px;overflow:hidden;white-space:nowrap;text-overflow:ellipsis">A long label that is cut</div>
<div style="position:absolute;left:10px;top:130px;width:200px;height:40px;overflow-y:auto"><div style="height:600px">scroll content</div></div>
<div style="position:absolute;left:300px;top:100px;background:#888;color:#777;padding:4px">Low contrast</div>
<button style="position:absolute;left:300px;top:200px;width:20px;height:20px;padding:0">x</button>
</body></html>"""
SELF_TEST_GOOD = """<!DOCTYPE html><html><body style="margin:0;background:#000;color:#fff;font:14px sans-serif">
<button style="position:absolute;left:10px;top:10px;width:100px;height:50px">First</button>
<button style="position:absolute;left:120px;top:10px;width:100px;height:50px">Second</button>
<div style="position:absolute;left:10px;top:100px;width:300px;overflow:hidden;white-space:nowrap;text-overflow:ellipsis">A short label</div>
<div style="position:absolute;left:10px;top:130px;width:200px;height:400px;overflow-y:auto"><div style="height:600px">scroll content</div></div>
<div style="position:absolute;left:300px;top:100px;background:#1c1c1e;color:#fff;padding:4px">Good contrast</div>
</body></html>"""


async def self_test():
    """The checks themselves: each must fire on a page made with that defect and stay quiet on a clean one."""
    async with async_playwright() as pw:
        browser = await pw.chromium.launch(channel="chrome", headless=True)
        page = await browser.new_page(viewport={"width": 800, "height": 600})
        await page.set_content(SELF_TEST_BAD)
        bad = await page.evaluate(CHECK_JS, [])
        await page.set_content(SELF_TEST_GOOD)
        good = await page.evaluate(CHECK_JS, [])
        await browser.close()
    got = {(f["check"], f["level"]) for f in bad["findings"]}
    ok = True
    for want in [("a-overlap", "FAIL"), ("b-clip", "FAIL"), ("c-tiny-scroll", "FAIL"), ("f-contrast", "FAIL"), ("d-small", "WARN")]:
        hit = want in got
        ok &= hit
        print(("PASS" if hit else "FAIL") + f" self-test: {want[0]} fires on its defect")
    quiet = [f for f in good["findings"] if f["level"] == "FAIL"]
    ok &= not quiet
    print(("PASS" if not quiet else "FAIL") + " self-test: a clean page has no FAIL" + (f" ({quiet})" if quiet else ""))
    ok &= await hold_tap_check()
    return ok


async def hold_tap_check():
    """
    Build 13 phone hold: with the camera phone held each way (state hold, No scope) the page's box takes the turned
    shape and a click lands on the camera's own picture point: a click at 25 % across and 10 % down of the box as
    shown must send tap x, y = (0.25, 0.10) at 90, (0.10, 0.75) at 0, (0.90, 0.25) at 180, (0.75, 0.90) at 270.
    """
    want = {90: (0.25, 0.10, 0.75), 0: (0.10, 0.75, 4 / 3), 180: (0.90, 0.25, 4 / 3), 270: (0.75, 0.90, 0.75)}
    page_html = open(PAGE, encoding="utf-8").read()
    ok = True
    async with async_playwright() as pw:
        browser = await pw.chromium.launch(channel="chrome", headless=True)
        for hold, (wx, wy, shape) in want.items():
            ctx = await browser.new_context(viewport={"width": 1366, "height": 768})
            st = base_state("en"); st["scopeMode"] = "noScope"; st["hold"] = hold
            cmds, sent = [], []
            state_now = st

            async def handle(route):
                u = urlparse(route.request.url)
                if u.path in ("/", "/index.html"):
                    return await route.fulfill(status=200, content_type="text/html; charset=utf-8", body=page_html)
                if u.path == "/api/state":
                    return await route.fulfill(status=200, content_type="application/json", body=json.dumps(state_now))
                if u.path == "/api/cmd":
                    cmds.append(route.request.post_data or "")
                    return await route.fulfill(status=200, content_type="application/json", body=json.dumps(state_now))
                if u.path == "/api/frame" and not sent:
                    sent.append(1)
                    return await route.fulfill(status=200, content_type="image/jpeg", body=FRAME, headers={"X-Frame-Seq": "1", "X-Region": "0,0,1,1"})
                await asyncio.sleep(0.5)
                return await route.fulfill(status=204, body="")
            await ctx.route(BASE + "/**", handle)
            page = await ctx.new_page()
            await page.goto(BASE + "/", wait_until="domcontentloaded")
            await page.wait_for_timeout(1500)
            r = await page.evaluate("(() => { const r = document.getElementById('picbox').getBoundingClientRect(); return [r.left, r.top, r.width, r.height]; })()")
            await page.mouse.click(r[0] + 0.25 * r[2], r[1] + 0.10 * r[3])
            await page.wait_for_timeout(900)
            taps = [json.loads(c) for c in cmds if c and '"tap"' in c]
            got = (taps[0]["x"], taps[0]["y"]) if taps else None
            hit = got is not None and abs(got[0] - wx) < 0.01 and abs(got[1] - wy) < 0.01 and abs(r[2] / r[3] - shape) < 0.02
            ok &= hit
            print(("PASS" if hit else "FAIL") + f" self-test: hold {hold}: box {r[2] / r[3]:.3f} (want {shape:.3f}), tap {got} (want {wx}, {wy})")
            await ctx.close()
        await browser.close()
    return ok


def main():
    ap = argparse.ArgumentParser(description="Layout matrix for the browser remote (no phone needed).")
    ap.add_argument("--out", default="/tmp/justscope-remote-layout-matrix")
    ap.add_argument("--only", default="", help="comma-separated entry ids (WEB-…)")
    ap.add_argument("--sizes", default=",".join(SIZES))
    ap.add_argument("--langs", default=",".join(LANGS))
    ap.add_argument("--self-test", action="store_true", help="only check that each check fires on a page made with its defect")
    ap.add_argument("--theme", default="", choices=[""] + list(READY_THEMES),
                    help="the phone's theme in the state (Design/Themes.md); default: none (the page's own colours)")
    a = ap.parse_args()
    global THEME_STATE
    THEME_STATE = theme_state(a.theme) if a.theme else None
    if a.self_test:
        sys.exit(0 if asyncio.run(self_test()) else 1)
    entries = [e for e in ENTRIES if not a.only or e["id"] in a.only.split(",")]
    if not entries:
        sys.exit("no entry matches --only " + a.only)
    os.makedirs(a.out, exist_ok=True)
    t0 = time.time()
    if not asyncio.run(self_test()):
        print("FAIL the checks did not pass their self-test: the matrix below cannot be trusted")
        sys.exit(1)
    results = asyncio.run(run_all(entries, a.sizes.split(","), a.langs.split(","), a.out))
    czech_only(results)
    fails, warns = write_report(results, entries, a.out, time.time() - t0)
    for r in results:
        for f in r["findings"]:
            if f["level"] == "FAIL":
                print(f"FAIL {r['entry']} {r['size']} {r['lang']} {f['check']}: {f['detail']}")
    print(f"\n{len(results)} screens, {fails} FAIL, {warns} WARN in {time.time() - t0:.0f} s; report {os.path.join(a.out, 'report.html')}")
    sys.exit(1 if fails else 0)


if __name__ == "__main__":
    main()
