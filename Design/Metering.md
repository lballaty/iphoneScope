# Metering choice

**File:** /Design/Metering.md (in the justScope repository)
**Description:** The metering choice (release plan J12, research R1): Whole picture, Centre-weighted, Spot and Protect
highlights, built on the eyepiece-ring metering. What each does, how it is measured, what it costs, where it is shown,
how it is remembered and logged, and the decisions made for the operator to review.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)

## What it is for

Backlit and high-contrast scenes: a white egret or gull, the Moon, a bird against a bright sky. The phone's own auto
exposure meters the whole frame. Through a scope that frame includes the black edge around the eyepiece's circle, which
the ring metering already corrects (Design/Scope-Modes.md, EyepieceRing.swift). The ring metering was the only metering
before build 13. The choice adds three more ways.

| Choice | Scope | No scope | How |
|---|---|---|---|
| **Whole picture** (default) | the image inside the eyepiece circle (the ring metering, unchanged) | the phone's own metering | app correction = ring correction (0 in No scope) |
| **Centre-weighted** | mostly the middle of the circle | mostly the middle of the frame | app: Gaussian weight, sigma 0.4 of the picture's radius |
| **Spot (tap point)** | a small spot at the last tap (centre until one) | the same | the camera itself: iPhone `exposurePointOfInterest`, Android `CONTROL_AE_REGIONS` weight 1000 |
| **Protect highlights** | Whole picture, then darker until the blown share is small | the same | app: steps of −1/3 EV while blown > 0.5 %, back up after 3 s under 0.1 % |

## Method (facts and the one assumption)

- **Assumption (field-tested 2026-12-19 for the ring):** the phone's auto exposure aims the whole frame's mean at its
  target. Every app-side mode therefore tells the camera the difference between the frame and the chosen area,
  `log2(frame mean / area mean)`, as exposure bias on top of the person's EV. This is the ring metering's formula
  (`EyepieceRing.meteringCorrection`) with a wider range (−3 … +2 EV; the ring alone was −3 … +1).
- The ratio of two means of the same frame does not change when the exposure changes (until clipping), so this is not a
  feedback loop and does not pump. Protect highlights is the one closed loop, and it is damped (below).
- **Centre-weighted:** weight `exp(−d² / 2σ²)`, σ = 0.4 × the picture's radius (the circle's in Scope, else half the
  frame's short side), pixels outside the circle weight 0. About two thirds of the weight lies in the middle 60 % of the
  radius (1 − e^(−0.36/0.32) = 0.675). Classic centre-weighted metering puts 60–80 % of the weight in the centre.
- **Spot:** the camera meters a point itself on both platforms, so the app adds no correction; it measures a disc of
  0.08 of the frame height (about 2.7 % of the picture, as a camera's spot) only for the log. A tap that sets exposure
  (or a press-and-hold AE lock) moves the spot there; Unlock puts it back in the centre. iPhone: the point is set with
  continuous auto exposure, so it keeps metering there; a locked or manual exposure is not touched.
  Android: a `MeteringRectangle` at the spot with `METERING_WEIGHT_MAX`; on a camera with no AE regions
  (`CONTROL_MAX_REGIONS_AE` = 0) the app's own spot correction is used instead (android/PARITY.md 0j).
- **Protect highlights:** the Whole picture correction plus `HighlightGuard` (Metering.swift): at most one step a second
  (each step judged on frames taken after it), down 1/3 EV while the blown share is over 0.5 %, back up only after it has
  stayed under 0.1 % for 3 s. A step up that is undone within 2 s doubles that wait (up to 24 s), so a white bird does not
  make the exposure go up and down. Floor −3 EV. The blown share is the existing measure (ExposureAnalysis.clippedFraction:
  any colour channel ≥ 250 of 255, inside the circle in Scope).
- Applied only with auto exposure, not locked; changed only by ≥ 0.15 EV (or back to 0), as the ring metering was.

## Cost (battery)

- Centre-weighted and Spot: one pass over the 120 × 160 grey copy the ring check already makes, twice a second
  (about 19 000 multiply-adds, well under 0.1 ms on an iPhone 12). Whole picture adds nothing.
- Protect highlights: the exposure-warnings analysis (240 px wide, 5 a second) runs while it is chosen, even with the
  warnings off. Android reuses the blown share its frame analysis already measures (no extra pass).
- Nothing per frame. **Found and fixed on the way (iPhone, No scope):** up to build 12 the twice-a-second ring time was
  noted only when the ring was searched, so in No scope every frame counted as due and got the grey copy (about 30 a
  second for nothing). It is now noted in both modes (MeteringCheck checks it).

## Where it is shown, remembered and logged

- **Expo tab** (both phones and the iPad/Mac remote): a symbol button beside the EV slider (Apple's metering symbols),
  opening the four choices. Hidden in manual exposure and for a camera phone on an older build. Lit when not Whole
  picture. The row keeps its width at 320 pt (the slider gives way).
- **Remembered per mode** with the camera settings (`SavedCameraSettings.metering`, nil = Whole picture), so Scope and
  No scope each keep their own, and in configurations ("metering" counts as a change). No scope's Photo default is Whole
  picture (the phone's own metering, as the Camera app).
- **Remote:** `RemoteCommand.setMetering`, `RemoteState.metering` and `meteringCorrection` (refused while mounting).
- **Setup record:** `metering` and `meteringCorrectionEV` in every photo taken in auto exposure.
- **Log:** `[METERING]` lines for each change of choice (with the mode and who asked), each correction change with its
  parts (ring, area, highlights), every Protect highlights step with the blown share, the spot's point of interest, and
  the spot reading every 10 s while in Spot.

## Decisions for the operator to review

1. **Spot is the camera's own point metering, not the app's.** The task asked for `exposurePointOfInterest` and AE
   regions; both platforms have them, and the app's correction then must be 0 or the two would add up. Apple does not
   document the size of the area it meters around the point, so iPhone's "spot" is Apple's; the test measures that the
   camera exposes a bright spot shorter than a dark one.
2. **Protect highlights' thresholds** (0.5 % down, 0.1 % up, 3 s) are chosen, not measured on a real white bird.
   Check them on the scope; they are constants in Metering.swift and Metering.kt.
3. **Spot follows the tap** (and the AE-lock hold). A tap in "focus only" mode does not move it.
4. **The Android menu row** for the zebra level is on the ⋯ top level; on iPhone it is in Screen and power → Picture aids (see
   Design/Zebras-And-Blinkies.md).

## Checks

- Mac: `Tools/Metering/MeteringCheck` (in Tools/run-mac-checks.sh): areas and corrections on synthetic pictures, Scope's
  circle, the point turn, Protect highlights' loop and back-off, MeteringWatch's parts per mode, source scans.
- Android JVM: `MeteringTest.kt` (same numbers).
- Device: `Tools/DeviceTests/bracketing.sh` (Spot's point of interest at each quarter, the exposure following the spot,
  one spot-metered photo).
