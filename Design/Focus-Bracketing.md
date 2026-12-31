# Focus bracketing

**File:** /Design/Focus-Bracketing.md (in the justScope repository)
**Description:** Focus bracketing (release plan E14): Single's Bracket menu offers 3, 5 or 9 photos with the lens stepped
from near to far around the focus now, for scenes deeper than the depth of field. Steps per mode, how each platform holds
the lens, the fallback, what is saved, logging, checks and decisions.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E14)
**Created:** 2026-12-31
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E14)

## The setting

Shoot → More… (Single): the one **Bracket** menu: Off / 3 photos / 5 photos (exposure, `Design/Bracketing.md`) /
**Focus, 3 photos** / **Focus, 5 photos** / **Focus, 9 photos**. One menu so the crowded card gains no row, and exposure and
focus brackets are never on together. Saved per mode with the camera settings and in configurations
(`focusBracketShots`, nil = off). Refused while mounting (as every capture setting). The Shoot note says what a press does.
Remote: a camera phone with it sends `bracketExtras: true`; an older one keeps the exposure-only menu. On the wire a focus
bracket is `shots 0` plus `focusShots`, so an older camera phone reads it as off, never as an exposure bracket.

## Lens positions

Lens travel 0 (nearest) … 1 (farthest). The positions are centred on where the lens is now, near to far:
t_i = t_0 + (i − (N−1)/2) × step. A window that would leave 0…1 slides back inside with the same step (at infinity in
Scope all photos are nearer); N steps that cannot fit at all are spread evenly over the whole travel.

| | Step | Why |
|---|---|---|
| **Scope** | 3 of the iPhone's 255 lens stops (0.0118 of the travel) | The phone focuses on the eyepiece's image near infinity, where the lens's stops are far apart in distance; the scope's own depth of field is shallow, so a few stops already move the sharp plane a long way. 9 photos cover 24 stops. |
| **No scope** | 10 stops (0.039) | The phone's own lens over a real scene: wider, so 5–9 photos reach from the subject to the background. |

iPhone: positions on the lens's own stops (1/255), each sent a quarter-stop below as the manual focus does, so it lands
exactly. Android: `LENS_FOCUS_DISTANCE` in diopters, d = minimumFocusDistance × (1 − t), the same fraction of the travel.

## How it is taken

- iPhone: for each position `setFocusModeLocked(lensPosition:)`; its completion says the lens has arrived; the lens position
  then is checked (within 1.5 stops) and one still photo is taken (no RAW; the same processing as Single). Android:
  `CONTROL_AF_MODE_OFF` + `LENS_FOCUS_DISTANCE`, waiting for the lens to be stationary (at most 600 ms), checked in the
  capture result.
- Afterwards the focus is put back as found: continuous or single autofocus as it was, a locked lens at its old position.
- **The camera that holds the lens:** Scope uses the main lens alone (it can). No scope uses the phone's virtual camera,
  which on the iPhone 12/13 refuses a custom lens position (the macro worker's "focus set to lens refused", 2026-12-30).
  Then, or when the first position is not reached (refused), **one ordinary photo** is taken, said on screen ("This camera
  cannot focus-bracket – one photo taken") and logged with the reason. Each lens move waits at most 2.5 s, so a camera
  that never answers cannot hang the bracket.
- **Device evidence, iPhone 12, 2026-12-31 00:37 UTC** (dark room, `focusbracket.sh`): Scope, lens at 1.000: positions
  0.976, 0.988, 1.000 each reached exactly in 228–259 ms, focus put back locked at 1.000. No scope: the first build tried
  the virtual camera's streaming wide lens (`activePrimaryConstituent`); iOS answered after 81 s with the lens unmoved,
  so that path was removed and No scope on the iPhone 12 falls back to one photo at once.

## What is saved

Every photo on its own, picture adjustments and crop as in Single. Setup record (schema 1, fields added only): `mode`
**FocusBracket**, `bracketId` ("F" and 8 hex digits; exposure brackets use "B"), `bracketIndex`, `bracketCount`,
`focusBracketLens` (asked, travel), `focusBracketStep`, `lensPosition` (reached), `focusMode` Locked. Caption: "justScope ·
Focus bracket 2 of 5, lens 0.612 · 1/250 s ISO 100 · zoom 1.0×".

## Logging ([FOCUS_BRACKET], always on)

The plan (lens now, step, positions, which camera, mode), each photo (asked, reached, ok or NOT reached, ms to settle), the
verdict ("lens positions as asked" or why not), the fallback with its reason, and the focus put back with the lens then.
Cost: no per-frame work; one lens move and one still per photo.

## Checks

- Mac: `Tools/FocusBracket/FocusBracketCheck` (in `run-mac-checks.sh`): positions (centred, both ends, 9 wide, too many to
  fit, Android's continuous travel), the lens check, log lines, the one menu (never both kinds, step and Merge kept), the
  JSON an older build sends and reads (a focus bracket is off to it), saved settings, record fields and captions.
- Android JVM: `FocusBracketTest.kt` (`android/PARITY.md`).
- Device: `Tools/DeviceTests/focusbracket.sh` (Scope 3 photos as asked; No scope as asked or the logged fallback; focus put
  back; Merge bracket). Pending on the iPhone 12 while it is in use (see the report).

## Decisions for the operator to review

1. **One Bracket menu for both kinds** instead of a new row or a sixth Shoot mode (the card is crowded; older remotes).
2. **Steps in lens stops, not distances:** the phones report no calibrated focus distance through a scope; 3 stops in Scope
   and 10 in No scope are starting values to be tuned on real scope photos.
3. **Centred on the focus now** (not starting at it): the person has focused on the subject; the bracket covers in front
   and behind.
4. **No scope fallback = one photo** on phones whose virtual camera refuses (iPhone 12 measured). Switching the session
   to the main lens alone for the bracket (a camera reconfiguration, about a second, a visible jump) was not built; it is
   the way to offer No scope focus brackets on these phones later.
5. **No focus stacking merge yet** (later): it needs alignment for focus breathing (magnification changes with focus) and a
   sharpness-weighted blend; the photos carry what it will need (shared id, order, lens positions).
