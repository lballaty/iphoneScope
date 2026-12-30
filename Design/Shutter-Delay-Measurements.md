# Shutter delay measurements

**File:** Design/Shutter-Delay-Measurements.md
**Description:** Measured time from a shutter press to the picture being taken and saved, per phone and setting. Baseline for the shutter-delay work (user research: speed is the most repeated complaint against camera apps, `Design/Research-User-Valued-Features.md`).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, shutter-delay)
**Created:** 2026-12-25
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a7ae900e54c0ea5b5): build 13 before/after on the iPhone 12 (shutterdelay.sh)
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb)

## iPhone 12, justScope 1.0.1 (7) `9ec3895`, 2026-12-25 10:20–10:22 UTC

On the scope (20×, new tripod), Single, timer off, on-screen shutter, zoom 1×, 1/550–1/558 s, ISO 33. Read from the app log: `shutter pressed` → `capture N taken by the sensor` (the time iOS reports the capture; with zero shutter lag the frame used can be earlier, so these are upper limits) → `just-taken` (in Photos).

| Exposure | Press → taken (ms), 5 presses | Typical | Press → in Photos |
|---|---|---|---|
| Auto | 170, 294, 180, 175, 291 | ~180 ms | 0.86–1.00 s |
| Manual (same values) | 256, 266, 228, 243, 261 | ~255 ms | 0.92–1.06 s |

Findings:
1. Manual exposure is consistently ~75 ms slower than a typical auto press: Apple's zero shutter lag does not apply with manual exposure, so the next frames are used.
2. Two of five auto presses were ~110 ms slower; in both, `capture start` came ~65 ms after `shutter pressed` (the app's own wait, fixable).
3. Saving is not the problem: the photo is in Photos < 1 s after the press.

Next: log the frame's own timestamp on iPhone (Android's `shot.timing` already does), remove the 65 ms wait, and for manual exposure use a frame the camera already has.

## iPhone 12, build 13 (release/build13 + this change), 2026-12-30 22:14 and 22:19 UTC: before and after

Protocol (`Tools/DeviceTests/shutterdelay.sh`, the same in both runs): Single, timer off, RAW off, no pre-capture, the on-screen shutter's path, one press every ~3 s once the previous photo is in Photos, 5 presses per group. On a desk at night: auto exposure chose **1/15 s** (ISO 5830 before, 3166 after; the room light changed slightly), so these are low-light numbers, not the daylight 1/550 s of 2026-12-25. Read from each photo's `[SHUTTER_TIMING]` line (`Design/Shutter-Delay.md`). Medians in ms; "frame" is the photo's own time against the press (negative = exposed before the press). "Before" is today's build with only the timing lines added; its test driver missed each group's 5th photo, so it has 4 values per group.

| Group | press→asked before → after | press→taken before → after | frame vs press before → after | press→saved before → after |
|---|---|---|---|---|
| Auto, quality (Fast shutter off) | 56 → **5** | 592 → **485** | +11 → **−196** | 1822 → **1756** |
| Auto, Fast shutter | 123 → **3** | 194 → **122** | +81 → **−19** | 799 → **749** |
| Manual (same values as auto) | 112 → **4** | 751 → **667** | +336 → **+252** | 2016 → **1885** |

All values: before auto-quality asked [16, 93, 18, 122], taken [599, 585, 533, 613]; auto-fast asked [149, 122, 124, 114], taken [224, 193, 196, 186]; manual asked [113, 107, 113, 112], taken [735, 760, 758, 744]. After auto-quality asked [11, 7, 1, 5, 3], taken [541, 493, 427, 442, 485]; auto-fast asked [6, 3, 3, 3, 3], taken [136, 120, 107, 122, 123], frame [−9, −44, −15, −19, −21]; manual asked [4, 3, 4, 3, 4], taken [700, 646, 645, 667, 671], frame [285, 231, 230, 252, 256]. Every press saved, settings put back (restore PASS; preferences unchanged apart from the app's own launch counters).

Findings:
1. **The app's own wait is gone**: 56-123 ms → 3-5 ms. It was the bookkeeping and two task hops on the main actor before the camera was asked; press → capture start was already 1 ms, so the 2026-12-25 "65 ms before capture start" had moved, not vanished.
2. **With Fast shutter the photo is now a frame from 19 ms before the press** (zero shutter lag), against 81 ms after it before: the moment caught is ~100 ms earlier. press→taken −72 ms.
3. **Quality (Deep Fusion / Smart HDR)**: the frames used start up to 250 ms before the press (multi-frame fusion of buffered frames); press→taken (~0.5 s at 1/15 s) is the fusion, not lag.
4. **Manual exposure gets no frame from before the press**: +230 to +285 ms at 1/15 s (about 3-4 frame times), although the output reports zero shutter lag on. Apple's zero shutter lag does not cover a custom exposure; the gain here is only the app's wait (−84 ms).
5. Saving is still ~0.75 s (Fast) to ~1.8 s (quality, dark) after the press; not the shutter's problem.
6. The camera's queue was never the cause: once the press asks directly, it starts on the request within 1 ms.

### Second after-run, 2026-12-30 23:31 UTC (merged with release/build13 slow shutter + ISO Auto; 1/15 s, ISO 5830)

| Group | press→asked | press→taken | frame vs press | press→saved |
|---|---|---|---|---|
| Auto, quality | 3 | 554 | −151 | 1721 |
| Auto, Fast shutter | 3 | 152 | −35 | 863 |
| Manual (same values) | 3 | 646 | **+164** | 1327 |
| **Exposure locked** (auto values held) | 2 | **461** | **−152** | 1133 |
| Auto, Fast shutter, **Shutter sound off** | 3 | 148 | −49 | 796 |

7. **The exposure lock keeps zero shutter lag** (frames from up to 226 ms before the press) and is ~185 ms faster to "taken" than manual at the same values. Advice for a fixed exposure without the delay: auto exposure, then lock it.
8. **Shutter sound off** works and costs nothing: all 5 photos asked iOS for no sound ("shutter sound off" in each photo's line); timings as Fast shutter with the sound on. The test put the switch back as found.
9. The app's own wait stayed 2-3 ms in every group with the slow-shutter code merged.

Every press saved, settings restore PASS, preferences unchanged apart from launch counters. 25 test photos on the iPhone 12 (saved 23:31:58-23:33:38 UTC) for clean-up; the 22:14 and 22:19 runs added 15 each.

Pending: a daylight repeat at the scope (1/500 s or faster) to compare with 2026-12-25; listening to the silent photos by ear (the log shows the request, not the sound).

## Android

Measured on every photo since `f9c1ff5` (`shot.timing` in View the log). No real-phone numbers yet: the emulator's camera timing is not representative; the tester's Pixel 8 Pro will give the first. Since build 13 `shot.timing` also carries `pressToAskedMs` (the app's own wait, as the iPhone's press→asked) and `pressToPreviewMs` (the quick preview on the thumbnail); no Android phone was wired on 2026-12-30.
