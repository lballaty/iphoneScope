# Smart suggestions (plan E29, build 13 first rules)

**File:** Design/Smart-Suggestions.md
**Description:** The first smart-suggestion rules, built for the operator's priority "picture quality and the ability to take pictures under adverse conditions": when the situation makes the chosen way of shooting a poor fit (dark, hand-held, heat shimmer, backlight, low battery or heat), a small one-tap chip offers a better one. It never changes anything by itself. Rules, thresholds and their sources, the chip, logging, tests and the decisions made for the operator. Source of truth for `DigiScope/SmartSuggestions.swift` and `android/.../SmartSuggestions.kt`. The full design and research are in the release plan's `designs/E29-Smart-Suggestions.md` (operator's folder, not in the repo).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
**Created:** 2026-12-31
**Last Updated:** 2027-01-01
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940): `noTelescope` ("No telescope seen", operator 2027-01-01), the finder's typed reasons, the Scope save note. Before that, worktree-agent-a13a9803975018289 (E29)

## What the user sees

- A slim chip at the **bottom of the live picture**, centred, at most 360 pt wide: one or two lines of reason with the real value ("The air is shimmering at 4×: …"), an **action button** ("Use Lucky") and **×** (not now).
- A tap on the reason (or the ⓘ) opens a small card: one more sentence, **Don't suggest this again** and **OK**.
- Nothing changes until the action is tapped. The action does exactly what the Shoot or Exposure tab would do, and the usual confirmation shows.
- **⋯ → Screen and power → Picture aids → Suggestions** (CS **Návrhy**; Picture aids since the build 13 layout fixes, 2026-12-31: Screen and power had eleven rows, past a 320 x 693 pt phone) switches them all on or off, next to Tips. On by default; each phone its own.
- **Remote:** the iPhone/iPad/Mac remote shows the same chip from the camera phone's state; its buttons act on the camera phone. The remote's own Suggestions switch hides the chip on the remote only.

The operator's request, verbatim (2026-12-29): *"if a phone is handheld do we really want to stack? maybe not? so ask the user"*. The chip is that question: it asks, the person decides.

## The rules (most important first; one chip at a time)

| Kind (log id) | When | Action | Chip text (EN) |
|---|---|---|---|
| `power` | battery ≤ 20 % unplugged, Low Power Mode, or thermal state / camera pressure serious or worse, **while** in a heavy mode (Stack, Lucky, Video, Long exposure, bracket) and the power saver is off | Field power saver on (this session) | Battery 15 %: the power saver makes it last longer. / The phone is hot: the power saver lets it cool. / Low Power Mode is on: the power saver uses less. |
| `handheldShake` | hand-held, and Lucky; or Stack whose frames will blur (measured blur ≥ 1.5 px, or high magnification); or Single at 1/15 s or slower that will blur | Burst | Hand-held: Lucky needs a steady mount. Burst keeps the sharpest. / Hand-held: this will blur. Burst keeps the sharpest. |
| `lowLightHandheld` | hand-held, dim, Single or Burst, ISO Auto off, and the shutter now is slower than one that keeps the measured movement under 0.5 px | Manual shutter at that speed with ISO Auto (its ceiling, 1600 by default) | Dim and hand-held: 1/125 s with ISO Auto keeps it sharp. |
| `lowLightMounted` | still mount, dim, Single or Burst | Stack | Dim, and the phone is still: Stack combines frames into a cleaner photo. |
|  | still mount, very dark, Stack of 12 | Stack 50 frames | Very dark, and the phone is still: a 50-frame stack gathers more light. |
| `shimmer` | still mount, high magnification, median shimmer ≥ 0.5 px over 5 s, not dim, Single/Burst/Stack, Lucky offered | Lucky | The air is shimmering at 4×: Lucky keeps the steadiest moments. |
| `backlit` | auto exposure, over 2 % of the picture blown and the picture's average under 0.35, metering not Protect highlights, no bracket | Protect highlights; on a still mount in Single, a 3-photo bracket of ±1 EV instead | Bright background, dark subject: Protect highlights keeps the bright parts. / … a 3-photo bracket keeps both. |
| `noTelescope` (2027-01-01) | Scope mode, and for 17 s (then the 3 s hold: about **20 s**): no eyepiece circle seen or kept since Scope was entered, zoom ≤ 1.2×, the picture brighter than 0.12, and at least 80 % of the ring finder's readings (≥ 20) saying "no dark surround" (see *No telescope seen* below). Listed second, after `power`, and judged **even while very shaky** | No scope (the same `setScopeMode` command as the switch) | No telescope seen: focus is fixed at infinity. Button: **Switch to No scope** (CS "Bez dalekohledu") |

**Very shaky** (the shake dot reads shaking) suppresses every chip except `noTelescope` (`power` too stays suppressed, as before): the person is moving or repositioning, and the E16 shake tip already speaks. A phone held by hand in Scope mode without a telescope is exactly what the 2027-01-01 field session looked like (the shake dot read "shaking" for most of the hour), so `noTelescope` is not suppressed.

### No telescope seen (operator 2027-01-01)

Field session 2027-01-01, iPhone 13: the app stayed in Scope mode with no telescope for about 64 minutes. Scope keeps the focus locked at infinity, so every photo and video was blurred, and nothing in the app said so (the log has no "eyepiece ring: seen" line between 12:56 and 14:00; the Stacks said "whole frame (no ring)"; the only tips shown were dark and shake). Operator: "indeed if images are blurry a graphical or some warning would be good to see just because I may not have noticed - keep in mind I wear glasses so I may rely on the tools more than what I see."

- **What counts as "no telescope".** The eyepiece ring finder (`EyepieceRing.find`, twice a second in Scope) now returns a **typed reason** (`EyepieceRing.NoRing`: a kind, the log text and, for an arc, its dark side's brightness) instead of text only. The brief named the two daylight reasons, `noDarkEdge` and `cornersNotDark`. **Device data changed that:** on the iPhone 12 on a desk with no telescope the finder said `notOnCircle` 53 of 58 times at 1× (`noDarkEdge` once) and `partialArc` 56 of 58 at 2.1× (2027-01-01 20:52 and 21:5x), so the daylight reasons alone never fire in a room. A reading now says "no telescope" (`NoRing.saysNoTelescope`) when the finder found **no circle** (`noDarkEdge`, `cornersNotDark`, `fewEdges`, `noCircle`, `notOnCircle`, `edgesSpread`, `centreOutside`, `circleTooSmall`, `brightNotCircle`, `zoomTooBig`), or found **an arc whose dark side is not black** (at least 25 of 255; the desk's arcs had 50–69; an eyepiece's surround is near black). An arc with a black surround (a telescope zoomed in past its circle) never counts, nor does a dark or plain picture (`brightAreaTooSmall`, `oneBrightness`). What keeps a real telescope out is the rest of the rule: zoom ≤ 1.2× (a real circle is found whole there) and a circle found in 3 of the last 10 readings stops the count for the stay.
- **Why zoom ≤ 1.2×.** A circle that fills the frame also reads "no dark edge" (EyepieceRingCheck: radius 0.6 of the height and up). The largest circle measured on the scope is radius 0.42 at 1× (60×, on-scope 2026-12-25); at 1.2× it is 0.50 and still found whole, at about 0.55 only an arc is in view. So the rule only judges where a real eyepiece circle would be seen.
- **Why brighter than 0.12.** A night sky gives dark, low-contrast frames with no circle; E16's dark mean (`Tips.darkMean`) keeps it out.
- **A telescope seen** (the finder itself finds a circle in 3 of its last 10 readings, 5 s) stops the count until Scope is entered again; the Scope-mode save note uses the same "seen" at any time since launch. One stray circle is not enough: on a desk the finder found one "circle" in 58 readings and RingKeeper kept it 3 s (iPhone 12, 2027-01-01 20:52), which would have stopped the count for the whole stay.
- **Device data (iPhone 12 on a desk, no telescope, 2027-01-01 20:52, zoom 2.1× from the saved Scope settings):** `[RING_REASONS]: partialArc 56, ring 1, noDarkEdge 1`. So at 2.1× a plain room reads "only N° of the circle's edge seen", the same reason as a telescope zoomed in, and the rule rightly does not judge there (zoom over 1.2×). `[RING_REASONS]` now also buckets `partialArc` by its dark side's brightness (`partialArc(dark 40s)`): an eyepiece's surround is near black, a room's darker parts are not (at 1× the desk's arcs read `partialArc(dark 50s)` and `(dark 60s)`).
- **The chip on a 320 pt phone** (photo about 187 pt wide): the layout matrix screenshots showed the reason cut after two lines and the button as "Switc…" / "Bez d…" (this cut every kind's text there, not only this one). A narrow chip (under 276 pt) now puts × beside the reason, drops the ⓘ (the reason still opens the card), lets the reason run to 7 lines and gives the button the chip's width; SmartSuggestionsCheck measures every text at that width in EN and CS.
- **Cost.** No new per-frame work: the finder already runs twice a second in Scope; the watch (`NoTelescopeWatch`, `SmartSuggestions.swift`) is stepped with the rules twice a second and keeps at most 40 booleans.
- **Logs.** `no telescope watch [NO_TELESCOPE_WATCH]: counting (…) | not counting: <why>; zoom, mean, finder` when counting starts or stops; `eyepiece ring: finder readings over 30 s [RING_REASONS]: noDarkEdge 48, fewEdges 12; zoom 1.0` every 30 s in Scope (what the finder says, for tuning); the chip's `SUGGEST_SHOWN` detail ends with `no telescope 17 s (finder 100 % no dark surround)`.
- **After the shot.** A Stack or Lucky in Scope that lined up over the whole frame (`whole frame (no ring)`) with no circle seen this session adds to its save message: "No telescope eyepiece seen: focus is fixed at infinity in Scope. Switch to No scope?", shown 6 s instead of 2 (`[NO_TELESCOPE_SAVE]` in the log).
- **Known limit.** A real telescope whose circle already fills the frame at 1× (corners not dark) would be taken for "no telescope"; the chip then asks once, × keeps it quiet for the session, and "Don't suggest this again" turns it off. No such eyepiece has been measured.
- The out-of-focus warning (Design/Focus-Warning.md) covers the same field case from the other side: it says the picture is blurred whatever the reason.

### Derived situations and their thresholds

| Situation | Rule | Source |
|---|---|---|
| Hand-held | motion sensors read *not still* in ≥ 60 % of the last 5 s (≥ 8 samples at 2 a second), and no remote/Siri/trigger press in the last 10 s | E29 §4; sensor levels from `MotionMonitor` (still < 0.02 rad/s, scaled for No scope by `ScopeAids.shakeScale`). On the scope in a breeze the sensors read 0.003–0.004 rad/s (Design/Stabilize-Tremor-and-Shimmer.md), far under the still limit |
| Mounted | sensors *still* in ≥ 80 % of the last 5 s, or a remote/Siri/trigger press in the last 10 s | E29 §4 |
| Dim | (auto exposure or ISO Auto) and ISO ≥ 1600 or ≥ 80 % of the camera's highest; or the picture's average under 0.12; or auto exposure at 1/15 s or slower | E16 `Tips.darkISO`, `Tips.darkMean`; `SlowShutterRules.liveSlowest` |
| Very dark | average under 0.06, or ISO ≥ 95 % of the highest | half of E16's dark mean; the camera at its limit [U, tune from the log] |
| Blur per frame | confirmed peak picture speed × shutter ≥ 1.5 px; without a measurable picture: shutter ≥ 1/15 s or high magnification | `PictureSteadiness.settlingBlur` (1.5 px), tuned on the device 2026-12-11 |
| Hand-held shutter | 0.5 px ÷ picture speed, rounded down to 1/30, 1/60, 1/125, 1/250 or 1/500 s; 1/60 s when not measurable | `PictureSteadiness.stillBlur` (0.5 px); Google Night Sight's motion metering (E29 §2.1); 1/60 s is twice the "1 / focal length" rule at 26 mm |
| High magnification | zoom ≥ 3×, or the eyepiece ring found in Scope | E29 §4 |
| Shimmer | median of the picture checks' tile disagreement over 5 s ≥ 0.5 photo px | Design/Stabilize-Tremor-and-Shimmer.md: baseline 0.12 px, "well above ~0.5 photo px" is its line for shimmer that matters |
| Backlit | blown share > 2 % of the 16 × 12 grid (≥ 250/255) and average < 0.35 | E16 `Tips.clippedShare`; 0.35 is under mid-grey (18 % grey ≈ 0.46 in sRGB), so most of the picture is dark while part is blown [U, tune from the log] |
| Low battery / hot | unplugged ≤ 20 %; Low Power Mode; thermal or camera pressure serious+ | E29 §4 (same test as `HeavyRunCooldown`) |

All are starting values: every chip and every suppressed rule is logged with the measured values, so field logs tune them.

### Rate limits and exclusions

- A rule must **hold 3 s** (E16's hold) before its chip appears; hand-held needs its 5 s window first.
- **At most one chip every 3 minutes** (any kind), **each kind at most every 10 minutes**.
- **×** keeps that kind quiet for the rest of the session **in that mode**; "Don't suggest this again" turns the kind off for good; switching Suggestions off and on again brings back every turned-off kind (decision 5).
- A chip goes by itself after **12 s**, or as soon as its situation ends, without counting as an answer.
- **Never during capture**: a chip on screen goes the moment a shot, recording, Repeat, countdown or Steady wait starts. Never while mounting, in the first 5 s after the camera starts, or while nobody can see it (camera screen off and no remote).

## Cost and battery

The rules read values the app already keeps on the main thread (sensor level at 30 Hz, picture checks at 10 a second, the brightness grid twice a second, battery and heat on change). They run **twice a second**, from the motion handler that already runs (no new timer, sensor, frame read or render). The engine keeps two 5 s rings (10 entries each). The chip is drawn only while it shows. Battery effect: none measurable.

## Logging (always on, no personal data)

- `SUGGEST_SHOWN kind=<id> action=<id> (<phone>); <measured values>` — mode, hand-held share, shutter and exposure mode, ISO of max, mean, clipped, zoom and ring, picture speed and blur, shimmer median, battery, Low Power Mode, heat, saver, metering, bracket.
- `SUGGEST_ANSWER kind=<id> answer=accept|dismiss|neverAgain|timeout|gone|shooting|excluded after 2.4 s (<phone>)`; an accepted action logs its own usual line ("capture mode …", "[AUTO_ISO] …", "metering …") from the source "suggestion".
- `SUGGEST_SUPPRESSED kind=<id> reason=dismissedThisSession|sameKindWithin10min|anotherWithin3min|veryShaky; <values>` — once per kind and reason per session, so "why didn't it suggest?" can be answered.
- `SUGGEST_FORCED kind=<id> (-diagFakeSuggestion)` for the device test; `smart suggestions switched on/off (<phone>)`; `suggestion turned off: <id>; off now: …`.
- The chip on screen logs `SUGGEST_CHIP drawn kind=<id> (<phone>)` once when it appears (proves it was drawn, for the device test).

## Tests

- **Mac check** `Tools/SmartSuggestions/SmartSuggestionsCheck` (in `Tools/run-mac-checks.sh`): each rule triggers on its values and not on the near miss; priority; very shaky suppresses; the 3 s hold; the 3-minute gap, the 10-minute per kind, the session quiet after ×; never while busy / mounting / unseen / starting; the chip ends on a shot, on timeout and when the situation ends; turned-off kinds and their stored form; the hand-held shutter; every kind has English and Czech text that fits two lines at 13 pt in the chip's width at 320 pt.
  It also runs each kind's device-test fake values (`SmartSuggestions.fakeInputs`) through the engine and checks that exactly that kind's chip appears.
  No telescope (2027-01-01): the watch's truth table (real no-telescope daylight counts 20 s; night sky, a telescope zoomed in, the finder saying "only N° seen", No scope, no fresh readings and half the readings other reasons never pass; a ring seen once stops it until Scope is entered again; a dark moment restarts the count; 9 in 10 readings is enough), the rule's order (after power, before hand-held shake, also while very shaky, never in No scope) and the chip through the engine at about 20 s. `Tools/EyepieceRing/EyepieceRingCheck` checks the typed reasons (daylight → `noDarkEdge`; a circle cut on every side → `partialArc`; a circle filling the frame → `noDarkEdge`, which is why the zoom limit exists; a black-surround arc never says no telescope, a room's arc (dark side 55) and `notOnCircle` do; dark or plain pictures never).
- **Android JVM** `SmartSuggestionsTest`: the same cases on `SmartSuggestions.kt` (`fakeInputsTriggerTheirKind` for the fake values).
- **Fake values must not let an earlier rule win.** The first iPhone fake for `lowLightHandheld` was a Single at 1/15 s with the picture moving 100 px/s (6.7 px blur per frame). That is `handheldShake`'s situation ("Single at 1/15 s or slower that will blur"), and that rule comes first, so the device test showed the Burst chip (iPhone 12 run 2026-12-31 03:42). The fake now uses 1/30 s (Android's value), and the chip suggests 1/250 s. `SUGGEST_FORCED` logs which kind the rules pick from the fake values, plus the values themselves, and marks a mismatch as an error. The rule order is unchanged: in dim light a hand-held Single at 1/15 s or slower that will blur gets Burst. **For the operator:** if ISO Auto at a sharp shutter is the better advice there, `lowLightHandheld` should come before `handheldShake` for dim Single shots (a one-line change on both platforms).
- **Device** `Tools/DeviceTests/suggestions.sh` (iPhone 12, camera alone): one launch per kind with `-diagFakeSuggestion <kind>`, which feeds the real engine fixed measurements for that rule (it still holds 3 s, logs the values and is rate limited); checks `SUGGEST_SHOWN` with the right action and values, `SUGGEST_CHIP drawn`, and with `-diagSuggestionAnswer accept` the action carried out (its own log line). Settings restored and compared; mounting mode turned off for the run and back on after.

## Parity

- Android has the same rules, chip, switch, strings and logging, except **shimmer**: Android computes no shimmer measure (its drift measure follows the whole picture only). Adding one would be new per-frame work, which this feature must not add, so Android has no `shimmer` rule (android/PARITY.md).
- Browser remote (Android's web remote): no chip yet.
- **Android's switch is one tap deeper:** Screen and power was at its 10-row limit at 320 dp, so Tips and Suggestions share a page there: ⋯ → Screen and power → Tips and suggestions › (CS "Tipy a návrhy"). iPhone: Suggestions is a row after Tips in Screen and power → Picture aids (build 13 layout fixes).
- Android test hook: debug launch extras `diagFakeSuggestion <kind>` and `diagSuggestionAnswer …` (answers 1 s after the chip). Its "very shaky / hand-held" input needs a gyroscope; without one, neither hand-held nor mounted is decided (power and backlit still work). Android's power text says "Low Power Mode" where Android calls it "Battery saver" (to reword at the text review).

## Decisions made for the operator (overnight, 2026-12-31)

1. **A chip, not a card above the tabs.** E29 §6.2 drew a card above the tab row; the build 13 brief asked for "a small one-tap suggestion chip". The chip sits at the bottom of the picture, never over the shutter, tabs, "!" or histogram. It covers about a fifth of the photo at 320 pt while it shows, so the overlay log reports it as a prompt the person answers ("opened by the user"), exempt from the 5 % overlay rule like an opened card; it goes by itself after 12 s.
2. **Hand-held Stack in the dark is left alone** unless its frames will blur (E29 S2: that is what HDR+ and Night Sight do). Hand-held Lucky always gets the Burst chip.
3. **Hand-held low light suggests ISO Auto at a measured shutter** (motion metering), not Stack: a fixed sharp shutter with ISO rising to its ceiling. The ceiling stays as the person set it (1600 by default).
4. **Backlit:** hand-held → Protect highlights (works on any shot); on a still mount in Single → a 3-photo ±1 EV bracket, which keeps both ends for merging (E3 merge is not in the app yet).
5. **× is "not now"** (quiet for the session in that mode); "Don't suggest this again" is in the chip's card (E29 Q4 (a)). The master switch restores turned-off kinds when switched back on (E29 Q5's list is not built; this is the simplest way back).
6. **Power saver from a chip is the session switch** (Field power saver on), not the saved setting.
7. **No "saves battery" claims** in the texts beyond "makes it last longer" for the power saver itself (E29 Q7).
