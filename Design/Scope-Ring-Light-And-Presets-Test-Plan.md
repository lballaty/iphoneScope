# Scope ring, light per magnification and the ten presets: test plan

**File:** Design/Scope-Ring-Light-And-Presets-Test-Plan.md
**Description:** How the eyepiece ring detection, "Fit to eyepiece", metering on the image only, the light loss at
20×/40×/60× and the ten ready-made configurations are tested: what is already automated, what needs the phone on the
scope with the operator, the order of the steps and what each step records.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
**Created:** 2026-12-19
**Last Updated:** 2026-12-25
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): on-scope results 2026-12-25, defects and fixes

## What was asked (operator, 2026-12-19)

- Ten ready-made configurations instead of five, made for a scope, with its magnification in mind (20×, 40×, 60×).
- Measure the light difference between 20×, 40× and 60× on the same area.
- The phone's zoom in each scope configuration, so the round black ring is not visible.
- Detect the ring and account for it: "the phone should not use the black on the edges"; the circle "may not be
  exactly on center so we should not have that be a criteria".
- Implement first, then the manual session on the scope.

## What is built (feature/photonaming)

| Part | Where | What it does |
|---|---|---|
| Ring finder | `DigiScope/EyepieceRing.swift` | Twice a second on a 120 px grey copy of the frame: dark/bright split by the frame's own histogram, rays from the middle of the bright area (not the frame's centre), the edge where the picture turns dark for good, circle chosen by consensus and fitted to the edges on it; a circle cut by the frame is found from its arcs (≥ 150° of edge, centre in the frame; 2026-12-25). Gives centre, radius, off-centre offset, the zoom factor that crops the ring, and the brightness inside the circle. A ring is kept while zooming in shows too little of it (RingKeeper, 2026-12-25). |
| Fit to eyepiece | Zoom tab (camera phone and remote), command `fitZoomToEyepiece` | Always shown (2026-12-25); with a ring it shows the zoom it will set and one tap sets it (the same zoom from any zoom); without one the tap says "No eyepiece ring seen". Names the side when the circle sits off-centre. |
| Metering on the image only | `CameraModel.ringMeasured` | With auto exposure and a ring seen, the exposure correction (log2 of whole-frame brightness ÷ image brightness, −3…+1 EV) is added to the person's EV. The EV shown and the readbacks stay the person's. Off with manual or locked exposure (Moon, Planets) and when no ring is seen. |
| Exposure warnings | `ExposureAnalysis.analyze(circle:)` | Histogram and blown-highlight share count only pixels inside the circle (camera phone). The remote's own warnings still count the whole frame: follow-up. |
| Log | app log | `eyepiece ring: seen: … zoom ×f crops it (a → b)`, `eyepiece ring: none (why)`, `eyepiece ring: metering on the image only, correction … EV`, `eyepiece ring: Fit to eyepiece, zoom a → b`. |

## 1. Automated, no scope (done or run with every change)

| Check | How | Status |
|---|---|---|
| Ring finder on drawn frames: centred, off-centre, soft edge, small circle, no ring, night scene, the Moon alone, a window in a dark room, a lamp, a dim room; fit zoom keeps every corner inside the circle and 3% less would not; metering correction | `Tools/EyepieceRing/EyepieceRingCheck` (run-mac-checks.sh) | 26 of 26 pass (2026-12-19); with the on-scope cases (60× cut circle, noisy variations, zoom, stale frame, kept ring): 57 of 57 (2026-12-25) |
| No ring indoors without a scope: no false "seen", no correction, no Fit button | iPhone 12, app log during the 6 on-screen tests (about 7 min) | first run FAILED: tiny "circles" in a dark room (radius 0.01, fit ×64) and a −0.4 EV correction; the finder now requires a circle of at least 0.2 of the height, close to the bright area, fit ≤ ×8; second run: no ring, no correction (7 × "none (circle too small …)") |
| Controls, menus and buttons unchanged | menus, buttons, quick choice, night mode, pinch UI tests | 6 of 6 pass, 85 touches, 0 cancelled (2026-12-19); controls part needs the iPad (remote) |

## 2. On the scope, with the operator (one step at a time, "ready" after each)

Before: exposure on Auto, EV 0 (Expo tab). Phone zoom at 1× to start. A plain, evenly lit area that stays the same
(wall, sign, grass), not moving clouds.

For each magnification, 20× then 40× then 60×:

1. **Mount and aim.** Operator: set the magnification, aim, say "ready 20". Recorded from the log: ring seen or not,
   circle centre and radius, off-centre offset, the fit zoom, the metering correction, shutter and ISO.
2. **Fit to eyepiece.** Operator taps it (Zoom tab). Recorded: zoom before → after; then the ring must be gone
   ("eyepiece ring: none"), and a screenshot shows no black corners. If the operator still sees a dark corner, the
   margin (4%) is too small.
3. **Light.** Hold still 15 s at the fitted zoom. Recorded: shutter × ISO (three exposure readings, median). The light
   loss in stops against 20×: log2((t × ISO at 40×) ÷ (t × ISO at 20×)).
4. **Off-centre.** Operator shifts the phone a little on the adapter, on purpose. Recorded: the side named by the
   hint, the larger fit zoom; then which way the phone had to move to re-centre. This fixes the hint's wording (it
   names the side only until measured).

Also once, at 40×: the same from the remote (Fit to eyepiece on the remote; the camera phone's log shows the command).

Results go into the table below and set the presets' zoom, slowest shutter and ISO per magnification.

| Magnification | Fit zoom | Circle offset | Metering correction | Shutter × ISO | Light vs 20× |
|---|---|---|---|---|---|
| 20× | ×2.61 (2.55–2.94 over 40 s); radius 0.28 of the height | +0.04, 0.00 | −1.3 … −1.5 EV | not recorded | 0 stops |
| 40× | ×2.44 (Fit 1.00 → 2.43 and → 2.44); radius 0.33 | −0.01 … +0.01, +0.05 | −0.5 … −1.0 EV | not recorded | not measured |
| 60× | about ×2.0–2.1 when found; radius 0.40–0.42 | up to +0.10 down (0.08–0.11) | not recorded | not recorded | not measured |

### Results 2026-12-25 (iPhone 12, build 9ec3895, operator on the scope; logs `/tmp/ring-test-2026-12-25/now*.jsonl`)

Defects found, and what changed (branch `feat/photonaming`, ringfixes; Android `feat/android-partial-ring`):

| Seen on the scope | Cause | Fix | Log line | Check |
|---|---|---|---|---|
| 20× and 40×: after **Fit to eyepiece** the ring was "gone" (`none (edges do not lie on a circle)`), the correction fell back to 0 and Fit had nothing left to fit | past about 2× too little of the circle is in view for the finder | a ring is kept in zoom-1 terms and mapped through the zoom (RingKeeper, as Android); metering measured with the kept circle; Fit sets the zoom-1 fit from any zoom; dropped when the phone is handled (over 1.5 rad/s), after 10 min without a sighting, or when the whole circle should be in view but is not seen | `eyepiece ring: kept from zoom a, mapped to b`; `eyepiece ring: kept ring dropped (why)` | EyepieceRingCheck: kept at the fit zoom, Fit gives the same zoom, correction measured with the circle at 2×, the three drops |
| A frame still taken at the old zoom was read with the new one (09:15:14: fit ×3.4 instead of ×2.6) | the ring was read with `zoom` (the zoom asked), not the frame's | a frame is read with the device's zoom only when the zoom is not moving and the frame was taken ≥ 0.15 s after the last zoom change (frame time vs. the moment `videoZoomFactor` was set) | `eyepiece ring: reading skipped, frame taken t s after the zoom changed to z` (once per change) | EyepieceRingCheck: stale-zoom fit is over 20% wrong, settle rule |
| 60×: the circle (radius 0.40–0.42, up to 0.10 off-centre) is cut by the frame's sides and bottom; often `none (edges do not lie on a circle)`, so the button disappeared and the operator zoomed to 2.0× by hand | the first dark pixel on a ray was taken as the edge (a dark subject inside stopped rays early) and one least-squares fit over every edge was pulled off by the stray ones | edge = where the picture turns dark *for good*; circle chosen by consensus of three-edge circles, then least squares on the edges that agree; centre must be in the frame and the edge seen over ≥ 150° (on an arc of θ a 1 px edge error moves the radius by about 1/(1−cos θ/2) px: 1.35 px at 150°, 2% of the 60× radius, half the 4% margin) | `seen: …; frame cuts the circle, edge seen over N°`; `none (only N° of the circle's edge seen (needs 150°))`; `none (circle centre outside the frame …)` | EyepieceRingCheck: 60× case found, fit ×1.96 (1.9–2.2), corners inside with the margin; 54 noisy variations with a branch all found (27 of 54 before); plain, Moon, lamp, disc at the side, too little arc: none. Android: the same cases in `EyepieceRingTest` |
| The button was hidden while no ring was found | shown only with a ring | **Fit to eyepiece** always shown (as Android); without a ring the tap says "No eyepiece ring seen" (cs, de, pt-PT) and logs it; an older camera phone (no `fitToEyepieceSupported`) keeps the old behaviour on the remote | `eyepiece ring: Fit to eyepiece – no ring seen, zoom left at z` | iOS build; to check on the phone |
| The operator took the loupe's enlarged picture for the whole picture | nothing on screen said it was enlarged | yellow frame round the photo and a "Loupe 4×" label (localised) above the loupe's small map, clear of the focus area; takes no touches | `loupe on (…), area …; shown with a frame round the photo and the label Loupe 4×`; `loupe check (…): label … inside photo: yes, clear of the focus area: yes` (or `loupe ERROR … label misplaced`) | to check on the phone, also at 320 × 693 pt |

### On-device check of 2504432 (iPhone 12, 60×, 10:27–10:30 UTC) and follow-ups

- Fix 3 works (Fit 1.00 → 2.04, corners clear); fix 2 logged `reading skipped`; fix 1 logged `kept from zoom 1.0,
  mapped to 2.0`.
- **Defect A:** the operator turned the phone slowly in the adapter (well under 1.5 rad/s); from 10:29:03 the finder
  found no circle and the app kept the old ring (`kept from zoom 1.0, mapped to 1.0`) although the circle had moved
  far. **Fix:** a kept ring is dropped when, at one zoom, nothing is found for 3 s while enough of the kept circle
  (≥ 150° of its edge) should be in view for the finder; the correction goes back to 0 and Fit says no ring
  (`kept ring dropped (not seen again for 3 s at zoom z)`). At the fit zoom too little of the circle is in view to
  expect a find, so the ring stays there (a plain 3 s rule would have undone fix 1). A ring found again at the zoom it
  was seen at, more than 0.05 from where it was, replaces it with a log line (`kept ring dropped (circle moved d at zoom
  z: centre a → b)`). Checks: EyepieceRingCheck and Android EyepieceRingTest.
- **Step 2.4 result (operator's adapter):** the phone slides up/down in the grippers and turns about the adapter's own
  pivot, which is off both the eyepiece axis and the lens. Turning the phone **clockwise** (looking at the screen,
  portrait) moved the round image to the **right** on screen (black appeared on the left). Slide direction: not yet
  measured. **Fix B:** the hint now says where the black is on the upright screen and which control to use: "Black on
  the left: turn the phone a little anticlockwise", "Black on the right: turn the phone a little clockwise", "Black at
  the top / bottom: slide the phone in the adapter" (cs, de, pt-PT on the iPhone; EN + CS on Android and its browser
  remote); logged each time it changes with the screen offset (`eyepiece ring: hint "…" (screen offset +x,+y)`).

**Website note (plain words):** *When the phone sits off-centre on the eyepiece, part of the picture goes black. In the
Zoom tab, justScope tells you where the black is and what to do: turn the phone a little in the adapter for black at
the left or right, slide it for black at the top or bottom. "Fit to eyepiece" then zooms just enough to hide the rest,
even when the round picture is larger than the screen (high magnifications). If you re-seat or turn the phone, the app
notices within a few seconds and measures the circle again.*

Still to do on the scope with this build: steps 2.1–2.4 again at 20×, 40× and 60× (Fit must now keep the ring, the
60× circle must be found with its number on the button), the light measurements (step 3) and the off-centre step (2.4).

## 3. The ten configurations (after section 2)

Designed from the measurements, then shown to the operator as a list before anything is built. Built from neutral
settings, never from the phone's current ones (the five made before inherited zoom 5.94, shadows +3 and highlights +3,
haze High and a motion trigger). Agreed so far: Moon, Planets, Stars as proposed; "Bird moments" instead of Action;
"Low light" (dawn and dusk) instead of Night scene; one with everything on manual; one on full auto for use without a
scope (operator 2026-12-19). None turns night mode on.

Each configuration is checked on the iPhone 12 by loading it and reading back from the camera (the setups self-test's
"check PASS – the camera has it" line), and its zoom against the fit zoom measured for its magnification. Old
ready-made configurations on the phones are replaced only where the person has not changed them.

## Open

- The remote's exposure warnings still count the black edge (it would need the circle and whether it shows the whole
  picture or the loupe's crop).
- Which way to move the phone for an off-centre circle (step 2.4): turning measured 2026-12-25 (clockwise moves the
  image right); which way to slide for black at the top or bottom is still to measure.
