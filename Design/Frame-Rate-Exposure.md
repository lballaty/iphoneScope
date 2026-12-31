# Frame rate changes with a manual exposure

**File:** /Design/Frame-Rate-Exposure.md (in the justScope repository)
**Description:** Why and how the camera's frame rate is changed safely when a manual (custom) exposure is held, and how the
screen's exposure follows the video format's ranges. Build 13 regression fixes, 2026-12-31.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes)
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 regression fixes)

## What happened

The build 13 device regression (release/build13 at 92f5a4d, iPhone 12) closed the app at 03:12:45 UTC: SIGABRT on the
camera's session queue in `CameraModel.applyVideoFormat` → `setFrameRate` → `AVCaptureDevice.setActiveVideoMaxFrameDuration`,
which re-applies a custom exposure internally (`setExposureModeCustomWithDuration`) and threw. The log just before: manual
1/502 s at ISO 5804 on the 4032x3024 photo format, then Video mode on the 1920x1440 video format, whose ISO tops out at 3168.
An Objective-C exception from AVFoundation cannot be caught in Swift, so the only fix is never to ask for an invalid value.

The same format change also left the screen showing ISO 5805 while the camera ran 3168 (ui-camera ZoomShootScreen and
RandomSession: "shown ISO: expected 3168 ±3%, got 5805"), because the main side read the exposure ranges only at camera start
and on a Scope / No scope swap.

## What the app does now

- Every frame-duration change goes through `CameraModel.setFrameDurations` (the Mac check fails any other assignment; the
  diagnostic exposure probe, which runs in auto exposure, is the one named exception):
  1. nothing is touched when the durations asked are already the camera's (no exposure blip on a repeated apply);
  2. with a custom exposure, the held shutter and ISO are brought inside the active format's ranges and the shutter no longer
     than the longest frame asked (`FrameRateExposure.safe`);
  3. only when the held values had to change, the durations are set with the exposure automatic and the custom exposure is
     put back with the safe values; held values that fit are left exactly as they are (the first device run stepped through
     automatic every time, and the next change read the automatic values still in flight, 1/120 s ISO 33, and put them back
     as the person's manual exposure);
  4. one log line with the values: `camera frame durations [FRAME_RATE_EXPOSURE]: …; custom exposure held 1/502 s ISO 5804 ->
     1/502 s ISO 3168 to fit the format and frame, exposure automatic while the frame changed` (warning level when values
     moved).
- After every video/photo format change, `applyExposureRanges` publishes the format's ranges and brings a manual exposure shown
  outside them inside, as the camera already did: `exposure ranges [EXPOSURE_RANGES]: …; manual exposure shown 1/500 s ISO
  5805 -> 1/500 s ISO 3168 (as the camera runs it)`.

Decision for review: the person's ISO 5805 is not remembered for the return to a photo mode; the shown and saved value is
what the camera can run (3168). Remembering a per-mode ISO would be a new setting, not a fix.

Cost: nothing per frame. The work happens only when the frame rate or format changes.

## Checks

- Mac: `Tools/VideoSettings/FrameRateExposureCheck` (the crash values, slow shutter 1/4 s against 30 fps, the format
  default, unchanged rate, the log line, the shown ISO, and a source scan of every frame-duration assignment).
- Device: the video settings test (`Tools/DeviceTests/videosettings.sh`, `-diagVideoSettingsTest`) first sets manual 1/4 s at
  the photo format's highest ISO, then Video mode at 30, the fastest 1080p rate and 30 fps again, and checks the app is still
  running, the shown ISO is inside the video format's range and the exposure found is put back.

## Android

No twin defect: Camera2 clamps out-of-range `SENSOR_SENSITIVITY` and lengthens the frame for a long `SENSOR_EXPOSURE_TIME`
instead of throwing, its ISO range is per camera rather than per stream format, and `applyVideoFrameRate` already shortens a
manual shutter to the video frame (`VideoFormatRules.shutterForRecording`). Nothing to change there.
