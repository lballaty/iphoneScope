# Photos' aspect ratio: how it is built, the shared names, and the device test plan

**File:** Design/Aspect-Ratio.md (in the justScope repository)
**Description:** The photos' aspect ratio on iPhone, iPad and Mac (camera phone and remotes) and Android: the choices, where the control is, how the crop is made and saved, the live mask, what is shared between the platforms (values, remote fields, setup-record fields, log lines), the checks, and the device test plan the lead runs.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
**Created:** 2026-12-30
**Last Updated:** 2026-12-31
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3): section 7, Auto (Scope's new default) and photos from the live picture following the phone hold (Design/Phone-Hold.md)

## Why

Operator, 2026-12-30: "we need to be able to change the aspect ratio too". The design below was approved the same day ("Ok that sounds fine please go ahead").

## 1. What the person sees

- **Shoot → More… → Aspect ratio** (Czech **Poměr stran**): 4:3 (the whole sensor, the default), 3:2, 16:9, 1:1, and in Scope also **Eyepiece square** (**Čtverec okuláru**). Under it, while a crop is chosen (not at 4:3): "Photos only: video and timelapse keep the whole picture." (always shown until the build 13 layout fixes, 2026-12-31: on Android it pushed the choice under the card's footer at 320 dp with No scope's Full resolution row). The remote's Shoot tab has the same control (it is the same panel).
- The ratio follows the photo: held upright, 16:9 gives a tall 9:16 photo; held sideways, a wide 16:9 one. Both keep the same part of the sensor.
- **Eyepiece square**: a square around the round picture the eyepiece makes (the ring the app already finds for Fit to eyepiece), as wide as the circle, moved and made smaller if it would leave the frame. With no ring seen it is the largest square at the centre. The log says which was used.
- **Live picture**: the part a photo leaves out is shaded with the theme's background colour and the kept part is outlined; the picture keeps its size. The remotes (iPhone, iPad, Mac) shade the same part. No mask in Video, nor while the loupe magnifies.
- **Saved per mode and per configuration**: Scope and No scope each keep their own ratio (with the rest of their camera settings); a configuration saved with a ratio sets it when loaded; a changed ratio marks the configuration as changed ("aspect ratio"). The configuration list's summary says "photos 16:9" when it is not 4:3.

## 2. How it is made (iPhone)

- **The camera is not changed**: no session preset, format or restart; Stack and Lucky line up and combine the whole frames as before. Only the saved photo is cropped.
- **At the press** (`CameraModel.aspectCropAtPress`, `AspectRatioCapture.swift`) the crop is fixed: the ratio, and for Eyepiece square the ring (kept in zoom-1 terms) mapped to the zoom of the camera now, and the phone's hold (the horizon-level capture angle). A change made while photos are still being saved applies to the next press.
- **When saved** (`CameraModel.stampSetup`, one place for every photo path): each processed photo is cropped and encoded once more in the camera's own type (HEIC) at quality 0.95 with its metadata (EXIF, TIFF, GPS; EXIF pixel sizes set to the crop; Apple's maker notes dropped as for every re-encoded photo), then its setup record is written into it. With picture adjustments on, the adjustments and the crop are one encoding (`CameraModel.adjustAndCrop`). A crop that cannot be made saves the photo whole and logs why.
- **Which photos**: Single, Burst (the kept ones), pre-capture and high-speed burst frames, Stack's result, Lucky's result, a long stack's result, the star-trail photo. **RAW (DNG) stays whole**; its processed photo's record holds the crop rectangle in the whole picture's pixels, so the RAW can be cropped the same in an editor. **Video and timelapse are never cropped**: the timelapse and star trails are fed the uncropped picture.
- **Sideways and upside-down photos**: centred crops are computed from the photo's own size (exact even for a photo that is not 4:3). An Eyepiece square is placed in the live picture's space and turned into the photo's (`AspectCrop.photoRect`: angle 90 as is, 270 turned round, 0 and 180 the sensor's own orientation either way round). Live-picture frames (pre-capture, high-speed burst) are saved upright whatever the hold and are cropped as upright.

## 3. Shared names (both platforms, exactly)

| What | Name and values |
|---|---|
| Values | `4:3`, `3:2`, `16:9`, `1:1`, `eyepiece` (unknown or absent = `4:3`) |
| Camera settings and configurations | `aspectRatio` inside the camera settings (`cameraSettings`, `cameraSettings.noScope`, a configuration's camera), absent = 4:3 (4:3 is never stored, so older saves compare equal) |
| Remote state | `aspectRatio` (the value in use), `aspectCrop` ([x, y, width, height] of the upright live picture, 0…1, origin top left, 4 decimals; absent when whole or in Video). Optional, so older peers still pair; a remote shows the control only when the camera sends `aspectRatio`. |
| Remote command | `setAspectRatio(value)` (iPhone remotes); refused while mounting (a capture setting) |
| Setup record in photos | `aspectRatio` (`3:2`, `16:9`, `1:1`, `Eyepiece square`), `cropRect` ("x,y,w,h" pixels of the whole upright picture), `cropSource` (`frame`, `ring`, `centre`) — only on a cropped photo (Design/Setup-Metadata-In-Photos.md) |
| Log codes | `ASPECT_RATIO` (changes, substitutions, the mask each screen draws), `ASPECT_CROP` (each crop with sizes, place, source, bytes, time and a read-back self-check; a failed crop; an Eyepiece square at the press) |

Log lines (always on), for example:

- `aspect ratio: 4:3 -> 16:9 (asked by remote); mask 0.125,0.000 0.750x1.000 of the picture [ASPECT_RATIO]`
- `aspect ratio: Eyepiece square not offered in No scope, 1:1 used (asked by configuration) [ASPECT_RATIO]`
- `aspect ratio: Eyepiece square at the press (single): square 0.150,0.220 0.800x0.600 of the picture around the eyepiece circle, zoom 2.10, hold 90° [ASPECT_CROP]`
- `aspect ratio: photo cropped 16:9, 3024x4032 -> 2268x4032 at 378,0 (centred, hold 90°) [ASPECT_CROP] 2875123 -> 2201456 bytes, 182 ms; read back 2268x4032`
- `aspect ratio: photo NOT cropped to 1:1, saved whole: the cropped photo could not be encoded [ASPECT_CROP]`
- `aspect ratio: mask on the remote's live picture, kept part 0.1250,0.0000,0.7500,1.0000 of the picture [ASPECT_RATIO]`

## 4. Checks (Mac, run by `Tools/run-mac-checks.sh`)

- `AspectRatioCheck`: the centred crops in the live picture, photo pixels for upright, upside-down and sideways photos, Eyepiece square (around a circle, clamped, moved inside, frame centre without a circle, mapped into sideways photos), squares square in pixels, offered and usable per mode, storing, the remote's rectangle, the log lines, and a source scan (no session or format change in the crop code, RAW untouched, every save path passes the crop taken at the press, the timelapse gets the uncropped picture, Stack, Lucky and long stack crop their result, the record has the three fields).
- `AspectCropFileCheck`: real HEIC and JPEG files (3024x4032 with EXIF, GPS and a marked square) cropped to 16:9, 1:1, 3:2 and an Eyepiece square: file type kept, size and EXIF pixel sizes right, EXIF and GPS kept, the right part of the picture, the setup record written after the crop read back from the file, a photo stored sideways with orientation 6 cropped upright, a crop outside the photo refused.
- `MountingModeCheck`: `setAspectRatio` is listed (refused while mounting).

Android: `AspectRatioTest` and the settings tests (JVM); see `android/PARITY.md`.

## 5. Device test plan (for the lead; iPhone camera phone, a second iPhone or iPad as remote, the Mac remote)

Prepare: build from `feat/aspectratio`, "Record setup in photos" on, Scope mode, Repeat off. Each step: what to do, what to see, the log line to find.

1. **Default unchanged.** Take a Single at 4:3. See: no shading; photo 3024x4032 (iPhone 13). Log: no `ASPECT_CROP` line.
2. **16:9 on the camera phone.** Shoot → More… → Aspect ratio → 16:9. See: left and right strips shaded on the camera phone and the remote at once. Log: `4:3 -> 16:9 (asked by camera phone)`, `mask on the camera phone's live picture`, `mask on the remote's live picture` (remote log). Take a Single: Photos shows a tall 9:16 photo; Info shows the camera, date, exposure and location as before. Log: `photo cropped 16:9, 3024x4032 -> 2268x4032 at 378,0 … read back 2268x4032`.
3. **Held sideways.** Turn the phone sideways, take a Single at 16:9: a wide 4032x2268 photo, the same scene width as the shaded live picture shows.
4. **From the remote.** On the remote: Shoot → More… → Aspect ratio → 1:1. Both screens shade top and bottom; log on the camera phone `(asked by remote)`. Take a Burst: every kept photo square. Take a Stack: the combined photo square, `stack lined up` as before.
5. **Adjustments on.** Colour → Picture: Haze High. Take a Single at 3:2: one `photo cropped 3:2 … with the picture adjustments` line, no second encoding.
6. **RAW.** Single, RAW on, 1×, 16:9: the HEIC is 9:16, the DNG alternate is whole (open in an editor); the photo's setup details (Review → hold the photo) show `cropRect 378,0,2268,4032`.
7. **Eyepiece square on the scope.** On the scope with the ring visible, Zoom 1× (ring well inside the frame): choose Eyepiece square. See: a square outlined around the round picture, the corners shaded. Take a Single: a square photo of the round picture. Log: `Eyepiece square at the press (single): square … around the eyepiece circle`, then `photo cropped Eyepiece square … (around the eyepiece circle …)`. Zoom in past Fit to eyepiece: the square fills the frame width (`clamped to the frame`).
8. **No ring.** Off the scope (no ring): Eyepiece square shades as 1:1 at the centre; the log says `no eyepiece circle seen, frame centre`.
9. **No scope.** Switch to No scope: the list has no Eyepiece square, and the ratio is No scope's own (4:3 the first time). Set 16:9 in No scope, switch back to Scope: Scope's own ratio returns. Log: `SCOPE_MODE_SETTINGS … aspect …` in the kept/entered summaries.
10. **Configurations.** Save a configuration at 16:9; set 4:3: the configuration shows as changed ("aspect ratio"). Load it: 16:9 back, the list's summary says "photos 16:9". Load a Scope configuration with Eyepiece square while in No scope: it switches mode as before (or, if used in No scope, `Eyepiece square not offered in No scope, 1:1 used`).
11. **Video and timelapse whole.** Video mode at 16:9: no shading; the clip is the usual size. Repeat with "Make a timelapse video" at 1:1, 5 photos: each photo square, the timelapse video whole (4:3).
12. **Lucky and long stack.** Lucky at 16:9 and a 50-frame Stack at 1:1: each result cropped, `lucky SELF-CHECK PASS` / `long stack SELF-CHECK` lines as before.
13. **Layout.** At 320 x 693 pt (Display Zoom) in English and Czech: Shoot → More… shows Aspect ratio / Poměr stran with "Eyepiece square" / "Čtverec okuláru" selected on one line, and the note under it; the More… card fits without being cut (`layout self-check` lines show no FAILED).
14. **Older peer.** A remote on build 12 without this change connected to a camera with it (or the reverse): they pair; the old remote shows no Aspect ratio control and no mask.
15. **Mounting.** Mounting on: changing the ratio from the remote is refused (`MOUNTING_COMMAND_REFUSED setAspectRatio`).

## 7. Build 13: Auto in Scope, and the phone hold (2026-12-31)

- **Auto** (raw value `"auto"`, Czech **Automaticky**) is Scope's default and is offered first in Scope only: the Eyepiece square while the eyepiece circle is in the picture, the whole 4:3 once zoomed in to the circle's fit zoom, back to the square only below 90 % of it; no circle found yet, the whole picture. An explicit choice stays. In No scope Auto is used as 4:3. Details, log lines and checks: Design/Phone-Hold.md.
- **Stored per mode**: the mode's default is not stored (Auto in Scope, 4:3 in No scope); an old Scope save without a ratio is now Auto (intended); 4:3 chosen in Scope is stored.
- **Photos from the live picture** (pre-capture, sharpest before the press, high-speed burst) are now saved at the phone's hold like every other photo, so their crop keeps the hold (item 2's `forLiveFrames` is gone).

## 6. Not done, and why

- **Apple's HDR gain map and other auxiliary images** in the camera's HEIC are not carried into a cropped photo (the same as for photos re-encoded with picture adjustments today): ImageIO's re-encoding writes the main image and its metadata only.
- **The Lucky and Stack alignment margins** are unchanged by design (the crop is taken from the combined whole picture).
- **No XCUITest yet**: the picker and the saved photo's size need a device run; the manual steps above cover it, with the log lines to check.
