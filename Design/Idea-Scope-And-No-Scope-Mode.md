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

## Where it would fit

After the Android tester's first results and the current parity work. Both apps would get it together, so they stay alike.
