# Record the setup in every photo and video (design for build 4)

**File:** Design/Setup-Metadata-In-Photos.md
**Description:** Item 4 of assignment 2026-12-11-worker-steady-01: what DigiScope writes into each saved photo and video about the framing, configuration, mode, trigger and camera state at the moment of capture. Status: **confirmed by the lead and the operator (2026-12-11 14:48 UTC); built on `feat/stabilize`, Mac-tested, device test pending.**
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
**Created:** 2026-12-11
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40): mode PreCaptureSharpest and `secondsBeforePress` (J11)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio): `aspectRatio`, `cropRect`, `cropSource` on cropped photos (added only, schema 1); earlier: Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, E30): the `target` field says Whole picture / Small bright object and the Lucky caption names no target; earlier: Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-14-worker-d03fd7-03): Build 5 modes (Lucky, LongStack, StarTrails) and the `target` field, added only (schema 1); earlier: location is its own switch (Design/Capture-Location-And-Direction.md); stamping shared (CaptureStamp)

## What the operator asked (2026-12-11, operator's words in quotes)

- "for all photos taken we should record the frame and config profile setup and configs that were in place at the
  time into metadata … knowing that a photo was triggered by motion detection set on low for instance is good
  information to have and that it was in burst mode or single or stack etc."
- A metadata **editor** is out of scope (decide later, after using the recorded metadata).

## As built (2026-12-11, `feat/stabilize`): two changes from the proposal below, with reasons

1. **Stamping: one ImageIO path for every photo**, not AVFoundation's capture customiser for camera-direct photos.
   The research flagged ImageIO's lossless metadata rewrite as uncertain; the Mac check
   (`Tools/StabilizeMeasurements/SetupRecordCheck`) shows it rewrites a real camera HEIC and a re-encoded photo with
   the decoded pixels identical, so one function (`SetupRecord.stamped`) serves Single, Burst, adjusted photos and
   Stacks, in one place just before `PhotoLibrary.save`. **To confirm on iOS 26 on the device**; the customiser
   stays the fallback if it doesn't hold there.
2. **The toggle is in the Setups sheet** (new **Photos** section), not the Shoot tab: the record is about framings
   and configurations, the Shoot tab is full at 320 × 693 pt, and the setting rides on the existing setups command
   and state (`SetupAction.setRecordInPhotos`, `SetupsState.recordInPhotos`), so the remote link and the control
   panel are untouched. It is still saved on its own, outside configurations, as confirmed.

## 1. Two layers in each file

1. **A short caption**, readable in Photos (Info panel) and in any photo viewer. One line, most useful first.
   Example: `justScope · Stack 9 of 12 · Steady · Framing "Railing east" · Config "Daylight 1x" (changed) · 1/332 s ISO 32 · zoom 1.0×`
   Example: `justScope · Single · Motion trigger Low · Framing "Feeder" · Config "Birds" · 1/500 s ISO 64 · zoom 3.0×`
   Written as XMP **`dc:description`**, duplicated in IPTC **Caption-Abstract** and EXIF **ImageDescription**: Apple
   Photos maps these to its Caption field on import, and cannot show a custom namespace at all (controller's
   research memo on photo metadata, 2026-12-11, §1.2, citing Apple Community and the Apple Photos User Guide).
   For videos the caption is the QuickTime `mdta` key **`com.apple.quicktime.description`**, which Photos and
   QuickTime Player show.
2. **Full detail** in a **declared DigiScope XMP namespace** (section 2a): every field in section 2,
   machine-readable, so a later tool (a Mac batch editor, DFF's reader) can read it back. Photos will not show it;
   it is for tools. For videos the same fields go into QuickTime `mdta` keys (`com.liborballaty.digiscope.<field>`),
   because AVFoundation cannot write XMP into a movie.

## 2. Fields (proposal: please strike or add)

| Group | Field | Example | In caption |
|---|---|---|---|
| Setup | Framing name and its 5 field values (labels as set in Setups) | "Railing east"; Scope: Kowa 88; Eyepiece: 25x; … | name |
| | Configuration name | "Daylight 1x" | yes |
| | Configuration changed after loading (and which settings) | yes: exposure, zoom | "(changed)" |
| Mode | Mode and counts | Single · Burst 3 of 10 kept · Stack 9 of 12 used (3 dropped) · Video · Repeat timelapse | yes |
| | Which of the kept photos this is | Burst photo 2 of 3 (sharpness rank) | yes for Burst |
| Trigger | What fired it | camera shutter / volume button / remote / timer N s / Steady (waited X s) / motion trigger (sensitivity) / Repeat (shot n of N, every T s) | yes |
| Camera | Focus | manual, lens position 0.83 / locked / auto | no |
| | Exposure | manual 1/332 s ISO 32 / auto with EV −3.0 / locked | shutter + ISO |
| | White balance | auto / locked / 5200 K tint +4 | no |
| | Zoom, RAW on/off, video stabilisation (videos) | 1.0×, RAW on | zoom |
| Picture | Adjustments applied to the saved image | haze High, detail +1, contrast 0, shadows 0, highlights 0 | no |
| Steadiness | Shake dot at capture; motion-sensor peak during the shot; picture speed and shimmer at capture | still; 0.004 rad/s; 14 photo px/s, shimmer 0.3 px | no |
| Phone | Thermal state, battery % (and charging) | nominal, 80% | no |
| App | App version and build | 1.0 (4) | no |
| Name (2026-12-17) | Session name typed by the user, and the item's own name (Design: PhotoNamePattern.swift) | Session "Jupiter 17 Dec" · justScope_2026-12-17_2245_Jupiter-17-Dec_Lucky_014 | yes (both, at the end) |
| Not recorded | Device name, remote's name, install IDs. Location and direction: only with the separate "Record location and direction" switch (Design/Capture-Location-And-Direction.md, 2026-12-13) | | |

Notes on fields:
- The **framing fields are free text the operator types**; they may name places. They travel with the photo when
  it is shared (see section 4).
- For **Stack**, the values are those of the reference frame (the one whose metadata the stack already keeps),
  plus the counts. For **Repeat**, each photo gets its own shot number; the **timelapse video** gets the run's
  settings and the number of photos in it.

## 2a. Namespace and schema (declared here; fixed once confirmed)

- **URI:** `https://github.com/lballaty/iphoneScope/ns/setup/1.0/` (the project's public address; a URI only, nothing
  is fetched from it). **Prefix:** `digiscope`. Registered with `CGImageMetadataRegisterNamespaceForPrefix` before
  writing (unregistered custom tags are silently dropped by ImageIO).
- **Versioning:** `digiscope:schemaVersion` = `1`. Fields are only ever added; a meaning change gets a new field name.
- **Properties** (all simple XMP text unless marked; numbers written as plain decimals, `.` separator; units in the name):

| Property | Type | Example |
|---|---|---|
| `schemaVersion` | integer | 1 |
| `appVersion`, `appBuild` | text | 1.0, 4 |
| `framingName` | text | Railing east |
| `framingFields` | ordered list (`rdf:Seq`) of `label: value` text | Scope: Kowa 88; Eyepiece: 25x |
| `configurationName` | text | Daylight 1x |
| `configurationChanged` | boolean | True |
| `configurationChanges` | text (comma list) | exposure, zoom |
| `mode` | closed choice: Single, Burst, Stack, Video, Timelapse; Build 4: HighSpeedBurst, PreCapture; Build 5: Lucky, LongStack, StarTrails; Build 13: PreCaptureSharpest (the sharpest live frame from just before the press, Design/Pre-Capture.md) | Stack |
| `target` | Lucky only: Whole picture or Small bright object (Build 5; "Moon" or "Planet" in photos taken before E30, 2026-12-29). Never a celestial body; the caption says only "Lucky best 20 of 200" | Whole picture |
| `framesTaken`, `framesUsed` | integer. Lucky: frames scored and used; LongStack: frames taken and combined; StarTrails: the Repeat run's photos and those lightened in | 12, 9 |
| `keptIndex`, `keptCount` | integer (Burst: this photo's rank of the kept) | 2, 3 |
| `secondsBeforePress` | real, seconds (PreCaptureSharpest: how long before the press the frame was taken; build 13) | 0.4 |
| `trigger` | closed choice: Shutter, VolumeButton, Remote, Timer, Steady, MotionTrigger, Repeat | MotionTrigger |
| `timerSeconds`, `steadyWaitSeconds` | real | 2, 1.4 |
| `motionSensitivity` | closed choice: Low, Med, High | Low |
| `repeatShot`, `repeatTotal`, `repeatIntervalSeconds` | integer / real | 3, 30, 10 |
| `focusMode`, `lensPosition` | text, real | manual, 0.83 |
| `exposureMode`, `exposureSeconds`, `iso`, `exposureBiasEV` | text, real, real, real | manual, 0.003012, 32, -3.0 |
| `whiteBalanceMode`, `temperatureK`, `tint` | text, real, real | locked, 5200, 4 |
| `zoom`, `raw`, `videoStabilization` | real, boolean, boolean | 1.0, True, True |
| `pictureHaze`, `pictureDetail`, `pictureContrast`, `pictureShadows`, `pictureHighlights` | text / real | High, 1, 0, 0, 0 |
| `shakeLevel` | closed choice: still, settling, shaking | still |
| `sensorPeakRadPerSec` | real | 0.004 |
| `pictureSpeedPhotoPxPerSec`, `shimmerPhotoPx` | real | 14.0, 0.3 |
| `thermalState`, `batteryPercent`, `charging` | text, integer, boolean | nominal, 80, False |
| `sessionName`, `photoName` (2026-12-17) | text, text | Jupiter 17 Dec, justScope_2026-12-17_2245_Jupiter-17-Dec_Lucky_014 |
| `aspectRatio`, `cropRect`, `cropSource` (2026-12-30, only on a cropped photo; Design/Aspect-Ratio.md) | text, text "x,y,w,h" (pixels of the camera's whole upright picture), text: frame, ring, centre | 16:9, 378,0,2268,4032, frame |

## 3. Where it is written (one place, before saving)

- All saving goes through `PhotoLibrary.save` / `PhotoLibrary.saveVideo` (`PhotoCapture.swift`). worker-fieldlink is
  changing what happens there (save on camera phone / remote / both, with a hash check). So the metadata is put
  on the **image bytes before they are handed to saving**: a new `CaptureRecord` (the fields above, filled in by
  `CameraModel` when the shutter fires) travels with each `CapturedPhoto`, and one function stamps it on.
  Every path, whether saved here, sent to the remote or both, then carries the same bytes, and the hash check
  sees the stamped file. No edits in `PhotoLibrary` or `RemoteLink`.
- **Photos straight from the camera** (Single, Burst with no adjustments): stamped at capture through AVFoundation's
  photo customiser (replacement metadata), so the image itself is **not re-encoded**.
- **Adjusted photos and Stacks** are already re-encoded once (`PhotoTools.encode`): the metadata is added there.
- **RAW (DNG)**: ImageIO has no DNG encoder, so the only route is AVFoundation's customiser on the RAW photo.
  Probe first (where the XMP lands: IFD0 or a sub-IFD). If it can't, the RAW file carries no record and the
  **HEIC partner in the same Photos asset carries it**; the log says so for each RAW (your Q4).
- **Videos and timelapses**: QuickTime `mdta` keys set on `AVAssetWriter` before writing starts (the caption as
  `com.apple.quicktime.description`, the fields as `com.liborballaty.digiscope.*`). No re-mux, no re-encode.
- **Native Apple frameworks only** (ImageIO `CGImageMetadata`, AVFoundation). No GPL code in the app: ExifTool,
  Exiv2 and similar stay out; they belong to a later Mac editor, which is not in scope.

### Probes to run before building the rest (results reported, then build)

1. **Customiser on HEIC and DNG:** does `AVCapturePhoto.fileDataRepresentation(with:)` replacement metadata carry
   a registered custom namespace and `dc:description` into the file, without re-encoding (compare image bytes)?
2. **Photos keeps it?** For each kind (camera HEIC, adjusted, Stack, RAW, video, timelapse): bytes handed to
   Photos vs the library copy (the 2026-12-10 lesson: Photos rewrote camera-JPEG EXIF), the caption shown in
   Photos > Info, and whether the DigiScope namespace survives an **edit in Photos**, **"Export Unmodified
   Original"** and an **iCloud round trip** (download on another device).
3. **ImageIO rewrite without re-encoding** (`CGImageDestinationCopyImageSource`) on a HEIC on iOS 26 / macOS 26:
   the research found contradictory reports. Only needed if the customiser can't do it; not relied on otherwise.

## 4. Setting and privacy

- **"Record setup in photos"**: on by default; in the Shoot tab's settings on the camera phone, mirrored on the
  remote. Saved on its own, **not in configurations** (like "Save photos on": it is about the files, not how the
  camera shoots). Proposal; the operator may prefer it inside configurations.
- When it is off, nothing DigiScope-specific is written (the camera's own EXIF stays as today).
- One line in the README: the record travels with the photo when you share it; turn the setting off before
  sharing if the framing names say where you were. **This setting writes no location**; location and direction
  have their own switch since 2026-12-13 (Design/Capture-Location-And-Direction.md).

## 5. Logging and tests

- **Logged** per saved item: "setup recorded: N fields, caption X chars, kind (HEIC/adjusted/stack/RAW/video)",
  or why not (setting off, DNG not writable, encoder failure). A failure never blocks saving the photo; it is
  shown on screen once ("Setup not recorded in this photo: …") and logged.
- **Mac test**: stamp and read back every field for HEIC, adjusted, stacked and video files; caption length limit.
- **Device test** (Release): one photo of each kind with the record read back from the library copy (byte diff as
  above); Photos > Info screenshot; setting off = no DigiScope fields.

## 6. Open questions for the operator

1. Strike or add fields in section 2 (e.g. drop battery/thermal from the record; add the scope's eyepiece/magnification if it isn't a framing field).
2. Caption content: is the example the right length and order?
3. Setting on by default, outside configurations: agreed?
4. RAW: if DNG can't carry it, is a record in the HEIC partner enough?
5. Namespace URI in section 2a: fine to fix it on the project's GitHub address?
