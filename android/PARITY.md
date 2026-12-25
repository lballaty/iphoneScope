# justScope Android: parity with the iPhone app

**File:** android/PARITY.md
**Description:** Every user-facing feature of the iPhone app's camera phone (reference: branch `release/build6`; section 0: what `feat/photonaming` added after it), whether the Android app has it, and for anything not there or not identical: why. Kept current with every Android change.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
**Created:** 2026-12-24
**Last Updated:** 2026-12-25
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb, android-play: API 36, App Bundle, clicker keys, remote seen frame)

Operator rule (2026-12-24): *as much parity as we can with the current iPhone build; if a feature is missing it must be added, and if it cannot be, the reason must be understood and documented.*

Status words: **Same** (works as on the iPhone), **Differs** (built, works differently, with the reason), **Not possible** (with the reason), **Out of scope** (not part of the camera phone), **Not needed now** (operator decision).

As of version 0.2.0-android (2026-12-25) every camera-phone feature of `release/build6` is built and wired on Android; what remains are the differences listed below, each with its reason.

## 0. iPhone changes after Build 6, not yet on Android

The iPhone branch `feat/photonaming` (`3d966a3`, 42 changes after `release/build6`, 2026-12-17 to 12-20) is the likely next iPhone TestFlight build. Found 2026-12-25 through Publishing's question; the eyepiece ring is now built (first row), the rest is not yet on Android. Status **Missing** until built (operator rule: add it, or say why not).

| iPhone (feat/photonaming) | Android | Status |
|---|---|---|
| **Eyepiece ring**: the dark ring is found in the live picture; **Fit to eyepiece** zooms to the round image; metering and exposure warnings use the picture inside the ring only | `EyepieceRing.kt` (port of `EyepieceRing.swift`, bf8babc): same finder (Otsu split, 72 rays from the bright area's middle, Kåsa fit with outliers dropped; radius ≥ 0.2, bright area 0.5–1.6× the circle, ≥ 2 dark corners, fit ≤ ×8), twice a second on a 120 px wide grey copy of the analysis stream (sensor layout, as the iPhone). Same 4% margin, publish thresholds (fit 4%, centre 0.02), metering correction log2(frame ÷ image) clamped −3…+1 EV, rounded to 0.1, changed only by ≥ 0.15 EV, only with auto exposure not locked; added to the person's EV in the request, the EV setting and the remote's readback stay the person's. Exposure warnings (histogram, blown share, blown mask) count only pixels inside 0.97 of the radius. Fit to eyepiece on the Zoom tab and the browser remote (command `fitZoomToEyepiece`, state `eyepieceRing`). Same log lines (`eyepiece ring: seen: …`, `none (why)`, `metering on the image only, correction … EV`, `Fit to eyepiece, zoom a → b`). The iPhone's 26 Mac checks ported as JVM tests (`EyepieceRingTest`) | **Differs**, four points: (1) the button is **always shown** (iPhone: only while a ring is seen); without a ring it reads "Fit to eyepiece" and a tap says "No eyepiece ring seen" and logs it, so the control can be found, explained in the manual and checked on the emulator, which has no ring. (2) The off-centre **hint names the side as seen on the upright screen** (sensor offset turned by the sensor's orientation); the iPhone names it from the sensor-layout offset, which on a portrait screen may be a quarter turn off; the log line keeps the iPhone's sensor-layout offset and adds `screenOffset`. Which way the phone has to move is still to be measured on the scope (test plan step 2.4) for both. (3) Metering correction is applied in the camera's **EV compensation steps** (usually 1/3 or 1/6 EV, within the camera's range, often ±2 EV; the iPhone's range is wider), so the applied value can differ from the logged one by up to half a step and is cut at the camera's limit. (4) **Zoom** (fixes for the two defects the iPhone 12 on-scope test found 2026-12-25, not yet fixed on the iPhone): every ring is kept in zoom-1 terms, so Fit to eyepiece sets the same zoom from any zoom, in or out (iPhone: current zoom × the frame's fit factor). Each frame is read with the zoom it was really taken at (from the capture results by sensor timestamp); a frame not yet at the zoom asked for is skipped and logged (`reading skipped, frame at zoom a while b is asked`), so the iPhone's stale-frame error (fit ×3.4 instead of ×2.6 right after 1.5 → 2.0) cannot happen. A ring seen whole stays valid while zooming in shows only an arc: it is mapped through the zoom (`kept from zoom 1.0, mapped to 2.4`), its metering measured in the current frame, so the correction does not fall back to 0; it is dropped (and logged) when the phone is handled (rotation over 1.5 rad/s), after 10 minutes without being seen whole, or when the whole circle should be in view but is not seen. Chosen over finding the circle from a partial arc, which the finder sometimes manages (it is used when it does) but which cannot be relied on once the ring is mostly out of view. On cameras that zoom in the app the frames are never zoomed, so the ring stays "seen" after fitting. The browser remote's exposure warnings come from the phone, so they already count the circle only (the iPhone's remote still counts the whole frame, its follow-up). Needs the scope to confirm: test plan `Design/Scope-Ring-Light-And-Presets-Test-Plan.md` section 2 applies unchanged |
| Field power saver (direct and remote capture) | not built | **Missing** |
| "Setups" called **Settings** on screen; Settings button with a quick choice of five (pinned first, then recent), pins | still "Setups" / "Sestavy", no quick choice | **Missing** |
| Focus tab: **Auto / Manual** focus-mode switch, MF badge; scope focus assistant named in full; Sound and Vibrate as labelled buttons | Android has auto/manual focus but not this layout or the helper's sound/vibrate buttons | **Missing** |
| **Pinch** on the live picture: two fingers zoom, three fingers focus (camera phone and remote) | not built | **Missing** |
| Exposure tab: AE lock button beside EV 0 | separate | **Missing** (layout) |
| **Photo names, session name, albums** | Android names photos by date/time, album = folder | **Missing** |
| Send diagnostics asks for an optional note first | not built | **Missing** |
| About: release history and exact build revision | version only | **Missing** |
| Night mode: loupe, peaking, AE lock visible; controls show red; loading a configuration says when night mode changes | partly | **Missing** (check) |

## 1. Settings and ready-made configurations

| Item | iPhone | Android | Status |
|---|---|---|---|
| Every shared default (zoom, focus, exposure, EV, Slowest, white balance, tap, grid, warnings, peaking, picture, modes, burst 10/3, RAW, stabilization, fast shutter, high-speed burst, pre-capture, record setup, record location) | see `android/app/src/test/.../CameraSettingsTest.kt` → `defaultsAreTheIphones` | same values | **Same** |
| Tabs and their order | Focus, Exposure, Colour, Zoom, Shoot; Focus open first | same | **Same** |
| Timer choices | Off, 2 s, 5 s, Steady | same | **Same** |
| Motion trigger sensitivity | Off | Off | **Same** |
| Repeat: stop at battery / make timelapse | 20 % / on | same | **Same** |
| Repeat: every (presets and Custom 1–3600 s with the iPhone's steps), free photo count (2–9999) and minutes (1–600), at least one stop always on | yes | same | **Same** |
| Lock AE, Screen off and Bright view kept between launches | yes | yes | **Same** |
| Peaking, Screen off and Bright view belong to the phone, not to configurations | yes | yes | **Same** |
| "Action" configuration (offered once) | Burst 15 keep 3, Fast shutter, Slowest 1/1000, high-speed burst, 1 s pre-capture | same | **Same** |
| Night configurations Moon, Planets, Stars, Night scene (offered once) | Lucky / long Stack presets | same, read back and self-checked at first launch | **Same** |
| Languages | English, Czech, German | English and Czech (app, Windows remote page, manual). **One choice for everything** (operator 2026-12-25): ⋯ → Language (Android 13+, the phone's language by default); the remote page, its manual link, warnings, error causes, photo captions and the diagnostics e-mail follow it; only Android's own dialogs stay in the phone's language, and View the log is technical English with a translated note | **Not needed now** (operator 2026-12-24: "the only language i need in android and windows is english and czech right now") |

## 2. Shooting

| Feature | Android status |
|---|---|
| Single, Burst (ranking, keep), 12-frame Stack (averaged in linear light), Video with stabilization, RAW (DNG), Fast shutter, Slowest, pre-capture, high-speed burst, timer and Steady, volume-button shutter, Moved-during-shot warning | **Same** |
| **Bluetooth shutter clicker** (AB Shutter3 type: Volume up from its iOS button; Camera, Enter, D-pad centre, Play/pause, headset hook or Space from its Android button) | **Differs**: on Android every one of those keys takes a photo (`ShutterKeys.kt`, logged `shutter` with source `key:<name>`), on the camera screen with nothing open over it (with a sheet open the key is left alone and logged `shutter.key_ignored`), first press only (a held key takes one photo). The iPhone takes only the volume keys, so its clickers work only through the iOS button. Not yet tried with a real clicker (JVM test and emulator `input keyevent` only) |
| Repeat with timelapse; motion trigger (same detector tuning) | **Same**. The timelapse is upright also for photos stored in sensor orientation with a rotation tag (fixed 2026-12-25, regression test) |
| **Lucky mode** (Moon, Planet): hundreds of live frames, keep the sharpest, align and average | **Same**, with differences: the frames come from the live stream at up to 1280 × 960 (iPhone 12: 1504 × 1128, the largest live size each camera gives); a second shutter press stops the run and combines the frames so far (the iPhone the same, kept here for clarity) |
| **Long Stack** 50/100/200/300 frames, aligned on the stars or the picture | **Same** |
| **Dark frames** for Stack | **Same**: averaged and subtracted in linear light (a level-10 dark from a level-100 pixel gives 99, as the iPhone), kept as a 16-bit linear TIFF plus JSON with the iPhone's keys. **Differs**: the master is stored in the sensor's orientation (the iPhone's upright); it is only used on this phone, so this is not visible |
| **Star trails** (Repeat option) | **Same**, brightness measured in linear light. **Differs**: the trail is built from the saved photos after the run ends (the iPhone builds it as the photos come in); the result is the same photo |
| Picture adjustments applied to **video** frames | **Same** in effect: with adjustments on, the camera draws into an OpenGL ES step that applies the same maths as photos to every frame, then into the recorder; 15 too-slow frames in a row switch the rest of the recording to unadjusted frames (as the iPhone); frame rate, missed, slow and unadjusted frames are logged (`video.gpu_frames`). **Differs**: Edge protection is not applied to video frames, and Detail sharpens at the video's scale; on some phones the camera only stabilizes streams it sees going to a video encoder, which the GPU step's input is not (not checkable on the emulator) |
| Setup record written into **videos** and timelapses | **Same** content. **Differs**: written as XMP in a top-level `uuid` box (Adobe's XMP UUID), because Android's recorders cannot write the QuickTime metadata items the iPhone uses; exiftool shows both, Android gallery apps generally show neither. The caption's exposure and ISO are those at the end of the recording (the iPhone takes them at the start) |
| **Shutter delay** (time from the press to the photo; the most repeated complaint against camera apps, user research §1) | **Differs**: Android **measures** it on every photo (`shot.timing` in View the log: press to exposure start, press to saved, whether zero shutter lag was used and why not; the latest also in the camera report sent with Send diagnostics). Android uses the camera's **zero shutter lag** (a frame already taken with the live picture) for Single when the camera offers it, and switches it off per photo for Burst, Stack, RAW, manual exposure and when Slowest changes the exposure (the log names the reason). The iPhone uses Apple's zero shutter lag and responsive capture; its delay is **not measured** yet. Without zero shutter lag on the camera, Android takes a normal still capture: using the newest live frame instead was not built, because live frames are at most 1280 × 960, far below the full photo (pre-capture and high-speed burst already use them). Real-phone numbers not yet collected (emulator only). **Remote case** (android-play): the browser's picture lags the camera, so a click on the page's shutter is late by that lag plus the shutter delay; with **Also save the picture seen in the browser** (Remote sheet, off by default) the frame the page showed is saved too (`_remote.jpg`, live-frame resolution), logged `remote.seen_frame_saved` with `frameAgeMs` (capture → click arriving), `shownForMs` and whether the very same camera frame was kept. The iPhone remote has no counterpart (checked `feat/photonaming` RemoteLink.swift: the shutter command carries only a delay) |
| Video carries the scope's **direction** | **Same** fields in the XMP (`justscope:aimHeadingDeg`, elevation, accuracy, calibration); the position in the standard `©xyz` atom. **Differs**: the iPhone also writes the QuickTime `direction.facing` key; no MP4 field that Android tools read exists for it |

## 3. Focus and screen

| Feature | Android status |
|---|---|
| Tap to focus/expose/lock, manual focus, AF centre, All auto, peaking, loupe 4× with overview, full screen, grid, histogram and blown areas, shake dot, night mode, screen off, heat/battery/storage warnings | **Same** |
| **Scope focus helper** (guides you while you turn the scope's focus knob; sound and vibration) | **Same**. Label: the button is **Scope focus** (iPhone: **Start** by Scope focus) |
| **Focus number** in the loupe (sharpness, best so far, star size) | **Same** |
| **Bright view** (+1 to +4 stops, live picture only, never photos; ⋯ menu and the Bright +N chip, a tap on the chip turns it off) | **Same**, in linear light on the GPU. **Differs**: needs Android 13 or later (the GPU effect on the camera view); on older phones the menu choice is kept but the picture is not brightened. Not applied to the browser remote's picture (the iPhone brightens the remote's too) |
| **Zoom buttons** 1×, 1.5×, 2×, 3×, 4× within the camera's limit | **Same** |
| **Edge protection** slider (Off, 1–10) in the picture More… card | **Same** (photos and the setting in configurations); see video above |
| **Live-picture notes**: very dark picture (with the settings that explain it), long shutter, slow live picture, manual exposure far below the meter | **Same** thresholds and log lines. **Differs**: in manual exposure Android's camera reports no meter reading (the iPhone's exposure target offset), so "far below" is **estimated from the live picture's brightness** against mid-grey and the note says "(estimated)" |
| **"… start anyway?"** before Video, Stack, Lucky or Repeat while a red heat, battery or storage warning is up | **Same**, also for the volume button. **Differs**: a press from the browser remote shows the question on the phone (the iPhone's remote asks on the remote) |
| Yellow dot on **More…** when a setting inside is not at its usual value | **Same** (Shoot: RAW, stabilization, fast shutter, burst, high-speed burst, pre-capture, stack frames, dark frames kept, Lucky target; Colour: picture adjustments). **Differs**: manual white balance is on the Colour panel itself on Android, so it does not light the dot |
| **"?" buttons** opening the manual at the matching section | Android has them (tab row, More… cards, Repeat card, Setups, Remote sheet); the iPhone has no in-app manual yet |
| **Android 16 (API 36)** target, required by Google Play for new apps | compileSdk/targetSdk 36 (android-play). Edge to edge cannot be turned off: every screen already keeps clear of the status and navigation bars (systemBarsPadding on the camera screen, Review, Manual, Log, About, Setups and Remote sheet). Predictive back is on (`enableOnBackInvokedCallback`): Back is handled only by Compose BackHandler; it now also closes Setups, About, the More…/Repeat cards, full screen and screen off (before, Back left the app there). Large screens (600 dp and wider) would ignore the portrait lock; the camera screen assumes portrait, so the activity keeps the temporary opt-out `PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY` (no longer honoured once the app targets API 37). Phones are not affected. Play App Bundle: `./gradlew bundleRelease` (signed with the tester key) |

## 4. Photos, review and diagnostics

| Feature | Android status |
|---|---|
| Setup record in photos (EXIF + UTF-8 XMP), location and direction in photos | **Same** |
| Scope-aim calibration after mounting (angled eyepiece) | **Android has it, the iPhone does not yet** (operator request 2026-12-24) |
| **Review module** from the last-photo thumbnail: browser (Recent = last 24 hours, justScope album, whole library), previous/next, Flag, Reject, Delete, Delete rejected, Compare side by side, 100 % / Fit, Info with the setup record, location and a map | **Same**. **Differs**: the "justScope album" is the Pictures/justScope folder (Android has no albums like Photos); the map is OpenStreetMap tiles (needs the internet; the iPhone uses Apple Maps); Flag is the gallery's Favourite, and Delete and changes to other apps' photos go through the system's confirmation (Android rule) |
| **Edit** (crop, straighten, exposure, temperature, tint, vignette, colour fringe, sharpening, noise reduction, haze; revert) | **Same** tools and the self-check after saving. **Differs**: Android has no Photos-style editable adjustments, so the untouched original and the settings are kept in the app's storage and Save writes the edited photo over the gallery item; **Revert to Original** restores it (only edits made in justScope) |
| **"Just-taken" check** after every photo, video and timelapse (it really is in the gallery) | **Same** 10 s limit and log lines; a missing one shows a message with its log reference |
| Send diagnostics, About | **Same** |
| **View the log** (⋯ menu) | **Same** content (summary, then the log). **Differs**: shown inside the app, the last 2000 lines (the iPhone opens the whole file in the system preview) |
| Manual inside the app, Czech and English | Android has it; the iPhone has none yet |

## 5. Remote

| Feature | Android status |
|---|---|
| **Remote from a computer** (⋯ menu): a browser on the same Wi-Fi (Edge, Chrome on Windows; also a Mac or tablet) sees the live picture and controls the camera; nothing installed | Android has it instead of the Apple-only phone/iPad remote (section 6). Pairing with a 6-digit code (5 wrong tries lock it for 60 s), one browser at a time (a second is told which one is connected), the page refuses other hosts and cross-site requests, loopback only in debug builds; stops when the app goes to the background; Disconnect ends the session and changes the code |
| Remote controls: shutter, timer, mode, zoom, tap focus on the picture, focus −/+/∞ and position, AF centre, All auto, unlock, EV, Lock AE, WB lock, Repeat (free values) and start/stop, motion trigger and Armed, its own 4× loupe | **Same** as the iPhone remote's |
| Remote controls round 2: manual ISO and shutter, Slowest, white balance Auto/Lock/Manual with Temp and Tint, picture adjustments (Haze, Detail, Edge protection, Contrast, Shadows, Highlights, Enhanced/Original), Setups (use a framing, load a configuration), More… options (burst, stack frames, Lucky target, RAW, stabilization, fast shutter, high-speed burst, pre-capture), peaking, exposure warnings, night mode, tap mode, screen off, Bright view | **Same** set of controls as the iPhone remote |
| Remote's live picture with the Enhanced look | **Same**: the photo adjustments are applied to each remote frame (about 10 a second; the frame gets smaller if that costs over 55 ms). **Differs**: Bright view and night mode stay on the phone's screen only; the remote's picture follows a change of the adjustments up to half a second late |
| How the computer connects (Android 0.2.1, operator 2026-12-25: "in the field [a served Wi-Fi] is not likely") | The same Wi-Fi; without Wi-Fi, the phone's own **hotspot** (no mobile data needed), **USB tethering** (the cable also charges) or **Bluetooth tethering** (slow: few live frames). Never reachable from the mobile network: only hotspot/USB/Bluetooth interfaces with private addresses, and only their own subnet. The sheet says which way is in use. Not yet tried on a real phone (the emulator has no hotspot) |
| Manual on the computer | The remote page has a **Manual** link (opens the beginner manual in a new tab, at the remote chapter); readable before pairing, it holds no photos or settings |
| Remote's language | English and Czech (the browser's language), as the app |
| **Picture seen in the browser** saved with the shot (Remote sheet switch, off by default) | Android only (see Shutter delay, section 2). The page sends the number of the frame it shows with each shutter click; nothing new is served to the browser, the extra photo stays on the phone |
| "Save photos on" the remote | The browser can show and download the last photo taken while it is connected; photos stay saved on the phone (the iPhone's remote can keep copies) |

## 6. Cannot be identical (with reasons)

| iPhone feature | Why not here |
|---|---|
| Remote from a second phone or iPad (MultipeerConnectivity) | That link exists only on Apple devices. Android has **Remote from a computer** instead (section 5); an Android ↔ iPhone remote needs a new cross-platform Wi-Fi link in both apps (Development plan, Build 8), waiting for the operator's go |
| "Save photos on" (camera phone, remote or both) and photo transfer to the remote | Part of the Apple remote. The browser remote can download the last photo taken while it is connected |
| Siri, Shortcuts, App Intents | Apple-only. Android's equivalent (Google Assistant app actions) needs the app in the Play Store |
| Mac app and the AI-assistant connector | Mac only |
| QuickTime metadata in videos, `direction.facing` | Android's recorders cannot write QuickTime metadata items; the same record goes into MP4 XMP (section 2) |
| Meter reading in manual exposure | Android's camera API reports none; estimated from the picture (section 3) |
| Lucky frame size | Each camera's largest live stream size (Pixel/emulator 1280 × 960, iPhone 12 1504 × 1128) |
| German | Not needed now (operator) |

## 7. Change log

- 2026-12-25 (android-play): target Android 16 (API 36) for Google Play, with Back through predictive back everywhere and the large-screen orientation opt-out; signed App Bundle (`bundleRelease`); Bluetooth shutter clicker keys; the remote's "picture seen in the browser" photo; emulator checks added for the lead's run.
- 2026-12-25 (android-shutter): shutter delay measured on every still photo (`shot.timing`, ShutterTiming.kt) and zero shutter lag for Single where the camera offers it, decided per photo (ZslDecision); emulator check added for the lead's run.
- 2026-12-25 (android-integration, 0.2.0-android): wired the browser remote, video adjustments and XMP, Review module and just-taken check; dark frames, star trails and Stack in linear light; upright timelapse; Bright view, zoom buttons, Edge protection slider, live-picture notes, start anyway, View the log, Repeat custom values, More… dot, "?" buttons; remote round 2; manual updated. Every row above is now Same or Differs with its reason.
- 2026-12-24 23:18 UTC (android-video): video adjustments on the GPU (VideoGl), setup record and location/direction as XMP in videos and timelapses (Mp4Xmp, CaptureMetadata).
- 2026-12-24 22:07 UTC: created from the parity audit of `release/build6` (defaults, presets, 18 feature gaps); defaults and Action fixed; Lucky, long Stack, dark frames, star trails, focus helper, focus meter, edge protection and photo edits ported and tested.
