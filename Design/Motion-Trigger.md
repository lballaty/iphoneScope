# Motion trigger (Armed): firing on change, not on drift

**File:** Design/Motion-Trigger.md
**Description:** How the motion trigger tells a local change (a bird, a plane, a satellite, a meteor flash) from the whole field drifting in an untracked scope or a slow change in light. Covers the method chosen, the alternatives considered, the cost per check, battery impact, tests and logs. Applies to both apps: `DigiScope/SceneMotionDetector.swift` and `android/app/src/main/java/com/searchingfool/justscope/MotionTrigger.kt`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, motiondrift)
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, motiondrift)

## The problem

The Android 0.4.0 emulator UI test ("no false fire on a still scene") found that with Armed on, the trigger fired every 6–8 s on a scene drifting steadily at about 12.5 px/s (3× zoom; the drift arrow's log shows the speed). An untracked scope at high magnification drifts in the same way, so in real use Armed kept taking photos of nothing new. The iPhone runs the same algorithm (Android is a port of it), so it had the same weakness.

### Why the old trigger fired

The old trigger (since 2026-12-10 on iOS, 2026-12-24 on Android) compares a 48 × 64 grey grid of the centre 70 % of the picture with a slowly updated background:

- It lines up the whole picture with the background in **whole cells** only (one cell is about 14 px of the upright frame). A shift of 2 cells or more counts as a bump.
- The background is a **running average** (10 % per check, 5 checks a second), always kept in the picture's own coordinates.
- Cells that look changed keep their old background for up to 5 s, so that a bird that lands and sits still keeps counting.

Under steady drift these three rules work against each other. The running average blends pictures from different positions, so the background trails the scene by about 2 cells and is smeared along the drift. The whole-cell line-up cannot remove the fraction of a cell that is left. Edges of craters and stars then look changed, those cells are **held**, and they fall further behind each check until a solid patch forms and the trigger fires. Then it starts again. When the eyepiece's black circle is in the grid, its edge (fixed to the phone while the scene moves) adds a second source.

The synthetic tests below reproduce this on the old code: the drift case fired on Med after 49 s, and the drift-inside-a-circle case fired at checks 33, 65, 101, 129, 157 … (every 6–7 s, as in the emulator).

## What the trigger must do

Fire on **local** change: something entering, moving within or changing in the field. Do not fire on:

- **whole-field translation** (drift of an untracked scope, at any steady speed up to a few cells a second);
- a **slow change in brightness** (cloud, dusk, auto exposure);
- **sensor noise**.

It must keep the existing behaviour: the existing sensitivities (Low 0.006, Med 0.003, High 0.0004 of the inner area in solid changed cells), a bump pauses the trigger instead of firing, a bird-sized object fires on Med within 2–3 checks, a tiny one only on High.

## Method chosen: global-motion-compensated background differencing

This is the "global motion compensation + residual" structure the live-analysis research (`RESEARCH-live-analysis-ring-focus-metering-motion.md`, section 4) identifies as the textbook approach. The old trigger already had it in a coarse form. What changes is that the compensation is now done to a fraction of a cell, and the background follows the drift.

Each check (5 a second, on the same 48 × 64 grid as before, built from the shared grey copy on iOS and the analysis frame on Android):

1. **Normalise brightness.** Divide every cell by the mean brightness of the cells used (inside the eyepiece circle when there is one). A sudden overall change of more than 3 % is treated as light or exposure: start afresh, as before.
2. **Measure the global shift against the background.** Whole cells by the least mean absolute difference over ±4 cells, as before. Then the fraction by fitting a parabola through the squared differences either side of the best whole cell, separately in x and y. A jump of 2 cells or more in one check is still a bump (pause and start afresh). Steady drift is far below that: 12.5 px/s is 0.18 cells a check.
3. **Take the shift out.** Resample the background by the measured shift (Catmull-Rom, bicubic) so it lines up with the picture to a fraction of a cell. Bilinear resampling was tried first. It blurs a sharp crater edge by up to half a cell when the shift is half a cell, which left one cell over High's threshold in the eyepiece case, so it was replaced.
4. **Score what is left.** Use the same rules as before: a cell is changed when it differs by more than 0.15 from the aligned background cell and all 8 of its neighbours, and only solid patches count (a changed cell whose 4 direct neighbours changed too). Fire when the score is over the threshold on 2 checks in a row.
5. **Update the background in its own coordinates.** Blend in the picture resampled into the background's coordinates (10 % a check; changed cells are held for up to 5 s, as before). Then **follow the drift in whole cells**: when the shift rounds to a whole cell, move the background array by that many cells (no resampling, so the background never blurs), and fill the uncovered edge from the current picture. The next check then only has to find the fraction left.
6. **Only inside the eyepiece circle, when one is seen.** Its black surround and edge stay put on the phone while the scene drifts, so they are not the scene. Cells are compared only if they lie 3.5 cells inside 97 % of the circle's radius. The background learns from cells up to 0.5 cells inside the edge. Scene that drifts out of the circle is marked unknown, and is taken straight from the picture when it comes back in, as the uncovered edge is in step 5. Learning it slowly instead left a band at the circle's leading edge that fired at 25 px/s. With no circle, or a circle covering fewer than 100 cells, the whole grid is used as before.

### Why this method

| Option | Per-check cost | Drift | Light ramp | Why not / why |
|---|---|---|---|---|
| **Old: whole-cell line-up + running-average background** | ~0.12 ms (Mac) | **fires every 6–8 s** | ok | The defect. |
| Frame-to-previous-frame difference after alignment | ~0.1 ms | ok | ok | Loses a bird that lands and then sits still: it only changes for one check. The background model exists for that case (2026-12-10 tuning). |
| Reuse the drift arrow's / steadiness meter's shift (research item 11) | ~0 extra | ok in principle | ok | It measures frame to frame on a different grid and clock (iOS 256² phase correlation at 10 Hz, Android 96 × 72 SAD at 10 Hz in sensor layout). The trigger needs the shift between this grid and a background built over several seconds. Summing frame-to-frame shifts adds up their errors (research section 4, "chaining … accumulates sub-pixel error"). It also stops when the meter is halved or paused (heat, power saver), and ties two threads together. The trigger's own search costs about 0.1 ms, so there is little to save. |
| Phase correlation (FFT) on the downscaled luma | ~0.1–0.3 ms (64² FFT pair) | ok | ok (brightness-invariant) | Its advantage is large shifts in one pass. Here the background follows the drift every check, so the shift to find is under a cell, and anything over 2 cells is a bump by definition. The ±4-cell search plus a parabola already gives a fraction of a cell at the same cost. It would also need padding from 48 × 64 and a window for the circle. |
| Dense optical flow (Vision `VNGenerateOpticalFlowRequest`), feature tracking (Lucas–Kanade) | many ms, GPU | ok | ok | Far heavier for a yes/no decision. Blank sky has no features to track (research section 4). |
| **Chosen: sub-cell compensation + background that follows the drift + circle mask** | ~0.17–0.22 ms (Mac), ~0.2 ms (JVM) | **max score 0.0000 at 12.5, 25, 37.5 and 50 px/s** | ok | Reuses the existing grid, search and scoring, so thresholds and tuning carry over. It adds two 48 × 64 resamples and five small sums. |

### Cost and battery

- **Per check:** measured on this Mac at 0.17–0.22 ms (old 0.12 ms) in `MotionTriggerCheck`, and 0.18–0.23 ms in the Android unit test on the JVM. Phones are slower than this Mac, so expect a few tenths of a millisecond a check, about 1–2 ms of CPU a second at 5 checks a second, only while Armed is on and nothing else is shooting.
- **What was added:** two bicubic resamples of 3,072 cells (16 multiply-adds each, separable), five extra sums over the inner area for the fraction, and the background move (3,072 copies) about once a second at 12.5 px/s.
- **Buffers:** iOS still builds the grid from the shared grey copy of the Y plane (LiveLuma, no Core Image render); Android from the analysis frame's Y plane through UprightSampler. No new frame reads or conversions; the arrays are 3,072 floats.
- **Battery:** the added CPU is about 0.05–0.1 ms a check, small next to the camera and display. The larger battery effect is fewer false photos, so fewer captures, saves and wake-ups while Armed.
- **Rates:** unchanged (5 checks a second). The trigger already pauses while the phone moves, and for 5 s after each shot.

## Logs (always on)

- **iOS** (`CaptureDiagnostics`): once a second `detect tick: shift dx,dy cells, score S (threshold T), fired yes/no, circle none|N cells`; `motion score … shift … cells, change at x,y of the picture [FIRE]` whenever the score passes half the threshold; `detect: whole picture shifted dx,dy cells — phone/scope moved or light changed, starting afresh` on a pause.
- **Android** (`DiagnosticsLog`): `trigger.check` once a second and on every fire, with `shiftX`, `shiftY` (cells), `cellPx` (pixels per cell of the upright frame, to turn the shift into pixels), `score`, `threshold`, `fired`, `state` (ARMED, PAUSED or FIRE after the gate's pause and cool-down), `pictureMoved`, `circleCells`, and `changeX`, `changeY` (the centre of the solid changed cells as fractions of the upright picture, so a fire can be traced to what moved). `trigger.fire` is unchanged.

A drift shows as a shift that creeps by a steady fraction of a cell each tick and jumps back by a whole cell when the background follows. The score stays at 0.

## Tests

Synthetic grids at 5 checks a second. The scene is a textured field with sharp-edged crater discs, and each cell is the mean of 4 × 4 samples, so the drift is a true fraction of a cell. The same cases run on both platforms:

- `android/app/src/test/java/com/searchingfool/justscope/MotionTriggerTest.kt` (`./gradlew testDebugUnitTest`)
- `Tools/LiveAnalysis/MotionTriggerCheck/main.swift` (`zsh Tools/run-mac-checks.sh MotionTriggerCheck`)

| Case | Old trigger | New trigger |
|---|---|---|
| Drift 12.5 px/s for 60 s, Low / Med / High: no fire, no pause | fired on Med (check 243) | pass (max score 0) |
| Drift 37.5 px/s on High | (not run) | max score 0 |
| Slow brightness ramp (1 EV down over 60 s while drifting; 0.4 EV up) | fired | pass |
| Sensor noise only (High) | pass | pass |
| Bird-sized object (6 × 6 cells) flying in while the field drifts: fires on Med within 20 checks | pass | pass |
| Drift inside a black eyepiece circle (12.5, 25, 50 px/s, High) | fired every 6–7 s | pass |
| Object inside the circle fires | (n/a) | pass |
| Earlier cases: grain, exposure ramp, bump pauses, bird on Med, tiny object only on High, gate pause and cool-down | pass | pass |

A sweep that is not committed ran 384 runs of 60 s on High: 4 scenes × 12 directions × 6, 12.5, 25 and 50 px/s, with and without the circle. It gave no fires and a highest score of 0 after the leading-edge fix in step 6. Before that fix, one scene gave 110 fires in 72 runs, every one with the circle at 25 px/s.

## Emulator UI test

`android/tools/emulator_ui_test.py --only trigger` runs the trigger checks alone for 30 s, starting from a cleared app. The emulator's virtual room is **not** a still scene. It sways slowly (the drift arrow reads about 5 px/s of the analysis frame; 12.5 px/s in photo pixels at 3× in-app zoom). It also holds a TV that shows a checkerboard with a coloured block jumping to a new place every second. With the new trigger, every fire in a 30 s run (17 detector fires; the 5 s cool-down let about 6 photos through) was located on that block, at x 0.59–0.67, y 0.38–0.47 of the upright frame. None came from the room drifting. The block is a real moving object, so firing on it is correct. The check now fails only on a fire located away from the TV ("no false fire from the drifting room"), and reports how many fires were on the TV.

Whether the 6–8 s fires in the original report came from the drift, the TV or both was not separated, because the old log had no location. The synthetic tests show the old trigger did fire on drift alone.

## Behaviour the person notices

- With Armed on, an untracked scope no longer takes a photo every few seconds of the same drifting Moon or star field. The status stays **Armed** (it does not flicker to Paused) while the field drifts.
- A bird, a plane, a satellite crossing or a meteor flash still fires at the same sensitivity as before.
- When an eyepiece circle is seen, a change in the black area outside it, or on its very edge, no longer counts. A small object right at the edge of the circle (within about 3.5 grid cells, roughly 50 px) is noticed only once it moves further in.
- A drift faster than about 2 cells per check (about 140 px/s at this zoom) is treated as the scope being moved: the trigger pauses, as it does for a bump.

## Still to measure on devices

- The cost per check on the iPhone 12/13 and the Galaxy S21 FE (the load line already carries the trigger's grid and feed times on iOS: `detectGrid`, `detectFeed`).
- False fires per hour on a real untracked Moon and a star field at 40–60×, with wind, and the time to fire on a real bird.
- Atmospheric shimmer at high magnification moves parts of the field differently (anisoplanatism). The solid-patch rule and the neighbour allowance absorb it in the synthetic tests; it needs a field check.
