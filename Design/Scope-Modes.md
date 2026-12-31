# Scope and No scope modes (E23): how it is built, and the shared names

**File:** Design/Scope-Modes.md (in the justScope repository)
**Description:** How E23 Scope / No scope modes is built on iPhone, iPad and Mac, and the names both platforms share: the settings keys, the remote command and state fields, the ready-made scene ids, the log lines, the user zoom rule and the battery method. The operator-facing design is `justScope-release-plan/designs/E23-Scope-NoScope-Modes.md` (signed off with the lead's answers of 2026-12-29); this note is the build contract. Android (`feat/scopemodeandroid`) uses the same names and behaviour.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopemode)
**Created:** 2026-12-29
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio): section 11, the photos' aspect ratio is a per-mode camera setting
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/noscopequality): section 11, each mode its own settings and No scope photos like the Camera app's (Photo default, per-shot quality, logs)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3): section 16, the phone hold per mode (Design/Phone-Hold.md)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopelevelcal): section 14, Calibrate scope level from the ⋯ menu and the scope's own up/down angle
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb): section 13, the level line and tilt in Scope too. Before that (feat/scopeui): section 12, the switch's green outline and the front/back tilt under the level line. Before that (feat/scopefocusinfinity): section 10, Scope focus at infinity by default (rule, presets, indicator, logs, migration)

## Why

Operator, 2026-12-29: "also for proper testing implementing that camera mode vs scope mode would be useful too". The lead answered the design's open questions with its suggested answers the same day (Q1 framings remember a mode; Q2 Lucky stays; Q3 drift arrow off by default in No scope with a switch; Q4 a level indicator; Q5 no fake blur; Q6 Czech "Dalekohled" / "Bez dalekohledu", short "Dalek." / "Bez"; Q7 no suggestions here, they belong to E29; Q8 one-handed layout later; Q9 finishing mounting opens the current mode's preset list).

## 1. The shared names (both platforms, exactly)

### Mode values

| Value (stored, sent, logged) | English | Czech | Short English | Short Czech |
|---|---|---|---|---|
| `scope` | Scope | Dalekohled | Scope | Dalek. |
| `noScope` | No scope | Bez dalekohledu | No scope | Bez |

An unknown value (a newer phone's) reads as `scope` and is logged.

### Settings keys (camera phone unless noted)

| Key | Type, default | Meaning |
|---|---|---|
| `scopeMode` | string, absent = `scope` | The current mode. Existing users have no value and so stay in Scope (today's behaviour). |
| `driftArrow.noScope` | bool, `false` (each phone its own) | The drift arrow switch while in No scope (Q3). The Scope switch stays `driftArrow`, default `true`. |
| `levelIndicator` | bool, `true` (each phone its own) | The level (horizon) line and its front/back tilt, in both modes (Q4 put it in No scope; both since section 13). |
| `scopeModeScenesOffered` | bool | The new ready-made scenes (section 3) were offered once. |

### Saved lists (`setupLibrary`)

| Field | Values | Meaning |
|---|---|---|
| configuration `mode` | `scope` / `noScope` | The mode the configuration was saved in. Absent only before the migration. |
| framing `mode` | `scope` / `noScope` | The mode the framing was saved in (Q1). |
| library `scopeModes` | integer, `1` | The migration was done (section 4). |
| camera settings `lensChoice` | `ultraWide` / `wide` / `telephoto`, absent | Ready-made No scope scenes only: the lens to use on this phone. Absent: the saved zoom is used, as before. |

### Remote (phone, iPad, Mac)

| Name | Kind | Meaning |
|---|---|---|
| `setScopeMode(String)` | command | Switch the camera phone to the mode (a raw value above). Sent only to a camera phone whose state has `scopeMode`; an older one cannot read it. Refused while mounting (mounting never switches mode) and during a run (section 5). |
| `scopeMode` | state, string, nil from an older build | The camera phone's mode. Nil: the remote shows no switch and the panel looks as before. |
| `lensZooms` | state, list of numbers, nil | No scope only: the lens buttons as user zooms, for example `[0.5, 1, 3]`. Nil in Scope or with one lens. |
| `minZoom` | state, number, nil | The lowest user zoom now: 0.5 in No scope with an ultra wide, otherwise 1 (nil from an older build = 1). |
| `activeLens` | state, string, nil | `ultraWide`, `wide` or `telephoto`: the lens streaming now. |
| setups state `scopeMode` | string, nil | The mode the camera phone's lists are filtered by (the quick choice and the shutter hold's presets). |
| setups configuration `mode` | string, nil | Each configuration's mode, so the remote filters and heads the full list the same way. |

**User zoom.** 1× is the main (wide) lens in both modes, so a saved zoom, the Zoom slider, the Camera Control slider and the remote all mean the same thing. In No scope the phone's virtual camera starts at the ultra wide, so the camera's own zoom number is the user zoom times the *wide factor*: the virtual camera's first switch-over zoom when its first lens is the ultra wide (2 on an iPhone 13 Pro), otherwise 1. Lens buttons: 0.5× when there is an ultra wide, 1×, and the telephoto at its switch-over zoom divided by the wide factor (2×, 3× or 5×).

## 2. What each mode turns on and off (as built)

| Feature | Scope | No scope |
|---|---|---|
| Camera | The main (wide) lens alone (`builtInWideAngleCamera`), as before | The phone's virtual camera (triple, dual wide or dual, whichever the phone has; the main lens alone when it has none) |
| Zoom tab | Slider 1×…15×, buttons 1× 1.5× 2× 3× 4×, Fit to eyepiece | Lens buttons (0.5× 1× tele), slider from the lowest lens; no Fit to eyepiece; holding 1× just goes to 1× |
| Eyepiece ring search, ring metering, alignment inside the circle | On | Off: no search (saves the 2-a-second search), the whole frame is metered and lined up |
| Scope focus assistant | On | Hidden; a running one is stopped when switching |
| Scope aim calibration (Settings) | On | Hidden; the camera's own direction is recorded |
| Drift arrow | Switch `driftArrow`, on by default | Switch `driftArrow.noScope`, off by default |
| Level indicator | Shown, the same (section 13): on a scope it reads the eyepiece's tilt | A thin line along the real horizon (turned by minus the phone's roll, upright or sideways), from the motion readings the app already takes; worked out only while this screen shows it or a remote shows the picture |
| Shake dot | As before | Looser thresholds (x3 on the rotation limits): a hand or tripod at 1× is not a 40× scope |
| Lens switching | None | Automatic between photos; locked while a photo, Burst, Stack, Lucky, Video, Repeat or a long stack runs (never set on a camera that reports switching unsupported, such as older wide + tele phones) |
| RAW | Single at 1× | Wherever the phone offers Bayer RAW on the virtual camera (often not: then RAW is off and says so). The person's RAW choice is kept per mode (`scopeMode.raw.scope`, `scopeMode.raw.noScope`), so returning to Scope brings it back |
| Everything else | = | = (Lucky kept, Q2; mounting identical, standing decision) |

## 3. Scenes (ready-made configurations) per mode

Offered once (`scopeModeScenesOffered`), like Action and the night ones; a name the user already has is never replaced. Stored under the English name with the id; shown in the phone's language.

| Id | Stored name | Shown (EN) | Mode | Main settings |
|---|---|---|---|---|
| `action` | Action | Birds in flight | scope | (exists) Burst 15 keep 3, 1/1000 s limit, pre-capture; focus ∞, tap = exposure only (section 10) |
| `moon`, `planets`, `stars`, `nightScene`, `meteors`, `aurora` | (exist) | (as before) | scope | (exist); focus ∞, tap = exposure only (section 10) |
| `birds` | Birds and wildlife | Birds and wildlife | scope | Single, Steady timer, Haze low, focus ∞, tap = exposure only (was tap = focus + exposure until 2026-12-30) |
| `landscape` | Landscape | Landscape | scope | Single, Haze low, focus ∞, tap = exposure only |
| `nsNight` | Night (no scope) | Night | noScope | Stack 12, auto exposure (the stack is the noise reduction) |
| `nsAction` | Action (no scope) | Action | noScope | Burst 15 keep 3, 1/1000 s limit, pre-capture, telephoto |
| `nsLandscape` | Landscape (no scope) | Landscape | noScope | Single, ultra wide, focus ∞, Haze off |
| `nsPortrait` | Portrait | Portrait | noScope | Single, telephoto, tap = focus + exposure, Detail lighter; no fake blur (Q5) |
| `nsMacro` | Close-up | Close-up | noScope | Single, 1× (the phone's own lens switching picks the ultra wide's close focus where it has it), autofocus |
| `nsBacklit` | Backlit | Backlit | noScope | Single, EV +0.7, Shadows up, Highlights held |
| `nsMeteors` | Meteors (no scope) | Meteors | noScope | As Meteors, on the ultra wide |
| `nsAurora` | Aurora (no scope) | Aurora | noScope | As Aurora, on the ultra wide |

Per-phone screen options (grid, exposure warnings, peaking, the level line) are not part of configurations, so the scenes do not turn them on; the design's "grid on" and "exposure warnings on" are left to the person.

## 4. Remembering, migration, presets

- The mode is saved under `scopeMode` at every switch and put back at launch (logged).
- **Migration (once, version 1):** every configuration and framing without a mode is marked `scope`. Nothing else changes. Logged with counts.
- **Saving** a configuration or a framing records the current mode.
- **The shutter hold and the Settings quick choice** list the current mode's configurations only: pinned first, then the mode's ready-made ones, then recent.
- **All settings…** lists both, the current mode's first, under the headings "Scope" and "No scope".
- **Loading** a configuration of the other mode switches mode first (by "preset"), then loads, and the message says so. **Selecting a framing** switches to its mode (by "framing") and loads its configuration.
- **Finishing mounting** (Q9) opens the current mode's preset list on the phone whose Done ended it; choosing nothing just closes it. Mounting itself never switches mode.

## 5. When a switch is refused

A switch is refused, logged and said on screen (each with its own words) while: mounting is on; a photo is being taken; photos are still being processed and saved; a video records; Repeat runs; a long stack runs; a timer counts down; the motion trigger is armed. The person tries again afterwards.

The new camera's lenses are set at once (so a preset's 0.5× is not clamped), but the mode is saved only once the new camera is in. If the camera cannot change, the mode, lenses and lowest zoom go back, nothing new is saved, and the screen says "Mode not switched – the camera could not change". After a swap the app puts back the preview's portrait rotation and a dark screen's "not drawing", reads the new camera's shutter and ISO ranges (manual exposure is also clamped to the camera in use at the moment it is set), and reinstalls the iPhone 16 Camera Control sliders in user zoom.

## 6. Log lines (always on; Android writes the same words and codes)

| Code | Example |
|---|---|
| `SCOPE_MODE_LAUNCH` | `scope mode: at launch [SCOPE_MODE_LAUNCH] mode=scope (saved: none)` |
| `SCOPE_MODE_SWITCH` | `scope mode: switched [SCOPE_MODE_SWITCH] scope -> noScope by=remote lens=wide zoom=1.00` |
| `SCOPE_MODE_REFUSED` | `scope mode: refused [SCOPE_MODE_REFUSED] to=noScope by=camera phone reason=recording` |
| `SCOPE_MODE_CAMERA` | `scope mode: camera [SCOPE_MODE_CAMERA] mode=noScope device=Back Triple Camera lenses=[ultraWide, wide, telephoto] buttons=[0.5, 1, 3] wideFactor=2.00 raw=no took=0.41s` |
| `SCOPE_MODE_LENS` | `scope mode: lens [SCOPE_MODE_LENS] wide -> telephoto zoom=3.00 took=0.28s mode=noScope` |
| `SCOPE_MODE_LENS_LOCK` | `scope mode: lens switching [SCOPE_MODE_LENS_LOCK] locked (run) lens=wide mode=noScope` |
| `SCOPE_MODE_MIGRATION` | `scope mode: migration [SCOPE_MODE_MIGRATION] v1 – configurations: 6 marked scope, 0 kept; framings: 2 marked scope, 0 kept` |
| `SCOPE_MODE_PRESET` | `scope mode: preset [SCOPE_MODE_PRESET] “‹text 3›” is noScope: switching from scope` |
| `SCOPE_MODE_PRESETS_AFTER_MOUNTING` | `scope mode: presets after mounting [SCOPE_MODE_PRESETS_AFTER_MOUNTING] mode=noScope phone=camera phone rows=6` |
| `SCOPE_MODE_SELF_CHECK` | `scope mode: SELF-CHECK PASS [SCOPE_MODE_SELF_CHECK] mode=noScope fit=hidden focusHelper=hidden ring=off camera=virtual` |
| `SCOPE_FOCUS_INFINITY` | `scope focus: infinity (camera start) [SCOPE_FOCUS_INFINITY] lens was 0.8314` (section 10) |
| `SCOPE_FOCUS_MANUAL` | `scope focus: manual 0.8300 (by user) [SCOPE_FOCUS_MANUAL]`, `scope focus: manual 0.6000 (by profile “‹text 3›”) [SCOPE_FOCUS_MANUAL]`, `scope focus: auto (by user) [SCOPE_FOCUS_MANUAL]` |
| `SCOPE_FOCUS_CHECK` | `scope focus: at infinity [SCOPE_FOCUS_CHECK] lens 1.0000 after 1 s (camera start)`; WARN: `scope focus: WARN not at infinity [SCOPE_FOCUS_CHECK] lens 0.8314 after 1 s (camera start)` |
| `SCOPE_FOCUS_TAP` | `scope focus: tap sets exposure only [SCOPE_FOCUS_TAP] focus stays at infinity` |
| `SCOPE_FOCUS_MIGRATION` | `scope focus: migration [SCOPE_FOCUS_MIGRATION] v1 – configurations: 2 ready-made and 1 own set to infinity, 1 own kept (chosen), 3 no scope unchanged; last settings: 0.8314 -> infinity` |
| `SCOPE_MODE_SETTINGS` | `scope mode: settings kept [SCOPE_MODE_SETTINGS] mode=scope: …`; `scope mode: settings [SCOPE_MODE_SETTINGS] mode=noScope from=Photo default at=switch: zoom 1.00, … (= Photo default)`; `scope mode: selected configuration [SCOPE_MODE_SETTINGS] mode=noScope now=none was=‹text 1›` (section 11) |
| `PHOTO_QUALITY` | `photo quality [PHOTO_QUALITY] capture=20 mode=noScope kind=single prioritization=quality (max quality, full processing) codec=hvc1 size=4032x3024 zsl=yes responsive=yes fastPrioritization=yes constituents=no lensSwitching=automatic lens=wide zoom=1.00 deviceZoom=2.00 shutter=1/60 ISO=100 picture=as the camera made it`; at start and after a swap `photo output [PHOTO_QUALITY] …` (section 11) |
| `SCOPE_FOCUS_SELF_CHECK` | `scope focus: SELF-CHECK PASS [SCOPE_FOCUS_SELF_CHECK] mode=scope want=infinity lens=1.0000 locked=yes tap=exposure` |

The photo's setup record gets `scopeMode` (`Scope` / `No scope`) and `lens` (`ultra wide` / `wide` / `telephoto`); its caption names "No scope" (Scope captions stay as before). The session log CSV gets a last column "Scope mode".

## 7. Research and battery (method, cost)

- **Lens handling:** one capture session, one input. Scope keeps the physical wide camera (no switching, no extra cost). No scope uses the phone's virtual camera, which streams one lens at a time and switches as zoom crosses each lens's range (Apple, `AVCaptureDevice.virtualDeviceSwitchOverVideoZoomFactors`, `primaryConstituentDeviceSwitchingBehavior`; WWDC21 "What's new in camera capture"). The app sets automatic switching between photos and locked during runs (`setPrimaryConstituentDeviceSwitchingBehavior(.locked …)`), so a run never jumps lens. Multi-cam (two cameras streaming) is never used: Apple reports it as a clear hardware and system-pressure cost (`AVCaptureMultiCamSession`, WWDC19 249).
- **Per-frame cost: none added.** The mode switch swaps the input once (about 0.2–0.5 s, logged and to be measured on the iPhone 12/13). No scope *removes* the eyepiece ring search (a 120 px grey copy twice a second). The level line uses the motion readings the shake dot already takes (30 or 15 a second), is not worked out while nobody sees it (the line off, the screen dark, no remote showing the picture), moves in 0.5° steps with a 0.2° hysteresis band, and goes to the remote at most twice a second rather than in every state packet. The active lens is read by key-value observation, not polled.
- **Uncertain until measured:** the switch and lens-change times; whether Bayer RAW is offered on the virtual camera on each phone; macro switching on phones without an autofocus ultra wide.

## 8. Checks

- `Tools/ScopeMode/ScopeModeCheck` (Mac): mode values and unknown ones, the aids per mode, when a switch is refused, the migration and its counts, preset filtering and headings, the lens buttons, user zoom and device zoom, the camera choice, the lens lock rule, the scenes per mode, the log lines; and a source scan that fails when the Zoom tab, the Focus tab, the camera or the remote stops consulting the mode.
- `ScopeModeCheck` also: the refusal reasons (photos in flight, armed trigger), RAW per mode, the level line's hysteresis and sideways angle, old saves and older builds (mirror types declared like the app's, plus a scan that every E23 field is Optional with a nil default; the app's own types need UIKit and AVFoundation and cannot build on the Mac), ready-made ids by name (a user's own "Portrait" is never tagged), and a scan for each review fix.
- `ScopeModeCheck` also (section 11): the keys per mode, where a mode's settings come from, a simulated Scope (Action) → No scope → Scope round trip, the Photo default, the selected configuration per mode, the per-shot quality rule, the log lines, and a scan that fails when a path goes back to one shared set or a No scope Single stops asking for `.quality`.
- `MountingModeCheck`: `setScopeMode` is refused while mounting (an explicit check, besides its scan that every command is listed).
- `ReadyMadeCheck`: the 17 ready-made ids and their Czech. The presets per mode are checked in `ScopeModeCheck` with `QuickSettings.presets` itself; `QuickSettingsCheck` is unchanged.
- The in-app self-check (`SCOPE_MODE_SELF_CHECK`) reads what is drawn: the Fit to eyepiece and scope focus assistant buttons count themselves while on screen (`ScopeAidsOnScreen`), a second after each switch, together with the frame queue's ring search and the camera in use.
- Layout matrix (`DigiScopeUITests/LayoutMatrixUITests.swift`): `<p>-STATE-NOSCOPE` (camera and remote: the switch, the Zoom tab's lens buttons and the Focus tab in No scope) and `<p>-STATE-MOUNTING-PRESETS` (the list after mounting). Mac remote screenshots: `noscope` state (`Tools/MacTests/MacRemoteLayout/run.sh`).

## 9. Differences from the design, and why

- **Where the switch sits:** at the start of the top bar (as the design's drawings show), not left of the ⋯ (as its text says). The bar takes the first form that fits: the two-part switch (iPad, Mac), the one button with icon and short name, the one button with the icon alone (VoiceOver still reads "Mode: Scope"), and on the narrowest phones (320 pt, where Settings already has its own second row) the one button with its short name at the start of that second row. So the bar keeps one row wherever there is room for the icon; which form each iPhone gets is for the device layout matrix to confirm.
- **Night (no scope)** is Stack 12 with auto exposure. It does not cap the shutter at 1/15 s: that is not one of the shutter-limit choices (Any, 1/250, 1/500, 1/1000), and a value outside them would show as "Any" on the Shoot tab. Nor does it lengthen the shutter on a tripod yet.
- **The Camera Control slider** (iPhone 16 and later) covers 1× and up in No scope; the 0.5× lens is reached with the Zoom tab's button, the slider or a pinch.
- **Finishing mounting opens the preset list** on every normal launch; on test launches only with `-diagPresetsAfterMounting YES` (the layout matrix passes it), because the other device suites turn mounting off and go straight on to the shutter.
- **Review**: Review's search finds "No scope" (it is in the caption of every No scope photo), which stands in for a mode filter for now.
- **Grid, level and exposure warnings** are per-phone screen options, not saved in configurations, so the scenes do not switch them on.
- **Review filter by mode** (the Mac as review app) is not in this item: the mode is in every new photo's setup record and the session log, ready for the filter.

## 10. Scope focus at infinity by default (2026-12-30)

Operator, 2026-12-30: "focus should be on infinite in scope mode by default unless the user has changed it on purpose in a profile there is no scenario I can think of on scope where we would want to change it except to see it is working". Evidence: in the 29 Dec field session (iPhone 13 camera, iPad Air remote, build 12) the camera came up with "focus locked at lens 0.8314" and the operator dragged the Focus slider between 0.43 and 1.0 looking for a sharp picture.

**The rule** (`DigiScope/ScopeFocusRule.swift`, Android `ScopeFocusRule.kt`; checked by `ScopeModeCheck` and `ScopeFocusRuleTest`):

| Mode | Active configuration | At camera start, switching into Scope, resume, session restart, loading |
|---|---|---|
| No scope | any | unchanged (autofocus etc., as before) |
| Scope, mounting on | any | unchanged (mounting sets ∞ itself) |
| Scope, focus assistant running | any | unchanged (the assistant holds the lens) |
| Scope | none, or its focus not chosen | **focus locked at infinity** (iPhone lens position 1.0 through the Focus tab's ∞ path, `setLensPosition`; Android manual focus 0 diopters, autofocus off) |
| Scope | focus chosen on purpose (`focusChosen`) | that configuration's focus: its locked lens, or autofocus |

The active configuration is the one being loaded, otherwise the selected one when it belongs to Scope. The last settings (`cameraSettings`) are not a profile: a manual focus left there never comes back in Scope.

- **Tap**: in Scope with the focus at infinity a tap on the picture sets the exposure only (never refocuses), whatever the tap setting. With the focus moved off infinity on purpose, the tap setting applies as before.
- **Manual focus stays available** ("to see it is working"): the slider, −/+ and Auto work in Scope. A change is temporary: the next camera start, switch into Scope, resume or restart goes back to infinity.
- **Saving**: a Save or Update in Scope stores `focusChosen: true` only when the focus is not at infinity at that moment (logged `SCOPE_FOCUS_MANUAL`); at infinity nothing is chosen, which is the same as the default.
- **Indicator** (camera phone, iPhone/iPad/Mac remote, Android): the top bar's focus badge reads "∞" in Scope at infinity (VoiceOver "Focus ∞"; EN "Focus ∞", CS "Ostření ∞"). Off infinity the badge is highlighted (MF or AF) and the strip below the photo shows "Focus manual 0.83" or "Focus auto" (CS "Ostření ruční 0,83", "Ostření auto") with "→ ∞"; a tap sends `focusAtInfinity` (hint "Back to focus at infinity" / "Zpět na ostření na nekonečno"). The remote works this out from the state it already gets (`scopeMode`, `isFocusLocked`, `lensPosition`, `mounting`, `scopeFocus`): no new state field, and a camera phone without `scopeMode` shows nothing new. The browser remote is not changed in this item.
- **Presets**: every Scope ready-made (Action, Moon, Planets, Stars, Night scene, Meteors, Aurora, Birds and wildlife, Landscape) is offered with focus ∞ and tap = exposure only (`NightSetups.offer`, the Action offer, `ScopeScenes`). No scope scenes are unchanged.
- **Migration** (once, `setupLibrary.scopeFocus = 1`, before the start's restore): each Scope configuration — a ready-made one becomes focus ∞ and tap = exposure only; the user's own with a locked lens below 0.99 stays and is marked `focusChosen`; the user's own on autofocus or at ∞ becomes focus ∞. No scope ones are untouched. The last settings in Scope move to ∞. Logged with counts (`SCOPE_FOCUS_MIGRATION`).
- **Logs and self-check**: each apply logs `SCOPE_FOCUS_INFINITY` (or `SCOPE_FOCUS_MANUAL` for a profile's focus) with the lens found; a second later the camera is read back: `SCOPE_FOCUS_CHECK` (WARN when the lens has not reached 0.99) and `SCOPE_FOCUS_SELF_CHECK`, the same shape as `SCOPE_MODE_SELF_CHECK`. User focus commands in Scope log `SCOPE_FOCUS_MANUAL` (at most once a second while a slider moves) or "back to infinity".
- **Device checks still needed**: that lens position 1.0 (iPhone 13) and 0 diopters (Pixel) is actually sharp through the scope on a distant subject; the WARN line never appears at start, resume and switch; the strip chip fits at 320 pt next to the other chips.

## 11. Each mode its own settings; No scope photos like the Camera app's (2026-12-30)

Operator, 2026-12-30 (iPhone 13, build 12): "the image when I use no scope is not good - in fact it is much worse than when I use the standard iphone camera", and "I see now it was automatically set to action".

**Causes (from the iPhone 13 log, 08:40–08:49 UTC):**

1. One shared set of last settings (`cameraSettings`), one set of picture adjustments (`pictureSettings`) and one selected configuration served both modes. Scope's Action settings (Burst 15 keep 3, fast shutter, 1/1000 s shutter limit, pre-capture 1 s, high-speed burst, manual white balance 4469 K, zoom 2×, AE lock, Shadows 1 / Highlights 4) were restored in No scope, and "Action" stayed selected.
2. So a No scope Single was taken with speed priority ("single: fast shutter (speed)", "asks for processing: speed"), at 1/1000 s and ISO 7616 (the shutter cap), at 5.56× on a phone with no telephoto (digital crop of the wide lens), and re-encoded by the app with the picture adjustments; 9 live-frame "pre-capture" photos were saved with it. Each one alone makes a photo worse than the Camera app's.
3. Not a cause: the session preset is `.photo` with the camera's own format (4032×3024, HEIC), `maxPhotoQualityPrioritization` is `.quality`, constituent photo delivery is off and the virtual camera switches lenses automatically between photos.

**The rule** (`DigiScope/ScopeModeSettings.swift`, Android `ScopeModeSettings.kt`; checked by `ScopeModeCheck` and `ScopeModeSettingsTest`):

| Stored per mode | Scope (existing keys) | No scope |
|---|---|---|
| Last camera settings | `cameraSettings` | `cameraSettings.noScope` |
| Picture adjustments | `pictureSettings` | `pictureSettings.noScope` |
| Selected configuration | `scopeMode.selected.scope` | `scopeMode.selected.noScope` |

- **Leaving** a mode saves its settings under its own key and remembers its selected configuration. **Entering** a mode (switch or launch) puts back its own; the first time in No scope (no key yet) it is the **Photo default**. Nothing is saved while the camera swaps. Every existing user's settings stay Scope's, so nothing is lost; a phone left in No scope with Scope's values starts No scope once from the Photo default.
- **Photo default** (as the iPhone's Camera app): 1× (the main lens, its whole sensor), continuous autofocus with tap = focus + exposure, auto exposure without a shutter cap or lock, EV 0, auto white balance, Single, Fast shutter off (quality), no pre-capture, no high-speed burst, no RAW, no motion trigger, Haze off and no Detail, Contrast, Shadows, Highlights or edge protection (the photo is saved as the camera made it, never re-encoded).
- **A deliberate profile wins:** loading a configuration (of either mode) sets everything it holds, as before; the per-mode restore stands aside for it.
- **Selected configuration:** entering a mode shows its own remembered one if it still exists there, otherwise none — never the other mode's.
- Per-phone screen options (grid, timer, warnings, theme, night) stay shared, as before.
- Photos' aspect ratio (2026-12-30, `Design/Aspect-Ratio.md`) is one of the camera settings, so each mode keeps its own (`aspectRatio` inside `cameraSettings` / `cameraSettings.noScope`, absent = 4:3) and configurations carry it; the Photo default is 4:3. Eyepiece square is offered in Scope only; arriving in No scope it is used as 1:1 and logged.

**Quality per shot.** `PhotoQuality.prioritization` decides: `.quality` unless the person's Fast shutter, a Burst frame or an overlapped capture asks for `.speed`; nothing with Bayer RAW (iOS refuses it). Apple: `.quality` = "photo quality is most important, even at the expense of shot-to-shot time"; `.speed` = "speed of photo delivery is most important, even at the expense of quality" (`AVCapturePhotoOutput.QualityPrioritization`); a shot cannot ask above `maxPhotoQualityPrioritization`, which is `.quality` at start and is set again after every camera swap. Zero shutter lag and responsive capture stay on (Apple's Camera uses them; they change when the frame is taken and let processing overlap, not the processing asked for). Fast capture prioritization stays on: per WWDC23 "Create a more responsive camera experience" it only eases processing while photos are taken in quick succession, as the Camera app does; the per-shot line records it so a rapid series can be told apart. Burst, the high-speed burst and pre-capture are lower quality by design and are not part of No scope's default.

**Not changed, and why:** the preview's video stabilization (it changes how the live picture looks, not the photo); the format (the `.photo` preset already gives the camera's default photo format; no format is forced anywhere, which the source scan enforces).

**Logs:** `SCOPE_MODE_SETTINGS` (settings kept, settings entered with where they came from and what differs from the Photo default in No scope, the selected configuration) and `PHOTO_QUALITY` (each camera photo, and the photo output at start and after a swap), see section 6.

**Device comparison still needed:** same scene, same moment, justScope No scope (Photo default, 1×) against Apple's Camera at 1× in daylight and indoors; compare at 100 % (detail, noise, HDR in the sky and shadows); the log's `PHOTO_QUALITY` line must read `prioritization=quality … picture=as the camera made it`.

## 12. The switch's green outline and the front/back tilt (2026-12-30)

Operator, 2026-12-30 (iPhone 13, build 12): "when choosing scope and no scope highlight the outline of the button that is on with a green line so it is clear that one is active", and "there is a horizon level helper in the screen which is quite nice, is there any way to put also a front and back level helper so tilt front and back not just side to side?"

**The switch** (`ScopeModeSwitch.swift`; Android `ModeSwitch` in `CameraScreen.kt`; the browser remote's header switch):
- The part that is on has a 2 pt green outline (theme colour "good", `ThemeGood` / Android `good`: #30D158 on a dark theme, #1E7B34 on Daylight, the theme's On colour in Night, where green would go dark under the red filter, and wherever the green stands out less than 3:1 against the theme's panel or background). VoiceOver and TalkBack read it as selected.
- Phones now show both parts as icons (binoculars | camera) where they fit, before falling back to the one-button forms; the one button, which shows the mode that is on, is outlined too. iPad and Mac keep the two parts with names.

**Front/back tilt** (`ScopePitch.swift`; Android `LevelMath.pitchDegrees`):
- The back camera's elevation from the same gravity reading as the level line: asin(gz / |g|) on the iPhone (CoreMotion gravity), asin(−az / |a|) on Android (the accelerometer reads the reaction to gravity). The camera's axis is the phone's −z axis upright or sideways, so the same formula is right both ways; 0 means the camera points level, which is also the useful zero on a scope.
- Shown under the level line, never turned with it: an arrow and "4.5° up" / "4.5° down" (CS "4,5° nahoru" / "4,5° dolů"), or "Level" (CS "Vodorovně") within ±1°, on a chip. VoiceOver "Camera pointing 4.5° up" (CS "Kamera míří 4,5° nahoru").
- 0.5° steps with the level line's 0.2° hysteresis band; worked out only when the level line is (no extra sensor or per-frame work); sent to the remote with the roll (`levelPitch` in the state, Optional, nil from an older camera phone, which then shows the line alone), at most twice a second.
- Shown wherever the level line is and only with it; its own ⋯ switch "Front/back tilt" (CS "Náklon vpřed a vzad", key `levelPitch`, on by default, per device) under "Level line", greyed while the line is off. Logged "front/back tilt switched on/off (camera phone|remote)".
- The level line's "level" colour is now the same green (it was the theme's On, yellow in Standard), so the line and the tilt reading agree.
- **Checks**: `ScopePitchCheck` (upright, sideways, flat, rolled, units, steps, hysteresis, the source scan that the screens pass the pitch wherever they draw the line); `ThemesCheck` (good colour per theme, 3:1); Android `ScopeModeTest`, `ThemesTest`.
- **Device checks still needed**: on the iPhone 13 held upright and sideways, the reading says level when a spirit level on the phone's back edge does; the green outline is clear in sunlight and in Daylight and Night; VoiceOver reads "selected" on the part that is on.

## 13. The level line and the front/back tilt in Scope too

Operator, 2026-12-30 (iPhone 13, build 12): "I dont see the tilt and horizon helper in the scope mode - only in non scope".

- Q4 had put the level line in No scope only; it is now shown in both modes (`ScopeAids.levelIndicator` true for Scope; Android `ScopeModeRules.showsLevel` true for both). The same switch, key and default (`levelIndicator`, on), the same tilt switch (`levelPitch`); the camera phone and the remote both list them in Scope.
- On a scope the phone sits on the eyepiece, so the side-to-side line shows whether the picture is level, and the front/back reading is the eyepiece's elevation: the scope's own on a straight scope, the scope's plus the eyepiece's angle (typically 45°) on an angled one. No correction is applied, because the app does not know the eyepiece angle.
- Cost unchanged: the same motion readings, worked out only while the line can be seen. A camera phone from before this change sends no tilt in Scope, so the remote shows no switch for it then.
- **Checks**: `ScopeModeCheck` (Scope has the aid; the model gates on `ScopeAids.levelIndicator`; a scan that neither screen offers the switch in No scope only); Android `ScopeModeTest`.

## 14. Calibrate scope level from the ⋯ menu, and the scope's own up/down angle

Operator, 2026-12-30: "also the calibration function doesn't make sense to me" / "for the tilt and so on" / "calibration should be quickly available from main menu".

- **What the user sees.** In Scope, the ⋯ menu's first row is **Calibrate scope level** (Czech **Kalibrovat náklon dalekohledu**). Tapping it shows one line over the upper part of the picture, "Point the scope level (or at a distant point at eye height) and hold still", with a 3 – 2 – 1 countdown and Cancel. Held still: "Scope level calibrated: eyepiece at 44.5° to the scope" (the angle between the phone's camera and the scope). Moved: "Hold still and try again". From then on, in Scope, the front/back reading under the level line is the **scope's** up/down angle, not the phone camera's, with a small **cal.** mark (Czech **kal.**); VoiceOver and TalkBack say "Scope pointing 2° up". The side-to-side line is unchanged. No scope ignores the calibration (the camera's own angle, as before). Not offered in No scope.
- **How.** The existing level method (`ScopeAim.calibrate` with no bearing and elevation 0: the last second of readings, every one within 3° of their mean). The countdown runs on the device where the row was tapped; the remote (iPhone, iPad, Mac) counts down on its own screen and then sends the existing `calibrateAim` command with bearing nil and elevation 0, so the camera phone calibrates from its own last second; the result comes back as the camera phone's message. The remote shows the row only when the camera phone is in Scope and takes the command (its Setups state has `aimCalibrated`). The calibration is the same saved one as Settings → Location → Calibrate aim… (method "level"), so photos record the scope's elevation too, and it is dropped as before when the phone is handled (over 1.5 rad/s).
- **The scope's elevation costs no extra sensor work.** Gravity alone gives an elevation: with the scope's axis `a` in the phone's frame (the calibration's x, y, z) and gravity `g`, elevation = asin((a · −g) / (|a| |g|)) — one dot product on the reading already taken for the level line (`ScopePitch.scopeDegrees`; Android `LevelMath.scopePitchDegrees` with the accelerometer, which reads "up", so the sign flips). The camera's own axis (0, 0, −1) gives the old reading. `ScopePitch.reading` / `LevelMath.pitchAxis` pick the scope's only in Scope with a calibration. A change of source restarts the 0.5° steps (the two differ by the eyepiece angle).
- **Android.** Same row (`menu-calibrate-level`, first on the first page in Scope; nine rows, within `MenuGroups.MAX_ROWS` 10), same countdown, words and mark. Its orientation sensor runs only while "Record location and direction" is on, so the quick calibration uses the level sensor's smoothed accelerometer instead (`ScopeAim.calibrateLevelFromGravity`: each reading's camera axis laid horizontal in its own vertical plane, the same 3° rule; a JVM test proves it gives the same axis as `calibrate` with no bearing). The level sensor is kept on during the countdown even when the Level switch is off (nothing is drawn then). The browser remote has no row yet.
- **Settings → Location → Calibrate aim…** stays for the compass direction (a landmark with a map bearing) and for Clear; its text is now in plain words and says the menu row does the quick level one.
- **Logs.** `scope level calibration: started from the ⋯ menu (camera phone|remote), hold still 3 s`; `… cancelled (…)`; `… succeeded (<source>): eyepiece at X° to the scope, spread Y°`; `… failed (<source>): moved, spread Y° (limit 3°)`; the existing `aim calibrated …` / `aim calibration failed …` lines now carry the spread; once per change `front/back tilt: the scope's elevation (calibrated, eyepiece at X° to the scope)` or `… the phone camera's elevation (scope level not calibrated | No scope, any calibration ignored)`. Android: `level.calibrate_start`, `level.calibrate_cancel`, `aim.calibrated` / `aim.calibrate_failed` with `source` and `spreadDeg`, `level.pitch_source`.
- **Checks**: `ScopePitchCheck` (straight scope 0° offset, 45° angled eyepiece, phone rolled 20° on the adapter, turned in azimuth, agreement with `ScopeAim.scopeAngles`, a moving scope's spread, No scope ignoring it, menu rule and log lines; scans for the row in Scope only on both screens, the "cal." mark, the reused command); Android `ScopeAimTest`, `MenuGroupsTest.calibrateScopeLevelFirstInScopeOnly`; strings in both languages (`CzechParity`, Android `StringsTest`). Not yet checked on a device: that nine rows fit the 320 x 693 pt menu in Czech (the layout matrix "fits" check covers it).

## 15. Mounting in the presets (J4, 2026-12-30)

Each configuration also records its **mount** (Scope / Adapter in Scope mode, Tripod / Handheld in No scope); a configuration without one reads Scope in Scope and Handheld in No scope (ready-made scenes have their own). Loading a configuration sets the current mount with its mode; the shutter hold keeps listing the current mode's presets only (section 4) but puts the current mount's first. Full design, names and decisions: `Design/Mount-In-Presets.md`.

## 16. The phone hold per mode (build 13, 2026-12-31)

Operator: "in scope mode it makes sense that it all stays upright, in camera mode it doesn't right?" Scope saves photos at the hold measured by **Calibrate scope level** (section 14), rounded to a quarter turn (portrait without one), never the live reading; its aspect ratio defaults to **Auto**. No scope saves every photo and video level with the horizon (kept while the phone faces up or down), turns its icons, and the remote shows its picture upright. The level line is no longer drawn while the phone lies nearly flat (the front/back reading stays). Full design, log lines, checks and the manual check: `Design/Phone-Hold.md`.
