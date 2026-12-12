# Low light: why justScope saw much less than Apple's Camera (investigation, 2026-12-11)

**File:** Design/Low-Light-Investigation.md
**Description:** The low-light investigation (operator, 2026-12-11: "the picture through the regular camera could see much better in the dark than through the app"): hypotheses, evidence, verdicts, the fix, what Apple's Camera does that apps can't, and what still needs a clean device run. Worked with the troubleshoot method.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
**Created:** 2026-12-11
**Last Updated:** 2026-12-11
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-steady)

## Failure

- **What happens:** in the dark, justScope's live picture and photos show much less than Apple's Camera on the same
  iPhone 12.
- **Expected:** in Auto, about as bright as Apple's Camera without Night mode.
- **Conditions:** dusk / night, phone on a stand. **Invariant:** daylight exposure is fine.

## Evidence

- **Device logs (iPhone 12):** every launch restored the operator's saved settings: **manual exposure, ISO 32-33,
  EV −3** (shutter 1/331 s in the day, 1 s later). The operator's own dusk photos at 17:50-17:51 UTC were taken at
  **1/13 s, ISO 32** (camera metadata in the capture log).
- **Probe run 1** (18:49-18:51 UTC, phone on a stand in the dark; **not clean**: another worker's remote moved the
  focus during the steps, so the numbers are indicative): see the table below.
- **Active format** (`.photo` preset, logged at start): 4032 × 3024, ISO 33-5808, exposure 1/71429 s-1 s, 1-30 fps,
  not binned, **low-light boost not supported**, 52 formats on offer, **none with a higher ISO or longer exposure**.
- **Apple's SDK headers** (iPhoneOS 27.1 SDK, AVFoundation):
  - `AVCaptureDevice.activeMaxExposureDuration`: in Auto, streaming frames are capped at this value, but "the full
    exposure duration may be applied during still capture".
  - `AVCapturePhotoOutput`: multi-image fusion "(reduce noise, preserve detail in low light …)" is applied according
    to `photoQualityPrioritization`; "Bayer RAW photos may not be processed by definition".

| Step (probe run 1) | Mode | Shutter | ISO | Off meter | Live brightness | Photo: camera / saved brightness, noise |
|---|---|---|---|---|---|---|
| S0 as found (another worker's locked exposure) | locked | 1/15 s | 5383 | 0.00 EV | 0.157 | 0.140 / 0.127, noise 6.5 → 8.5 |
| S1 Auto, EV 0 | auto | 1/15 s | 5514 | −0.08 EV | 0.162 | 0.143 / 0.130, noise 6.6 → 8.6 |
| S2 Auto, ceiling 1/4 s | auto | 1/9 s | 3168 | −0.08 EV | 0.176 | 0.156 / 0.141, noise 4.7 → 6.2 |

(Brightness: mean of a 1024 px centre square, 0-1. Noise: RMS of pixel minus its 3 × 3 mean, × 1000.)

## Hypotheses and verdicts

| # | Hypothesis | Verdict | Why |
|---|---|---|---|
| 1 | **The saved manual daylight exposure** is in force | **Confirmed: root cause** | Restored at every launch; the operator's dusk photos at ISO 32 where Auto picks ~ISO 5000: about 7 stops darker. Nothing on screen said so. |
| 2 | Auto exposure is capped (1/15 s ceiling) | Not the darkness | Auto reaches the meter's target at 1/15 s by raising ISO. A 1/4 s ceiling made it choose 1/9 s at ISO 3168: +9% brightness, **29% less noise**, slower live picture, more tremor blur on a scope. A trade-off for the operator, not a fix. |
| 3 | The active format limits ISO/exposure | Ruled out | It already allows the highest ISO and longest exposure on offer. |
| 4 | Low-light boost is off | Ruled out | Not supported on this format. |
| 5 | Live picture and photo differ | Small | Live 0.16 vs photo 0.14 at the same settings; Apple says stills may use longer exposures in Auto. |
| 6 | **Picture adjustments** (haze High) darken photos | **Contributes** | Saved photos 9% darker than the camera's own; dark pixels 2% → 7-12%; noise up ~30% (detail sharpening). |
| 7 | **RAW turns off Apple's multi-frame processing** | Open (code + Apple header agree; device test pending) | With RAW on the app can't ask for `.quality` (iOS refuses it with Bayer RAW), so the processed photo loses multi-frame low-light processing. The operator's settings have RAW on. |

## Fix (built, `feat/stabilize`)

- **Warning when a manual or locked exposure is far below the meter** (root cause, hypothesis 1): amber
  "Manual exposure is n stops darker than the meter" (or "Locked exposure …") on both phones, when the camera's
  `exposureTargetOffset` is below −3 EV for 2 seconds; clears above −2 EV or in Auto; tips say to tap Auto; dismissible
  (stays away until the exposure is near the meter again). Logged on every change.
- **Logging that would have shown this at once:** the format's limits at every start; an exposure line every 10 s
  (mode, shutter, ISO, offset from the meter, auto-exposure ceiling, frame durations, low-light boost, live brightness);
  the processing each capture asks for ("quality", "speed", "none (RAW too)").
- **Not changed without the operator's decision:** a longer auto-exposure ceiling in low light (hypothesis 2: less
  noise, slower live picture, more tremor blur), turning off haze in the dark (hypothesis 6), and what to do about
  RAW in low light (hypothesis 7, once measured).

## What Apple's Camera does that apps can't (or don't by default)

- **Night mode** (long multi-second, multi-frame captures with alignment and fusion, the moon symbol) is not offered
  to third-party apps through AVFoundation; no header exposes it. Apps get **multi-image fusion** only through
  `photoQualityPrioritization` (`.quality`), and not with Bayer RAW.
- Apple's Camera also runs its own exposure ceilings and live-view processing; an app sees the camera's frames with
  the format's ceiling (1/15 s by default here) unless it raises `activeMaxExposureDuration`.
- So a fair comparison is justScope in Auto (RAW off) against Apple's Camera with **Night mode off**; Night mode on
  shows what apps can't match.

## Still needed (device, clean slot; then the operator in the morning)

1. Clean probe re-run (pre-flight now refuses if another run is in progress or a settings backup is pending): S0 with the
   operator's real settings (the warning should appear), S1 Auto, S1b/S1c RAW off/on (hypothesis 7), S2 ceiling.
2. Operator: Apple's Camera at the same spot, Night mode off and on, photo + screenshot, AirDropped to the Mac.
3. Regression coverage of the exposure range in `Tools/DeviceTests/` once worker-loupe's harness is merged.
