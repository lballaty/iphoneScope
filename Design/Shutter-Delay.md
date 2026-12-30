# Shutter delay and shutter sound

**File:** Design/Shutter-Delay.md
**Description:** How justScope cuts the time from a shutter press to the photo (release plan J2 and J5) and the "Shutter sound" switch (R4), on the iPhone, iPad and Mac remotes and Android: what was changed, what each photo logs, what Apple's and Android's options allow, and the decisions taken. Numbers: `Design/Shutter-Delay-Measurements.md`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5)

## What was slow (iPhone 12, 2026-12-30, before)

The new per-photo timing showed that the app itself waited **56-123 ms (median per group)** between the press and the moment it asked the camera (`capturePhoto`). The press reached `runCapture` within 1 ms; the wait was the shot's bookkeeping on the main actor (shot history, setup record, aspect crop, log lines) plus two hops to new tasks before the request reached the camera's queue, all behind whatever the screen was drawing. That is the "~65 ms wait" seen in two of five presses on 2026-12-25.

## What changed (iPhone, iPad and Mac remote)

1. **A Single press with the timer off asks the camera in the press itself** (`CameraModel.shutter(delay:)` → `beginPhoto` → `askCamera`), before the bookkeeping and without a hop to another task. The request is on the camera's queue in the same call; the shot's records are made afterwards from the settings as they were at the press (nothing can change them in between: the main actor is held). A press from the iPad or Mac remote arrives as the same `.shutter` command, so it takes the same path. Timer, Steady, Burst, Stack, Lucky and video keep their own start (`ShutterDelay.asksAtPress`).
2. **On the camera's queue, `capturePhoto` comes first**; the per-shot log lines (location, processing asked, PHOTO_QUALITY) are written after it.
3. A RAW request still waits for earlier photos (RAW never overlaps), as before.
4. `takePhoto` now frees whoever waits for the sensor when mounting mode refuses the photo (before, that waiter would have waited for ever).

Result: press→asked **3-5 ms** median; the frame used is now **19 ms before the press** with Fast shutter (zero shutter lag), against 81 ms after it before. Numbers per group in the measurements doc.

## What every photo logs

One always-on line per camera photo once it is in Photos (or failed to save), code `[SHUTTER_TIMING]`:

`shutter timing [SHUTTER_TIMING] capture 12 (press, auto): press→asked 3 ms (requested at 0 ms, session queue from 1 ms), press→taken 122 ms, frame 19 ms before the press, press→saved 749 ms`

- *press→asked*: the app's own wait; *requested* / *session queue from*: where that wait went (the main actor, or the camera's queue busy with settings).
- *press→taken*: iOS's "taken by the sensor" callback (for a quality photo this comes after the multi-frame capture, so it is longer than the moment).
- *frame*: the photo's own time (`AVCapturePhoto.timestamp`, converted from the session's clock to the host clock): **negative means the frame was exposed before the press**, which is what zero shutter lag does. This is the honest "moment" number.
- *press→saved*: in Photos.
- After a timer, Steady, Repeat or the motion trigger the reference is "shot start" instead of the press.
- Android's `shot.timing` carries the same numbers (`pressToAskedMs`, `pressToSensorMs`, `pressToPreviewMs`, `pressToSavedMs`).

## Apple's options (AVCapturePhotoOutput), what is on and why

| Option | State | Why |
|---|---|---|
| Zero shutter lag (`isZeroShutterLagEnabled`, iOS 17) | **On** (already, since build 3) | Frames from just before the press. |
| Responsive capture (`isResponsiveCaptureEnabled`) | **On** (already) | The next photo can start while the last is processed. |
| Fast capture prioritization (`isFastCapturePrioritizationEnabled`) | **On** (already) | iOS eases processing when presses come fast. |
| Deferred photo processing (`isAutoDeferredPhotoDeliveryEnabled`) | **Off on purpose**, logged ("deferred processing off (supported true)" on the iPhone 12) | iOS would hand back a proxy to be finished in Photos later. Every justScope photo is adjusted, cropped to its aspect ratio and stamped with its setup record before it is saved, and Review and the remote show it at once; a proxy breaks all three. Not offered on the Mac. Revisit only if saving, not taking, becomes the complaint. |
| Zero shutter lag with **manual exposure** | **Not available** | Measured: with manual exposure the frame is 230-285 ms *after* the press at 1/15 s (no frame from before the press), while the output still reports zero shutter lag on: Apple's zero shutter lag does not use buffered frames for a custom exposure. The exposure lock keeps it (measured: frames up to 226 ms before the press, press→taken 461 ms against 646 ms in manual at the same values), so a fixed exposure without the delay is auto exposure, then lock. For manual, the fix is the one above (the camera is asked at once); the frames before the press stay out of reach. |

## Shutter sound (R4)

- **iPhone**: Shoot → More… → **Shutter sound** (Czech **Zvuk spouště**), on by default, camera phone only. Off: each photo asks iOS 18's shutter sound suppression (`photoSettings.isShutterSoundSuppressionEnabled`), and its log line says "shutter sound off". The switch is shown only when `isShutterSoundSuppressionSupported` is true (false in regions that require the sound, such as Japan and Korea, and before the camera has started); a photo never asks for silence where iOS does not allow it (it would throw). Logged at launch, when changed and when the switch appears.
- **Not on the remote**: the sound plays on the camera phone; the switch lives where the sound is. (Decision for the operator to review: a remote switch would need a new state field and command on the link.)
- **Android**: already silent (Camera2 plays no sound and justScope plays none). Added: where the region requires a sound (Android 13+, `MediaActionSound.mustPlayShutterSound()`), the app plays the system's shutter click on every still capture, matching the iPhone's hidden switch there. Logged once (`shutter.sound`).

## Android (J5)

- The app is Camera2 only (no CameraX). The Camera2 equivalents: `CONTROL_ENABLE_ZSL` per still request where the camera offers it (already since 2026-12-25, `ZslDecision`: Single, no RAW, not manual, not Slowest, not a No scope full-quality photo); otherwise the still request is sent at once with no AE/AF precapture sequence, which is what CameraX's `CAPTURE_MODE_MINIMIZE_LATENCY` does.
- **press→asked** is now logged (`pressToAskedMs`, when `CameraCaptureSession.capture` was called), like the iPhone's.
- **Quick preview of the shot** (`QuickPreview.kt`): a Single photo's thumbnail appears next to the shutter as soon as the camera hands over its JPEG, decoded on its own thread from the JPEG's EXIF thumbnail (or at 1/16 size), turned upright; the saved photo's thumbnail replaces it. `shot.preview` logs how and when (`pressToPreviewMs`); a failed decode logs `shot.preview_failed` and the photo is still saved; a photo that fails to save takes its preview with it. One decode per photo, ~160 px: no per-frame cost. iPhone: not built (its thumbnail updates when the photo is saved); recorded in `android/PARITY.md`.
- No Android phone was available on 2026-12-30: JVM tests only; numbers on the tester's phones later.

## Checks

- Mac: `Tools/ShutterDelay/ShutterDelayCheck` (in `Tools/run-mac-checks.sh`): the line, the press rule, the waiting value, the sound rules, and a source scan (the press asks before the task hop, `capturePhoto` before the log lines, deferred processing off, silence only through the rule).
- Android JVM: `ShutterTimingTest` (asked/preview times, region sound), `QuickPreviewTest`.
- Device: `Tools/DeviceTests/shutterdelay.sh` (`DigiScope/ShutterDelayTest.swift`, `-diagShutterDelayTest YES`): 5 presses each in auto-quality, auto-fast, manual-quality, locked-quality and auto-fast with the shutter sound off, one every ~3 s; `check-shutterdelay-logs.py` gives the medians and checks every photo was saved and asked for silence only in the silent group. Settings backed up from the found state and put back; mounting mode off for that launch only.
