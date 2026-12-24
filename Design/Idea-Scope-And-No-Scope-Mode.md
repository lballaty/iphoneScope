# Idea (back burner): scope mode and no-scope mode

**File:** Design/Idea-Scope-And-No-Scope-Mode.md
**Description:** A parked product idea, not scheduled: justScope knowing whether the phone is on a scope or used without one (in the hand, or mounted on a tripod without a scope), and what that could change. Written so the idea can be picked up later; nothing is built.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)
**Created:** 2026-12-24
**Last Updated:** 2026-12-24
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb)

Operator, 2026-12-24: "put also on the back burner the idea of this having a scope mode and no-scope mode - and what could that mean in principle - means the phone is being handled or mounted without a scope."

**Status:** parked. Applies to both apps (iPhone and Android). No work until the operator schedules it.

## What the two modes mean

| | Scope mode (today's app) | No-scope mode |
|---|---|---|
| How the phone is used | Clamped to an eyepiece; the scope does the magnifying | Held in the hand, or on a tripod/clamp without a scope |
| What the picture looks like | A bright circle in a dark ring (the eyepiece's image); heavy magnification, so every tremor shows | A normal full-frame picture |

Within no-scope there are two cases that need different help: **handheld** (the phone moves all the time) and **mounted without a scope** (still, like a tripod camera: nest cams, timelapses, a feeder).

## What could change (in principle)

| Area | Scope mode | No-scope mode |
|---|---|---|
| Lens | Main lens only, never switches | Could allow the phone's other lenses (telephoto for distant birds, wide for scenes), since nothing sits in front of them |
| Zoom | Remove the dark ring; 3–4× sweet spot | Normal zoom range; no ring to remove |
| Shake help (Steady, shake dot, Moved during the shot) | Tuned for a magnified, trembling scope | Handheld: allow the phone's own stabilisation, a shorter Slowest; tripod: same as scope mode but less strict |
| Focus | Scope's knob does most of it; Scope focus helper, ∞ | Normal autofocus; Scope focus helper hidden |
| Haze, Detail, Lucky, long Stack | Long-range and astro tools | Haze still useful at distance; Lucky makes little sense without magnification |
| Vignette in Edit | Common (eyepiece ring) | Rarely needed |
| Aim calibration and direction | Calibrate the scope's axis after mounting | No calibration: the camera's own direction is the aim |
| Setups | Framings describe scope, eyepiece, adapter | A framing could be "no scope", with its own configuration |
| Motion trigger, Repeat | Same | Same (useful for a tripod-mounted phone at a feeder) |

## How the app could know which mode it is in

1. **The user says so**: a switch, or a framing marked "no scope". Simplest and reliable.
2. **Detected from the picture**: the eyepiece's bright circle with a dark ring is easy to recognise; a full-frame picture means no scope. Could suggest switching ("No scope seen – switch to no-scope mode?"), never switch silently.
3. **Detected from movement**: constant motion means handheld; stillness means mounted (scope or tripod).

A suggestion from 2 and 3, confirmed by the user (1), avoids surprises.

## Open questions for the operator

- Is no-scope mode for the same users (birders without their scope that day), or a wider audience?
- Should no-scope mode allow other lenses, given the app's identity is "stays on one lens"?
- One app with two modes, or keep justScope scope-only and leave no-scope use to the phone's own camera?

## Operator direction, 2026-12-24 (later the same day)

Operator, verbatim: "I like the idea of adding this to the framings/ profiles - which means if I have noscope/tripod the setup and UI changes appropriately, also other modes such as handheld, portrait, backlit, more camera like functions and features that are normally in digital cameras - with appropriate presets - and a slightly different access since having the phone in your hand either vertical or horizontal will impact how you can reach the controls".

This answers the first design choice: **the mode lives in the framing**. Choosing a framing sets up the camera **and** the screen.

### 1. Mount type in each framing

A framing gets a **Mount** field:

| Mount | Camera set-up | Screen |
|---|---|---|
| **Scope** (today) | Main lens only; scope tools (Scope focus, aim calibration, Lucky, long Stack, vignette) | Today's layout |
| **Tripod, no scope** | Other lenses allowed; normal autofocus; Steady, Repeat and the motion trigger stay | Scope-only tools hidden; same panel layout |
| **Handheld** | The phone's stabilisation on; shorter Slowest; Burst favoured; shake help retuned for a moving hand | One-hand layout (section 3) |

Existing framings default to **Scope**, so nothing changes for current users. A framing still carries its configuration; the mount decides which tools and which layout are shown.

### 2. Scene presets, as on a digital camera

Ready-made configurations in the style of a camera's scene dial, offered once like Action and the night presets, built from the current settings and saved under the user's own names when changed:

| Preset | Main settings (to be tuned) |
|---|---|
| **Portrait** | Telephoto lens where allowed, focus on the face/eyes, a lighter Detail, background-blur only if the phone offers it to apps |
| **Backlit** | Exposure on the subject (tap meters there), Shadows up, Highlights held, exposure warnings on |
| **Landscape** | Wide lens where allowed, focus at infinity, Haze Low, grid on |
| **Sports / action** | Action's settings without the scope tools |
| **Macro / close-up** | Closest focus, Focus tools, peaking |
| **Night handheld** | Stack with a short shutter (no tripod), noise reduction |

Plus "camera-like" functions a digital camera has that the app doesn't yet, each to be checked against what Apple and Android let apps do: exposure bracketing, a timer burst, aspect ratio choice (4:3, 3:2, 16:9, 1:1), face/eye focus, a level indicator (horizon), zebra highlights, a flash option for no-scope use.

### 3. Controls you can reach

With a scope the phone is fixed and you reach it from anywhere. In the hand, the thumb decides:

- **Vertical (portrait) one hand:** shutter, zoom and the most-used control within thumb reach at the bottom; everything else one level deeper. Left- or right-handed choice.
- **Horizontal (landscape) two hands:** the camera turns with the phone; shutter and zoom under the right thumb (like a camera's grip), settings under the left; the picture uses the full width.
- **Volume buttons** stay the shutter in both; landscape matches a camera's shutter position.
- Tripod and scope keep today's layout; in landscape it rotates as well.

### Still open

- Other lenses: allowed only in no-scope mounts (keeps the scope mode's "one lens" promise)? Suggested: yes.
- Which camera-like functions first: suggested level indicator, aspect ratio, bracketing (cheap, useful in all mounts).
- Both apps together, after the Android tester's first round, so they stay alike.

## Where it would fit

After the Android tester's first results and the current parity work. Both apps would get it together, so they stay alike.
