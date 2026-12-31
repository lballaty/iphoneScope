# Phone hold: which way round photos are saved in Scope and No scope, and Scope's Auto shape

**File:** Design/Phone-Hold.md (in the justScope repository)
**Description:** How justScope handles a camera phone held at any angle (build 13): Scope's fixed hold from the mount's scope level calibration, Scope's new Auto aspect ratio, No scope's horizon-level photos and videos for every output, icons that turn in No scope, the remote's upright picture, and the orientation defects fixed with it (dark master hold, flat cutoff, Stack size check). The operator's words, the behaviour, the log lines, the checks, the device test and a short manual check for the operator. iPhone, iPad and Mac side; Android follows the same rules (android/PARITY.md).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3)
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb: straightening decision recorded)

## Why (the operator's words, 2026-12-31, verbatim)

- "in scope mode it makes sense that it all stays upright, in camera mode it doesn't right?"
- "since the aspect ration that makes most sense in scope is square it probably doesn't make sense to have the user to have to think about what position the phone is in ... it will be mostly upright but can be at some angle due to the ways in which scopes are made and also moving iwth the scope"
- "but for zooming in a different aspect ration might make sense"
- On straightening (proposed, **not built**): "I'm not clear about the straightenin you are talking about i don't know that it's needed". **Decided 2026-12-31 (~18:58 UTC): not in this release.** After a plain explanation the operator answered "ok agree" to leaving it out; revisit only if they see tilted photos in field use. See "Straightening: proposal kept, not built" below.

The lead proposed the design below and said it would go ahead unless told otherwise; the operator did not object.

## 1. What the person sees

**Scope**
- The screen stays upright, as before. Photos are saved the way the phone sits on the mount: after **⋯ → Calibrate scope level**, the phone's roll measured then, rounded to the nearest quarter turn. A phone clamped sideways saves landscape photos; upright, portrait. Without a calibration, photos are portrait.
- Pointing the scope steeply up or down never flips the photos (the live reading is not used in Scope).
- **Aspect ratio** (Shoot → More…) is **Auto** by default (Czech **Automaticky**): the Eyepiece square while the eyepiece circle is in the picture, the whole picture (4:3) once zoomed in so far that the picture fills the circle. Any ratio the person picks stays picked; Auto never overrides it. The remote's Shoot panel offers the same choice.

**No scope** (like the Camera app)
- Every photo and video is saved level with the horizon whichever way the phone is held: Single, Burst, brackets, Stack, Lucky, Repeat, video, video pre-roll, pre-capture, sharpest-before-the-press and high-speed burst.
- While the phone faces nearly straight up or down (photographing a page on a table), the last hold is kept.
- The camera screen's icons and short labels (AF/AE/WB badges, loupe, full screen, ⋯, the shutter's countdown, the last photo) turn to stay readable; the layout does not move.
- The remote shows the camera's picture upright (turned to 4:3 when the camera phone is held sideways); taps and holds on it focus where they land. In Scope the remote shows what the eyepiece shows, unturned.

## 2. How it is built (iPhone)

- **Rules** (pure, Mac-checked): `DigiScope/PhoneHold.swift`. Hold as the capture angle: 90 upright, 0 top to the left, 180 top to the right, 270 upside down.
  - Scope: `AimCalibration.holdDeg`, recorded by every scope calibration (the mean "up" in the phone's frame over the calibration's second of readings, `ScopeAim.holdDeg`), rounded to a quarter turn. A calibration made before build 13 has none: portrait (logged as such; calibrate again to get the hold).
  - No scope: from the gravity reading the app already takes ~30 times a second (`MotionMonitor.rollDeg`, no extra sensor work, a few comparisons per reading); a new quarter turn only 15° past the half-way (60° from the current hold), so it does not flicker at 45°. Nearly flat (|gz| / |g| > 0.85, about 32° from flat, Android's cutoff) the roll is nil and the hold is kept. Without a motion sensor (a Mac), the camera's own horizon-level reading.
- **Capture side**: `DigiScope/PhoneHoldCapture.swift`. `refreshHold()` on each motion reading and at each press; `captureHoldAngle` is what every capture path reads (the photo connection's rotation at each press, the photo's Flip, Lucky's frame turn, the aspect crop's hold). A multi-frame run keeps the hold it started with (`beginHoldRun`): Stack, long stack, dark frames and a whole Repeat run (timelapse and star trail frames must be one size).
- **Live-picture photos** (pre-capture, sharpest before the press, high-speed burst): `FrameSaving.photo(…, orientation:)` turns the sensor frame to the hold (audit defect 1; before, always portrait). Their aspect crop now keeps the hold (`forLiveFrames` removed).
- **Video**: the track's turn is the hold at the start of the recording (`recordingHold`). **Pre-roll**: its writer is made when armed, so the hold at the press is set at export on a passthrough composition (`VideoRecorder.exportPreRoll(rotation:)`; no re-encoding; audit defect 2).
- **Icons**: `DigiScope/HoldIconTurn.swift` (`.turnsWithHold()`, `rotationEffect` only, so layout and touch areas stay; 0.25 s ease). The camera screen sets the turn; the remote never does, so its shared Shoot panel stays upright.
- **Remote**: `RemoteState.hold` (No scope only; nil in Scope and from older builds). `RemotePreview(pictureTurn:)` turns the picture with its grid, warning marks, peaking marks and aspect mask as one; taps and holds map back exactly (`PhoneHold.portraitPoint`). The loupe is not turned (its drag and mini-map work in the camera's own picture). The level line on the remote turns with the picture.
- **Auto aspect** (`AspectRatio.auto`, `AspectAuto` in `DigiScope/AspectRatio.swift`): uses the eyepiece ring Fit to eyepiece already finds (zoom-1 terms) and its fit zoom (the zoom at which the frame lies wholly inside the circle, its soft edge allowed for). Square below the fit zoom; whole picture at or past it; back to the square only below 90 % of it (the margin). No circle found yet: the whole picture (nothing is cut on a guess).
- **Stored per mode**: `storedValue(scopeMode:)` leaves the mode's default out (Auto in Scope, 4:3 in No scope), so an old Scope save without a ratio is Auto (intended) and a 4:3 chosen in Scope is stored and kept.

## 3. Defects fixed with it

- **D3 dark master hold.** `DarkFrameInfo.hold` records the hold; for a stack the master is turned to the stack's hold (hot pixels sit on the sensor, so the turn is exact: checked pixel for pixel on a Mac) and `matches()` requires the same hold. A master from before build 13 is taken as portrait or the sensor's landscape by its shape.
- **D6 flat cutoff.** The level line is not computed while the phone is nearly flat (it spun). The front/back tilt reading stays (the scope's elevation matters most when it points high), shown alone in the same place.
- **Stack size check.** A frame whose size differs from the first is left out and logged (as long stack and trails do); with the run's hold kept it should not happen.

## 4. Shared names (both platforms)

| What | Value |
|---|---|
| Hold | capture angle 0 / 90 / 180 / 270 |
| Flat cutoff | |gz| / |g| > 0.85 |
| No scope margin | 15° past 45° |
| Auto aspect raw value | `"auto"` (Scope only; No scope uses 4:3) |
| Auto margin | back to square below 0.9 × fit zoom |
| Remote state field | `hold` (Int, No scope only) |
| Test switch | iOS `-diagFakeHold <0|90|180|270>` (with `-diagCapture YES`) |

## 5. Log lines (always on)

- `phone hold: 0° (sideways, top to the left) from the scope level calibration, Scope, for single [PHONE_HOLD]` at each press (sources: the scope level calibration; a calibration made before build 13: portrait; no scope level calibration: portrait; the phone's hold; kept from before the phone faced up or down; -diagFakeHold (test); the camera's horizon-level reading).
- `phone hold changed: 90° -> 0° (sideways, top to the left), roll -64.0° [PHONE_HOLD]` once per No scope change.
- `phone hold: stack keeps 0° … for every frame [PHONE_HOLD]`, `phone hold: … after the switch to No scope [PHONE_HOLD]`.
- `aim calibrated: … phone hold on the mount 2.1° (photos saved at 0°, sideways, top to the left) [PHONE_HOLD]`.
- `recording writer … hold 0° [PHONE_HOLD]`; `dark frames kept: … hold 90° [PHONE_HOLD]`; `dark frames: master turned 270° from hold 90° to the stack's 0° [PHONE_HOLD]`; `stack frame 4: skipped (size …) [PHONE_HOLD]`.
- `remote picture: turned -90° for the camera phone's hold … [PHONE_HOLD]` on the remote.
- `aspect ratio: Auto now Eyepiece square: eyepiece circle visible (zoom 1.00, …) [ASPECT_RATIO]` on a change; `aspect ratio: Auto at the press (single): 4:3, zoomed in to fill the frame (…) [ASPECT_CROP]` at each press; `aspect ratio: photo cropped Auto as Eyepiece square, …`.
- `photo orientation [PHOTO_ORIENTATION] name=… stored=4032x3024 exif=6 upright=3024x4032 portrait` for every saved photo (read from the bytes handed to Photos).

## 6. Checks

- `Tools/PhoneHold/PhoneHoldCheck` (in `Tools/run-mac-checks.sh`): Scope's hold from the calibration (never the live reading), No scope's margin and the flat cutoff, the fake switch, EXIF orientation, video turn, icon turn, the remote's turn (shown to give the photo's way up for every hold) and exact tap mapping, the dark master turned to every other hold matching pixel for pixel, `matches()` with the hold, Stack's size check, Auto with its margin, the per-mode default and stored value.
- `ScopeAimCheck`: the calibration's hold (upright and angled eyepiece 90, top left 0, top right 180; an old calibration decodes without it). `AspectRatioCheck`: Auto offered first in Scope only, raw values, storing. `PreRollCheck`: a real pre-roll export turned to 0°, 90° and 180° keeps its length and carries the turn.
- **Device test** `Tools/DeviceTests/phonehold.sh` (part `phonehold`, in the default and camera-only runs): a Single in Scope and No scope at each fake hold, then No scope sideways with pre-capture; `check-phonehold-logs.py` checks each press's `PHONE_HOLD` line and every photo's `PHOTO_ORIENTATION` (landscape for 0 / 180, portrait for 90 / 270, the camera photo's EXIF 1 / 6 / 3 / 8, or the turn in its pixels when the photo is encoded again for picture adjustments, as Scope's defaults do). Test photos only (TEST_ names).
- **Device result, iPhone 12, 2026-12-31 11:09–11:14 UTC** (build at the merge 6f462c7, camera-only): every press logged its fake hold and mode; Scope 0 / 90 / 180 / 270 saved landscape / portrait / landscape / portrait (EXIF 1, turned in the pixels: Scope's picture adjustments re-encode); No scope the same shapes with the camera's EXIF 1 / 6 / 3 / 8; No scope sideways with pre-capture saved 11 photos, all landscape; Scope's presses logged "Auto at the press (single): 4:3, no eyepiece circle seen" (no scope attached). The first run's check wrongly demanded EXIF on the re-encoded Scope photos; the check was corrected and passes on that run's log. Settings and found state put back, no new crash reports.
- Layout: the turned icons do not change layout (rotationEffect); the Aspect ratio picker gains "Auto" / "Automaticky" (shorter than "Čtverec okuláru", which already fits 320 pt).

## 7. Short manual check for the operator (really turning the phone)

1. **No scope, sideways.** Switch to No scope. Hold the phone sideways (top to the left) and take a photo. Open it in Photos: it is landscape and the right way up. The icons at the top and the shutter's last photo have turned to read upright.
2. **No scope, upside down and the other side.** Repeat with the top to the right, then upside down. Each photo is the right way up.
3. **No scope, flat.** Hold the phone sideways, then lay it flat on the table, screen up, and take a photo of something on the table. The photo keeps the sideways hold (it does not jump to portrait).
4. **No scope, video.** Record a few seconds held sideways. The video plays landscape, the right way up.
5. **Remote.** With the remote connected in No scope, turn the camera phone sideways: the remote's picture turns upright (wider and shorter). Tap something on it: the camera focuses there.
6. **Scope, sideways on the mount.** Clamp the phone sideways on the scope, run ⋯ → Calibrate scope level, take a photo: it is landscape. Point the scope steeply up and take another: still landscape (it does not flip).
7. **Scope, Auto.** With the eyepiece circle visible, take a photo: it is the Eyepiece square. Zoom in until the circle's edge is gone, take another: the whole 4:3 picture. Pick 16:9 in Aspect ratio: photos are 16:9 at any zoom.

## 8. Decisions made for the operator to review

- **Fake hold in Scope** replaces the calibration's hold (so the device test can check Scope sideways without a mount).
- **Old calibrations** (before build 13) give portrait in Scope until the scope level is calibrated again; the log says so at each press.
- **No circle seen → whole picture** under Auto (rather than a centred square), so nothing is cut on a guess.
- **Front/back tilt kept while flat** (the line alone hides): differs from Android, which hides both; recorded for the Android worker.
- **The loupe is not turned** on the remote (its drag and mini-map work in the camera's own picture).
- **Brackets, Burst frames** take the hold at each photo; only Stack, long stack, dark frames and Repeat keep one hold for the run.
- Straightening (spec item 3): not built; the operator decided on 2026-12-31 to leave it out of this release.

## Straightening: proposal kept, not built

Kept from the build 13 spec so the idea is not lost; the operator decided on 2026-12-31 to leave it out of this release.

- **What it is:** a phone clamped on a scope is often a few degrees crooked, so photos come out slightly tilted. Straightening would read the small tilt from the motion sensor at the press (the level line's roll relative to the calibrated quarter turn) and turn the saved photo by that angle, one angle for the whole run (Stack, Lucky, long stack, trails, timelapse, live long exposure and brackets all use it, so frames still line up).
- **Eyepiece square:** turn about the square's centre; the circle stays whole; corners outside it black; no limit.
- **Whole picture or another ratio:** only up to 5 degrees, cropped to the largest upright rectangle of the same ratio; above 5 degrees saved as is.
- **Skipped:** when the scope points 60 degrees or more up or down (no horizon), and for video. Log angle, pitch, crop percent, or why skipped; the setup record in the photo would carry the angle.
- **Proposed switch:** on by default in Scope, under ⋯ -> Screen and power -> Picture aids, "Straighten photos" / Czech "Vyrovnat fotky".
- **Workarounds today:** re-clamp the phone straighter, or straighten afterwards in Photos.
