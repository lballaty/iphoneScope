# Press and hold: shortcuts on the camera screen

**File:** Design/Press-And-Hold.md
**Description:** One set of press-and-hold shortcuts for the iPhone and Android camera screens (and their remotes). Source of truth for both implementations; the Review long-press for selection is in Design/Review-Select-And-Filter.md.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, press-and-hold)
**Created:** 2026-12-25
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 iPad run fixes): the preset list's height is limited to the room above the shutter

Operator, 2026-12-25: "we should probably think about where else we can make use of long press or hold to make actions more convenient"; agreed the first four below ("agree"), then all eight ("implement all of them").

## Rules for every hold

- Hold = 0.5 s, with a light haptic tick when it triggers; releasing earlier does the normal tap (if any).
- **The shutter never takes a photo from a hold** (the most shake-sensitive moment); a photo is a tap, the volume keys or a clicker. Its one hold opens the presets (below): the press that opens the list takes no photo, however long the finger stays down.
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

## The shutter: presets (operator 2026-12-26)

Operator, 2026-12-26: "I think we could create links to preset framings/configs from the UI so that a single long hold would provide direct access to the presets and list the pinned ones first as discussed". The lead put it on the shutter; it is one modifier on the shutter button (iPhone `PresetHoldModifier`, Android `Modifier.pressAndHold` on the shutter, the page's `onHold`), so it can move to another control if the operator prefers.

| Where | Hold does | Same as (non-hold path) | Notes |
|---|---|---|---|
| **Shutter** (camera phone, iPhone/iPad remote, Mac remote, Android phone, Android browser remote) | Opens a compact **preset list**: the **pinned** configurations (the quick choice's pins, five at most, in pin order), then the **ready-made** configurations this phone still has (Action, Moon, Planets, Stars, Night scene), then the **recently loaded**; each once, ten at most; **All settings…** at the foot. One tap loads it; a tap outside closes it. | Settings → quick choice, or Settings → Configurations → Load | **Never takes a photo**: the press that opens the list is not a shutter press (iPhone `ShutterHold`: no photo while the list is open or after a hold in the same press; Android: the hold takes the rest of the press). Loads with the same command as the quick choice, so the same message and night-mode note. Not offered in mounting mode (the shutter is off) or by an older camera phone without saved settings. VoiceOver / TalkBack action "Presets" (Czech "Předvolby"). Hint: "Tip: hold the shutter to load a preset." List rule: iPhone `QuickSettings.presets`, Android `QuickSettings.presets` (same rule, Mac check and JVM test). |

Logged, with values: the hold and the list shown (iPhone: `hold.presets: list shown on the <phone>: N [names (source)…]`; Android: `hold.presets` with each row as library index and source, ready-made ids by name; user-typed names are never logged on Android), then `… loaded (source, row r of N)` or `list closed without a choice`; Android's load also logs `setups.load_config` as from the quick choice.

**Height (iPhone/iPad, 2026-12-31).** The list opens above the shutter and is never taller than the room between the screen's safe area and the shutter, less the popover's arrow and margin (`PresetListFit`, at most 520 pt, at least 120 pt); a longer list scrolls inside it. Why: on the iPad remote held sideways the shutter sits about 275 pt from the top, the list took its full height, and its rows were drawn above the screen (iPad Air run 2026-12-31, layout matrix IOS-REM-STATE-MOUNTING-PRESETS: `presets.row.1` at y −6 pt in English, −28 pt in Czech). Phones and the upright iPad keep the full height (the shutter is low). The Mac is not limited: its popover is a window of its own. Logged when the list opens: `hold.presets: list height up to N pt on the <phone> (shutter top T pt, safe area top S pt, room R pt…)`, with `TOO LITTLE ROOM` when the room is under 120 pt. Mac check `Tools/PresetHold/PresetListFitCheck`; device check: the layout matrix bounds entry above. Android: its list is a Compose `DropdownMenu` (`PresetMenu`), which Compose places inside the window and scrolls; no change.

## A button that has both a menu and a hold (iPhone, build 9 fix 2026-12-26)

SwiftUI's `Menu` opens on touch-down, so any hold on it opened the menu as well (build 9 device run: holding ⋯ switched Night and opened the menu). And a `confirmationDialog` attached to the whole camera screen, used for the last-photo hold, never appeared on iOS 26 although "menu shown" was logged. Both now use one UIKit-backed control, `DigiScope/HoldMenuButton.swift`, on the camera phone and the remote:

- **⋯:** a tap opens the system menu (presented on touch-up with `performPrimaryAction`); a 0.5 s hold switches Night only.
- **Last-photo slot:** a tap opens Review; a hold shows the photo's menu as a system menu on the slot (the photo's name as its heading; a spinner row while the newest justScope photo is found).
- The menu's rows are built when it opens, so a redrawing screen never rebuilds an open menu.
- Always logged: `menu shown (after a tap|hold)` only once iOS really displays the menu, `menu closed`, and `menu FAILED to appear` (an error) if a tap asked for it and nothing came within 2 s. Checked by `Tools/DeviceTests/check-holds-themes-logs.py` and `DigiScopeUITests/HoldsThemesUserTests.swift`.

Any new control with both a menu and a hold uses `HoldMenuButton`, not `Menu` plus `.holdAction`.
