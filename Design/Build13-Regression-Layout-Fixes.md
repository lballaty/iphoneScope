# Build 13 regression: layout and UI fixes

**File:** Design/Build13-Regression-Layout-Fixes.md
**Description:** What the build 13 device regression (release/build13 at 92f5a4d, iPhone 12 camera phone, iPad Air remote, night of 2026-12-31) found on the screens and in the UI tests, what was changed, and the decisions left for the operator to review.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 layout fixes)
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 layout fixes)

Results of the failing run: `/tmp/js-b13-regression-results/run-20261231-011602-79457/` (not kept in the repo).

## 1. The Photo / Video switch over the drift arrow

**Found:** on the camera phone at 320 x 693 pt the photo is 187 x 249 pt (panel open). The switch (128 x 36 pt, the photo's bottom left) covered 10 % of it, twice the overlay budget (`OverlayLog.errorShare`, 5 %): "overlay ERROR (camera phone): Photo/Video switch covers 10% of the photo" failed morecard, driftarrow (fake, off, real) and overlays-camera (all 36 of its problems). The layout matrix found it under the drift arrow on every tab (`driftArrow [83,342 153x24] × photoVideoSwitch [74,339 127x36]`).

**Changed (iPhone, iPad, Mac):** two icon buttons, 44 pt each (VoiceOver "Photo" / "Video"), placed by `PhotoVideoSwitchLayout` (VideoSettings.swift, checked by VideoSettingsCheck):
1. stacked (48 x 92 pt) in the margin left of the photo when there is one: it covers nothing (the 320 pt camera screen has a 66 pt margin there; the iPad remote 129 pt);
2. otherwise side by side (92 x 48 pt) at the photo's bottom left, only while that covers under 4 % of the photo; the drift arrow then rises above it (`driftLift`);
3. otherwise not shown (Shoot → Mode still has Video).

Each change of place is logged, e.g. `photo/video switch [PHOTO_VIDEO_PLACE] (camera phone): in the margin left of the photo 187x249 pt, 48x92 pt, covers 0 % of it`.

**Android:** its switch is small (about 100 x 26 dp) and it already lifts the drift arrow over it on a narrow picture (`PV_BESIDE_DRIFT_DP`); not changed.

**Smart suggestions (E29, merged while this was being fixed):** its chip is drawn at the bottom middle too, where the drift arrow is. First the chip was lifted above the drift arrow; on the 249 pt photo it then reached the tilt reading in the middle (device run 2). Now the drift arrow steps aside while a chip shows (the chip is brief and asks for an answer; the arrow comes back when it closes, logged as "drift arrow off screen" / "on screen"), and the chip sits above an inside switch (`PhotoVideoSwitchLayout.chipLift`, iPhone camera screen and remote picture). On Android the chip's lift takes the drift arrow into account the same way (it was 46 dp while a lifted drift arrow sat at 40 to 64 dp).

## 2. The ⋯ menu's Screen and power ran past the screen

**Found:** eleven rows (screen off, field power saver, power saver setting, bright view, drift arrow, zebra level, level line, front/back tilt, Flip picture, Tips; build 13 added Zebra level): IOS-CAM-MENU-SCREEN "fits" FAIL, Tips below the fold in English, Flip picture and Tips in Czech.

**Changed:** what is drawn on the picture moved one level down: ⋯ → Screen and power → **Picture aids** (Czech **Pomůcky v obraze**): Drift arrow, Zebra level, Level line, Front/back tilt, Flip picture, Tips and Suggestions. Screen and power keeps the screen and power rows. Camera phone and remote. The layout matrix opens it (`MENU-AIDS`); `UserSimulation.menuRow` opens Screen and power first.

**Decision for the operator:** a nested submenu is one more tap for these switches. The alternative was a third top-level group, but the top level is full at 320 pt in Czech (nine rows in Scope); moving Grid and Exposure warnings off the top level would have changed the rows the operator uses most and every UI test that looks for them.

## 3. Other layout matrix findings (camera role)

- **Level line and its tilt reading** (`levelIndicator × levelPitch`, phone on its side): by design the tilt chip stays upright under the turning line and the line runs through it when the phone is held sideways (operator 2026-12-30: the chip keeps it readable). A turned line's frame is its bounding box, so any nearby place overlaps it at some roll. Added to `allowedOverlaps` with that reason.
- **Focus aid over the loupe's position box in Czech** (IOS-CAM-STATE-LOUPE, "Ostrost 1124 · nejlepší 1124" 210 pt wide): the badge is no wider than the room right of the box and shows the numbers only ("1124 · 1124") when the words do not fit.
- **STATE-MOUNTING "closed"**: after mounting mode the preset list opens by design (E23 Q9) and covers the ⋯ button. "Closed" is now judged with the list open; the list's own entry checks the screen comes back.
- **REVIEW-MERGE "back"**: the test strip covered the whole back button of Merge exposures, so the tap went to the strip. The button is now tapped with the strip moved away (as Cancel of Send feedback already was).
- **Full screen: the one-time drag tip's × over the "!" tips badge** (IOS-CAM-STATE-FULLSCREEN): the drag tip leaves the tips' column (56 pt) free on the right.
- **The Photos are saved on reminder** lies over the panel's tab bar by design until OK; the No scope walk's tab taps then missed ("the switch did not reach No scope"). The walk inspects it once (STATE-TRANSFER-REMINDER) and closes it with OK; its overlap with the tab bar is allowed.
- **"no summary (xcodebuild exit 1)"**: after that back failure the walk tapped `review.close`, which was not there; a tap on a missing element ends the whole XCTest method, so the SUMMARY line was never printed and the run read as "no summary". The close is tapped only when it exists (else a FAIL line), so the summary always prints.

## 4. holds-themes: 0 of 4

**Found:** only one of the four camera tests ran. `holds-themes.sh` passed `"${(j: :)${pairs#*=}}"`: inside double quotes zsh joins the array before `#*=` runs, so only the first name lost its `ui-holds-…=` prefix and the other three `-only-testing` ids matched no test. Nothing in build 13 changed this; Select photos (00f636a) did not touch the last-photo menu. The `uisession.sh` dry-run plan had the same expression. Both now use `(@)`; test-onesession.sh checks the plan lists four bare ids.

The one test that ran failed for a second reason: in Scope the focus is held at infinity (manual), and an earlier test had left manual exposure (1/15 s ISO 5808), so the hold had nothing to lock ("hold.livePicture: none … manual focus yes, manual exposure yes"). That is the app's correct behaviour; the test now sets Expo → Auto first when the exposure is manual.

## 5. overlays-remote: "overlay 'message' never reported"

**Found:** the remote's overlay sweep taps the picture in full screen to get a message over the photo. In Scope at infinity (the default since build 12) a tap sets the exposure only and showed nothing, so no message came. A person tapping saw no answer either.

**Changed (iPhone and Android, English and Czech):** the tap says what it did: "Exposure set here – focus stays at infinity" (CS "Expozice nastavena zde – ostření zůstává na nekonečnu"), or with manual exposure "Focus stays at infinity – exposure is manual" (CS "Ostření zůstává na nekonečnu – expozice je ruční"), as the manual-focus tap already said "Manual focus kept". ScopeModeCheck (Mac) and ScopeModeTest (Android) check it is there.

## 6. Shutter tests: night or defect

| Step | Verdict | Evidence |
|---|---|---|
| C05-fast-single-8 (camera) | **defect, fixed** | "shutter ignored: 6 photos still being saved" at the 8th press (8 presses in 1.27 s). Each save takes about 1.2 s (adjust 0.4 s, review to the remote 0.2 s, Photos 0.45 s), all serial, so 7 photos were waiting. That does not depend on the light: by day the captures end sooner, so the queue fills at least as fast. |
| R19, R27 (remote), C21, R09 (pre-capture) tap focus | **night only, daylight rerun** | Every one: the single-shot autofocus reported "not adjusting" with no scan seen ("single-shot scan seen: no"), iOS locked the lens itself, then 1.3 to 1.7 s later the lens swept while locked ("focus: lens moved while locked, 0.537 -> 0.478 … not asked by the app"), in a picture at 0 % brightness ("picture very dark", live brightness 0.002 to 0.003, 45 of 50 picture checks with no detail). The readback came during the sweep ("read back while the lens was still moving"). The app never moved the lens; the same steps passed in controls-camera and controls-remote that night. |

**Fix for C05 (decision for the operator):** the save bound is a memory load of 12 units, a photo with RAW counting 2 (`ShutterRules.maxLoad`, `rawWeight`), instead of 6 photos whatever they were: up to 12 processed photos (about 50 MB) or 6 with RAW (as before) may wait. Logged on each queued save ("load 7 of 12"). Android has no such bound.

**Not looked into here (log problems, no step failed):** the pre-capture run saved 43 live frames in 8 presses (5 to 18 expected) and R12's two shots were both taken with haze High; both are in the shutter checks' output for the owner of those features.

## 7. Device runs after the fixes (iPhone 12 camera phone, iPad Air remote)

- 04:40–05:26 UTC (morecard, driftarrow, holds-themes, overlays, layout matrix): morecard camera and remote PASS; driftarrow fake, off and real PASS; holds-themes PASS (4 of 4 UI tests: 1 lock, 2 night lines, last-photo menu shown and closed); overlays camera PASS and remote PASS (0 problems each); settings as found, no new crash report. The camera layout matrix printed its SUMMARY again (9 FAIL each language): the suggestion chip and the transfer reminder, fixed after.
- 06:01 and 06:40 (camera layout matrix only): the chip over the drift arrow, then over the tilt reading; fixed after.
- 07:23–07:37: **layoutmatrix-camera-en PASS** (32 entries, 151 PASS, 0 FAIL) and **layoutmatrix-camera-cs PASS** (151 PASS, 0 FAIL); settings as found; no new crash report.
- The iPad Air's UI automation did not start ("Timed out while enabling automation", 6 tries over 15 minutes, then 3 more), so the remote-role layout matrix is a **morning check** (iPad unlocked, Settings → Developer → Enable UI Automation).
- Android layout matrix (emulator, phone320, English and Czech): AND-CARD-SHOOT-MORE-FULL-NOSCOPE PASS in both after the card change. Still FAIL and not changed here: AND-STATE-TRIGGER-ARMED (the PAUSED badge and a "Photo saved" banner squeezed and cut short, banner contrast 1.51:1) and AND-REVIEW-GRID (the one-time "Tip: hold a photo…" over the last grid row). Both came back on a second run.
