# Scope ring, light per magnification and the ten presets: test plan

**File:** Design/Scope-Ring-Light-And-Presets-Test-Plan.md
**Description:** How the eyepiece ring detection, "Fit to eyepiece", metering on the image only, the light loss at
20×/40×/60× and the ten ready-made configurations are tested: what is already automated, what needs the phone on the
scope with the operator, the order of the steps and what each step records.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
**Created:** 2026-12-19
**Last Updated:** 2026-12-19
**Last Updated By:** Claude Opus 5.5 (iphonescope-worker-stabilize session)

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
| Ring finder | `DigiScope/EyepieceRing.swift` | Twice a second on a 120 px grey copy of the frame: dark/bright split by the frame's own histogram, rays from the middle of the bright area (not the frame's centre), circle fitted to the edges. Gives centre, radius, off-centre offset, the zoom factor that crops the ring, and the brightness inside the circle. |
| Fit to eyepiece | Zoom tab (camera phone and remote), command `fitZoomToEyepiece` | Shown only while a ring is seen, with the zoom it will set; one tap sets it. Names the side when the circle sits off-centre. |
| Metering on the image only | `CameraModel.ringMeasured` | With auto exposure and a ring seen, the exposure correction (log2 of whole-frame brightness ÷ image brightness, −3…+1 EV) is added to the person's EV. The EV shown and the readbacks stay the person's. Off with manual or locked exposure (Moon, Planets) and when no ring is seen. |
| Exposure warnings | `ExposureAnalysis.analyze(circle:)` | Histogram and blown-highlight share count only pixels inside the circle (camera phone). The remote's own warnings still count the whole frame: follow-up. |
| Log | app log | `eyepiece ring: seen: … zoom ×f crops it (a → b)`, `eyepiece ring: none (why)`, `eyepiece ring: metering on the image only, correction … EV`, `eyepiece ring: Fit to eyepiece, zoom a → b`. |

## 1. Automated, no scope (done or run with every change)

| Check | How | Status |
|---|---|---|
| Ring finder on drawn frames: centred, off-centre, soft edge, small circle, no ring, night scene, the Moon alone, a window in a dark room, a lamp, a dim room; fit zoom keeps every corner inside the circle and 3% less would not; metering correction | `Tools/EyepieceRing/EyepieceRingCheck` (run-mac-checks.sh) | 26 of 26 pass (2026-12-19) |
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
| 20× | | | | | 0 stops |
| 40× | | | | | |
| 60× | | | | | |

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
- Which way to move the phone for an off-centre circle (step 2.4).
