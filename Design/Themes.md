# Themes: ready-made and your own

**File:** Design/Themes.md
**Description:** Colour themes for the iPhone and Android apps and the Android browser remote: four ready-made themes and up to five of the user's own, with a readability guard. Source of truth for both implementations.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, themes)
**Created:** 2026-12-25
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopeui): the derived "good" colour (green outline of the Scope / No scope part that is on, a level reading). Before that (themes-everywhere): Night dim text #E0564A; the guard covers every text pair the screens draw; how the screens draw the roles

Operator, 2026-12-25: "the blue on dark background is hard to see and read so adjust it to better contrast" (done: action colour #7CB4FF on both phones, iPhone `c6ddd6d` + `2f9cacc`, Android `24084fb`), then "it might be nice to make these colors configurable and create configurable themes - say having 2-5 configurable themes might be good", then "yes go ahead".

## Roles (what a theme sets)

| Role | Used for | Standard |
|---|---|---|
| Background | screens, behind the picture | #000000 |
| Panel | control panel, sheets, cards | #1C1C1E |
| Text | normal text | #FFFFFF |
| Dim text | secondary text | #B8B8C0 |
| Action | things you tap (buttons, links, switches when off→on, menu items) | #7CB4FF |
| On | on / locked / selected (AE/AF lock, chosen segment, pins) | #FFCC00 |
| Warning / Error | heat, battery, storage; errors | #FF9F0A / #FF6961 |
| Text size | 100 %, 115 %, 130 % | 100 % |

The live picture and photos are never tinted, except by Night (see below), which tints only the controls and the screen, never the saved photos.

## Ready-made themes (cannot be deleted; can be copied)

1. **Standard** — the roles above.
2. **High contrast** — background #000, panel #000 with a 1 px #FFFFFF outline, text #FFFFFF, action #FFFFFF underlined/outlined, on #FFE000, bold text, 115 %.
3. **Daylight** — for strong sun: background #F2F2F7, panel #FFFFFF, text #000000, dim #3A3A3C, action #0040C0, on #B85C00 (dark amber), warning #A04000, error #C00000. The live picture keeps its own colours.
4. **Night** — astronomy: everything red on black (text #FF3B30, dim #E0564A, action #FF453A outlined, on #FF6A50; the first draft's dim #A02018 was 2.7:1 on black, below the guard; #E0564A is 5.5:1, lead's decision 2026-12-25), screen brightness held low; replaces today's separate night-mode switch (night-mode settings, configurations and logs map to it; "night mode on/off" messages and the ⋯ hold toggle switch to/from Night).

## Your own themes (up to 5)

- ⋯ → **Appearance** → **New theme** (copies the chosen one), name it, change any role colour (a colour wheel + a few suggested swatches) and the text size, with a live preview of a control panel and a menu.
- **Readability guard**: each colour pair the screens draw as text must reach **4.5:1** contrast (WCAG AA): text/background, text/panel, action/panel, on/panel, dim text/panel, and (since every screen follows the theme, 2026-12-25) dim text/background, action/background, warning/background, warning/panel, error/background, error/panel — eleven in all; the editor shows each ratio and refuses to save below it, naming the pair ("Action on panel 3.1:1 — needs 4.5"). Night is exempt from the *hue* rule but not from contrast. All four ready-made themes pass every pair (Tools/Themes/ThemesCheck prints each ratio).

## How the screens use the roles (every screen, 2026-12-25)

- **Everywhere**: no fixed colours on the screens: camera screen, control panel and More cards, overlays, chips and badges, histogram, loupe frame and label, sheets (Settings, Save photos on, Appearance, About, diagnostics, Repeat, configurations), Review (grid, photo, edit, compare, filter panel, select bar), the remote and the Mac review window. The Mac check `Tools/Themes/FixedColourCheck` fails any new fixed colour outside its allowlist (each exception with its reason: the night filter itself, the screen-off black, the diagnostics sample picture, the theme-to-colour conversion, UI-test frames).
- **Sheets and lists**: Background behind, rows on Panel, Text; footers and secondary lines Dim text.
- **On as a fill** (AE/AF lock, ARMED, chosen segment, Loupe label, pending-save count), **Action as a fill** (Repeat label, Bright view chip, a chosen filter chip), **Warning / Error as a fill** (device warnings, PAUSED, REC): the text on the fill is black or white, whichever reads better (any colour reaches 4.58:1 with one of them). On appears as text only on panels.
- **Over the live picture or a photo** (messages, progress, status chips, the focus aid, the full-screen buttons, the setup record over a photo): Panel at 90 % with Text on it, so the text reads whatever the picture is (checked over a black and a white picture for every ready-made theme; at 80 % Night's red on a white sky was 3.5:1).
- **Marks on the picture** (focus tap box, loupe box and frame, grid): On for the tap and loupe marks, Text for the grid.
- **Shutter**: ring and button in Text, video and stop in Error, blocked in Dim text.
- **Steadiness dot**: still Text, settling Warning, shaking Error.
- **Good** (2026-12-30, not a role a theme sets; worked out from the theme, `ThemeGood` / Android `good`): the outline of the Scope / No scope part that is on (operator: "a green line") and a level reading (the level line and the front/back tilt within 1°). #30D158 on a dark theme, #1E7B34 on a light one (5.3:1 on white), the theme's On colour in Night and wherever the green stands out less than 3:1 (WCAG's minimum for a control's outline) against the theme's panel or background. Checked by `ThemesCheck` and Android `ThemesTest`.
- **Night**: under the red filter the screens draw with Night's roles (whatever theme comes back when Night is off), so a light theme never turns into a bright red screen.
- Rename, duplicate, delete (with confirmation); the chosen theme can't be deleted while in use.

## Choosing

- ⋯ → **Appearance**: the list of themes (ready-made first), tap to use; the change is immediate.
- **Hold ⋯** cycles: (previous theme) ↔ **Night** (as agreed in the press-and-hold design; Night ↔ last non-Night theme).
- A **configuration can carry a theme** (optional field "Appearance"): loading Moon / Planets / Stars switches to Night (as night mode does today), loading a day configuration back to the theme in use before; the message says so.
- The **browser remote** and the **iPhone/iPad remote** follow the camera phone's theme (the remote page gets the role colours with the state; a page setting "Use my computer's light/dark" may override on the PC only).

## Both phones the same

Theme definitions are plain data (JSON: name + role colours + text size), identical on both phones; stored on the device (not in photos). Logs: `theme.chosen` (name of ready-made or "custom n"), `theme.saved`, `theme.refused` (pair, ratio).

## Tests

Pure logic on both: contrast formula, guard per pair, Night mapping from old night-mode settings, configuration carry-over. UI: each ready-made theme at 320 wide in Czech (screenshots), editor refuses a low-contrast pair, remote page follows the theme.
