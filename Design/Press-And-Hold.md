# Press and hold: shortcuts on the camera screen

**File:** Design/Press-And-Hold.md
**Description:** One set of press-and-hold shortcuts for the iPhone and Android camera screens (and their remotes). Source of truth for both implementations; the Review long-press for selection is in Design/Review-Select-And-Filter.md.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, press-and-hold)
**Created:** 2026-12-25
**Last Updated:** 2026-12-25
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb)

Operator, 2026-12-25: "we should probably think about where else we can make use of long press or hold to make actions more convenient"; agreed the first four below ("agree").

## Rules for every hold

- Hold = 0.5 s, with a light haptic tick when it triggers; releasing earlier does the normal tap (if any).
- **Never on the shutter** (the most shake-sensitive moment); the shutter stays a tap, the volume keys or a clicker.
- Every hold action is also reachable without a hold (button, menu) — nothing hidden-only; VoiceOver / TalkBack expose it as a named action.
- First time each hold is possible, a one-line hint (once per hold, dismissable; "Tip: hold … to …"); a "Press and hold" section in both manuals.
- **Every hold works from the remotes too** (operator 2026-12-25: "of course this all needs to work also from the remote"): the Android **browser remote** — right-click, or a touch hold on a tablet, on the same element of the page does the same; the iPhone/iPad **remote** — a hold on the remote's control does the same on the camera phone. Last-photo hold on the browser remote acts on the last photo the remote already shows (within the remote's safety rule "only the last photo").
- Logged: `hold.<name>` with the result (counts and values only).
- Every text in the app's languages (Android EN + CS; iPhone all its languages, natural Czech).

## The first four (agreed)

| Where | Hold does | Same as (non-hold path) | Notes |
|---|---|---|---|
| **Live picture** | **Lock focus and exposure at that point** (AE/AF lock), yellow "AE/AF LOCK" label; a tap anywhere unlocks as today's tap does | tap + Lock AE / AF lock buttons | As Apple's Camera app. In manual focus or manual exposure, locks only the automatic one(s) and says so. |
| **Last-photo thumbnail** | Small menu: **Delete** (system confirmation), **Flag**, **Reject**, **Share** for the photo just taken | Review → photo → actions | Works for the newest justScope photo only; shows its name. |
| **A tab** (Focus, Exposure, Colour) | **Reset that tab to automatic** (Focus: AF continuous, focus helper off; Exposure: Auto, EV 0, Slowest Any, AE unlocked; Colour: WB Auto, picture adjustments to the configuration's values) and a message "Focus set to automatic" | "All auto" / each control | Zoom and Shoot tabs: no hold. |
| **A slider or EV** | **Back to the default** (EV 0; ISO/shutter → Auto exposure; manual focus → AF; Temp/Tint → WB Auto; adjustment sliders → 0 / the configuration's value) | drag / Auto buttons | Hold on the slider's knob or label. |

## Later (proposed, not agreed yet)

1× zoom button → Fit to eyepiece; Settings button → full list, hold a quick-choice item → pin/unpin; ⋯ → night mode; Review photo → setup details while held.
