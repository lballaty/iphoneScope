# Framings and configurations (design for build 3)

**File:** Design/Framings-and-Configurations.md
**Description:** Design for saved framings and configurations, agreed with the operator on 2026-12-10, to be built and device-tested before TestFlight build 3. Status: **confirmed by the operator 2026-12-10**; ready to build.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
**Created:** 2026-12-10
**Last Updated:** 2026-12-10
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-7fdc9f)

## Decisions from the operator (2026-12-10, operator's words in quotes)

- **Timing:** in build 3, before uploading it: "i want all in build 3", "so that the build 3 is as complete as possible".
- **Configuration content:** "our present configuration that is persistent should be part of the configuration profile".
- **Framing details:** "Maybe 5 fields which the user can name and then use those as standard for their setups."
- **Relationship:** "framing and configuration are explicitly separate until they are linked by the names".
- **Clarified:** "the framing is a list of 5 the configuration is everything we save and is persistent today not a list of 5".
- **Confirmed:** (1) screen off stays out of configurations: "agree"; (2) renaming a configuration updates the framings linked to it: "yes, also current configuration can always be saved under a new name not affecting the current one"; (3) default field labels Scope, Eyepiece, Magnification, Adapter, Notes: "ok since they are configurable/changeable".
- Background: the release plan (worker-c76746, branch `release/releaseplan`): a framing owns the name, the physical setup details and a link to one configuration; the configuration owns phone zoom and capture settings; several framings may share one configuration, and one physical setup may appear in several framings with different configurations.

## Model

**Configuration** — a named snapshot of everything the camera phone saves today (the persistence checklist the operator approved):

| Group | Settings |
|---|---|
| Camera | zoom, focus (locked lens position or auto), exposure (manual shutter/ISO, EV, exposure lock), white balance (auto, lock with exact gains, manual K/tint) |
| Capture | mode, RAW, Stabilize video, trigger sensitivity, Armed |
| Repeat | all Repeat settings (on/off, interval, count, time, battery stop, timelapse) |
| Picture | picture adjustments (haze, detail, contrast, shadows, highlights) |
| View | Enhanced/Original, night mode |

Not in a configuration: camera-phone screen off (a power state; loading it would black out the screen; confirmed), per-phone screen options (grid, exposure warnings, timer, loupe, full screen, open tab).

**Framing** — a name, values for the 5 framing fields, and the name of one configuration (or none).

**Framing fields** — 5 labels the user names once (defaults: Scope, Eyepiece, Magnification, Adapter, Notes), used by every framing. Renaming a label keeps each framing's values.

## Behaviour

- Configurations and framings are separate lists, each with unique names, held and saved on the camera phone; the remote shows and edits them through the link (same as every other setting).
- **Save configuration:** the current settings can always be saved under a new name ("Save as new"); this never changes the currently selected configuration or any other. Overwriting a named configuration is a separate action and asks first. Nothing is saved into a configuration automatically.
- **Load configuration:** applies it (same path as restoring saved settings at start, so the camera itself is set, verified by reading the camera back).
- **Select framing:** shows its 5 fields on both phones and loads its linked configuration. A framing whose configuration was deleted or renamed away shows "configuration not found" and loads nothing.
- Rename and delete for both lists. Deleting a configuration does not delete framings; they show it as missing. Renaming a configuration updates the framings linked to it (confirmed).
- After loading, changing a setting does not change the configuration; the selected names stay shown with "changed" until saved or another is loaded.
- Current selection (framing and configuration names) is shown on both phones and remembered.

## Where in the app

- Camera phone and remote: a **Setups** button in the top bar showing the current framing name, opening a sheet with two sections, Framings and Configurations (select, new, edit, rename, delete) and the field-label editor. Works at 320×693 pt and on the iPad upright and sideways.

## Logging and tests

- Marks: configuration saved/loaded/renamed/deleted (with summary), framing selected/edited, link not found, from which phone.
- Device tests: save A and B, load each and read the camera back; framing loads its configuration on both phones; rename/delete/missing link; relaunch and update keep lists; remote-driven save/load; layouts at 320×693 and iPad both ways.
