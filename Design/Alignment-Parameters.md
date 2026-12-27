# Alignment parameters (Lucky and Stack), the reference for both platforms

**File:** Design/Alignment-Parameters.md
**Description:** The exact methods and constants Lucky and Stack use to line frames up, as implemented on iPhone/iPad/Mac (`DigiScope/FrameAlignment.swift`). iOS is the reference; Android (`android/.../Registration.kt`) cites this table and lists every place it differs.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, B6 review fixes)
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Last Updated By:** iphonescope lead-f11abb

The methods come from the research review (`RESEARCH-alignment-lucky-stacking.md`, 2026-12-27). The fixes listed come from the independent code review of the same day.

## Where alignment looks

| Parameter | Value | Where |
|---|---|---|
| Eyepiece circle | `EyepieceRing.find` on a copy at most 384 px long | `FrameAlignment.circle`, `LuckyImaging.findLongSide` |
| Coarse region | the square around the circle, inside the frame; without a circle, the frame's middle square | `FrameAlignment.region` |
| Circle taper | weight 1 inside 0.86 R, cosine to 0 at 0.96 R (margin 0.04 R, taper 0.10 R) | `circleMargin`, `circleTaper` |
| Window function | Tukey, α = 0.25 | `FrameAlignment.weights` |
| Fine window placement | a planet disc: on the disc. Otherwise on the window-sized tile with the most gradient energy fully inside the circle (weight ≥ 0.9) in the reference, then the circle's centre, then the frame's middle (M1) | `FrameAlignment.detailCentre`, `Aligner.windowPlacement` |
| Fine window weights on the frame | the frame's own circle weights at its shifted window; NCC counts pixels where min(reference, frame) weight ≥ 0.5 (L1) | `Aligner.refine` |

## Matching

| Parameter | Value | Where |
|---|---|---|
| Coarse step | phase correlation (vDSP FFT) on a 256² copy of the region (512² when the region is wider than 1,600 px) | `Aligner.coarseShift` |
| Coarse trust range | ±0.35 × n (beyond: "moved beyond the coarse range") | `reliableFraction` |
| Fine step | phase correlation on a full-resolution window: Lucky 256², Stack 512² (never larger than the frame) | `LuckyImaging.windowSide`, `PhotoStacker.fineSide` |
| Then | a ±2 px search with a sub-pixel (parabola) fit, weighted by both windows' circle masks and normalised over pixels with weight ≥ 0.5, so the fixed ring does not vote for zero shift (same as Android's `bestOffsetWeighted`) | `FrameAlignment.bestOffsetWeighted`, `normalisedWeighted` |
| PSR gate | peak-to-sidelobe ratio ≥ 7, with the sidelobe region outside an 11 × 11 box around the peak | `minPSR` |
| NCC gate | normalised correlation ≥ 0.5 at the chosen shift | `minNCC` |
| Search edge | a best match on the edge of any search is "not lined up", never used | `bestOffset` returns nil |
| Stack shift limit | at most 5 % of the width each way | `PhotoStacker.maxShiftFraction` |

## Time and drift

| Parameter | Value | Where |
|---|---|---|
| Lucky frame time | the camera sample's presentation time. Frames without a finite time are refused and counted as "no frame time" (L3) | `LuckyRunner.offer` |
| Stack photo time | when each photo was asked for, a stand-in for the exposure moment (M3) | `CameraModel.runStack` |
| Non-finite times | if any time isn't finite, the whole run falls back to frame order | `LuckyImaging.combine`, `PhotoStacker.stack` |
| Drift line | Theil–Sen (median pairwise slope, then median intercept) per axis, from at least 4 frames | `DriftLine.fit` |
| Off-line tolerance | max(8 px, 4 × 1.4826 × median distance from the line) | `DriftLine.tolerance` |
| Reference frame | Lucky: the sharpest in the middle half of the run's time. Stack: the sharpest | `LuckyImaging.combine`, `PhotoStacker.stack` |
| Motion sensor | off by default (`-diagLuckyGyroAlign YES` switches it on). Its prediction is always logged | `AlignmentFallback.MotionModel` |

## Intake (Lucky)

| Parameter | Value | Where |
|---|---|---|
| Pending frames | at most 1 camera buffer held while scoring; more are skipped and counted (M2) | `LuckyRunner.maxPending` |
| Camera drops | counted during a run and logged ("dropped by the camera") | `LuckyRunner.noteDropped` |
| Copies | only frames that would be kept | `LuckyRunner.score` |

## Logging

- Per frame: `lucky align …` / `stack align …` with frame, time, ok, how, dx, dy, ncc, psr, edge, the drift and gyro predictions, and the coarse shift, also for failed frames (L4). `Tools/AstroMeasurements/plot-alignment-log.py` reads these lines.
- Per run: `… align summary: fine window <placement>; psr accepted n N min M median D (gate 7)` (L2).
