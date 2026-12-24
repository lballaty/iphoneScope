# justScope Android: parity with the iPhone app

**File:** android/PARITY.md
**Description:** Every user-facing feature of the iPhone app's camera phone (reference: branch `release/build6`), whether the Android app has it, and for anything not (yet) there: what is planned, or why it cannot be done. Kept current with every Android change.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
**Created:** 2026-12-24
**Last Updated:** 2026-12-24
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb)

Operator rule (2026-12-24): *as much parity as we can with the current iPhone build; if a feature is missing it must be added, and if it cannot be, the reason must be understood and documented.*

Status words: **Same** (works as on the iPhone), **Ported, not wired** (the processing is in the app and tested, the screens and camera flow are being built), **To do** (planned, nothing built yet), **Differs** (built, but works differently, with the reason), **Not possible** (with the reason), **Out of scope** (not part of the camera phone).

## 1. Settings and ready-made configurations

| Item | iPhone | Android | Status |
|---|---|---|---|
| Every shared default (zoom, focus, exposure, EV, Slowest, white balance, tap, grid, warnings, peaking, picture, modes, burst 10/3, RAW, stabilization, fast shutter, high-speed burst, pre-capture, record setup, record location) | see `android/app/src/test/.../CameraSettingsTest.kt` → `defaultsAreTheIphones` | same values | **Same** |
| Tabs and their order | Focus, Exposure, Colour, Zoom, Shoot; Focus open first | same | **Same** (changed 2026-12-24) |
| Timer choices | Off, 2 s, 5 s, Steady | same | **Same** (Android had an extra 10 s; removed) |
| Motion trigger sensitivity | Off | Off | **Same** (was Med) |
| Repeat: stop at battery / make timelapse | 20 % / on | same | **Same** (were off / off) |
| Lock AE and Screen off kept between launches | yes | yes | **Same** |
| Peaking and Screen off belong to the phone, not to configurations | yes | yes | **Same** |
| "Action" configuration (offered once) | Burst 15 keep 3, Fast shutter, Slowest 1/1000, high-speed burst, 1 s pre-capture, built from current settings | same | **Same** |
| Night configurations Moon, Planets, Stars, Night scene (offered once) | Lucky / long Stack presets | — | **To do**, after Lucky and long Stack are wired |
| Repeat: custom interval (1–3600 s) and free photo count / time | yes | preset choices only | **To do** |
| German language | yes | English and Czech | **To do** (translations come from the iPhone's) |

## 2. Shooting

| Feature | Android status |
|---|---|
| Single, Burst (ranking, keep), 12-frame Stack, Video with stabilization, RAW (DNG), Fast shutter, Slowest, pre-capture, high-speed burst, timer and Steady, volume-button shutter, Moved-during-shot warning | **Same** |
| Repeat with timelapse; motion trigger (same detector tuning) | **Same** |
| **Lucky mode** (Moon, Planet): hundreds of live frames, keep the sharpest, align and average | **Ported, not wired** (`LuckyImaging.kt`, 9 tests) |
| **Long Stack** 50/100/200/300 frames, aligned on the stars or the picture | **Ported, not wired** (`StarStack.kt`, 8 tests) |
| **Dark frames** for Stack | **Ported, not wired** (`DarkFrames.kt`, 6 tests). Differs: kept as a raw 16-bit file plus JSON instead of a TIFF (no TIFF writer on Android; same content) |
| **Star trails** (Repeat option) | **Ported, not wired** (`RunningMax` in `StarStack.kt`) |
| Picture adjustments applied to **video** frames | **To do**. Android's video recorder takes the camera's frames directly; applying adjustments needs a GPU step between camera and recorder (OpenGL), which is planned. |
| Setup record written into **videos** | **To do**: written after recording as an XMP box in the MP4 (Android's recorder has no metadata field for it). Videos already carry their position. |
| Video carries the scope's **direction** | **Not possible with Android's video recorder** (it only takes a position). The direction is in each photo and in the log. Could be added with the same after-recording MP4 box as the setup record. |

## 3. Focus and screen

| Feature | Android status |
|---|---|
| Tap to focus/expose/lock, manual focus, AF centre, All auto, peaking, loupe 4× with overview, full screen, grid, histogram and blown areas, shake dot, night mode, screen off, heat/battery/storage warnings | **Same** |
| **Scope focus helper** (guides you while you turn the scope's focus knob; sound and vibration) | **Ported, not wired** (`FocusHelper.kt`) |
| **Focus number** in the loupe (sharpness, best so far, star size) | **Ported, not wired** (`FocusMeter.kt`) |
| **Bright view** (+1 to +4 stops, live picture only) | **To do** |
| **Zoom buttons** 1×, 1.5×, 2×, 3×, 4× | **To do** |
| **Edge protection** slider (stops halos from the adjustments) | **Ported, not wired** (`EdgeProtection.kt`) |
| **Live-picture notes** (very dark picture, long shutter, slow live picture, manual exposure far from the meter) | **To do** |
| **"… start anyway?"** before Video, Stack or Repeat while a red warning is up | **To do** |
| Yellow dot on **More…** when a setting inside is not at its usual value | **To do** |

## 4. Photos, review and diagnostics

| Feature | Android status |
|---|---|
| Setup record in photos (EXIF + UTF-8 XMP), location and direction in photos | **Same** |
| Scope-aim calibration after mounting (angled eyepiece) | **Android has it, the iPhone does not yet** (operator request 2026-12-24) |
| Last-photo review (Fit, Centre 100 %, open in Gallery, share) | **Same** |
| **Review module**: browser (recent, justScope album, whole library), previous/next, flag, reject, delete, delete rejected, Compare side by side, setup record and location shown | **Built, being wired** (`ReviewRoot.kt`, `ReviewLibrary.kt`, `ReviewModel.kt`, 22 tests; commits 91e753d, 4e9555b). Differs: "Recent" = since the app was opened (iPhone: last 24 h); the "justScope album" is the Pictures/justScope folder (Android has no albums like Photos); the location is shown as text with **Show on map** (the iPhone embeds a map; no map library in the app); Flag = the gallery's Favourite, Delete and changes to other apps' photos go through the system's confirmation (Android rule) |
| **Edit** (crop, straighten, exposure, temperature, tint, vignette, colour fringe, sharpening, noise reduction, haze; revert) | **Built, being wired** (`ReviewEdit.kt` on `PhotoEdit.kt`; self-check after saving as on the iPhone). Differs: Android has no Photos-style editable adjustments, so the untouched original and the settings are kept in the app's storage and Save writes the edited photo over the gallery item; **Revert to original** restores the original (only edits made in justScope) |
| **"Just-taken" check** (the saved photo is really in the gallery) | **Built, being wired** (`JustTaken.kt`, same 10 s limit and log lines) |
| Send diagnostics, About | **Same** |
| **View the log** menu item | **To do** |
| Manual inside the app, Czech and English | Android has it (first draft); the iPhone has none yet |

## 5. Out of scope for this Android build (with reasons)

| iPhone feature | Why not here |
|---|---|
| Remote (second phone or iPad controls the camera phone) | The iPhone's link (MultipeerConnectivity) exists only on Apple devices. An Android ↔ iPhone remote needs a new cross-platform Wi-Fi link in both apps (Development plan, Build 8). Waiting for the operator's go. |
| "Save photos on" (camera phone, remote or both) and photo transfer | Part of the remote. |
| Siri, Shortcuts, App Intents | Apple-only. Android's equivalent (Google Assistant app actions) needs the app in the Play Store. |
| Mac app and the AI-assistant connector | Mac only. |

## 6. Change log

- 2026-12-24 22:07 UTC: created from the parity audit of `release/build6` (defaults, presets, 18 feature gaps); defaults and Action fixed; Lucky, long Stack, dark frames, star trails, focus helper, focus meter, edge protection and photo edits ported and tested.
