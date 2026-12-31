# Night & astro (build 5, part 1)

**File:** Design/Night-and-Astro.md
**Description:** How the build 5 night and astro features work (Lucky mode, focus aid, Bright view, dark frames, ready-made night setups, long stacks, star trails, the drift arrow), the Mac evidence behind their settings, what is still to be measured on a device, and the README sections to fold into README.md at merge.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
**Created:** 2026-12-11
**Last Updated:** 2026-12-29
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30): Lucky targets shown as Whole picture / Small bright object; messages, captions and records name no celestial body (earlier: E10, section 5, Meteors and Aurora)

## 1. Lucky mode (Moon and planets)

### How it works

Moving air blurs the Moon and planets by a different amount from one moment to the next. Lucky imaging takes many short frames, keeps the few that the air left sharp, lines them up and averages them.

- **Frames:** from the live video stream at its full rate (about 30 a second, 1128 × 1504 on an iPhone 12), not from photos. Photos at speed priority come several times slower. Which gives more *usable* frames is measured on the device: every run logs the rate (see 1.4).
- **Score per frame** (`LuckyImaging.measure`): find the bright object (planet disc, or the Moon filling the frame), then take its gradient energy divided by its signal energy, after a light 3 × 3 smoothing. Dividing by the signal makes the score ignore brightness flicker (scintillation). The smoothing stops sensor noise counting as detail. The score rewards a crisp planet edge and bands, and crisp craters along the Moon's terminator.
- **Keeping the best:** only the best N frames stay in memory while the frames stream in (`LuckyImaging.Selector`). A 400-frame run never holds more than 20 frames.
- **Aligning:** translation onto the sharpest frame. For a planet, the coarse step uses the object's centre; for a Moon close-up, a two-level search on small copies. Then a ±4 px search at full resolution, with sub-pixel refinement on brightness-normalised windows. Patch-by-patch alignment for the Moon's surface is a later step.
- **Averaging:** the Stack's own mean (`PhotoStacker.average`), then the picture adjustments, then one HEIC photo.
- **Setup recorded in the photo:** description and EXIF user comment, for example `justScope Lucky (whole picture): best 20 of 200 frames, 1/250 s, ISO 640, zoom 2.0x, focus 0.812, configuration Moon` (the configuration is the person's own name). The shutter, ISO and time also go into EXIF. The setup caption says `Lucky best 20 of 200`; the setup record's `target` field says `Whole picture` or `Small bright object`.
- **Settings held:** focus, exposure and white balance are held for the run, as for Stack.

**Target names (E30, operator 2026-12-29).** The targets were shown as Moon and Planet, and the app said "Saved Lucky Moon: best 20 of 200" and wrote "Lucky Moon" into the caption and setup record of photos that were not of the Moon ("I didn't shoot the moon though"). They are now shown as **Whole picture** ("Moon, landscape, large subjects"; Czech **Celý obraz**, "Měsíc, krajina, velké objekty") and **Small bright object** ("Planet, distant light"; **Malý jasný objekt**, "planeta, vzdálené světlo"). Messages, captions, photo names and setup records never name a celestial body ("Saved Lucky: best 20 of 200"). The stored values stay `Moon`/`Planet` (iPhone) and `MOON`/`PLANET` (Android), so saved settings, configurations, presets, the remote protocol, the Mac connector's `moon`/`planet` and the Siri/Shortcuts titles keep working; Siri and Shortcuts also accept the new names as synonyms.

| Target (shown name) | Stored value | Frames | Kept | Why |
|---|---|---|---|---|
| Whole picture | Moon | 200 | 10 % (20) | Bright, quiet frames: averaging more frames lowers grain, and the blur of a subject that fills the picture is milder at its size. |
| Small bright object | Planet | 400 | 5 % (20) | Small and dim, so short exposures at high ISO make noisy frames; only the sharpest few are worth keeping. |

### Mac evidence (`Tools/AstroMeasurements/LuckyImagingCheck`, 2026-12-11)

Synthetic runs of 120 frames each, 720 × 960. Seeing blur σ varied per frame from 0.6 to 6 px (log-normal around 2.2 px). The frames also had drift with ±2.5 px jitter, ±15 % brightness flicker and sensor noise. 31 gates in all; every one passes:

| | Planet (noise 4 %, keep 5 %) | Moon (noise 1.5 %, keep 10 %) |
|---|---|---|
| Score against the true blur (Spearman) | −0.995 | −0.999 |
| Kept frames among the truly sharpest 2N | 100 % | 100 % |
| Alignment error against the known shifts | RMS 0.031 px, worst 0.049 px | RMS 0.012 px, worst 0.023 px |
| Error against the true picture: Lucky | **0.0208** | **0.0061** |
| … sharpest single frame | 0.0274 | 0.0104 |
| … all 120 frames averaged (perfectly aligned) | 0.0376 | 0.0150 |
| … today's Stack (Vision alignment) on the same kept frames | 0.0237 | 0.0077 |
| Time on a Mac (score 120 frames + combine) | 0.23 s | 0.33 s |

Also checked:
- **Edge cases:** dark frames are refused with their reason; one frame comes back as itself; the selector keeps exactly the best N; the score is unchanged at 70 % brightness.
- **The app's frame collector:** fed 4:2:0 camera-format frames at 30 a second, it counts every frame and keeps the best, best first. Its frame copies are identical and separate from the camera's buffers, so the camera's pool is never held.
- **The in-app brightness self-check** passes.
- **The saved HEIC** carries the setup text and the shutter and ISO.

**Finding (keep fraction):** with quiet frames (noise 1.5 %), the planet's single sharpest frame beat every Lucky stack. Keeping 3 % scored 0.0181 against the single frame's 0.0173. With realistically noisy frames (4 %), Lucky won at 3–10 % and was best at 5 %. Hence 5 % for planets. On real frames, the Picture → Detail adjustment (sharpening) is expected to add the rest, as in desktop lucky-imaging software.

Re-run:

```
swiftc -O -o /tmp/lucky-check Tools/AstroMeasurements/LuckyImagingCheck/main.swift DigiScope/LuckyImaging.swift DigiScope/LuckyRunner.swift DigiScope/PhotoStacker.swift
/tmp/lucky-check                                   # gates
LUCKY_SWEEP=1 /tmp/lucky-check                     # keep fraction × noise table
/tmp/lucky-check <folder of photos | video file> [keep fraction] [out.png]   # real frames
```

### 1.4 Logging, self-checks and tests

- **Every run logs one line**, `lucky frames: …`, with the frames received, the rate, frames scored, frames skipped while scoring was busy, unusable frames by reason, the score spread and the object size. The device test prints these lines: they are the frame-rate measurement.
- **Also logged:** the start (target, frames, keep, shutter, ISO, zoom, focus), a warning when the shutter is longer than 1/60 s, `lucky combined` (used, rejected, largest shift, time), and `lucky saved` or `lucky failed`.
- **Self-checks:** `lucky SELF-CHECK PASS/FAIL` for the frame count reached (or the time limit, which is twice the frames' time at 30 a second plus 10 s), for brightness kept by the averaging (within 5 %), and for at least one usable frame.
- **User actions:** the mode and the target (Whole picture / Small bright object) come in through the command layer like every other control. They are logged with their source (camera phone or remote) through the existing touch and command logging.
- **Device test:** `Tools/DeviceTests/lucky.sh`, part `lucky` of `run-all.sh`. It does a Moon run and a planet run, pointed at anything bright, and checks both self-checks, the save, and that nothing failed.
- **All-controls sweep:** Lucky mode and its target both ways (`mode-lucky`, `lucky-target-*`), from either phone. It is skipped for a camera phone without Lucky.

### Limits and open points

- **Both phones need the Lucky build.** A remote on an older build cannot read a camera state whose mode is Lucky. A remote never offers Lucky to a camera phone that lacks it.
- **Not yet measured on a device:** the frame rate and scoring time on an iPhone 12 (scoring may skip frames), heat over a 400-frame run, and how many frames a real planet drifts out of.
- **Device slot needed:** one short run of `lucky.sh` on the wired iPhone 12, indoors at anything bright, for the frame-rate measurement. Clear-night tests need the operator.
- **Lucky's resolution** is the live stream's (1128 × 1504 on an iPhone 12), not the photo's. For a planet this is enough, since it covers a small part of the frame. A higher-resolution stream for Lucky is a later option.
- **The 320 pt layout is unchecked:** the Mode row's label gives way when five modes don't fit (`ViewThatFits`). Check this on the device in the slot (not in a simulator).

## 2. Focus aid

### How it works

- **Where it shows:** while a loupe is open on either phone, a number appears in the loupe's corner, for example `Focus 42 · best 45 · star 3.1 px`. It turns green when it is within 5 % of the best so far. **Tap it** to start the best again.
- **What is measured:** the camera phone measures the loupe's area of the live frame 5 times a second (`FocusMeter`, `FocusAid`). The remote's loupe area is used while the remote's loupe is on; otherwise the camera phone's own.
- **The number:** the gradient energy over the squared mean brightness, after a light 3 × 3 smoothing. Blur never changes the mean, so the number falls steadily with blur in any scene. It ignores brightness changes, and it is smoothed over readings (the air and sensor noise make single readings jump).
- **Star size**, when the brightest thing in the area is a star: its width at half brightness, from its light divided by its peak above a local sky level. Smaller is better.
- **When the best starts again:** when asked (either phone), when the loupe area moves, or when the zoom changes. Numbers from different areas or zooms do not compare.
- **Why not Lucky's score:** the Mac check showed it rising again at strong blur on a daytime texture, because its background level moves with blur. It stays right for ranking the frames of one object within a Lucky run.

### Mac evidence (`Tools/AstroMeasurements/FocusAidCheck`, 2026-12-11; 20 gates, all pass)

| Scene (282 × 376 px loupe area, noise 1 %) | Number at blur 0 / 0.6 / 1.2 / 2 / 3 / 4.5 px |
|---|---|
| Stars | 66.5 / 56.2 / 45.0 / 36.7 / 34.7 / 33.5 |
| Moon edge | 16.4 / 13.6 / 10.1 / 6.8 / 4.6 / 3.0 |
| Daytime texture | 17.3 / 14.4 / 11.6 / 8.5 / 5.2 / 1.7 |

- **Star size against the truth** (2.355 × √(1 + blur²)): 2.70 vs 2.35, 3.25 vs 3.02, 4.38 vs 4.25, 6.85 vs 6.34 px.
- **No star is reported** for the daytime texture, the empty sky or the Moon's edge.
- **Brightness:** at 60 % brightness the number is unchanged.
- **Steadiness:** at fixed focus with 2 % noise, the shown number varies by 0.2 %.
- **Focus sweep:** in a simulated sweep, the highest number came at 0.60 against a true focus of 0.62 (step 0.02).
- **Tracker:** best kept, and started again on reset, on an area move and on a zoom change.

Two methods were dropped after failing these gates, and are recorded in the code:
- the half-brightness pixel count, which overstated stars under 3 px;
- a brightness-weighted spread, which sky noise dominated for wider stars.

### Logging, self-checks and tests

- **Logged:** `focus aid on: remote's loupe | camera phone's loupe at x,y` and `focus aid off`; every `best started again` with its reason or who asked; a reading every 5 s; the badge tap (`touch: button "Focus aid reset"`).
- **Self-check:** `focus aid SELF-CHECK PASS: first reading N ms after the loupe opened`, or `FAIL` when none arrives within 3 s.
- **All-controls sweep, both ways:** `focus-aid-reading`, `focus-aid-reset`, and the reading cleared at `loupe-off`.
- **Device:** check the badge's place at 320 × 693 pt, and the cost of 5 readings a second (the frame-load line).

### README section (for "The loupe")

> **Focus aid.** While the loupe is open, a number in its corner shows how sharp the magnified area is: higher is sharper. The best value so far is shown next to it, and the number turns green when you are back at the best. On a star it also shows the star's size in pixels: smaller is sharper. Turn the focus slowly through the best and back to it. Tap the number to start the best again. It also starts again when you move the loupe or change zoom. Works on both phones.

## 3. Bright view (live pictures only)

### How it works

- **The choice:** ⋯ menu → **Bright view (screen only)**: Off, +1, +2, +3 or +4 stops. It is one setting for both phones, held by the camera phone and kept between launches.
- **What it changes:** both phones' live pictures, the camera phone's own view and the remote's stream, brightened in linear light (+1 stop doubles the light). A dim night scene or a faint planet can then be framed.
- **What it never changes:** photos, videos, Lucky frames and the exposure warnings (histogram), which all use the camera's own frames.
- **While it is on:** a cyan **Bright +N** chip sits in the status row on both phones; tap it to turn Bright view off. The status row moves into the strip below the photo with `feat/loupe`.
- **With Original chosen:** the view is brightened, not adjusted. With Enhanced, it is adjusted and then brightened.
- **When the phone is hot:** brightening pauses with the other drawn views (existing thermal rule).

### Mac evidence (`Tools/AstroMeasurements/NightViewCheck`, 10 Bright view gates, all pass)

- Off returns the picture itself.
- +1 to +4 multiply the light by exactly 2, 4, 8 and 16 (linear light, all three colours).
- The setting is clamped to 0…4.
- **Read from the app's source:** `BrightView.apply` occurs in exactly two places, both inside the live-frame handler, which makes no photo or video. The recording is handed the camera's own frame before any brightening. A future use in a capture path fails this check.

### Logging and tests

- **Logged:** every change, as `bright view: Bright +3 (live pictures on both phones only; photos and videos unchanged), from the remote|camera phone`. The chip tap is logged as a touch.
- **All-controls sweep, both ways:** `bright-view-3`, `bright-view-chip-off`, and back to the setting found.
- **Device:** check that the chip fits the status row at 320 pt, and measure the frame-handler cost with Bright view on and Original chosen (the drawn view now runs then too).

### README section (for "The camera screen")

> **Bright view** (⋯ menu): brightens the live picture on both phones by 1 to 4 stops, so you can frame a dim night scene or find a faint planet. Only the screen is brightened: photos and videos are taken as they are set. While it is on, a **Bright +N** chip shows; tap it to turn Bright view off.

## 4. Dark frames for Stack (capped scope)

### How it works

- **Taking them:** in Stack mode, the Shoot panel's RAW row (Stack has no RAW) becomes **Dark**. It shows the kept dark frames, or "None kept", and has **Take…** → "Take dark frames (cap the scope first)" or "Remove dark frames". This works from either phone.
- **Manual exposure is required.** Dark frames must match the stack's shutter and ISO, and with auto exposure, capping the scope would itself change the exposure. Without it the app says so and takes nothing.
- **What the camera does:** takes 8 frames at the current shutter and ISO with focus and colour held ("Dark frame n of 8"), and averages them into a master. If the master's average is above 0.08, the scope wasn't capped: it is **refused** with that reason and nothing is kept. Otherwise it is kept as a 16-bit TIFF with a description (shutter, ISO, size, frames, average, hot pixels).
- **Stack:** subtracts the master from every frame (never below black) when the size matches, the shutter is within 5 % and the ISO within 10 %. Otherwise it logs why the master was not used. Turning the phone changes the size, so the master is not used.
- **Limit:** the iPhone's photos are already processed (noise reduction, tone curve). Subtraction removes hot pixels and glow well, but it is not the raw-sensor correction that astronomy cameras do. Lucky mode does not use dark frames: its frames come from the video stream, a different pipeline.

### Mac evidence (`Tools/AstroMeasurements/NightViewCheck`, 9 dark-frame gates, all pass; 19 in the tool)

The synthetic sensor had 50 hot pixels, corner glow and noise 0.01:
- **Master:** from 8 capped frames it was accepted (average 0.0135) and found exactly 50 hot pixels. Uncapped frames (average 0.175) were refused with the reason.
- **Subtraction:** the error against the scene fell from 0.0215 to 0.0105. That is the noise floor of 0.0106 (the frame's own noise plus the master's), so nothing systematic is left. No hot pixel remains, nothing goes below black, and a dark frame minus the master is black.
- **Matching:** same shutter (±5 %), ISO (±10 %) and size only.
- **Keeping:** the master reads back within 0.00001 (16-bit), and removal works.

### Logging, self-checks and tests

- **Logged:** the start (shutter, ISO), each refusal with its reason, the kept master's numbers, the removal with who asked, and for every Stack, `stack: dark frames subtracted (…)`, `not used (kept … ; this stack …)` or `no dark frames kept`.
- **Self-checks:** `dark SELF-CHECK` on the master's average (capped). After a subtraction, a check that the frame got darker by about the master's average.
- **Device test:** `Tools/DeviceTests/dark.sh`, part `dark`. It runs `-diagDarkTest YES`: dark frames as the room is (refused if lit), then accepted anyway in test mode, then a Stack that must subtract them, then the user's own dark frames are put back as found.
- **To do:** add "Take dark frames" to the all-controls sweep. It needs manual exposure set first, which the sweep's exposure steps do.

### README section (for "The control panel → Shoot", under Stack)

> **Dark frames** (Stack, for night photos): hot pixels and sensor glow show up in long night exposures. Set a manual shutter and ISO, cap the scope, then choose **Dark → Take… → Take dark frames**. The app takes 8 frames in the dark and keeps their average. If light got in, it tells you and keeps nothing. From then on, every Stack at the same shutter and ISO (with the phone turned the same way) has them subtracted. **Remove dark frames** clears them.

## 5. Ready-made night setups

### How it works

- **Offered once:** on the first launch with this build, four configurations are added to Setups as starting points, the same way as build 4's "Action": **Moon**, **Planets**, **Stars**, **Night scene**.
- **Never over the user's own:** a configuration the user already has under one of these names is kept as it is, and is logged. Deleting or renaming one keeps it gone (not offered again).
- **What each sets:** each starts from the user's current configuration, so zoom and focus stay theirs.

| Name | Mode | Exposure | Also |
|---|---|---|---|
| Moon | Lucky, Moon | manual 1/250 s, ISO 200 | Detail 2 |
| Planets | Lucky, Planet | manual 1/125 s, ISO 800 | Detail 2 |
| Stars | Stack | manual 1 s (the iPhone's longest), ISO 1250 | night mode (red screen) |
| Night scene | Stack | manual 1/4 s, ISO 800 | night mode (red screen) |

- **All four:** RAW off, Repeat off, motion trigger off, exposure compensation 0, auto white balance.
- **Values to confirm on a clear night:** the Moon's brightness through the scope varies with magnification and phase.
- **Bright view is not part of a configuration.** It is a screen choice, like the grid.

### Meteors and Aurora (build 12, plan E10)

- **Offered once, by their own flag** (`skyEventConfigurationsOffered`), so a phone that already had the four night ones gets these two as well. Same rules: never over a configuration of the same name, deleting or renaming keeps it gone.
- **Both:** zoom 1× (a wide view of the sky; take the phone off the scope or use the phone's own lens), night mode (red screen), Single, RAW off, auto white balance, Repeat on with a time limit and the battery stop kept (20 % if it was off).

| Name | Exposure | Repeat | One-line explanation (shown in the help) |
|---|---|---|---|
| Meteors | manual 1 s (the longest), ISO 1250 | a photo every 1 s for 60 min, no timelapse | Points the phone at a dark patch of sky and takes 1-second photos one after another for an hour, so a shooting star lands in one of them. |
| Aurora | manual 1/2 s, ISO 1600 | a photo every 2 s for 30 min, timelapse at 15 photos a second | Short night photos every 2 seconds keep the moving curtains of light sharp, and become a timelapse of the aurora. |

- **Values to confirm on a real night:** ISO 1250–1600 at 1 s is noisy on older phones; the dark-sky brightness decides.
- **Shutter hold list:** Meteors and Aurora come after the four night ones. With five pins the list's ten places end at Night scene, so these two show only with four pins or fewer (Tools/QuickSettings check).

### Logging, self-checks and tests

- **Logged:** each name, as `added (offered once): <summary>` or `not added – a configuration of that name already exists`.
- **Self-check:** each added configuration is read back from the saved Setups and compared with what was built (`night setups SELF-CHECK PASS/FAIL`).
- **Device test:** `Tools/DeviceTests/nightsetups.sh`, part `nightsetups`. It launches with `-diagNightSetupsOffer YES`, so the four (and, from build 12, Meteors and Aurora) are offered again for that launch, and checks that every name is judged, every addition reads back, and a plain relaunch offers nothing. The suite's settings restore puts the user's setups back exactly.
- **No Mac check:** the configuration types live with the app's link code, which does not build on a Mac. The read-back self-check and the device test cover it.

### README section (for "Framings and configurations (Setups)")

> **Ready-made night configurations.** justScope adds **Moon**, **Planets**, **Stars** and **Night scene** to your configurations once, as starting points. Moon and Planets use Lucky mode with a short shutter; Stars and Night scene use Stack with a long shutter and the red night screen. Load one, adjust it to your scope and sky, and save it under your own name. A configuration you already had with one of these names is never replaced.
>
> **Meteors and Aurora.** Two more ready-made configurations for the night sky without a scope. **Meteors** takes 1-second photos one after another for an hour, so a shooting star lands in one of them; look through the photos afterwards for the streaks. **Aurora** takes a short photo every 2 seconds for half an hour, which keeps the moving light sharp, and makes them into a timelapse. Put the phone on a tripod, point it at the sky, load the configuration and press the shutter once.

## 6. Long astro stacks (Stack with 50–300 frames)

### How it works

- **Choosing it:** in Stack mode, **Frames** (in the row that holds Dark) offers 12 (today's Stack), 50, 100, 200 or 300. It is saved, and part of configurations.
- **Ready-made setups:** Stars uses 100 frames, Night scene 50.
- **Taking and combining:** each frame (up to 1 s, the iPhone's limit) is taken at held settings and **combined as it arrives** into one 32-bit running mean. A 300-frame stack needs no more memory than a 3-frame one. The next frame is taken while the previous one is combined.
- **Dark frames:** subtracted from every frame when they match (logged once per stack).
- **Alignment:** decided by the first frame.
  - 8 or more stars: **on the stars**. Each frame's stars are matched to the previous frame's, by voting for the shift, then fitting rotation and shift to the matched pairs. The steps are chained back to the first frame, so the sky's slow turn is followed.
  - Fewer stars: **by picture** (night scene), onto the first frame with Lucky's search.
- **Stopping, keeping what was combined:**
  - the shutter on either phone (shown as a red stop square, like Repeat);
  - all frames taken;
  - 10 frames in a row without matched stars (the stars have left the view: at 40–60× an untracked sky leaves the field within minutes);
  - the phone critically hot (a serious temperature is logged once and the stack goes on);
  - the battery at Repeat's battery-stop level.
- **Progress:** "Stack n of N" with the other progress (the strip below the photo, once `feat/loupe` is merged).

### Mac evidence (`Tools/AstroMeasurements/StarStackCheck`, 13 gates, all pass)

60 synthetic frames: 150 stars, a faint nebula, dark current 0.03, 40 hot pixels, noise 0.02. The sky turns 0.03° and drifts (0.9, −0.6) px per frame with jitter, reaching 1.8° and 64 px in all.
- **Stars found:** all 30 brightest within 0.5 px.
- **Alignment against the known motion:** worst corner of each frame, RMS **0.064 px**, worst 0.113 px.
- **Running mean:** equals an ordinary mean of the same frames, within half-float steps.
- **Noise:** 0.0206 → 0.0019. The nebula, 0.4× the noise in one frame, stands at **5.0×** in the stack.
- **Dark subtraction** puts the sky back at 0.0493 (true 0.050; 0.080 without).
- **Memory:** +18 MB over 50 frames.
- **Starless frames:** a frame whose stars have gone is refused. A starless night scene is aligned by picture to 0.01 px.
- **Star trails:** lighten equals the per-pixel maximum.

Problems the check caught, all fixed:
- The accumulators need a linear colour space: 0.5 came back as 0.214.
- Each frame's work needs its own autorelease pool: memory otherwise grew by one frame per frame.
- Lit windows were taken for stars: stars must now be compact.

The check also measured today's Stack alignment (information only, reported to the lead): 3.2 px corrected as 1.52 px at 1200 × 900, and as 2.94 px at photo size.

### Logging, self-checks and tests

- **Logged:**
  - the start: frames, shutter, ISO, exposure mode, dark frames, temperature, battery and stop level;
  - one line per frame: stars, matches, fit error, turn, shift, or why it was skipped;
  - the stop reason and the counts.
- **Self-checks:** frames combined + skipped = taken; the result's brightness equals the frames' (within 5 %).
- **Device test:** `Tools/DeviceTests/longstack.sh`, part `longstack`, daytime-safe. It runs a 300-frame stack stopped by a second shutter press after 20 s (saved), and one stopped at once by the battery level. Test switches: `-diagStackFrames N`, `-diagStackBatteryStop P`.
- **Needs the operator, on a clear night:** a real star field with the scope, to see how long stars stay in view at 40–60×, and heat over a 300 × 1 s stack.

### README section (for "The control panel → Shoot", Stack)

> **Long stacks for stars and night scenes.** In Stack mode, set **Frames** to 50, 100, 200 or 300. justScope then takes that many frames, up to 1 second each, and adds each one into the picture as it arrives, lined up on the stars (or, without stars, on the scene). The more frames, the fainter the stars and nebulae that show. Press the shutter at any time to stop: what was combined so far is saved. The stack also stops by itself if the stars drift out of view, if the phone gets too hot, or at your Repeat battery-stop level. Use a manual shutter and ISO, and dark frames if you have them.

## 7. Star trails (Repeat, lighten)

### How it works

- **Turning it on:** Repeat's settings have **Star trails (lighten)**, saved with Repeat and so part of configurations.
- **During the run:** each photo the run saves (Single, the best of a Burst, or a Stack) is also lightened into one running picture (`RunningMax`), which keeps each pixel's brightest moment. The stars draw their trails.
- **At the end:** the trail is saved as one more photo, with the first photo's metadata.
- **With Timelapse on:** the timelapse frames are the trail so far, 1920 px on the long side, so the video shows the trails growing.
- **Order guaranteed:** the work runs on the timelapse queue (serial), so every photo is added before the trail and the timelapse are made.
- **Size changes:** a photo of another size (phone turned) is left out, with the reason logged.

### Mac evidence

- **`TrailsCheck`, 7 gates, all pass.** It runs the app's `TrailBuilder` with a stand-in logger on 12 synthetic HEIC photos of a turning sky:
  - 12 photos added; 12 timelapse frames written at 1920 × 1440, each at least as bright as the one before;
  - a trail photo saved as HEIC at full size;
  - the self-check passes;
  - the brightest star is bright at both ends of its trail;
  - a photo of another size is refused with the reason.
- **`StarStackCheck`:** lighten equals the per-pixel maximum over 60 frames.

### Logging, self-checks and tests

- **Logged:** trails on at the start, photos added (every 10th), refusals with their reason, the trail saved (or failed).
- **Self-check:** the trail is at least as bright as the brightest photo added. A lighten can only brighten.
- **Device test:** `Tools/DeviceTests/trails.sh`, part `trails`, daytime-safe. A 4-photo Repeat every 3 s with trails and timelapse; test switch `-diagRepeatTrails YES`.
- **Not yet in the all-controls sweep:** the Repeat sheet's new toggle is not swept yet; that is open.

### README section (for "Repeat")

> **Star trails.** Turn on **Star trails (lighten)** in Repeat's settings. When the series ends, justScope also saves one photo that keeps each spot's brightest moment, so the stars turning across the sky draw trails. With **Make a timelapse video** on, the video shows the trails growing. Use a long manual shutter and a steady mount; the phone stays still while the sky turns.

## 8. Drift arrow (where the subject drifts, and when it leaves the view)

At 40–60× without a tracking mount the Moon or a planet crosses the field in a minute or two, and a resting animal drifts as the scope settles. The drift arrow says which way and how soon (`DigiScope/DriftArrow.swift` for the rules, `DigiScope/DriftArrowView.swift` for the badge; built 2026-12-26 on `feat/driftarrow`).

### How it works

- **The measurement** is the picture-movement meter's steady drift (`PictureDrift`, build 4): the mean velocity of the picture checks over the last 5 s, in the upright photo's pixels. A bump (re-aiming), a gap in the frames or a picture without detail starts it again. Since this build the reading also gives the checks' scatter about the mean (`spread`), which is the tremor.
- **When the arrow shows:** once a second the camera phone compares the reading now with the readings 5 and 11 s earlier (windows that do not overlap). It shows the arrow when:
  - the drift is at least 2 photo px/s;
  - the drift is above a tremor floor of a fifth of the scatter, so the stronger the tremor, the faster a drift must be to show;
  - the earlier readings agree, within 30° of direction and a factor 2 of speed.
  The arrow appears about 13 s after the measurement starts. One odd reading does not hide it; two in a row do.
- **Direction:** the arrow points where the subject is heading on the picture (in steps of 5°).
- **Time to leave:** the subject is taken to have been centred when the measurement last (re)started (a re-aim restarts it), and to keep moving at the current mean velocity. The view is the photo's rectangle, cut by the eyepiece's image circle when one is seen (`EyepieceRing`, at the current zoom). The badge says "Leaves view in 38 s" under 2 minutes and "Leaves view in 4 min" above. Once that time has run out it says "Left view? Re-centre". On a small photo (the More… card open on a 320 pt phone) the badge shows the short form, "84 s", "4 min" or "Re-centre". The full text was cut to "Leaves vie…" there. The arrow hides when the subject would take over 30 min to reach the edge from the centre, and stays up to 40 min once shown.
- **Where:** a small badge at the bottom middle of the photo, above the full-screen buttons. It covers nothing in the middle of the picture, where the subject is. The loupe does not magnify it. While the loupe is on, it moves up clear of the loupe's position box and its label, and of the focus aid (`DriftArrow.loupeLift`). On the iPhone 12 it first sat over them; the layout matrix's overlap check missed it, because the label is part of the box's accessibility element, and the screenshot showed it.
- **Switch:** each phone has its own: ⋯ → Screen and power → Picture aids → **Drift arrow** (Czech "Šipka pohybu"). It is on by default and saved, like Grid. The remote shows the camera phone's reading (`RemoteState.driftArrow`). It offers the switch only when the camera phone sends `driftArrowSupported`, so a camera on an older build shows no switch.

### Mac evidence (`Tools/AstroMeasurements/DriftArrowCheck`, 98 gates, all pass; in `Tools/run-mac-checks.sh`)

The readings come through the real `PictureDrift`, 10 checks a second as on the phone.

| Case | Result |
|---|---|
| Steady drift (8, −6) px/s with a 30 px/s tremor | shown within 15 s, pointing within 10° of the true 323°; it counts down (about 3 min at 16 s, 2 min at 41 s; 189 s from the centre) |
| Fast drift 25 px/s left | 180°; about 44 s left at 16 s, then 10 s less 10 s later; shown in seconds |
| Breeze, no drift (three sway components of 1–4 Hz at 20–80 px/s, ±13 px, plus check noise; 5 × 300 s), with wandering and with steady phase | never an arrow. Without the tremor floor: 2.6 % and 1.3 % of the time. With one 5 s comparison and 45°: 21 %. |
| Slow sway 0.4 Hz, ±24 px (its period divides 5 s) | never an arrow (33 % with the 5 s comparison alone) |
| A 30 px/s drift in that breeze | shown 78 % of the time after 20 s, pointing right |
| A 6 px/s drift in that breeze | hidden, reason "trembling" (a breeze leaves that much random movement too) |
| Still, too slow (2000 s), the 30/40 min margin, one odd reading, a reversal, a bump (the countdown starts again), no detail for 2 s, the time running out | each as described above |
| Eyepiece circle, centred and off-centre, against a step-by-step walk | within 0.02 s |

The check also covers the log lines, the diagnostics fake drift and the wire format (`degrees`, `leavesIn`).

### Logging, self-checks and tests

- **Always-on log (camera phone):**
  - `drift arrow: shown, heading 335° (upRight), 22.4 photo px/s, centre to edge 76 s, 15 s since the measurement started, leaves view in 61 s`, then a `drift arrow: reading: …` line every 10 s while shown;
  - `drift arrow: hidden – <reason>` whenever the reason changes. The reasons are not measured, confirming the direction, direction not steady, still, trembling too much to tell, and too slow to show;
  - a note when the eyepiece circle cuts the field;
  - the drift's scatter in the once-a-second picture line.
- **Always-on log (each phone's screen):** `drift arrow switched on|off (<phone>)`, `drift arrow on screen (<phone>): heading …, leaves view in … s` and `drift arrow off screen (<phone>)`. The badge is also listed among the overlays on the photo ("opened by the user").
- **Device test:** `Tools/DeviceTests/driftarrow.sh`, part `driftarrow` of `run-all.sh` (camera-only runs included). It takes about 2 minutes, takes no photos and saves nothing. Its three phases are checked by `check-driftarrow-logs.py`:
  - a fake drift with the switch on;
  - the same with the switch off;
  - the real meter with the phone lying still, where the arrow must never show.
  Test switch: `-diagFakeDrift "x,y"` (photo px/s).
- **Device evidence (iPhone 12 at 320 × 693 pt, 2026-12-26, camera-only runs of `run-all.sh --only "driftarrow layoutmatrix"`):** `driftarrow-fake`, `-off` and `-real` PASS; the badge confirmed at 335° and 22.4 photo px/s for the fake (20, −10). The layout matrix camera role passed in English and Czech, as did the app's self-checks, the put-back, the found state and the crash-report check. The first run found two defects, both fixed:
  - the overlay held the camera screen at the picture's old size, so the More… card pushed the top bar off the screen;
  - the log hid the badge's quoted text on the Mac.
  The remote role was not run, because the iPads were out of reach.
- **Layout matrix:** every screen is walked with `-diagFakeDrift 18,-9`, so the badge is checked against everything else in English and Czech. The launch step checks that the badge is there. The Mac remote layout tool (`Tools/MacTests/MacRemoteLayout/run.sh`) uses the same fake drift.
- **Needs the operator, on a clear night:** the Moon or a planet at 40–60× on a steady mount. This shows whether the arrow agrees with the real drift, how soon it appears, and whether a real breeze stays under the tremor floor. The rules' thresholds come from the synthetic tests above and may need tuning on real tremor.

### README section (for "The camera screen")

> **Drift arrow.** Without a tracking mount, the Moon, a planet or a resting animal slowly drifts out of the view. When justScope measures a steady drift, a small arrow at the bottom of the picture points where the subject is heading and says how long until it leaves the view ("Leaves view in 38 s"). It counts from when you last aimed the scope. When the time has run out, it says to re-centre. It appears after about 13 seconds of steady drift and stays hidden while the scope shakes too much to tell. Turn it off in ⋯ → Screen and power → Picture aids → Drift arrow (each phone has its own switch; the remote shows what the camera phone measures).

## README sections (to fold into README.md at merge)

### For "The control panel → Shoot" (after Stack)

> **Lucky** (Moon, planets, distant landscapes): one press takes 200 frames (Whole picture) or 400 frames (Small bright object) from the live picture in a few seconds. The app keeps the sharpest 20, the moments the air was steadiest, lines them up and combines them into one photo. Choose **Whole picture** (Moon, landscape, large subjects) or **Small bright object** (planet, distant light) under **Target**.
> - Use a short shutter, 1/100 s or faster (Exposure → Manual).
> - Lock the focus first.
> - Keep the Moon or planet near the middle: it drifts across the view, because the scope doesn't track the sky.
>
> The photo's description records how it was made (frames kept, shutter, ISO, zoom, focus). Picture → Detail sharpens the result further. Lucky works on both phones. As with Stack, the shutter is busy until the photo has been combined and saved.

### For "Roadmap → Build 5"

> Lucky mode for the Moon and planets is in development (`feat/astro`).
