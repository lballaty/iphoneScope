# Shutter priority with Auto ISO (J14, research R3)

**File:** Design/Shutter-Priority.md
**Description:** Manual exposure with "ISO Auto": the user fixes the shutter, the app picks ISO from the metered brightness, within an ISO ceiling; and the wider "Slowest" auto-shutter list (1/15 … 1/2000 s). Rules in `DigiScope/SlowShutterRules.swift` (AutoISO) and `android/app/src/main/java/com/searchingfool/justscope/SlowShutterRules.kt`; loops in `DigiScope/SlowShutter.swift` and the Android camera controller.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)

## Why

A bird in flight needs a fixed fast shutter (1/1000 s) while the light changes; manual exposure cannot follow the light, auto exposure lengthens the shutter. Research R3 (Design/Research-Camera-Modes-And-Newest-Phones.md) ranked shutter priority with Auto ISO and an ISO ceiling first among the exposure-side gaps.

## The rules (same numbers on both platforms)

- **ISO Auto** is a choice in manual exposure (Exposure tab: an "ISO Auto" switch beside the ISO slider). With it on, the shutter slider stays the user's, the ISO slider shows the chosen ISO and is not draggable, and the up/down full-screen drag sets the exposure compensation, which the loop honours.
- **ISO ceiling**: 400, 800, 1600, 3200, Max (the camera's highest). Default **1600** (decision below). Saved per mode with the other camera settings.
- **The loop** (`AutoISO.next`): every 0.5 s, from the metered offset `o` (EV, positive = brighter than the target):
  - correction c = −o; nothing changes when |c| < 1/6 EV (dead band: no hunting);
  - a step is at most ±1.5 EV (a sudden change converges in two or three ticks without overshoot);
  - metered product = live ISO × live shutter × 2^c; photo ISO = product / photo shutter, within [camera's lowest ISO, min(ceiling, camera's highest)];
  - live ISO = photo ISO × photo shutter / live shutter (so with a slow shutter the live view still uses 1/15 s, Design/Slow-Shutter.md);
  - when the ceiling or the lowest ISO stops it, the photo is under/over by log2(product / (photo ISO × photo shutter)) stops; the readout shows it ("−1.3 EV at the ISO ceiling").
- **Metering**: iOS reads `AVCaptureDevice.exposureTargetOffset`, which the camera keeps measuring in custom exposure; it already includes the exposure compensation (`exposureTargetBias`), so the loop does not add it again (assumption, see below). Android without a priority mode measures the live frames' mean luma (`offsetFromLuma`: linear = (Y/255)^2.2, o = log2(linear / 0.18), within ±4 EV), plus the compensation.
- **Android 16**: where `CONTROL_AE_AVAILABLE_PRIORITY_MODES` offers `CONTROL_AE_PRIORITY_MODE_SENSOR_EXPOSURE_TIME_PRIORITY`, the app uses the camera's own mode (AE on, priority mode set, SENSOR_EXPOSURE_TIME = the live shutter) and only reads back the ISO it chose, capping it at the ceiling by switching to the app loop when the camera goes above it. Else the app's own loop.
- **Logged** (always on), each ISO choice `[AUTO_ISO]`: metered offset, live shutter and ISO, photo shutter and ISO, ceiling, stops short, and which path (app loop / Android priority mode). Only changes are logged, so a steady scene writes nothing.
- **Slowest list** (auto exposure's longest shutter, No scope and Scope): Any, 1/15, 1/30, 1/60, 1/125, 1/250, 1/500, 1/1000, 1/2000. Shown as a menu (nine choices do not fit a 320 pt row as segments).

## Decisions for the operator to review

1. **Default ceiling 1600.** The iPhone 12/13 main camera's full-size photos show strong chroma noise above about ISO 1600; Max stays one tap away. Android uses the same default.
2. **Exposure compensation in ISO Auto** comes from the up/down drag and the EV slider, as in auto exposure; the iOS offset is assumed to include it. If the device test shows the compensation has no effect in ISO Auto, the loop adds it itself (one line, `AutoISO.next(..., biasEV:)`).
3. **0.5 s loop, 1/6 EV dead band**: two property reads a second, no per-frame work on iOS. Android's luma comes from the analysis frames it already measures.

## Tests

Mac: `Tools/SlowShutter/SlowShutterCheck` (AutoISO: dead band, step limit, ceiling and stops short, live ISO with a slow shutter, the ceiling list, the Slowest list). Android: `SlowShutterRulesTest` (the same, plus offsetFromLuma and the priority-mode choice).
