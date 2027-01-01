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
- **In Review**, a photo saved while the warning's reading was "blurred" has a small **"Out of focus"** badge at the top left, and Info's Photo section has a **Focus check** line: "Out of focus (edges 11.2 px wide; sharp is about 5)". The photo's setup record carries `focusCheck = Out of focus` and `focusEdgeWidthPx`.

## The measure: edge width (Marziliano et al. 2002)

**Method.** Marziliano, Dufaux, Winkler and Ebrahimi, "A no-reference perceptual blur metric", IEEE ICIP 2002, vol. 3, pp. 57–60, doi:10.1109/ICIP.2002.1038902. At each strong edge (a local peak of the brightness gradient along a row or a column) the edge's width is the distance between the darkest and the brightest point it rises through. The reading is the median width over all row and column edges, in live-frame pixels. A blur widens every edge by about its own size, whatever the scene.

**Where it is read.** A 160 × 160 window at the centre of the camera's own brightness (Y) plane, at the live frame's full resolution, every `zoom`-th pixel (the digital zoom's whole part, so an upscaled picture is read at about the sensor's detail). It is read with the eyepiece ring's reading, **twice a second, only while the focus is fixed** (locked), on the frame queue. No new full-frame pass and no render: the shared 240 px grey copy was tried first and is too small (see *Alternatives*).

**Noise.** Each line is smoothed with a [1 4 6 4 1] kernel before the gradient; an edge must be at least 30 % of the strongest gradients (99th percentile) and 4 × the median gradient (mostly sensor noise), so noise neither counts as edges nor ends a real edge early. Too little contrast (standard deviation under 5 grey levels: a wall, the sky) or fewer than 30 edges: no judgement.

**Numbers (Mac check, synthetic pictures).** "Dead leaves" scenes (overlapping discs with power-law sizes, the standard model of natural-image statistics) and a brick wall, with sensor noise of 1 and 3 grey levels, at full and 35 % brightness:

| Gaussian blur σ (live-frame px) | 0 | 0.7 | 1 | 2 | 3 | 6 |
|---|---|---|---|---|---|---|
| Dead leaves (three scenes) | 4–6 | 6–8 | 7–9 | 9–12 | 11–16 | 14–21 |
| Brick wall | 4 | 4–5 | 5–6 | 6–7 | 6–8 | 6–8 |

A 0.5 m scene with the focus at infinity on the iPhone 12's main camera (f = 4.2 mm, f/1.6, 1.4 µm pixels) blurs about 16 px of the 4032 px photo, about 6 px of the 1504 px live frame: a disc of 6 px diameter, σ ≈ 2 px.

**Thresholds** (`FocusWarningWatch`): blurred at a width of **9 px** or more (the warning clears only under **7 px**: hysteresis), or at **1.6 ×** the narrowest reading of the last minute at the same zoom (at least 7 px). The relative check catches a scene whose own structure caps its edge widths (the brick wall's 10 px bricks: σ 2 px reads 7 px, 1.6 × its sharp 4 px). **2 s** of blurred readings show it, **2 s** of sharp readings clear it.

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
- **iPhone 12:** see *Device check* below (the `[FOCUS_CHECK]` line logs each reading's time).
- Two readings a second while the focus is fixed, none otherwise: at under 1 ms a reading that is under 0.2 % of one core. No GPU work, no render, no new frame pass (the Y plane's centre window is read in place). Battery effect: not measurable against the camera's own draw.

## Logging (always on, no personal data)

- `focus check [FOCUS_CHECK]: on (focus fixed: Scope, infinity | locked at 0.83) | off (autofocus | mounting)` when the check starts or stops.
- `focus check [FOCUS_CHECK] self-check PASS|FAIL: synthetic squares sharp 5 px (under 7), blurred 17 px (at least 9)` once per launch when the check first runs: the measure as built for this phone on two synthetic pictures.
- `focus check [FOCUS_CHECK]: edge width 11.2 px (412 edges, contrast 38), zoom 1.0×, blurred, warning on; measure 0.31 ms` every 10 s while the check runs.
- `out-of-focus warning shown [FOCUS_WARNING] (camera phone and remote): edge width 11.2 px (shows at 9), 412 edges, contrast 38, zoom 1.0×, Scope, focus fixed at infinity`; `… cleared [FOCUS_WARNING] after 14.5 s: sharp again (edge width 5.0 px under 7) | focus no longer fixed | mounting | movement blur 2.1 px | too little contrast …`; `… tapped away [FOCUS_WARNING] (from the remote)`.
- `out-of-focus warning drawn [FOCUS_WARNING] (camera phone | remote), edge width 11.2 px, haptic once` when a view draws it; a **self-check ERROR** `log self-check: out-of-focus warning on for 3 s but not drawn on the camera phone` when it stays undrawn on a lit screen.
- Review: `review: … marked out of focus (the setup record's focus check) [FOCUS_WARNING]`.

## Tests

- **Mac** `Tools/FocusWarning/FocusWarningCheck` (in `Tools/run-mac-checks.sh`): the measure on the synthetic pictures above (sharp under 7 px everywhere; σ ≥ 2 px at or over 9 px on the natural-looking scenes at both noise levels and brightnesses; steady rise with blur; the brick wall caught by the relative check and σ 0.7 px not; brightness alone changes nothing; flat pictures not judged; the zoom step; under 2 ms), and the watch (2 s to show, hysteresis, 2 s to clear, never with autofocus, not on movement blur, never while mounting, not on too little detail, a tap hides it until it clears, autofocus clears it at once, relative only at the same zoom, stale readings ignored, manual focus marked "not Scope").
- **Layout** `IOS-CAM-STATE-FOCUSWARN` in the layout matrix (Design/Layout-Matrix.md): the warning and the No telescope chip together at 320 × 693 pt in English and Czech (overlap, bounds), the title at least 20 pt tall, a tap hides it (`-diagFakeFocusWarning YES` shows it with fixed values).
- **Device** `Tools/DeviceTests/focuswarning.sh` (run-all.sh part `focuswarning`, camera phone alone, nothing faked): the phone on a desk in Scope (focus at infinity on a near scene): the self-check PASS, readings with widths, the warning shown and drawn, and the No telescope chip within 30 s of the camera starting.

## Device check

(Filled from the iPhone 12 run below.)

## Known limits

- Fixed focus only (see *When it shows*, 1).
- The window is the centre 160 × 160 px of the live frame: a sharp subject off-centre over a blurred centre reads blurred (in Scope the subject is framed in the middle).
- A scene of only closely spaced fine structure caps the widths (the brick wall): caught only by the relative check, against a sharper reading of the same scene in the last minute.
- Very dark, noisy pictures can read sharper than they are (noise edges); the night sky is mostly "too little to judge".
- Android: not built (Android has the No telescope suggestion, not this warning).
