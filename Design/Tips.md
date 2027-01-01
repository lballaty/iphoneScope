# The "!" tips (plan E16, build 12)

**File:** Design/Tips.md
**Description:** How the small "!" on the live picture offers one short tip when it applies (dark scene in Single → Stack, blown highlights, shaking), on the camera phone, the iPhone/iPad/Mac remote and Android. Source of truth for both implementations.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
**Created:** 2026-12-27
**Last Updated:** 2027-01-01
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb, E16)

## What the user sees

- A small "!" in a round chip at the **top right of the photo**, once a tip has applied for **3 seconds** (no flicker). It goes when the tip no longer applies.
  - When the level line is shown, the chip takes the first place inside the photo that keeps clear of the line at any tilt (72 pt/dp around its pivot), the tilt reading, the histogram and the AE/AF LOCK label (2027-01-01, after a gate FAIL on the 320 pt phone: the chip sat on the line). iPhone and remote (Tips.swift `badgeCenter`, 419966f): top right, top left, middle right. Android (Tips.kt `TipBadgePlace`, 568a995): top right, top left (right of the shake dot), middle right, bottom right. The chosen place is logged each time the chip shows or moves (`tips.badge_place` on Android); no clear place logs an error and falls back to top right. Checks: Tools/Tips/TipsCheck (450 phone layouts) and TipBadgePlaceTest (756 layouts).
- A tap opens a small card: the tip, **Don't show this tip** (turns that one off for good), **OK**.
- **⋯ → Screen and power → Picture aids → Tips** switches all tips on or off (each phone its own; on by default).

## The tips (most urgent first; a turned-off one gives way to the next)

| Tip | When | Text (EN) |
|---|---|---|
| shake | the shake dot says shaking | The picture is shaking. Use the Steady timer, which waits until it stops, or take the photo from a remote so you don't touch the phone. |
| highlights | over 2 % of the picture blown out | Part of the picture is pure white and will have no detail. Turn on Exposure warnings to see where, and make the picture a little darker on the Exposure tab. |
| dark | Single mode, auto exposure, and ISO 1600 or more or a picture darker than 12 % on average | It's dark, so a single photo will be grainy. Try Stack: it combines several photos into one cleaner photo. |

- **Never** in mounting mode, while the screen is dark, while shooting (capture, Repeat, recording) or in Video.
- A lit remote continues to show tips when the camera phone's own screen is off.
- **Manual exposure** gets no dark tip: the user chose the settings.
- **Camera and remote:** With Exposure warnings off or on, use the existing 16 × 12 brightness grid twice a second. Count values at least 250/255 (231 in video range) in that pass. Four of 192 samples exceed 2%. A tiny bright spot between samples can be missed. The remote receives both values in the existing state message on threshold changes. For an older camera it falls back to the remote histogram when available, then ISO alone.
- **Cost:** 192 extra comparisons per sampled frame, no extra pixel reads, render, mask or timer. Threshold changes alone trigger UI updates for this measurement. The expected battery cost is small and has not been measured.

## Logging and tests

- **Always-on log:** `tip shown: <id> (<phone>; ISO, single, shaking)`, `tip gone`, `tip card opened`, `tip turned off: <id>; off now: …`, `tips switched on/off`.
- **Mac check:** `Tools/Tips/TipsCheck` (which tip applies and in what order, exclusions, turned-off tips, the 3 s settle, histogram average, stored form). Android: `TipsTest`.
- **Still to do at the build 12 regression:** the layout of the card at 320 × 693 pt in Czech and on iPad and Mac, and a device check that a dark scene shows the "!" after 3 s.
