# Zebras at a chosen level, and blinking blown areas in Review

**File:** /Design/Zebras-And-Blinkies.md (in the justScope repository)
**Description:** Release plan J8 (research R8): the exposure warnings' blown-highlight marking with a chosen level
(90 / 95 / 98 / 100 %), and blinking blown areas in Review's single-photo view. No exposure-warnings design note existed,
so this is it.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)

## Zebras

- **Level** (⋯ → Screen and power → Picture aids → Zebra level on iPhone/iPad/Mac; ⋯ → Zebra level on Android): 100 % ("Pure white
  only"), 98 %, 95 %, 90 %. Each phone keeps its own (`zebraLevel`); a remote marks the picture it receives at its own
  level. Default 98 %.
- **Measure:** the brightest colour channel of each analysed pixel (the blown test's own measure, iPhone), 0…255:
  90 % → 230, 95 % → 242, 98 % → 250, 100 % → 255. 98 % is exactly the marking every build up to 12 drew (any channel
  ≥ 250), so nothing changes for anyone who does not choose a level.
- **Drawing:** solid red where blown (≥ 250, or ≥ 255 at 100 %), red diagonal stripes (3 px of the 240 px copy on, 3 off)
  between the level and blown, so "nearly gone" and "gone" read apart and a red subject is not mistaken for a warning.
- **The blown share** (`clippedFraction`, used by Protect highlights, Design/Metering.md) stays ≥ 250 at every level;
  `zebraFraction` is the share at or over the level.
- **Cost:** none added; the same analysis pass as before (240 px wide, 5 a second, only while the warnings are on).
- **Log:** `[ZEBRA]` line on each level change (level, first value marked, first value solid, who asked).
- **Android difference:** Android measures brightness (luma), not the brightest channel, for the zebras and the blown
  share (android/PARITY.md 0j): a single saturated channel (red plumage) may not count there.

## Blinking blown areas in Review

- **Toggle:** the triangle button in the single-photo view's top bar (iPhone/iPad/Mac), photo ⋯ → Blink blown areas
  (Android). Remembered on the phone (`reviewBlinkBlown`).
- The parts of the shown photo whose brightest channel is at or over this phone's zebra level flash red, on 0.5 s and off
  0.5 s, over the fitted photo (not at 100 %).
- **Cost:** the mask is made once per photo from a copy at most 480 px wide, off the main thread (a few milliseconds);
  the blinking is only the overlay's opacity.
- **Log:** turned on/off (with the level) and, per photo, the share marked.

## Checks

- Mac: `Tools/Metering/MeteringCheck`: thresholds, solid and stripes, the blown share unchanged by the level and a lower
  level marking more on a Core Image ramp; Review's mask on drawn pictures (share, 480 px, levels), the blink timing.
- Android JVM: `ZebraLevelTest.kt`.

## Decisions for the operator to review

1. **98 % as the default** (= the old marking), not 100 %: no change for existing users.
2. **Stripes only between the level and blown**, solid as before for blown.
3. **iPhone's row is in Screen and power → Picture aids** (since the build 13 layout fixes, 2026-12-31: Screen and power had grown to eleven rows) (the ⋯ top level fits a 320 × 693 pt phone in Czech only at its current
   length); Android put it on its top level, which its menu test allows.
