# Exposure bracketing

**File:** /Design/Bracketing.md (in the justScope repository)
**Description:** Exposure bracketing (release plan J13, research R2): Single's drive option for backlit and
high-contrast scenes. Settings, order, how each platform takes it, what is saved, logging, checks, decisions.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
**Created:** 2026-12-30
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14): the Merge switch and focus brackets in the same menu

## The setting

Shoot tab → More… (Single only): **Bracket** Off / 3 photos / 5 photos, and when on **Step** ⅓, ⅔, 1 or 2 EV. Each press
takes the photos around the exposure the camera has now:

- **Auto exposure:** exposure-bias brackets on top of the current bias (the person's EV plus the metering correction,
  Design/Metering.md), each within the camera's range.
- **Manual exposure:** shutter-time brackets at the same ISO; where the shutter reaches the camera's limit, the ISO makes
  up the rest within its range. A photo the range still limits is marked "limited" in the log.

Order as dedicated cameras take them: the metered photo first, then under, over (0, −s, +s, −2s, +2s), so the first photo
is usable if the subject moves away. Saved per mode with the camera settings and in configurations (nil = off; No scope's
Photo default is off). Refused while mounting. The Shoot tab's note says what a press does; the More… dot shows it is on.

## How it is taken

| | iPhone | Android |
|---|---|---|
| API | `AVCapturePhotoBracketSettings` with `AVCaptureAutoExposureBracketedStillImageSettings` (auto) or `AVCaptureManualExposureBracketedStillImageSettings` (manual) | a burst of still requests: one `captureBurst` of manual exposures from the current auto (or manual) exposure with white balance locked when the camera has manual sensor control; otherwise one photo per step with AE compensation and a fixed 700 ms settle |
| Per request | at most `maxBracketedCapturePhotoCount` photos (3 on an iPhone 12/13): 5 photos are 3 + 2, one request after the other | the whole bracket |
| Processing | speed priority: iOS does not fuse bracket photos, and a later merge (E3) wants each photo's own exposure | as the camera's still pipeline |
| RAW | not taken in a bracket (logged) | not taken (logged) |
| A camera that takes no bracket | (max 0) one photo, said on screen and in the log | n/a |

## What is saved

Every photo of a bracket is saved as its own photo, picture adjustments and aspect-ratio crop applied as for Single. Setup
record (Design/Setup-Metadata-In-Photos.md, schema 1, fields added only): `mode` "Bracket", `bracketId` (shared, "B" and 8
hex digits), `bracketIndex` (order taken), `bracketCount`, `bracketEV` (offset from the metered exposure, plain number to 2
decimals: "-0.67", "1", "0"). Caption: "justScope · Bracket 2 of 3, -1 EV · 1/500 s ISO 50 · zoom 1.0×". The photo's own
shutter is read from its EXIF.

## Logging ([BRACKET])

The setting each time it changes (old → new, who asked); at the press the plan per photo (offset, camera bias or shutter and
ISO, limited), the camera's maximum per request and each request; each photo as delivered with its EXIF shutter, ISO and
bias; and one verdict line: "exposures as asked" or "NOT as asked" with each photo's EV from the metered one (EV of
shutter × ISO). A request iOS never delivers is given up after 15 s plus 4 exposures per photo, as a Single capture.

## Checks

- Mac: `Tools/Metering/MeteringCheck`: offsets and order, auto and manual plans with the camera's limits, requests split at
  the camera's maximum, texts, the record's caption and fields; source scan that the iPhone uses the bracket APIs within
  `maxBracketedCapturePhotoCount`. `ScopeModeCheck` allows the bracket's speed priority as the one exception to the
  per-shot quality rule.
- Android JVM: `BracketingTest.kt` (same numbers; bracketEV in the iPhone's number form).
- Device: `Tools/DeviceTests/bracketing.sh` → in-app `-diagBracketTest` (BracketTest.swift): a 3-photo bracket at 1 EV
  whose EXIF exposures must lie 0, −1, +1 EV (±0.4) from the metered one, plus the Spot checks; deletes only its own photos
  (iOS asks a person to confirm, so an unattended run leaves them on record and says how to delete them).

## Decisions for the operator to review

1. **Single only, not a sixth Shoot mode.** A new `CaptureMode` value would break older remotes, which cannot decode
   unknown modes; as Single's drive option it needs only an optional field and a new command.
2. **Speed priority for brackets on iPhone.** Quality priority would let iOS fuse frames and change each photo's
   exposure; brackets are meant to differ.
3. **Order 0, −, +** (the cameras' default), not darkest to brightest.
4. **No RAW in brackets** (keeps the request simple and within the camera's buffer limit).
5. **Review grouping not done.** The photos carry a shared `bracketId`; grouping them in Review is left for the merge
   work (E3), where it matters. Since 2026-12-31 the **Merge** switch on the Step row makes one merged photo after each
   bracket (`Design/Merge-Exposures.md`), and the same Bracket menu offers focus brackets (`Design/Focus-Bracketing.md`).
6. **Android without manual sensor control** waits a fixed 700 ms per step instead of watching AE converge.
