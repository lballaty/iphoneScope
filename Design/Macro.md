# Macro where possible (J16)

**File:** Design/Macro.md
**Description:** How justScope takes close-ups without a scope: on phones whose ultra wide lens autofocuses very close, a Macro switch uses that lens, cropped to frame like the main lens; on every other phone it says so and uses the main lens at its closest focus with peaking. No scope only. Rules in `DigiScope/MacroRules.swift` and `android/app/src/main/java/com/searchingfool/justscope/MacroRules.kt`; checks in `Tools/Macro/MacroCheck` and the Android JVM test `MacroRulesTest`; device test `Tools/DeviceTests/macro.sh`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)

## What the operator asked

"macro where possible should be available and high priority" (2026-12-30, release plan J16). Constraint from the start: one lens is a core rule of Scope mode, so the lens is never switched automatically there.

## The rule (same on both platforms)

| Situation | What Macro does |
|---|---|
| Scope mode | Not offered. A Macro command is refused and logged (`[MACRO] refused (Scope)`); switching to Scope turns a running Macro off (the No scope setting stays saved). |
| No scope, the phone has a macro lens | The ultra wide at close focus, the lens held (no automatic switching while Macro is on), cropped digitally to the main lens's framing (camera zoom = wide factor × user zoom, 2.0 on a triple camera at 1x). Continuous autofocus with the range limited to Near. |
| No scope, no macro lens (iPhone 12, iPhone 13, the simulators, most Androids) | The message **"Macro: closest focus of the main lens (this phone has no macro lens)"**, the main lens held, focus locked at its closest position (or, on a camera that cannot lock a lens position such as the iPhone 12/13's No scope camera, autofocus limited to Near), and focus peaking turned on (turned off again when Macro ends, if Macro turned it on). Move the phone until the subject is sharp. |

"Has a macro lens" is decided **at run time from what the camera reports**, never from a model list:

- iOS: the ultra wide constituent of the back virtual camera (`builtInUltraWideCamera`) must support autofocus (`isFocusModeSupported(.autoFocus)`) and report `minimumFocusDistance` > 0 and ≤ 50 mm, and closer than the main lens. Known results: iPhone 13 Pro and later Pro (ultra wide autofocus, about 20 mm), iPhone 16 / 16 Plus and iPhone 17 (Apple added macro to the non-Pro ultra wide on the 16), not iPhone 15 / 15 Plus or earlier non-Pro (fixed-focus ultra wide), not iPhone Air (no ultra wide). The numbers come from the device; the list is only what we expect them to say.
- Android: see the Android section below (a physical macro camera, or an ultra wide whose `LENS_INFO_MINIMUM_FOCUS_DISTANCE` is at least 20 diopters, i.e. 50 mm or closer).

Threshold 50 mm (`closeFocusMaxMM`): main lenses report 100–200 mm, close-focus ultra wides about 20 mm, so 50 mm separates them with room on both sides. An ultra wide that is no closer than the main lens gains nothing and is not used.

### Crop

Apple's Camera crops its macro picture so it frames like 1x. justScope does the same: the user zoom keeps its meaning (1x = main lens framing) and the camera zoom on the held ultra wide is `max(user, 1) × wideFactor`, clamped to the camera's range. The crop factor is logged. Zooming past 1x while Macro is on is digital on the ultra wide (the lens is held), so the picture gets softer; this is the same trade Apple's Camera makes.

## iOS

- No scope already uses the back virtual camera (triple / dual wide). Macro on (ultra wide plan): the camera's zoom goes below the first switch-over so the ultra wide becomes the active constituent, the app waits for `activePrimaryConstituent` to be the ultra wide (up to 1.5 s, polled every 0.1 s on the session queue), then `setPrimaryConstituentDeviceSwitchingBehavior(.locked)` and the crop zoom. `ScopeModeRules.lensLocked` now also holds the lens while Macro is on.
- Macro on (main lens plan): if the active lens is not the main one the zoom goes to 1x first; the lens is held; `setLensPosition(0)` (the one existing manual focus path) locks focus at the closest position **where the camera can lock a lens position**. Found on the iPhone 12 (device run 2026-12-30 23:35 UTC): No scope's Back Dual Wide virtual camera reports `isLockingFocusWithCustomLensPositionSupported` false ("focus set to lens 0.0 refused"), so there the closest focus helper is continuous autofocus with the range Near, plus peaking (`MacroRules.mainClosestFocus`; logged "autofocus limited to near (this camera cannot lock a lens position)"). **Decision for the operator:** the alternative is to swap No scope's camera to the main lens alone (`builtInWideAngleCamera`, which does lock a lens) while Macro is on; not done overnight because it is a session input swap with its own failure modes, and it would cost the 0.5x button while Macro is on.
- Macro off: the lens switching returns to the usual rule (held only while taking pictures), the zoom stays where it is, the focus returns to what it was before Macro (a locked lens position, or continuous autofocus).
- Remembered per mode: `SavedCameraSettings.macro` (nil = off), saved with No scope's settings and in configurations, restored at start and on switching into No scope.
- Remote: `RemoteCommand.setMacro(Bool)`, `RemoteState.macro` (`MacroState`: on, plan, chosen focus range, whether the camera takes a range). A remote shows the Macro button only when the camera phone's state carries `macro` (an older build cannot take the command).
- Refused while mounting (a camera setting, like the others).

### Logged (always on)

- `[MACRO] capability on <camera>: ultraWide|mainClosest (ultra wide closest N mm, main closest N mm; why not)` at camera start and after each camera swap.
- `[MACRO] on: ultra wide at close focus (closest 20 mm), crop 2.00x (user zoom 1.00), lens now ultraWide, lens locked, …`
- `[MACRO] on: closest focus of the main lens (closest 120 mm; this phone has no macro lens: ultra wide is fixed focus), lens 0.000 locked, peaking turned on`
- `[MACRO] off (<reason>): was <plan>, focus back to <auto|lens 0.742>, …`
- `[MACRO] refused (Scope|mounting|busy), asked by <source>`
- `[MACRO] self-check PASS|FAIL` one second after Macro turns on: the lens actually streaming, the camera zoom and the lens position read back from the device (FAIL at error level when the ultra wide plan is not on the ultra wide, or the main plan's lens is not near 0).

## Android

Decided before the port; what the port built and decided is in `android/PARITY.md` section 0g (camera reopened on a separate macro camera id with the crop, or held at the ultra wide zoom without crop when the lens is only reachable through the logical camera's zoom; the main-lens fallback holds `LENS_FOCUS_DISTANCE` at the closest in every request, which Camera2 allows on the main camera, so Android does not have the iPhone's virtual-camera limit):

- Capability from `CameraCharacteristics`, never a model list. In order: (1) a back camera id (logical or one of its `LOGICAL_MULTI_CAMERA_PHYSICAL_IDS`) whose focal length is shorter than the main camera's and whose `LENS_INFO_MINIMUM_FOCUS_DISTANCE` ≥ 20 diopters (≤ 50 mm) with autofocus (`CONTROL_AF_AVAILABLE_MODES` has AUTO); (2) a fixed-focus camera (`LENS_INFO_MINIMUM_FOCUS_DISTANCE` = 0) whose `LENS_INFO_HYPERFOCAL_DISTANCE` ≥ 10 diopters (focused at 10 cm or closer), which is how maker "macro" modules (2–5 MP, fixed focus about 4 cm) present themselves. Otherwise the main camera at its closest focus (`LENS_FOCUS_DISTANCE` = `LENS_INFO_MINIMUM_FOCUS_DISTANCE`, AF off) with peaking, and the same message as iOS.
- Many phones hide extra lenses from apps (Samsung S21 Ultra precedent); when the lens is not exposed the fallback is used and the log says which camera ids were seen.
- Crop: the same rule (frame like the main camera at the user's zoom) via the zoom ratio / crop region.

## Not done (recorded for the operator)

- Focus stacking or focus bracketing (E14) is separate.
- No automatic macro switching anywhere (the iPhone's virtual camera can switch to the ultra wide by itself when a subject is too close; with Macro off and nothing running No scope keeps that automatic behaviour as before, with Macro on the lens is held).
- Device check on a phone with a macro lens: none of the test phones has one (Decision A in the release plan: a used iPhone 15 Pro or later). The fallback path is tested on the iPhone 12.
