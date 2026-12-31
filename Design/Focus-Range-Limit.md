# Focus range limit: Near / Far / Full (J17, research R6)

**File:** Design/Focus-Range-Limit.md
**Description:** A focus limiter like a camera lens's switch, for No scope: Far keeps autofocus from hunting onto branches in front of a bird, Near keeps it on close subjects. iOS passes it to the camera as a hint; Android has no such API, so the app enforces it. Rules in `DigiScope/MacroRules.swift` (`FocusRange`) and `android/app/src/main/java/com/searchingfool/justscope/MacroRules.kt`; checks in `Tools/Macro/MacroCheck` and `MacroRulesTest`; device test `Tools/DeviceTests/macro.sh`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)

## The setting

- **Full** (default, today's behaviour), **Near**, **Far**. Focus tab → More… → "Autofocus range", No scope only (Scope holds focus at infinity, ScopeFocusRule, so a range has no meaning there and the camera is given none).
- With Macro on, the range in effect is Near whatever is chosen (the chosen value is kept and comes back when Macro ends).
- It only affects autofocus. Manual focus, a locked lens and the slider ignore it.
- Remembered per mode (`SavedCameraSettings.focusRange`, nil = Full), so in configurations ("presets") too; restored at start, on switching into No scope and when a configuration is loaded.
- Remote: `RemoteCommand.setFocusRange(String)`; `RemoteState.macro.focusRange` and `focusRangeSupported`. Refused while mounting.

## iOS: a hint to the camera

`AVCaptureDevice.autoFocusRangeRestriction` = `.none` / `.near` / `.far`, set only where `isAutoFocusRangeRestrictionSupported`. Apple's wording is that autofocus "primarily" searches that range: it is a hint, and developers report it can still settle outside it. This is recorded here and in the log line ("a hint to autofocus"); justScope does not police the result on iOS (it has no calibrated distance for the lens position to compare with).

- Applied on every change, when Macro turns on or off, after the camera starts and after a Scope / No scope swap (the property belongs to the device object, which stays the same across interruptions; a newly opened device starts at `.none`).
- Not supported (the camera says no): the choice is kept, the camera searches the full range, the log says so, and the More… row says "Not offered by this camera".
- Logged: `[FOCUS_RANGE] <reason>: chosen far, applied far in noScope, camera restriction now far (a hint to autofocus)`; read back from the device after setting.

## Android: the app enforces it (decision)

Camera2 has no range restriction. Options considered:

| Option | For | Against |
|---|---|---|
| AF regions only | Cheap | Regions choose *where*, not *how far*; does not stop near branches |
| Manual focus at a fixed distance | Never hunts | No autofocus at all; a bird at 4 m vs 40 m differs |
| **Clamp the settled autofocus distance (chosen)** | Autofocus keeps working inside the range; the camera's own `LENS_FOCUS_DISTANCE` (diopters) is read from each result already | Only possible where the camera reports calibrated distances; one correction cycle visible |

Chosen: continuous autofocus stays on. When a capture result shows autofocus settled (`CONTROL_AF_STATE` PASSIVE_FOCUSED or FOCUSED_LOCKED) at a distance outside the range, the app sends the repeating request once with AF off and `LENS_FOCUS_DISTANCE` at the range's edge, holds it 2 s, then returns to continuous autofocus (which starts searching from that edge). The edges, shared with iOS's notes in `FocusRange`:

- **Far:** nothing nearer than 3 m (`farNearestDiopters` = 1/3 D). A phone main lens's hyperfocal distance is about 2–3 m, so 3 m keeps everything from about 1.5 m to infinity acceptably sharp while autofocus is clamped.
- **Near:** nothing further than 1 m (`nearFurthestDiopters` = 1 D).

Fallback (manual distance): when the clamp fires 3 times within 20 s (autofocus keeps returning outside the range), the app stops cycling and holds manual focus at the edge until the range, the focus mode or the camera changes; logged `[FOCUS_RANGE] … holding manual focus at 3.0 m`.

Cameras whose `LENS_INFO_FOCUS_DISTANCE_CALIBRATION` is UNCALIBRATED report distances that are not diopters: there the setting is shown as not offered and nothing is clamped (logged once). Battery: no per-frame work; it reads two fields of results the app already receives, and sends at most one request per clamp.

## Not done / to check on devices

- Whether `.far` actually stops near-focus hunting on the iPhone 12 / 13 (research item 6): the device test checks that the setting reaches the camera (read back), not the optical result. A field check with a branch in front of a far subject is listed for the operator.
- Android: the S21 FE's and Pixel 8 Pro's calibration values are logged at camera start; not yet measured on a device.
