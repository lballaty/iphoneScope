# Watch a long exposure build up (J18, research R9: live composite / ND look)

**File:** Design/Live-Long-Exposure.md
**Description:** While a Long exposure, a Stack (12 frames or a long stack of 50…300) or a star-trail Repeat run is being taken, the live picture shows the result built so far (mean for Long exposure, the ND look and Stack; lighten for star trails, the live composite), refreshed about once a second, with the frame count and the elapsed time; "Stop and keep" ends the run and saves what has built up. Rules in `DigiScope/LiveCompositeRules.swift` and `android/app/src/main/java/com/searchingfool/justscope/LiveCompositeRules.kt` (same numbers); Mac check `Tools/LiveComposite/LiveCompositeCheck`, Android JVM test `LiveCompositeRulesTest`, device test `Tools/DeviceTests/livelong.sh`.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18)

## What the user sees

- On the camera phone, while a run builds a combined picture, a picture of the result so far covers the live view (the live view itself keeps running underneath; framing aids stay on top). A label at the top reads, for example, "Long exposure · frames: 8 · 0:08" ("Dlouhá expozice · snímků: 8 · 0:08"), and a **Stop and keep** button ("Zastavit a ponechat") ends the run at once: the frames combined so far are saved exactly as when the run ends by itself. The shutter still stops a long stack and a Long exposure, as before.
- The remote (iPhone, iPad, Mac and the browser remote) shows the same picture in place of the live picture, with the same label and the same Stop and keep (it sends the shutter or Stop command the camera already understands).
- When the run ends, the live view comes back and the saved photo is announced as before.

| Run | Blend shown | Built from | Stop and keep |
|---|---|---|---|
| Long exposure (Single beyond the phone's longest shutter, J3) | mean (the ND look) | the long stack's running mean (`RunningMean`, `StarStack.swift`) | stops the long stack; saves the frames combined |
| Stack, long (50…300 frames) | mean | the same running mean | the same |
| Stack, 12 frames | mean of the frames taken so far, not yet lined up (the saved photo picks the sharpest and lines them up) | a small preview-size running mean (the same `RunningMean` class at preview size) | stops taking frames; the frames taken (at least 2) are combined and saved as usual |
| Repeat with Star trails | lighten (max), the live composite | the trail's running maximum (`RunningMax`, `StarTrails.swift`) | stops the run; the trail is saved as usual |

## Rules (same numbers on both platforms)

| Rule | Value |
|---|---|
| Refresh | at most one preview render a second (`refreshSeconds` 1.0, 20 ms tolerance), and only when a new frame was combined since the last render; the first combined frame renders at once. Star trails at a 30 s interval therefore refresh once per photo. |
| Preview size | long side 960 px (`previewLongSide`), never enlarged |
| Label | kind · frames: n · elapsed (`m:ss`, `h:mm:ss` from one hour) |
| Remote | the camera sends the preview picture, JPEG quality 0.5, once per render (so at most one a second); live frames are not sent while a preview is up, so the remote never flickers between the two. The state carries `liveComposite` (kind, blend, frames, elapsed seconds). |

## Cost (per render, at most once a second)

Measured on a Mac in `LiveCompositeCheck` and logged on the phone with each render (`[LIVE_COMPOSITE] refresh … render N ms`).

- **No work per frame is added** to the long stack, Long exposure and star trails: the preview reads the accumulator those already keep. Once a second the GPU reads the accumulator (12 MP RGBA float on the iPhone: 4032 × 3024 × 16 B ≈ 195 MB read, a few milliseconds of memory bandwidth), scales it to 960 px and writes one 960 × 720 RGBA8 picture (2.8 MB). On Android the accumulator is a float array on the CPU; the render samples every k-th pixel into the 960 px picture (k = long side / 960), ≈ 0.7 M samples, measured ≈ 10…30 ms on the CPU.
- **12-frame Stack**: each frame is also decoded at preview size (ImageIO thumbnail on the iPhone, `inSampleSize` on Android; 126 ms for a cold 12 MP HEIC on the Mac, on a utility-priority queue) and added to a preview-size running mean (960 × 720 × 16 B = 11 MB on the iPhone, 960 × 720 × 3 floats = 8 MB on Android). This is the only per-frame cost, for 12 frames.
- **Remote**: one JPEG of ≈ 60…120 KB a second, less than the live stream it replaces (the live stream is already paused during a Stack or Long exposure).
- **Memory**: one preview picture (2.8 MB) plus, for the 12-frame Stack, the preview mean; freed when the run ends.

### Measured

- Mac (`LiveCompositeCheck`): a 12 MP RGBA-float accumulator to a 960 px preview, median 1.8 ms; 2016 × 1512, 4.4 ms.
- iPhone 12 (`livelong.sh`, 2026-12-31 00:03 UTC): Long exposure 6 × 1 s, 6 renders, gaps 1.27…1.46 s, render 332 ms for the first (cold) and 31…62 ms after; long stack, 5 renders, 34…59 ms. So the real cost is ≈ 40 ms of GPU work once a second.

## Logging (always on)

- `[LIVE_COMPOSITE] start: <kind>, blend <mean|lighten>, preview up to 960 px, refresh every 1.0 s`
- `[LIVE_COMPOSITE] refresh <k>: frames <n>, elapsed <s> s, preview <w>x<h>, render <ms> ms, mean <0..1>, gap <s> s`
- `[LIVE_COMPOSITE] stop and keep asked (<kind>, frames <n>, from <camera|remote>)`
- `[LIVE_COMPOSITE] end: <kind>, <n> refreshes in <s> s, frames <n>, average render <ms> ms, shortest gap <s> s`
- `[LIVE_COMPOSITE] SELF-CHECK PASS|FAIL: no two refreshes closer than 0.98 s (shortest <s> s)`, and `SELF-CHECK PASS|FAIL: preview mean <a> within 0.03 of the result's mean <b>` for mean runs (the preview shows what is saved).

## Platform differences (android/PARITY.md, section 0j)

- **Android star trails** are made from the run's photos when the run ends, so the live trail there is a separate preview-size lighten fed with each photo as it is saved (≈ 8 MB); the iPhone renders its own running maximum.
- **Android 12-frame Stack** is one burst request: Stop and keep cancels the rest of the burst (photos already on their way are dropped). On both platforms the shutter does not stop a 12-frame Stack; only Stop and keep does. Neither platform runs the preview-mean self-check for it (its saved photo is the sharpest frames lined up, not the plain mean).
- **Remotes**: the iPhone/iPad/Mac remote shows the label and Stop and keep over the picture (command `stopAndKeep`, sent only while the camera's state has `liveComposite`); Android's browser remote shows the same in English and Czech.

## Decisions for the operator to review

1. **The preview shows the result as it is, not brightened.** A faint star stack looks as dark as the saved photo will; brightening it is the job of Stretch in Review (`Design/Stretch.md`). Picture adjustments set on the camera are applied to the saved photo only, as before.
2. **12-frame Stack shows a plain mean of the frames taken, not lined up.** Lining up 12 MP frames once a second would cost more than the stack itself; the plain mean already shows framing and brightness. The label says "Stack".
3. **Lighten only for star trails.** A separate "live composite" mode (OM System style) is what star trails already is; a lighten Long exposure was not added.
4. **Stop and keep on screen** besides the shutter: a person waiting through 30 s or 300 frames should see that stopping keeps the result.

## Tests

- Mac `Tools/LiveComposite/LiveCompositeCheck`: the refresh rule (frames every 0.2 s for 10 s give 10 renders; frames every 3 s give one render per frame; nothing new, no render), preview size, the label's time text, and on synthetic frames that the preview of `RunningMean` is the mean and of `RunningMax` the lighten of the frames, at 960 px, with render time.
- Android JVM `LiveCompositeRulesTest`: the same cases, and the preview of the Android accumulators.
- Device `Tools/DeviceTests/livelong.sh` (iPhone 12): a 6 s Long exposure (6 × 1 s): at least 3 `[LIVE_COMPOSITE] refresh` lines with gaps ≥ 0.98 s, both self-checks, the saved photo; then a 50-frame long stack stopped by `-diagStopAndKeepAfter 6` (test mode: presses Stop and keep 6 s in): stopped for that reason, the frames combined saved. Settings put back (mounting mode off for the run and back on after when found on). Its 2 photos are recorded by id and left for deletion with a tap (`run-all.sh --delete-test-photos`). First run 2026-12-31 00:03 UTC: all 11 results PASS.
- Not yet on a device: the remote's badge and Stop and keep (iPad), and the star-trail preview (a Repeat run of several minutes).
