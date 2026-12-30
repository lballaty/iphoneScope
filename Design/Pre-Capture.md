# Recording just before you press: video pre-roll and the sharpest frame from before the press

**File:** Design/Pre-Capture.md (in the justScope repository)
**Description:** Release plan J11 (operator HIGH priority, 2026-12-30: "recording just before you press"). Short research on how cameras and phones do pre-capture, the memory and heat cost, the battery-economical design chosen for both apps, what was built on iPhone/iPad/Mac and Android, the checks, the heat and battery measurement, and the decisions for the operator to review.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40)

## 1. Research (short, sourced)

| Product | What it keeps | How long | Notes |
|---|---|---|---|
| OM System OM-1 Mark II **Pro Capture** | Full photos (RAW/JPEG) in a rolling buffer from the half-press | 0–99 frames before the full press (the OM-1: 0–70) | Frame-count limiter caps the total; the buffer is the camera's RAM ([OM-1 Mark II manual, p.193](https://www.uwcamerastore.com/media/manuals/om-system/OM-System-OM-1_Mark_II_MANUAL_EN.pdf); [OM System: OM-1 Mark II](https://explore.omsystem.com/c/en/om-1-mark-ii)) |
| Nikon Z8 **Pre-Release Capture** | JPEG frames at C15/C30/C60/C120 while half-pressed | Up to 1 s before the press (120 frames at C120); cancelled after ~300 s of half-press (firmware 2.0; was 30 s) | [Nikon online manual d3](https://onlinemanual.nikonimglib.com/z8/en/csmd_pre-release_capture_options_228.html); [Nikon UK](https://www.nikon.co.uk/en_GB/learn-and-explore/magazine/gear/never-miss-a-shot-again-with-z-8) |
| GoPro **HindSight** (HERO9–12) | Encoded video | 15 or 30 s before the press | GoPro: "the camera is recording the entire time, significantly impacting battery life"; it can use the battery faster than normal recording ([GoPro: HindSight Information](https://community.gopro.com/s/article/HindSight-Information?language=en_US); [HERO11 manual](https://usermanual.com/support/gopro/web-manual/hero11-black/hero11-black-power-tools)) |
| iOS: **AVAssetWriter fragmented MP4** (iOS 14+) | Encoded segments delivered in memory to a delegate at a chosen interval (`outputFileTypeProfile = .mpeg4AppleHLS`, `preferredOutputSegmentInterval`) | Any; the app keeps what it wants | [WWDC20 session 10011, Author fragmented MPEG-4 content with AVAssetWriter](https://developer.apple.com/videos/play/wwdc2020/10011/) |
| Android: **MediaCodec + circular buffer + MediaMuxer** | Encoded H.264 in a RAM ring; MediaMuxer writes the MP4 at the press | Any | The AOSP graphics guide describes exactly this ("continuous capture": encoder input surface from `createInputSurface()`, encoded video in a circular buffer, MediaMuxer at the press): [AOSP SurfaceTexture case study](https://source.android.com/docs/core/graphics/arch-st); Grafika's [CircularEncoder](https://github.com/google/grafika/blob/master/app/src/main/java/com/android/grafika/CircularEncoder.java). CameraX's `Recorder` has no pre-record option that I could find (not verified against the CameraX issue tracker) |

**What this says for a phone app (inference):**

1. **Keep compressed video, not frames.** A 1920 × 1440 frame in the camera's 4:2:0 format is about 4 MB; 30 s at 30 fps would be 3.7 GB. Encoded at about 10–12 Mbit/s, 30 s is 38–46 MB. Only short photo pre-capture (10 frames a second, at most 2 s) keeps raw frames, which justScope already does.
2. **The cost of video pre-roll is the cost of recording**, all the time it is armed (GoPro says so plainly). The length kept changes only the memory, not the heat or the battery: the encoder runs the same either way. So heat decides **whether** to keep it armed; memory decides the **longest length** offered.
3. **Memory, not flash.** Writing a loop to storage while waiting costs flash energy and wear for footage that is mostly thrown away; keep it in RAM and write only after the press.
4. **One encoder session for the whole armed time.** Rotating writers costs a writer set-up per segment (30–70 ms on an iPhone 12, measured in this repo's recording logs, CameraModel's writer comment).

## 2. Design (both apps)

- **Video pre-roll**, Video mode only, **off by default**. Lengths **Off, 5, 10, 20, 30 s** (iPhone: the Video options in the panel, also on the iPad/Mac remote; Android: Shoot More… and the browser remote).
- While armed, the live frames go through the **same path as a recording** (scaled to at most 1920 px, picture adjustments on the GPU) into a hardware encoder; the encoded output is kept in memory as **1-second groups, each starting with a key frame**; only the last N seconds (plus at most one group) are kept, with a 120 MB safety cap.
- A **press** keeps those groups and everything after it; the **stop** saves one clip = pre-roll + what followed, with the setup record and location as any video. The motion trigger's video press gets the pre-roll too.
- Pre-roll is **armed again at once** after the press (iPhone: a new segmented writer; Android: the same encoder carries on into a fresh ring, no camera session change), so the next moment is caught while the clip is saved.
- **"Pre-roll armed"** badge while armed (iPhone: above the shutter, on the camera phone and the remote; Android: the badge column with REC and Armed).
- **Disarms automatically** on **serious heat** or **battery ≤ 15 % not charging**, with a message ("Pre-roll off – phone hot" / "– battery low"); it stays off until the user chooses a length again (no flip-flopping around the threshold). A recording already pressed is never cut.
- While armed, the camera counts as recording for the frame-rate caps: full camera rate under the power saver (pre-roll must not be 10 fps), and the reduced adjusted-live-view rate a recording uses.
- **Sharpest from before the press** (photo pre-capture): a switch in Burst and in Single with Fast shutter. The existing pre-capture ring (copies of the live frames, 10 a second) keeps the last 1 s; at the press the frames from the last second are scored with the burst's own sharpness measure (iPhone: `PhotoTools.sharpness`, the edge average; Android: Laplacian variance on a quarter-size grey copy, as Burst), and the sharpest is saved **beside** the normal photo, marked in the setup record as mode **PreCaptureSharpest** with **secondsBeforePress** (Android: `precapture: PreCaptureSharpest`, `fromBeforePress: true`, `secondsBeforePress`). It is compared with the first live frame after the press (same size, so comparable) and the **tally** is logged on every press: `sharpest from before the press: frame i of n, x s before, sharpness a vs b at the press (before is sharper | …); before-press frame sharper in X of Y presses (Z%)`. That is the metric asked for: how often the moment before the press is sharper. When pre-capture already saves every frame from before the press, the sharpest is not saved twice (logged).

### Per-frame cost (stated, as the quality bar asks)

- Video pre-roll: per frame, one GPU scale (and adjustments when on) plus hardware encode, the same as recording (the existing log reports "encode mean … ms" per clip; the 10-minute run below reports the armed cost). No CPU per-frame work beyond copying the encoded bytes (Android: one `ByteArray` copy per frame, about 50 kB at 12 Mbit/s).
- Sharpest from before the press: no per-frame work beyond pre-capture's existing 10-a-second copy (already measured in "frames kept" lines); the scoring runs **only at a press**, on at most 10 frames (logged as "scored in N ms").

## 3. What was built

| | iPhone / iPad / Mac (DigiScope) | Android |
|---|---|---|
| Rules | `PreRoll.swift`: `PreRollRules` (choices, `dropCount`, `savePlan`, `trimOffset`, `disarmReason`, `ringBytes`), `PreRollRing` (thread-safe store; spills to a file after the press so a long recording is not held in memory), `PreCaptureBest` | `PreRoll.kt`: the same `PreRollRules`, `EncodedRing` (groups by key frame), `PreCaptureBest` |
| Encoder | `VideoRecorder` segmented mode: one `AVAssetWriter` with `.mpeg4AppleHLS`, 1 s segments, key frame at least every second; `exportPreRoll` makes the .mov with a passthrough export trimmed **exactly** to N s before the press, with the setup record | `PreRollRecorder.kt`: MediaCodec H.264 12 Mbit/s, key frame every second, VideoGl for adjustments; MediaMuxer into the gallery entry at the press |
| Camera | `CameraModel` (pre-roll section): arm, disarm, press, finish, 5 s check, once-a-minute measure line | `CameraController`: the armed encoder is the session's video surface; press, stop, 5 s check, measure line |
| Settings | `preRollSeconds`, `preCaptureBest` (kept between launches; launch arguments `-preRollSeconds N`, `-preCaptureBest YES` for tests); remote state `fastShooting.preRollSeconds / preRollArmed / preCaptureBest`, commands `setPreRoll`, `setPreCaptureBest` (refused while mounting) | `CameraSettings.preRollS`, `preCaptureBest` (in settings and configurations); browser remote `shootOptions.preRoll / preCaptureBest`, state `shoot.preRoll / preRollArmed / preCaptureBest` |
| Texts | English and Czech (Předzáznam videa, Předzáznam aktivní, Nejostřejší z doby před stisknutím) | same |

**Log lines** (both, with actual values): `pre-roll armed: keeping the last N s of video (reason); battery, thermal`; `pre-roll writer … made in X ms` (iPhone); `pre-roll press: P s from before the press kept (asked N s; ring held …)`; `pre-roll clip: S s saved = P s before the press + A s after (expected E s)`; `pre-roll disarmed: reason (armed T s)`; `pre-roll: not armed – phone hot | battery low`; `pre-roll measure: armed M min, battery …, thermal …, ring … MB (… Mbit/s), frames … skipped … dropped`.

## 4. Heat and battery measurement (10 minutes armed)

Run by `Tools/DeviceTests/preroll.sh` (step 2): 3 minutes in Video mode without pre-roll (baseline), then 10 minutes with 30 s pre-roll armed; the once-a-minute measure lines and the load lines' CPU are compared.

Measured 2026-12-30 23:41–23:51 UTC on the **iPhone 12** (wired, so charging), build of this branch, run `run-20261230-233718-53200`:

| | Baseline (Video, not armed, 3 min) | Pre-roll 30 s armed (10 min) |
|---|---|---|
| CPU (load lines, 100 % = one core) | 16 % (17 lines) | 30 % (62 lines): **+14 points** |
| Thermal state, start → end | serious → fair → nominal (cooling after the earlier tests) | **nominal → nominal** (never fair or worse) |
| Battery | 95 % → 100 % over the run, charging | +5 % since arming, charging: not a drain figure |
| Ring | n/a | 30 one-second segments, 30.0 s, 1.4–1.5 MB (0.4 Mbit/s) |
| Frames | n/a | 9172 offered in 10.2 min, **0 skipped, 0 dropped** |
| Automatic disarm | n/a | none |

What the numbers say, and their limits: (1) the 10-minute armed cost on the iPhone 12 is about 14 % of one CPU core and no heat build-up on the bench; (2) the phone lay still in the dark (frames at about 15 a second, exposure 1/15 s), so the encoder had almost nothing to encode: 0.4 Mbit/s and 1.5 MB is far below a bright, moving scene, where HEVC at this size typically runs near 10 Mbit/s (an estimate; the measure line will report it in the field); (3) the battery figure is not usable while wired. **The same run showed the heat rule working on the device**: the clip step started while the phone was at **thermal serious** (after other tests), and pre-roll was refused with `pre-roll: not armed – phone hot` and the message "Pre-roll off – phone hot"; the press then recorded a normal video.

**Clip on the device** (iPhone 12, 23:56 UTC, run `run-20261230-235620-13268`, thermal fair): armed with 10 s, pressed 25 s after launch, stopped 5 s later: `pre-roll press: 10.00 s from before the press kept`, `pre-roll clip: 15.01 s saved = 10.00 s before the press + 5.01 s after (expected 14.95 s)`, `video saved`, armed again, exactly one new item on the test record, pre-roll keys unchanged in the preferences: all PASS.

The first run (22:35) was blocked entirely by mounting mode left on by an earlier run; `preroll.sh` now ends it (logged `pr-mounting-found-on`), and both apps log why a chosen length is not armed (`pre-roll: N s chosen, not armed (mounting mode on)`).

Note: the test phones are on the Mac's cable and charge, so battery % per minute while wired is not the drain; the CPU rise and the thermal state are the usable measures on the bench. An unplugged measurement is a step for the operator (Manual test below).

**Offered maximum (decision):** 30 s on both. Reason: the length changes only memory (section 1, point 2): 30 s is about 38–46 MB (iPhone default HEVC rate, an estimate until the measure line reports it; Android fixed at 12 Mbit/s = 46.5 MB), well inside both phones' limits, and the 120 MB cap protects against a higher bit rate. GoPro offers the same 30 s. Heat is handled by the automatic disarm at serious heat, not by a shorter length. `PreRollRules.offeredMaximum` / `OFFERED_MAXIMUM` is the single place to lower it if the measurement says otherwise.

## 5. Checks

- Mac: `Tools/PreRoll/PreRollCheck` (in `Tools/run-mac-checks.sh`): the rules, a 60 s simulated ring, and a **real encode** through the segmented `VideoRecorder` (synthetic 30 fps frames, press at 12 s with 5 s pre-roll, 3 s more): saved .mov 8.04 s against 8.00 s expected, ring held 5.0 s before the press, no frames dropped.
- Android JVM: `PreRollTest` (7 tests: the same rules, thermal mapping, `EncodedRing` with simulated encoder output, settings round trip).
- Device: `Tools/DeviceTests/preroll.sh` (camera phone only): 10 s pre-roll, press at 25 s, stop 5 s later, the saved clip about 15 s and within 0.5 s of the expected length, armed again after the press, exactly one new item on the test record; then the heat and battery run. Settings by launch argument only; the pre-roll keys compared before and after; deletes only with `DELETE=1` (exactly the items on the test record, iOS asks at the phone).

## 6. Decisions for the operator to review

1. **Lengths and default**: Off, 5, 10, 20, 30 s; off by default; maximum 30 s (section 4).
2. **Auto-disarm** at serious heat or ≤ 15 % battery not charging, and it stays off until a length is chosen again (no automatic re-arm when the phone cools: the user decides).
3. **Android clip start**: MediaMuxer cannot trim inside a group of frames, so the Android clip starts at the key frame at or before N s back, up to 1 s earlier than asked (the iPhone trims exactly). Logged ("the clip starts at a key frame X s before the press").
4. **Configurations**: on Android pre-roll and the sharpest switch are part of the camera settings, so they are kept in configurations; on the iPhone they are app-wide settings like pre-capture, not in configurations (the configuration format is unchanged). Recorded in android/PARITY.md.
5. **Sharpest from before the press** is a separate switch (not a pre-capture length), offered in Burst and Single with Fast shutter on the iPhone (Android shows it in Shoot More… always, used in those modes); when pre-capture already saves every frame, the sharpest is only marked in the log, not saved again.
6. **Badge position**: iPhone above the shutter (small, fixed size; it may cover what sits right above the shutter at 320 pt: to be checked in the layout matrix); Android in the top-left badge column.

## 7. Manual test (operator, unplugged)

1. Video mode, ⋯ panel → **Pre-roll: 10 s**. Expect the red **Pre-roll armed** badge.
2. Wait 15 s, press **Record**, record 5 s, press **Stop**. Expect "Saved video (0:15) with 10 s before the press"; the clip in Photos starts 10 s before the press.
3. Leave it armed 10 minutes unplugged, note battery % at the start and end (the log's `pre-roll measure` lines have the numbers).
4. Burst, ⋯ panel → **Sharpest from before the press** on; press. Expect an extra photo "Sharpest from before the press" beside the burst.
