# Scope tremor and air shimmer: measurements and decisions (build 4)

**File:** Design/Stabilize-Tremor-and-Shimmer.md
**Description:** What was measured on the operator's 2026-12-11 railing test, what was built (picture movement for the shake dot, Steady, and Burst/Stack ranking) and what was not (a sharpest-of-N mode, patch-by-patch stacking), with the numbers, the tools to re-run them, and what would reopen each decision.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
**Created:** 2026-12-11
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker): PictureDrift's scatter for the drift arrow

## The problem (operator, 2026-12-11)

The scope sits on "a very firm railing with a metal clamp made for purpose … there is a tiny breeze and you can see
that things are a bit fluid"; "some apparent movement is from the haze because I still see even the house kind of
wavy"; "we want to try to solve both problems – tiny movements of the scope and the shimmering".

## Test material

Two bursts, one 12-frame stack (frames as delivered by the camera), one 5 s video with stabilisation, and the
camera phone's diagnostics log. iPhone 12, 1x zoom, manual 1/332 s, ISO 32, bright daylight. Kept outside git
(photos of the operator's surroundings); the tools below take its folder as an argument.

## Measurements

| What | Result |
|---|---|
| Motion sensors during every capture | 0.002–0.007 rad/s peak (still threshold 0.02): **the sensors cannot see this movement** |
| Whole-picture movement, video (15 checks/s, picture meter) | median 14, max 53 photo px/s |
| Whole-picture movement, stack frames 133 ms apart | median 0.9, max 2.4 photo px between frames |
| Blur that movement causes in one 1/332 s exposure | under 0.2 px: **none visible** |
| Shimmer after Stack's whole-frame alignment (64 px tiles vs the frames' average shape) | median 0.12 px (0.08–0.14 per frame) |
| Sharpness spread across the 12 frames (app's measure) | sd 0.6% of the mean |
| Same measure on one frame blurred by 0.4 px / 1 px motion | 75 / 121 sd below the mean: the measure works, the frames really were equal |
| Detail vs grain (noise measured from frame differences) | single frame: fine-band 9.41 total = 9.15 noise + 2.21 detail; mid 5.06 detail |
| Today's Stack | detail fine 2.24, mid 5.12 (all of a frame's detail), grain about 1/3 |
| Patch-by-patch stack (prototype) | detail fine 1.85, mid 5.19; leftover misalignment 0.10 px (Stack 0.12); 1.3 s for a 1536² crop on a Mac (≈ 4× Stack) |
| Picture meter accuracy (synthetic shifts 0–15 px on a scope photo) | within about 0.05 px; noise floor ≤ 0.06 px |

What the operator sees as "fluid" is mostly the whole picture wandering a few pixels (tremor), plus a little shimmer.
At this shutter speed neither blurs a photo; both move or bend it slightly from frame to frame.

## Decisions (lead, 2026-12-11 14:48 UTC, operator: "run what it takes to get it done")

1. **Built: picture movement for the shake dot and Steady** (`ImageMotionMeter.swift`). The dot shows the worse of
   the sensors and the picture; the picture's level is the blur a photo would get at the current shutter speed
   (still < 0.5 px, settling < 1.5 px; > 600 px/s or a sudden loss of every tile match = bump; two checks in a
   row; first second after start/zoom ignored; tuned on the device 2026-12-11, see below). Steady waits for
   both. Thresholds are first guesses from this material.
2. **Built instead of a new "Sharpest of N" mode: Burst and Stack rank frames by picture movement as well as
   sharpness**, one log line per frame. A separate mode would pick noise at fast shutters (row "sharpness spread").
3. **Not built: patch-by-patch (lucky-imaging) stacking.** No gain over Stack on this material at four times the
   cost. Prototype kept: `Tools/StabilizeMeasurements/LuckyStackPrototype/`.

### What would reopen 3

The capture log now records shimmer for every photo ("capture … shimmer X px"). If field logs show shimmer well
above ~0.5 photo px between checks, or the lead's planned 2–3× zoom material shows Stack losing mid-band detail
against a single frame, re-run the prototype on that material. A device version would also need the warp done on
the GPU (a Core Image kernel), not in Swift loops.

## Device session 1 (iPhone 12 on the scope, 2026-12-11 15:27-15:35 UTC)

- The live frames are **not stabilised** (the 5 s test video was): the picture moved 40-200 photo px/s in the
  breeze while the sensors read 0.003-0.004 rad/s. With the first thresholds (0.25 / 1 px, bump 150 px/s) the dot
  changed 148 times in 7 minutes, and each camera start read 240-400 px/s for a check or two (camera settling).
  Changed: still < 0.5 px, settling < 1.5 px, bump > 600 px/s, two checks in a row, 1 s warm-up.
- Cost: through Core Image the check took 6.9 ms (about 10% of a core at 15 a second). Now read straight from the
  frame's brightness plane with Accelerate: the same speeds (median 11.5 vs 11.4 photo px/s on the test video) at
  about a fifth of the cost on the Mac; the device figure comes from session 2.

## Device session 2 (same place, but the scope indoors and out of focus, 2026-12-11 16:35-16:43 UTC)

- Cost: 2.5-3.5 ms per check on the fast path (session 1: 6.9 ms); none fell back to Core Image. On the Mac the
  fast path is 0.3 ms, and removing the 282 -> 256 px resize saved little, so the FFTs dominate on the phone.
  Checks reduced from 15 to 10 a second (~3% of a core); next session measures it.
- **Defect:** on the out-of-focus indoor picture the tiles' "peaks" were noise: 490-1060 photo px/s, tiles ~60
  photo px apart, sensors still; the dot was amber/red (370 changes) and Steady gave up after 15 s. Fixed: only tiles
  within 2 analysis px of the median count (consensus); a jump needs a previous check with 10 or more agreeing
  tiles. Mac test on the operator's video: as recorded 61/61 checks measurable, all still at 1/331 s (unchanged);
  blurred 12 px + grain 1/61 measurable (sensors decide); grain only 0/61; a 20 px/frame bump still reads shaking
  for 2 checks.
- Not judged (indoors): dot behaviour against a real scene, Steady timing, tremor, shimmer.
- Settings test: 94 PASS, 1 FAIL "set B – focus after AF centre is not reported as locked". The same FAIL is in
  session 1 (outdoors), in the lead's run of 2026-12-10 and in another worker's run on `main` today: it predates
  this branch.

## Build 4: cost and the drift reading (2026-12-12, Mac; device numbers come from `Tools/DeviceTests/steadiness.sh`)

- The ~3 ms per check on the phone was wall-clock time (session 2), against ~0.3 ms for the same work on a Mac: more
  than the CPU difference explains, so part of it is likely waiting while the frame thread is pre-empted. The check
  now records its own thread CPU time too (load line and once-a-second line), and warns once per launch in the log
  when it uses more than 2% of a core.
- The correlator does the same work for less: two real tiles per complex FFT forward (separated by the spectrum's
  symmetry), two cross-power spectra per inverse FFT, the cross-power step vectorised, scratch buffers reused. Mac:
  0.20 ms per check against 0.29 ms (71%), every tile's shift identical to the old code (difference 0.00000 px over
  96 tiles; the old code is kept as `Tools/StabilizeMeasurements/ImageMotionMeterCheck/ReferenceCorrelator.swift`).
- While the phone is hot (the rule that pauses the enhanced view) it checks 5 times a second instead of 10.
- `PictureDrift`: the time-weighted mean velocity of the measurable checks over the last 5 s, in the upright picture
  (the sensor's square turned a quarter clockwise: upright x = -sensor y, upright y = sensor x), with the time until
  the centre reaches the edge. A bump or a gap over 1 s starts it again. Mac check: a picture moving steadily on the
  sensor reads (-8.1, -13.8) photo px/s for a true (-8, -14). For the drift arrow (build 5).
- 2026-12-26: the reading also gives the checks' scatter about the mean (`spread`, time-weighted RMS, photo px/s), so
  the drift arrow can tell a slow drift from the random mean movement a trembling scope leaves in 5 s (its tremor
  floor; `Design/Night-and-Astro.md` section 8). The once-a-second picture line logs it as "scatter".

## Re-running

From the repo root; build commands are in each tool's header.

- `Tools/StabilizeMeasurements/LuckyStackPrototype/main.swift`: today's Stack vs patch-by-patch, detail and noise
  per band, leftover misalignment, time. Arguments: material folder, first and last stack frame number, output
  folder (grey PNG crops; keep out of git).
- `Tools/StabilizeMeasurements/SharpnessMeasures/main.swift`: spread of three sharpness measures across the real
  frames, and how far a 0.4–2 px blurred frame falls outside it.
- The picture meter itself builds on a Mac from `DigiScope/ImageMotionMeter.swift` alone;
  `Tools/StabilizeMeasurements/ImageMotionMeterCheck/` checks it (accuracy, old-vs-new tiles, no false movement,
  cost, drift).
