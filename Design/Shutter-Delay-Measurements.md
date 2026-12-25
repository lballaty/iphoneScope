# Shutter delay measurements

**File:** Design/Shutter-Delay-Measurements.md
**Description:** Measured time from a shutter press to the picture being taken and saved, per phone and setting. Baseline for the shutter-delay work (user research: speed is the most repeated complaint against camera apps, `Design/Research-User-Valued-Features.md`).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, shutter-delay)
**Created:** 2026-12-25
**Last Updated:** 2026-12-25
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

## Android

Measured on every photo since `f9c1ff5` (`shot.timing` in View the log). No real-phone numbers yet: the emulator's camera timing is not representative; the tester's Pixel 8 Pro will give the first.
