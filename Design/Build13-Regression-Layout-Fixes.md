# Build 13 regression: layout and UI fixes

**File:** Design/Build13-Regression-Layout-Fixes.md
**Description:** What the build 13 device regression (release/build13 at 92f5a4d, iPhone 12 camera phone, iPad Air remote, night of 2026-12-31) found on the screens and in the UI tests, what was changed, and the decisions left for the operator to review.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 layout fixes)
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 leftovers, worktree-agent-a014b8f2df300df62): section 8, the four leftovers (Android banner and Review tip, pre-capture count, R12 haze)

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

## 8. The four leftovers (2026-12-31 morning, worktree-agent-a014b8f2df300df62)

### 8.1 Android AND-STATE-TRIGGER-ARMED: the "PAUSED" badge and "Photo saved" banner

**Found:** the three FAILs (PAUSED "needs 118 %", banner "needs 970 %", banner contrast 1.51:1, text #ffcc00 on #ffffff) were measured on pixels of a different screen. On the emulator's moving scene the armed trigger fired between the uiautomator dump and the screenshot: the dump held PAUSED and "Photo saved", the screenshot showed ARMED and no banner, so the banner's box was read on the white picture and the ARMED badge's yellow. The banner itself is the theme's text on the theme's chip (dark panel at 90 %), far above 4.5:1 when it is really there.

**But a real defect was behind it:** captured on purpose (new entry **AND-STATE-TRIGGER-SAVED**: armed, shutter with the 2 s timer, the banner held by the debug extra `diagMessageSeconds`), the banner, centred 30 dp from the picture's top, lay over the ARMED badge at 320 dp. The layout matrix did not report the overlap because the banner's test tag sat after its inner padding, so only its text was in the dump.

**Changed (Android):** the banner goes below the top-left badge column (`BannerPlace.top`: 30 dp, or the column's bottom + 4 dp when that is lower; logged `layout.banner` with `top_dp` and `badges_dp`), and its tag covers the whole chip. **Layout matrix:** every entry is captured as dump, screenshot, dump again, taken again (at most 3 times) while the visible texts changed, and on a screen seen changing a pixel verdict (cut short, contrast) on a changing text is a WARN, as are the trigger badge's words (they flip faster than a dump on the emulator). Tests: `BannerPlaceTest` (3), layout matrix self-test (5 new expectations).

**iPhone twin:** the iPhone shows messages in the strip under the photo, never on it (`PhotoInfoStrip`), and its ARMED / PAUSED capsule is `fixedSize`; nothing to change. Its banner contrast is the theme text on the theme chip, checked by the iPhone layout matrix.

### 8.2 Android AND-REVIEW-GRID: the one-time "choose several" tip over the last row

**Changed:** Android draws the tip above the grid in its own room (the grid starts below it while it shows, 7 s); the iPhone's, which lay over the first row, now takes room at the top of its scroll view the same way (`holdHints(_:inset:)`, logged "hint shown above the content"). Emulator: the tip above the grid, no overlap (phone320 EN).

### 8.3 Pre-capture "43 frames where 5–18 are expected"

**Finding (evidence: the camera log of run-20261231-011602-79457, C05-fast-single-8-precapture):** neither pre-roll (d918a06) nor the 12-unit save limit changed how many frames are kept. The camera phone's own taps came at 1.4 a second (8 presses over 5.10 s, thermal serious), and every frame was saved once (10 + 4 + 0 + 8 + 0 + 9 + 10 + 2, each press noting the frames the previous one took). The checker's own rule is "the span of the presses plus 1 s at 10 a second": 61 frames for 5.10 s. The fixed 5–18 fitted only presses within about 0.4 s (the remote's 17 a second, 11 frames that night). **The expectation was wrong:** `check-shutter-logs.py` now computes the bound from the presses' span (`precapture_bounds`: 0.40 s gives 5–18 as before, 5.10 s gives 5–65).

**A real defect found on the way, fixed:** each press's window ended when its capture task ran, not at the press. A task waiting behind an earlier capture ran up to 1.23 s late, so a press saved frames from after it as "from before the press" (`pre-capture: 9 frames … (oldest 0.96 s before)` 1.23 s after the press). Now the window is claimed and its frames fetched at the press (`preCaptureTake`, before the ring, which holds only the pre-capture length, drops them); each line says `window ends at the press, newest X s before it, capture started Y s after the press`, and the checker fails a frame from after a press.

**Device (iPhone 12, camera only, run-20261231-081120-32697, 08:11–08:19 UTC):** shutter-camera-precapture PASS (31 of 31 steps, 0 log problems): 8 presses in 0.99 s, 14 frames (bound 5–24), capture started 0.00–0.25 s after the press, newest frame 0.05 to 0.14 s before each press.

### 8.4 R12: both shots taken with haze High

**Cause (camera log, R12, 02:12:05):** the remote's shutter, haze High and shutter arrived within 4 ms. The first press queued its capture task; the haze change ran before that task, and the task read the picture adjustments when it started, so both photos were taken and saved with High. A person on the remote changing haze just after pressing gets the same. The camera-side step (C12) passed because its taps are 120–250 ms apart. **An app defect, fixed:** the adjustments are read at the press (`pictureAtPress`) and logged when they changed before the shot started (`picture changed between the press and the shot's start (122 ms; now …): this shot keeps the press's …`). Timer and Steady still read them at the shot (the photo is taken then).

**Test:** new step **fast-adjustment-same-instant** (both roles): shutter, haze High, shutter sent back to back as the link delivers them; checked by `check-shutter-logs.py` like -between. **Device (same run):** shutter-camera PASS (40 of 40 steps, 0 log problems); C13-fast-adjustment-same-instant: first shot haze Off, second High, the change logged 122 ms before the first shot started. The remote role (R12, R-same-instant) waits for the iPad's UI automation: a **morning check**.

**Android (not changed, follow-up):** `shutter()` posts the capture to the camera thread while a browser-remote picture command updates the settings at once, so the same race is possible when the camera thread is busy (read in the code, not reproduced). Carrying the press's settings needs `pendingPress` to become a queue; recorded in android/PARITY.md.

### 8.5 Checks

Mac checks 89 / 89 (new: ShutterLogCheck, `Tools/DeviceTests/test-check-shutter-logs.py`, 8 cases); iOS and Mac Catalyst builds; Android JVM 1044 tests, 0 failures; Android layout matrix (emulator, phone320, phone411, tablet; EN and CS) for AND-STATE-TRIGGER-ARMED, AND-STATE-TRIGGER-SAVED and AND-REVIEW-GRID: **PASS, 0 FAIL, 95 WARN in 18 screens** (after merging release/build13 at cf46ce6; WARNs are the long-standing under-44 dp controls and five "screen kept changing" notes on the emulator's moving scene, none a verdict left unjudged). The one-time Review tip shows only on the run's first Review grid (phone320 EN: above the grid, no overlap). Photos the device run took (48, named TEST_…, in the tests album) are listed in its shutter-*-check.txt; not deleted (iOS asks at the phone, nobody there overnight).
