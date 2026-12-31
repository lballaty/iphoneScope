# Slow shutter with a smooth live view (J3)

**File:** Design/Slow-Shutter.md
**Description:** How a manual shutter slower than 1/15 s is taken without turning the live view into a slide show: the live view stays at 1/15 s or faster (ISO raised to keep the brightness), the slow exposure is taken once at the press, and beyond the phone's longest shutter a "Long exposure" is made by stacking frames at that longest shutter. Rules in `DigiScope/SlowShutterRules.swift` and `android/app/src/main/java/com/searchingfool/justscope/SlowShutterRules.kt`; checks in `Tools/SlowShutter/SlowShutterCheck` and the Android JVM test `SlowShutterRulesTest`; device test `Tools/DeviceTests/slowshutter.sh`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a)
**Created:** 2026-12-30
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-aba36dea75a6f7f1f)

## The problem

Manual exposure set the camera's own exposure, so a 1/2 s shutter made the live picture 2 frames a second (1 fps at 1/2 s measured on the iPhone 13, 2026-12-30 16:49). The full-screen sideways drag therefore stopped at 1/15 s with a note. The operator approved the fix on 2026-12-30: the live view never runs slower than 1/15 s; a slower manual shutter is taken once, at the press.

## The rules (same numbers on both platforms)

| Rule | Value |
|---|---|
| Live view's slowest shutter | 1/15 s (`liveSlowest`) |
| Live view when the photo's shutter S is slower | shutter 1/15 s, ISO = photo ISO × S / (1/15), within the camera's ISO range; when the range stops it, the live view is darker by log2(wanted/got) stops and the readout says "live view darker" |
| Photo at S ≤ 1/15 s | as before: the camera's own exposure is the photo's |
| Photo at 1/15 s < S ≤ the camera's longest | taken once at the press with (S, photo ISO) as a separate still request; the live view's exposure is not touched |
| Photo at S > the camera's longest (`deviceMax`) | **Long exposure**: n = ceil(S / deviceMax) frames at deviceMax, each at ISO = photo ISO × S / deviceMax (each frame alone has the photo's brightness), combined by the long stack's running mean (aligned as the long stack aligns). Total time n × deviceMax is shown ("Long exposure 8 s: 8 × 1 s") |
| Longest shutter offered | 30 s (`longestOffered`); stops beyond 1 s: 1.3, 1.6, 2, 2.5, 3.2, 4, 5, 6, 8, 10, 13, 15, 20, 25, 30 |
| Video | unchanged: no slower than a frame (1/30 s); slow shutter applies to photo modes only |
| Lucky | uses live frames, so it uses the live view's exposure (logged) |

Mean of n frames at ISO_f × deviceMax keeps the brightness of one S exposure at the photo ISO, and the photon count (so the shot noise) of one S exposure; read noise is n times that of one frame, the usual cost of stacking. When ISO_f would exceed the camera's highest ISO, it is clamped and the photo is darker by the logged number of stops.

### iOS

- Live view: `setExposureModeCustom(duration: min(S, 1/15), iso: liveISO)`.
- Press: `AVCapturePhotoBracketSettings` with one `AVCaptureManualExposureBracketedStillImageSettings(exposureDuration: S, iso: photoISO)`. The session's own exposure is not changed, so the live view returns at 1/15 s as soon as the frame is read out. Guarded: the photo output must offer `maxBracketedCapturePhotoCount ≥ 1`; S and ISO are clamped to `activeFormat` again (an out-of-range value raises an exception that cannot be caught).
- Quality prioritization: a bracketed capture is asked with `.speed` (decision below); RAW + processed works as before (RAW takes no prioritization).
- Logged per press `[SLOW_SHUTTER]`: asked S and ISO, live shutter and ISO, the photo output's max prioritization, what was asked, then on delivery the photo's EXIF ExposureTime and ISO, the delivered size, and "kept" or "CLAMPED" (EXIF within 3% of S).

### Android

- Live view: the repeating request keeps AE off with SENSOR_EXPOSURE_TIME ≤ 1/15 s and SENSOR_SENSITIVITY raised as above.
- Press: a separate still `CaptureRequest` (TEMPLATE_STILL_CAPTURE) with AE off, SENSOR_EXPOSURE_TIME = S, SENSOR_SENSITIVITY = photo ISO, FRAME_DURATION ≥ S. The repeating request stays at ≤ 1/15 s.
- Logged the same way, with the CaptureResult's exposure time and sensitivity.

### While exposing

The live view may pause during the exposure itself. Both apps show a countdown "Exposing 2 s" (Long exposure: "Long exposure 3 of 8") on the camera phone, and the remote shows it from the state (`slowShutter.exposingSeconds`).

### Full-screen sideways drag

The 1/15 s cap is lifted: the drag goes to the longest offered (30 s, through Long exposure). The readout stays honest: above 1/15 s its note says "photo 1 s · live view 1/15 s", beyond the phone's longest "Long exposure 8 × 1 s". In Video the drag still stops at 1/30 s. Manual up/down (ISO first, then shutter) still stops at the phone's own longest shutter, never entering Long exposure by itself.

## Decisions for the operator to review

1. **Bracketed captures ask for speed processing (iOS).** A single long exposure gains nothing from Deep Fusion / Smart HDR (they merge several short frames, which is exactly what a 1 s exposure is not), and iOS limits what bracketed captures may ask. The log states the prioritization asked and the photo output's maximum, so a loss can be seen.
2. **Long exposure averages, it does not add.** Brightness is matched by raising each frame's ISO; adding frames would clip highlights sooner and gives the same photon count.
3. **30 s longest offered.** 30 frames of 1 s on the iPhone 12/13; a longer exposure is what the long Stack (50…300 frames) already does.
4. **Burst and Stack honour the slow shutter too**: each frame is a slow still. The live view stays at 1/15 s throughout.

## Cost and battery

No per-frame work is added. The live view runs at 15 fps or faster instead of 1…2 fps: more frames processed while a slow shutter is set (the same as any 1/15 s exposure today). One still request per press.

## Tests

- Mac: `Tools/SlowShutter/SlowShutterCheck` (live view clamp and ISO match, ISO range limit and stops short, still plan per S, stack frame count and per-frame ISO, the stop list, drag stops and texts).
- Android: `SlowShutterRulesTest` (the same cases).
- Device: `Tools/DeviceTests/slowshutter.sh` takes a 1 s and a 1/4 s photo, checks the log's `[SLOW_SHUTTER]` delivered exposure (EXIF) and that live-view frames kept arriving at ≥ 10 fps before and after; puts the settings back.

## The slow still is a one-photo bracket: where its photo goes (build 13 fix, 2026-12-31)

The slow still is asked as `AVCapturePhotoBracketSettings` with one manual exposure, so iOS delivers it as a bracketed photo. The exposure bracketing change (J13, merged into build 13 after this one) kept every bracketed photo apart as a bracket part, so the slow still and every Long exposure / long-stack frame arrived with no photo: on the iPhone 12 run of 2026-12-31 every slow still logged "delivered without readable metadata", Photos refused the empty item (error -1), and the long stacks took 5–6 frames and combined none. The camera itself had delivered the photos (1 s, ISO 640 in their EXIF).

Rule (`SlowShutterRules.photoPart`): only a request the exposure bracket made (`takeBracketRequest`, `keepsBracketParts: true`) keeps bracketed photos apart; any other bracketed photo is the photo itself. Logging: a `[PHOTO_PART]` line per slow still ("kept as the photo", with its size), and a single request that ends with no photo fails as "no data" with a `[PHOTO_PART] … NO PHOTO` line instead of reaching Photos empty. Checks: SlowShutterCheck (the rule, and a source scan that the processor routes by it and that exactly one processor — the bracket's — keeps parts apart; it fails on the unfixed code), and the device parts `slow-*-photo-part` and `livelong-longexposure-frames`.
