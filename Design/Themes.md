# Themes: ready-made and your own

**File:** Design/Themes.md
**Description:** Colour themes for the iPhone and Android apps and the Android browser remote: four ready-made themes and up to five of the user's own, with a readability guard. Source of truth for both implementations.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, themes)
**Created:** 2026-12-25
**Last Updated:** 2026-12-25
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb)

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
4. **Night** — astronomy: everything red on black (text #FF3B30, dim #A02018, action #FF453A outlined, on #FF6A50), screen brightness held low; replaces today's separate night-mode switch (night-mode settings, configurations and logs map to it; "night mode on/off" messages and the ⋯ hold toggle switch to/from Night).

## Your own themes (up to 5)

- ⋯ → **Appearance** → **New theme** (copies the chosen one), name it, change any role colour (a colour wheel + a few suggested swatches) and the text size, with a live preview of a control panel and a menu.
- **Readability guard**: each colour pair (text/background, text/panel, action/panel, on/panel, dim text/panel) must reach **4.5:1** contrast (WCAG AA); the editor shows the ratio and refuses to save below it, naming the pair ("Action on panel 3.1:1 — needs 4.5"). Night is exempt from the *hue* rule but not from contrast.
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
