# Press and hold: shortcuts on the camera screen

**File:** Design/Press-And-Hold.md
**Description:** One set of press-and-hold shortcuts for the iPhone and Android camera screens (and their remotes). Source of truth for both implementations; the Review long-press for selection is in Design/Review-Select-And-Filter.md.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, press-and-hold)
**Created:** 2026-12-25
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build9-fixes): a button with both a menu and a hold (HoldMenuButton)

Operator, 2026-12-25: "we should probably think about where else we can make use of long press or hold to make actions more convenient"; agreed the first four below ("agree"), then all eight ("implement all of them").

## Rules for every hold

- Hold = 0.5 s, with a light haptic tick when it triggers; releasing earlier does the normal tap (if any).
- **Never on the shutter** (the most shake-sensitive moment); the shutter stays a tap, the volume keys or a clicker.
- Every hold action is also reachable without a hold (button, menu) — nothing hidden-only; VoiceOver / TalkBack expose it as a named action.
- First time each hold is possible, a one-line hint (once per hold, dismissable; "Tip: hold … to …"); a "Press and hold" section in both manuals.
- **Every hold works from the remotes too** (operator 2026-12-25: "of course this all needs to work also from the remote"): the Android **browser remote** — right-click, or a touch hold on a tablet, on the same element of the page does the same; the iPhone/iPad **remote** — a hold on the remote's control does the same on the camera phone. Last-photo hold on the browser remote acts on the last photo the remote already shows (within the remote's safety rule "only the last photo").
- Logged: `hold.<name>` with the result (counts and values only).
- Every text in the app's languages (Android EN + CS; iPhone all its languages, natural Czech).

## The first four (agreed)

| Where | Hold does | Same as (non-hold path) | Notes |
|---|---|---|---|
| **Live picture** | **Lock focus and exposure at that point** (AE/AF lock), yellow "AE/AF LOCK" label; a tap anywhere unlocks as today's tap does | tap + Lock AE / AF lock buttons | As Apple's Camera app. In manual focus or manual exposure, locks only the automatic one(s) and says so. |
| **Last-photo thumbnail** | Small menu: **Delete** (system confirmation), **Flag**, **Reject**, **Share** for the photo just taken | Review → photo → actions | Works for the newest justScope photo only; shows its name. |
| **A tab** (Focus, Exposure, Colour) | **Reset that tab to automatic** (Focus: AF continuous, focus helper off; Exposure: Auto, EV 0, Slowest Any, AE unlocked; Colour: WB Auto, picture adjustments to the configuration's values) and a message "Focus set to automatic" | "All auto" / each control | Zoom and Shoot tabs: no hold. |
| **A slider or EV** | **Back to the default** (EV 0; ISO/shutter → Auto exposure; manual focus → AF; Temp/Tint → WB Auto; adjustment sliders → 0 / the configuration's value) | drag / Auto buttons | Hold on the slider's knob or label. |

## The other four (operator 2026-12-25: "go ahead and implement all of them not just the four and we can test them")

| Where | Hold does | Same as (non-hold path) | Notes |
|---|---|---|---|
| **1× zoom button** (Zoom tab) | **Fit to eyepiece** | the Fit to eyepiece button | Says "No eyepiece ring seen" when none, as the button does. |
| **Settings button** | Opens the **full Settings list** directly (skips the quick choice) | quick choice → All settings… | |
| **An item in the Settings quick choice** | **Pin / unpin** it (max 5, as the Settings screen's pins) | pins in the Settings screen | Message "Pinned" / "Unpinned". |
| **⋯ button** | **Night mode on/off** (red) | ⋯ → Night mode | Message names the new state. The hold does Night only: the menu opens on a tap, never on a hold (see below). |
| **A photo in Review** (single-photo view; in the grid a hold selects) | Shows its **setup details** overlay while held: scope/eyepiece/magnification, framing/configuration, mode, shutter, ISO, EV, zoom, focus, WB, location yes/no, direction/elevation (scope or phone), date/time; disappears on release | the photo's Info/details | No hold in the grid (that is selection). |

## A button that has both a menu and a hold (iPhone, build 9 fix 2026-12-26)

SwiftUI's `Menu` opens on touch-down, so any hold on it opened the menu as well (build 9 device run: holding ⋯ switched Night and opened the menu). And a `confirmationDialog` attached to the whole camera screen, used for the last-photo hold, never appeared on iOS 26 although "menu shown" was logged. Both now use one UIKit-backed control, `DigiScope/HoldMenuButton.swift`, on the camera phone and the remote:

- **⋯:** a tap opens the system menu (presented on touch-up with `performPrimaryAction`); a 0.5 s hold switches Night only.
- **Last-photo slot:** a tap opens Review; a hold shows the photo's menu as a system menu on the slot (the photo's name as its heading; a spinner row while the newest justScope photo is found).
- The menu's rows are built when it opens, so a redrawing screen never rebuilds an open menu.
- Always logged: `menu shown (after a tap|hold)` only once iOS really displays the menu, `menu closed`, and `menu FAILED to appear` (an error) if a tap asked for it and nothing came within 2 s. Checked by `Tools/DeviceTests/check-holds-themes-logs.py` and `DigiScopeUITests/HoldsThemesUserTests.swift`.

Any new control with both a menu and a hold uses `HoldMenuButton`, not `Menu` plus `.holdAction`.
