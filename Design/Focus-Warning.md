# Out-of-focus warning

**File:** Design/Focus-Warning.md
**Description:** The large "Out of focus" warning over the live picture while the focus is fixed and the picture is blurred, and the "Out of focus" mark on such photos in Review. Why it exists, the measure chosen and its sources, when it shows and clears, the cost, logging, tests and known limits. Source of truth for `DigiScope/FocusWarning.swift`, `FocusWarningCamera.swift` and `FocusWarningView.swift`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940)
**Created:** 2027-01-01
**Last Updated:** 2027-01-01
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940)

## Why

Field session 2027-01-01 (iPhone 13): the app stayed in Scope mode with no telescope for about 64 minutes. Scope keeps the focus locked at infinity, so every photo and video was blurred, and the app said nothing. Operator: "indeed if images are blurry a graphical or some warning would be good to see just because I may not have noticed - keep in mind I wear glasses so I may rely on the tools more than what I see."

Two features answer it: the "No telescope seen" suggestion (Design/Smart-Suggestions.md) says *why* in that one case; this warning says *that* the picture is blurred, whatever the reason, whenever the camera cannot fix it by itself.

## What the user sees

- **On the camera phone and on the remote** (iPhone, iPad, Mac), top middle of the live picture: a plate in the theme's warning colour, at most 340 pt wide (the picture's width less 16 pt on a 320 pt phone), with a warning triangle and **"Out of focus"** in bold title size, and one line saying why the camera cannot fix it: **"Focus fixed at infinity (Scope)"** or **"Focus locked"** (a manual focus or a lock). Czech: **Rozostřeno**, "Ostření pevně na nekonečno (Dalekohled)", "Ostření zamčeno".
- **A tap hides it** until the picture is sharp again (then a new blur shows it again). VoiceOver reads "Warning: Out of focus. Focus fixed at infinity (Scope)" and the hint.
- **One haptic** per episode: always on the remote; on the camera phone only while it is not still, so a phone on a scope or tripod is never shaken.
- **In Review**, a photo saved while the warning's reading was "blurred" has a small **"Out of focus"** badge at the top left, and Info's Photo section has a **Focus check** line: "Out of focus (edge width 20; sharp is about 5)" (CS "Rozostřeno (šířka hran 20; ostrý obraz asi 5)"). The photo's setup record carries `focusCheck = Out of focus` and `focusEdgeWidth`.
- **On a 320 pt phone** the photo is about 187 pt wide: the first layout matrix screenshots showed "Out of fo…" / "Rozostř…" at title2, so the title is title3 heavy shrinking to fit one line and the second line takes up to three lines (SmartSuggestionsCheck measures both texts at that width in EN and CS).

## The measure: edge width (Marziliano et al. 2002)

**Method.** Marziliano, Dufaux, Winkler and Ebrahimi, "A no-reference perceptual blur metric", IEEE ICIP 2002, vol. 3, pp. 57–60, doi:10.1109/ICIP.2002.1038902. At each strong edge (a local peak of the brightness gradient along a row or a column) the edge's width is the distance between the darkest and the brightest point it rises through. A blur widens every edge by about its own size, whatever the scene. The reading is the **25th percentile** of the widths (Marziliano averages them): a sharp room also has soft edges (shading, things out of the depth of field), and the sharpest edges are what a blur widens; on the iPhone 12 desk the median read 16 in autofocus against 23 at infinity, the 25th percentile 10 against 20. It is counted in **window samples** (live-frame px ÷ the zoom step), so a sharp picture reads the same at any zoom.

**Where it is read.** A 160 × 160 window at the centre of the camera's own brightness (Y) plane, at the live frame's full resolution, every `zoom`-th pixel (the digital zoom's whole part, so an upscaled picture is read at about the sensor's detail). It is read with the eyepiece ring's reading, **twice a second, only while the focus is fixed** (locked), on the frame queue. No new full-frame pass and no render: the shared 240 px grey copy was tried first and is too small (see *Alternatives*).

**Noise.** Each line is smoothed with a [1 4 6 4 1] kernel before the gradient; an edge must be at least 30 % of the strongest gradients (99th percentile) and 4 × the median gradient (mostly sensor noise), so noise neither counts as edges nor ends a real edge early. Too little contrast (standard deviation under 5 grey levels: a wall, the sky) or fewer than 30 edges: no judgement.

**Numbers on the iPhone 12** (on a desk, no telescope, 2027-01-01 22:1x, `Tools/DeviceTests/focuswarning.sh`):

| Situation | 25th percentile (p10, p50), samples |
|---|---|
| No scope, autofocus, zoom 2.0× | 5 (4, 8) |
| Scope, focus at infinity, zoom 1.0× | 20–21 (16, 23–24) |
| Scope, focus at infinity, zoom 2.1× | 20–21 (16–17, 23–24) |

**Numbers on synthetic pictures** (Mac check): "dead leaves" scenes (overlapping discs with power-law sizes, the standard model of natural-image statistics) and a brick wall, noise 1 and 3 grey levels, full and 35 % brightness: sharp 5 (bricks 3); Gaussian σ 1 px 6–7, σ 2 px 7–10, σ 3 px 11–13 at full brightness, σ 6 px 18–22; the brick wall's 10 px bricks cap it at 13.

**Thresholds** (`FocusWarningWatch`): blurred at **11 samples** or more (the warning clears only under **8**: hysteresis), or at **1.6 ×** the narrowest reading of the last minute at the same zoom (at least 8). So the desk's 5 in autofocus and 20 at infinity are far from both lines. The relative check catches a scene whose own structure caps its widths (bricks: σ 3 px reads 8, 1.6 × its sharp 3). **2 s** of blurred readings show it, **2 s** of sharp readings clear it. First thresholds from synthetic pictures only (9 px on the median) were wrong for the real camera: its autofocused desk read 16 on the median (the baseline check in focuswarning.sh failed), which is why the device run decides.

**Alternatives tried on the same pictures** (decision record):
- *Variance of the Laplacian* (Pech-Pacheco et al., ICPR 2000) and *Tenengrad* (Krotkov, IJCV 1988; both ranked among the best in Pertuz, Puig and García, "Analysis of focus measure operators for shape-from-focus", Pattern Recognition 46(5), 2013, doi:10.1016/j.patcog.2012.11.011): excellent for finding the *best* focus of one scene, but their values depend on the scene's amount of texture, so no single threshold tells "blurred" from "a sharp picture with little texture". The field case needs an absolute judgement: the whole hour was blurred, so "worse than the recent best" never fires.
- *Crété-Roffet's re-blur ratio* (Crété-Roffet, Dolmiere, Ladret and Nicolas, SPIE Electronic Imaging 6492, 2007): a ratio, so less scene-dependent, but sensor noise makes blurred pictures read sharp (dead leaves σ 6 px with noise 2 read 0.23–0.46, about the same as sharp ones at 0.20), and a brick wall's values are half a landscape's.
- *The shared 240 px grey copy*: the live frame scaled by about 6, so the 0.5 m blur above is 1 px there, below what any of these measures separates from the scaling's own softness.

## When it shows

Every reading step (twice a second, with the smart suggestions), `FocusWarningWatch.step`:

1. **Only while the focus is fixed** (`isFocusLocked`: Scope's infinity, a manual focus, a lock). With autofocus the camera keeps the picture sharp by itself, and the measure is not even read. *Not built:* "the lens far from where autofocus would put it" needs autofocus to run, which a locked lens does not; a fixed focus is the case that matters (the field session).
2. **Not while mounting**, and no judgement while movement would blur the picture anyway (the picture checks' speed × the shutter ≥ 1.5 px, `SmartSuggestions.blurLimit`) or the reading has too little to judge.
3. A fresh reading (≤ 1.5 s old) only.

## Cost and battery

- **Mac (Apple silicon):** 0.14 ms per reading (FocusWarningCheck, 200 runs).
- **iPhone 12:** 0.34–2.5 ms per reading, typically 0.4–0.9 ms (74 `[FOCUS_CHECK]` lines, 2027-01-01; the longer ones while the UI was busy).
- Two readings a second while the focus is fixed, none otherwise: about 1–2 ms of CPU a second, 0.1–0.2 % of one core. No GPU work, no render, no new frame pass (the Y plane's centre window is read in place). Battery effect: not measurable against the camera's own draw (the camera and the live view take tens of percent of a core).

## Logging (always on, no personal data)

- `focus check [FOCUS_CHECK]: on (focus fixed: Scope, infinity | locked at 0.83) | off (autofocus | mounting)` when the check starts or stops.
- `focus check [FOCUS_CHECK] self-check PASS|FAIL: synthetic squares sharp 5 (under 8), blurred 17 (at least 11)` once per launch when the check first runs: the measure as built for this phone on two synthetic pictures.
- `focus check [FOCUS_CHECK]: edge width 20 samples (step 1) (p10 16, p50 23; 498 edges, contrast 42), zoom 1.0×, blurred, warning on; measure 0.85 ms` every 10 s while the check runs.
- `out-of-focus warning shown [FOCUS_WARNING] (camera phone and remote): edge width 20 samples (shows at 11, best of the last minute 19), 493 edges, contrast 42, zoom 1.0×, Scope, focus fixed at infinity`; `… cleared [FOCUS_WARNING] after 14.5 s: sharp again (edge width 5 under 8) | focus no longer fixed | mounting | movement blur 2.1 px | too little contrast …`; `… tapped away [FOCUS_WARNING] (from the remote)`.
- `out-of-focus warning drawn [FOCUS_WARNING] (camera phone | remote), edge width 20, haptic once` when a view draws it; a **self-check ERROR** `log self-check: out-of-focus warning on for 3 s but not drawn on the camera phone` when it stays undrawn on a lit screen.
- `focus check in the photo's record [FOCUS_RECORD]: Out of focus, edge width 20` for each saved photo while the check runs.
- Test only: `-diagFocusCheckAlways YES` also measures with autofocus (the device test's sharp baseline); `-diagFakeFocusWarning YES` shows the warning with fixed values (layout matrix).
- Review: `review: … marked out of focus (the setup record's focus check) [FOCUS_WARNING]`.

## Tests

- **Mac** `Tools/FocusWarning/FocusWarningCheck` (in `Tools/run-mac-checks.sh`): the measure on the synthetic pictures above (sharp under 7 px everywhere; σ ≥ 2 px at or over 9 px on the natural-looking scenes at both noise levels and brightnesses; steady rise with blur; the brick wall caught by the relative check and σ 0.7 px not; brightness alone changes nothing; flat pictures not judged; the zoom step; under 2 ms), and the watch (2 s to show, hysteresis, 2 s to clear, never with autofocus, not on movement blur, never while mounting, not on too little detail, a tap hides it until it clears, autofocus clears it at once, relative only at the same zoom, stale readings ignored, manual focus marked "not Scope").
- **Layout** `IOS-CAM-STATE-FOCUSWARN` in the layout matrix (Design/Layout-Matrix.md): the warning and the No telescope chip together at 320 × 693 pt in English and Czech (overlap, bounds), the title at least 20 pt tall, a tap hides it (`-diagFakeFocusWarning YES` shows it with fixed values).
- **Device** `Tools/DeviceTests/focuswarning.sh` (run-all.sh part `focuswarning`, camera phone alone, nothing faked): the phone on a desk in Scope (focus at infinity on a near scene): the self-check PASS, readings with widths, the warning shown and drawn, and the No telescope chip within 30 s of the camera starting.

## Device check

iPhone 12, camera only, on a desk with no telescope, 2027-01-01 22:20–23:10 UTC (`run-all.sh --only "focuswarning suggestions layoutmatrix ui"`, RESULT PASS):

- `focuswarn-sharp-baseline PASS` (No scope, autofocus: 5 samples, no warning); `focuswarn-selfcheck PASS` (synthetic 5 / 17); `focuswarn-shown PASS` (Scope at infinity, 1×: 20 samples, shown and drawn); `focuswarn-photo-record PASS` (the test photo's record: Out of focus, edge width 20).
- No telescope: `notelescope-counting PASS`, `notelescope-chip PASS after 25.0 s from camera running` (the zoom goes to 1× 3 s after launch); `suggest-noTelescope-shown/-chip/-accept PASS` (Switch to No scope sends `setScopeMode("noScope")`).
- Layout matrix camera EN and CS: 33 entries, 160 PASS each, including `IOS-CAM-STATE-FOCUSWARN` (shown, large, overlap, bounds, tap). UI tests: FocusExposureColour 37, ZoomShootScreen 42, HumanMistakes 16, EmptyAreas 17, RandomSession 1, LoupeHit 115, all PASS; settings as found; no new crash reports.
- Earlier runs found and fixed: text cut at 320 pt (screenshots), the narrow chip over the tilt reading, thresholds from synthetic pictures only, the daylight-only no-telescope reasons, one stray circle stopping the count. One run had ZoomShootScreen UC37/39/40 (loupe) FAIL with the loupe tap not reaching the app; it did not repeat in the final run (42 of 42).

## Known limits

- Fixed focus only (see *When it shows*, 1).
- The window is the centre 160 × 160 px of the live frame: a sharp subject off-centre over a blurred centre reads blurred (in Scope the subject is framed in the middle).
- A scene of only closely spaced fine structure caps the widths (the brick wall): caught only by the relative check, against a sharper reading of the same scene in the last minute.
- Very dark, noisy pictures can read sharper than they are (noise edges); the night sky is mostly "too little to judge".
- Android: not built (Android has the No telescope suggestion, not this warning).
