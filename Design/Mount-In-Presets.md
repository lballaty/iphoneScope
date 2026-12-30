# Mounting in the presets (J4)

**File:** Design/Mount-In-Presets.md (in the justScope repository)
**Description:** Each configuration (preset) records how the phone is mounted — Scope, Tripod, Handheld or Adapter; the shutter hold's list shows the current mount's presets first; loading one sets the mount and its Scope / No scope mode. iPhone, iPad, Mac and Android; decisions made overnight for the operator's review.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J4)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J4)

## Why

Operator, 2026-12-30 (release plan section J): "including the mounting in the presets is a high priority". Plan J4: each preset and configuration records its mount; the long-hold list shows the current mount's first; loading one sets the mount. Builds on Scope / No scope (`Design/Scope-Modes.md`). Mounting mode (`Design/Mounting-Mode.md`, the shutter-off screen while clamping the phone) is a different thing and is not changed.

## The shared names (both platforms, exactly)

| Value (stored, sent, logged) | English | Czech | Mode | Meaning (decision D1) |
|---|---|---|---|---|
| `scope` | Scope | Dalekohled | Scope | On a spotting scope or telescope (in its eyepiece adapter or held to the eyepiece) |
| `adapter` | Adapter | Adaptér | Scope | In an adapter on other optics: binoculars, a microscope |
| `tripod` | Tripod | Stativ | No scope | The phone on its own tripod |
| `handheld` | Handheld | Z ruky | No scope | The phone in the hand |

Editor label "Mount:" / "Uchycení:". Keys: a configuration's `mount` (iPhone `NamedConfiguration.mount`, Android the configuration map's `mount`); the current mount `currentMount` in the saved lists; the migration flag `mounts: 1`; the remote's `SetupsState.mount` (current) and `ConfigurationInfo.mount`; the command `setConfigurationMount(name, mount)`.

## Rules (`DigiScope/MountRules.swift`, `android/.../Mount.kt`)

- **A configuration's mount** = its stored one when it fits its mode; else a ready-made one's own (table below); else its mode's default: **Scope → Scope, No scope → Handheld**. Configurations saved before J4 read this way, and the one-time migration writes it (`MOUNT_MIGRATION` with counts: from their mode, ready-made, kept, per mount; iPhone also a read-back self-check).
- **Ready-made scenes:** every Scope scene → Scope; Night, Meteors and Aurora (no scope) → Tripod (long exposures); Action, Landscape, Portrait, Close-up and Backlit (no scope) → Handheld.
- **The current mount** (D2) is stored in the saved lists and **set when a configuration loads** (with its mode, as before). It is read through the current mode: a stored mount of the other mode reads as the mode's default. A Scope / No scope switch never writes it, so going back brings the mount back (Adapter → switch to No scope = Handheld → back = Adapter). Never set: the mode's default.
- **Saving** a new configuration records the current mount. **Saving over** one keeps its own mount when it fits the mode it is now saved in, else the current mount (D3: a mount chosen in the editor survives "Save current settings here").
- **The shutter hold's list** (D4): still only the current mode's configurations (E23, unchanged); within them the current mount's presets first (pinned, ready-made, recent among them), then the others in the same order; ten at most. The list's heading names the mount ("Presets · Adapter" on the iPhone, "Presets · Scope · Adapter" on Android, whose heading already named the mode).
- **The editor** (D5): each configuration's actions show "Mount: Scope"; it offers only **its mode's two mounts** (Scope/Adapter or Tripod/Handheld), so a mount never contradicts the settings saved with it. A different mode means saving the configuration in that mode. Changing the mount of the configuration in use changes the current mount too. A mount of the other mode sent by a remote is refused and logged.
- The mount is never a "changed" setting and never reaches the camera settings (Android: excluded from `changes()` and `apply()`).

## Log lines (always on; same words and codes on both)

`mount: migration [MOUNT_MIGRATION] v1 – configurations: N from their mode, N ready-made, N kept; scope=… adapter=… tripod=… handheld=…`, `mount: at launch [MOUNT_LAUNCH] current=… (stored: …) mode=…`, `mount: [MOUNT_SET] <was> -> <mount> by=configuration <name> mode=…` on every load, `mount: [MOUNT_SAVED] configuration <name> recorded …`, `mount: [MOUNT_EDIT] configuration <name> <was> -> <mount>` (or `refused … : not a <mode> mount`), and with the hold list `mount: preset list [MOUNT_LIST] current=…: N of M rows are this mount's, shown first` (the iPhone adds each row's mount to the list line; Android's `presets` event has `mount` and `mounts`). Names the person typed are redacted as elsewhere.

## Layout (320 x 693 pt, English and Czech)

- iPhone editor: "Mount: Handheld" / "Uchycení: Dalekohled" is one action row like Rename…; its two choices open as full-width rows under it (rows, not a menu, as the other actions: a menu in this sheet cancelled the finger, fe6f63f). Longest Czech row "Uchycení: Dalekohled" ≈ 170 pt with the 20 pt indent and icon: fits.
- Android editor: a row under Save / Rename / Delete: "Uchycení:" + "✓ Dalekohled" + "Adaptér" ≈ 255 dp at 12–13 sp: fits 320 dp with the sheet's 14 dp padding.
- Hold list heading: Czech "Předvolby · Z ruky" / Android "Předvolby · Bez dalekohledu · Z ruky" (one line, shrinks on the iPhone; Android at 12 sp ≈ 230 dp in its 280 dp menu).
- Layout matrix: no new screen and no new state; the Settings sheet and the preset list already in the matrices show the rows. To check after merge: the iPhone Settings sheet with a configuration's actions open, and the Android Settings screen, at 320 in Czech.

## Decisions for the operator's review

- **D1** what Scope vs Adapter mean (scope vs other optics). Alternative: Scope = held to the eyepiece, Adapter = clamped in a digiscoping adapter. Only the words and the ready-made table would change.
- **D2** the current mount is set only by loading a configuration (or editing the one in use); there is no separate mount switch on the camera screen. If wanted, a mount chooser could sit in the hold list's heading.
- **D4** the hold list keeps E23's "current mode only". Alternative: list every preset, current mount first, other mode last (loading one would switch mode).
- **D5** the editor offers only the configuration's mode's two mounts.

## Differences between the platforms

- The Android browser remote's preset list comes in the mount order (it is built by the phone) but its page shows no mount yet; the iPhone/iPad/Mac remotes show and edit it.

## Checks

- Mac: `Tools/MountPresets/MountPresetsCheck` (in `run-mac-checks.sh`): values, ready-made table fits each scene's mode, migration on read and its counts, current mount across a switch, hold list order and limit, log lines; and a source scan that fails when loading stops setting the mount, saving stops recording it, the hold list stops ordering by it, the launch stops migrating, or the editor stops offering it.
- Android: `MountTest` (JVM): the same rules, plus SetupsModel save / save over / editor refusal / never "changed" / JSON round trip and old files.
- No device test: nothing here depends on the camera. Not yet tried by hand: the editor rows and the hold list's heading in Czech at 320.
