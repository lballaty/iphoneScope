# RAW and High-Resolution Photos (J15 + E7)

**File:** Design/RAW-And-High-Resolution.md
**Description:** RAW beyond Single 1× (Burst, Stack, zoomed shots, Repeat), Apple ProRAW, 48 MP photos and Android's maximum-resolution mode: what each phone can do, the rules both apps follow, the logging, and the decisions made overnight for the operator to review.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
**Created:** 2026-12-30
**Last Updated:** 2027-01-01
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 log privacy: the [PHOTO_SAVED] name shows the session as ‹session›)

## 1. Capability matrix (from Design/Research-Camera-Modes-And-Newest-Phones.md)

| Phone | Bayer RAW (DNG) | Apple ProRAW | Largest photo | What justScope offers |
|---|---|---|---|---|
| iPhone 12, 13 (operator's test phones) | Yes, main camera in Scope; not on No scope's lens-switching camera | No | 12 MP | RAW in Single, Repeat and Burst; a zoomed Single gets the whole sensor's RAW; Stack gets a 16-bit TIFF. No kind choice, no Full resolution (both hidden). |
| iPhone 12 Pro, 13 Pro | Yes | Yes (12 MP) | 12 MP | As above, plus **RAW kind: Bayer / ProRAW**. ProRAW works zoomed and in No scope. |
| iPhone 14 Pro and later Pro, every iPhone 15 and later, 17, Air, 18 Pro | Yes (12 MP binned on the 48 MP sensor) | Pro models only (up to 48 MP) | 48 MP (24 MP only through deferred delivery) | As above, plus **Full resolution (48 MP)** for Single photos: a size choice in No scope, a switch with "adds size, not detail" in Scope. |
| Android with RAW (hardware level 3) | Yes, `RAW_SENSOR`, always the whole sensor | n/a | The camera's largest JPEG | RAW in Single, Repeat and Burst (up to 10), zoomed Single in Scope too (same capture); Stack, long stack and Long exposure get a 16-bit TIFF. |
| Android declaring `ULTRA_HIGH_RESOLUTION_SENSOR` (Android 12+) | Also a maximum-resolution RAW (not used) | n/a | e.g. 50 MP | **Full resolution** for Single photos at 1× (section 6): size choice in No scope, switch with the note in Scope; that capture carries no RAW. |

Facts used (Apple's `AVCapturePhotoOutput.h`, iOS SDK on this Mac): Bayer RAW needs `photoQualityPrioritization` speed and `videoZoomFactor` 1.0; Apple ProRAW has neither rule; enabling ProRAW (`isAppleProRAWEnabled`, only where `isAppleProRAWSupported`) adds its formats after the Bayer ones; 24 MP (5712 × 4284) "is only serviced as 24MP via deferred photo delivery"; per-photo `maxPhotoDimensions` must be one of the format's `supportedMaxPhotoDimensions` and not above the output's. Android: `SCALER_CROP_REGION` says RAW streams "are not croppable" (the crop is applied after the RAW-to-colour conversion), so a Scope zoom on the main lens never crops the DNG.

## 2. Rules (one source each platform: `DigiScope/RawAndResolution.swift`, `android/.../RawAndResolution.kt`)

- **Kind:** the person's choice where the camera has it, else the kind it has. The choice is shown only where both exist.
- **Single and Repeat:** RAW in the same capture at 1×; ProRAW at any zoom. **Zoomed with Bayer (iPhone, Scope):** the photo is taken as now, then the camera's zoom is set to 1 for one RAW capture of the whole sensor (its processed partner is dropped) and put back as soon as it is delivered (the live picture shows 1× for a moment; the shutter is held until then, so no photo is ever taken at the wrong zoom). The screen says "Saved photo + RAW of the whole sensor (1×)". Not on No scope's lens-switching camera, where 1× on the device can be another lens: photo without RAW, as before. Android: the RAW of the same capture is already the whole sensor.
- **Burst:** RAW in every frame up to 10 frames, kept with the frames that are kept. Over 10 frames, or zoomed with Bayer, the burst is taken without RAW and the screen says why. RAW frames never overlap, so a RAW burst is slower (the log's rate line shows it).
- **Stack (12 frames and long stack, including the slow shutter's Long exposure in Single, which runs the long stack):** with RAW on, the combined result is also saved as a **16-bit TIFF** (`<photo name>_16bit`), its own Photos/gallery item, whole (no aspect-ratio crop, like RAW). The frames' RAW is not kept.
- **Lucky and Video:** no RAW (live picture).
- **Storage:** RAW, Full resolution and the TIFF are refused when writing them would leave under 1 GB free (estimates: Bayer 2 bytes a pixel, ProRAW 2.1, TIFF 6, a Full HEIC 0.5). The shot is still taken, without the large file, and the screen says "storage low". `-diagFakeStorageMB` tests it.
- **Full resolution:** Standard is the largest size up to 13 MP; Full is the largest size when at least 1.5 times Standard. It applies to Single photos only (Burst and Stack hold many frames in memory). Kept per Scope mode.

## 3. Logging (always on)

- `[RAW_PLAN]` per shot: `raw plan [RAW_PLAN] shot=single zoom=2.06: Bayer RAW of the whole sensor at 1x right after the photo (zoomed in)`, and `raw formats [RAW_PLAN] at start: Bayer …, ProRAW none (supported false, enabled false)` per camera.
- `[PHOTO_SAVED]` per saved item: `photo saved [PHOTO_SAVED] name=… photo=HEIC 4032x3024 2.1 MB raw=Bayer DNG 4032x3024 11.8 MB (whole sensor at 1x, …)` (header reads only, no decoding). The name shows the session part as `‹session›` (`PhotoNamePattern.logText`, as the "photo name:" line; checked by RawRulesCheck and the PhotoNameLogs scan). Android writes it in `photo.saved` (photo) and `raw.saved` (DNG), which are separate gallery items there.
- `[PHOTO_RESOLUTION]` at start, after a camera change and on a change of the choice; Full refusals for storage.
- The whole-sensor RAW: the zoom change, `zoom put back to 2.06x after N ms`, its size, failure or 15 s give-up.

## 4. Decisions made overnight (for the operator to review)

1. **Stack result as 16-bit TIFF, not DNG.** ImageIO cannot write DNG, and a DNG of a processed, averaged picture would be a "Linear DNG" with none of RAW's advantages. The TIFF keeps the precision averaging adds (about log2(N)/2 bits) for stretching star fields. Keeping each frame's RAW was rejected: 12 to 300 DNGs per stack, and the stack is made from the processed frames anyway. Android's TIFF is written from the linear sums before picture adjustments and uncompressed (~6 bytes a pixel); the iPhone's after the adjustments, LZW.
2. **Zoomed Bayer RAW is a second capture at 1×, RAW kept** (a RAW-only request gave a RAW the file writer could not write on the iPhone 12, so a small processed partner is asked and dropped; the RAW is asked 0.3 s after the zoom change so the frames are at 1×, and the zoom goes back only after delivery, as iOS asks not to change zoom during a RAW capture; measured on the iPhone 12: zoom back after about 260 ms of 1× in the live picture) (not the photo itself at 1× cropped by the app): the photo keeps Apple's full processing and exact framing; the RAW is the honest whole sensor. Cost: a short 1× flash in the live picture and about 0.3–1 s more before the next press.
3. **24 MP not offered** (deferred delivery only). Standard (12 MP) is now the default size: before this change the app asked every photo for the output's largest size, so a 48 MP iPhone took 48 MP photos in every mode, Burst and Stack included.
4. **The RAW kind and the resolution are phone settings**, not part of configurations (they depend on the phone's hardware, like the grid).
5. **Burst RAW on Android**: built in build 13 (section 6.1). (Was: taken without RAW, `raw.burst_not_built`.)
6. **Android maximum-resolution capture**: built in build 13 (section 6.3), untested on a real sensor (neither Android phone the operator has is known to declare `ULTRA_HIGH_RESOLUTION_SENSOR`: Pixel 8 Pro an open question in the research doc; Galaxy S21 FE 12 MP).
7. A Stack photo's name in Photos now matches the name in its setup record (the save used to take a new number).

## 6. Android gaps closed in build 13 (worker `android-rawgaps`, 2026-12-31)

Rules in `RawAndResolution.kt` (`BurstRawRule`, `FullResolutionRule`), JVM-tested in `RawAndResolutionTest` (13 tests, 7 new); capture in `CameraController.kt`.

### 6.1 Burst RAW

- The shared plan decides (`RawPlanRule.plan`, unchanged): RAW in every frame of a burst of up to 10, at 1× (a zoomed burst and a burst of 11 or more go without, and the screen says why in the iPhone's words: "Burst without RAW: RAW in bursts of up to 10 photos", "… RAW needs 1× zoom in Burst", "… storage low"). High-speed burst (live frames) takes no RAW.
- **Same session, same capture**: each burst request targets the JPEG and the `RAW_SENSOR` reader, which are in the session only where `isSessionConfigurationSupported` confirmed preview + analysis + JPEG + RAW (unchanged rule; otherwise RAW is off on that camera, as before).
- **Memory**: the RAW reader now has `BurstRawRule.readerImages` slots (as many 2-byte-a-pixel frames as fit 200 MB, 2 to 10: 8 for 12 MP, 2 for 50 MP). An ImageReader allocates an image only when the camera fills it, so a Single still uses one. Each RAW is paired on the camera thread with its capture result by `SENSOR_TIMESTAMP` (the JPEG's and the RAW's `Image.getTimestamp` are the same value), written by `DngCreator` to the app's cache on a RAW writer thread, and its image released at once, so the reader never holds more than the frames still being written. A RAW the camera could not deliver (`onCaptureBufferLost`) is logged (`raw.burst_lost`) and that photo goes without.
- **Storage**: refused when the burst's DNGs (frames × ~2 bytes a pixel, all written before the ranking) would leave under 1 GB free; the burst is then taken without RAW and says "storage low".
- **Kept photos only**: after ranking, each kept photo's DNG is copied into the gallery under the photo's own name (`RawSaver.publish`), with a `[PHOTO_SAVED]` line each (`raw.saved`, burst frame number), and the unkept frames' DNGs are deleted; one summary line `raw burst [RAW_PLAN] <name>: N kept, M with RAW, … unkept RAW removed`. A photo whose RAW has no timestamp match goes without rather than with a neighbour's (pairing by order only when no timestamp matches at all and every RAW arrived). The burst's save waits at most 15 s for the DNG writes.
- Decision: **a zoomed burst in Scope goes without RAW** although Android's RAW is always the whole sensor, to keep the one shared rule and words (the iPhone cannot); revisit if the operator wants the Android burst to carry the whole-sensor RAW zoomed.

### 6.2 Long stack and Long exposure 16-bit TIFF

The long stack (Stack with more than 12 frames) and the slow shutter's Long exposure (a Single past the camera's longest shutter, which runs the long stack) now save `<photo name>_16bit.tif` with RAW on, as the iPhone: the existing `StackTiff` writer, fed from the long stack's running mean (`RunningMean.linearSample`, linear light, before the 8-bit photo and its adjustments), sRGB-encoded, uncompressed (~6 bytes a pixel), orientation tag from the first frame with Flip picture composed in. Decided at the press with the 1 GB storage guard (`[RAW_PLAN]` line `shot=longStack`); saved as `stack.tiff_saved` (kind "long stack" / "long exposure"); a failure never touches the photo.

### 6.3 Full resolution

- **Offered** (`FullResolutionRule.offered`): Android 12+, `REQUEST_AVAILABLE_CAPABILITIES_ULTRA_HIGH_RESOLUTION_SENSOR`, a JPEG size in `SCALER_STREAM_CONFIGURATION_MAP_MAXIMUM_RESOLUTION` (4:3 preferred) at least 1.5 × Standard (the shared `ResolutionRule.full`). Hidden elsewhere.
- **UI** (Shoot → More…, Single only, exactly as the iPhone): No scope "Resolution [Standard (12 MP)] [Full (50 MP)]" with "Single photos. Full resolution makes larger files and saves more slowly."; Scope a "Full resolution (50 MP)" switch with "Through a scope this adds size, not detail: the eyepiece limits what the sensor can record." Kept per Scope mode (`photoResolution.scope` / `.noScope`), a phone setting. Android shows each note only while Full is chosen (layout matrix 2026-12-31: always shown, the note pushed Bracketing under the card's footer at 320 dp in English and Czech; with it hidden while Standard, AND-CARD-SHOOT-MORE-FULL-NOSCOPE / -SCOPE PASS at 320 dp EN/CS).
- **Session**: the maximum-resolution JPEG reader (`OutputConfiguration.addSensorPixelModeUsed(SENSOR_PIXEL_MODE_MAXIMUM_RESOLUTION)`) is in the session only while Full could be used (Single, Full chosen, offered, not recording), beside preview + analysis + JPEG + RAW; if the camera refuses five streams, without the RAW stream; if it refuses that too, no Full on that camera until the app restarts (`photo.resolution_refused`), photos at Standard. Changing the choice, the shooting mode or the Scope mode re-configures the session when the camera is idle.
- **Capture** (`FullResolutionRule.decide`): a Single at 1× with Full chosen, the stream in the session and storage allowing (0.5 byte a pixel estimate, 1 GB reserve) is one request in `SENSOR_PIXEL_MODE_MAXIMUM_RESOLUTION` targeting only the maximum-resolution stream (Camera2: such a request may target only streams configured for that mode), no zero shutter lag, focus and metering regions moved into `SENSOR_INFO_ACTIVE_ARRAY_SIZE_MAXIMUM_RESOLUTION` coordinates. Otherwise Standard, with the reason logged: zoomed (Full needs 1×), bracketing, Long exposure, stream refused, storage low ("Storage low – photo taken at standard resolution").
- **Logged**: `[PHOTO_RESOLUTION]` per press (`photo.resolution_shot`: "Full 8160x6144 …" or "Standard 4080x3072 (why)"), at open (with `fullStream=in session|no`), on a change and after a mode switch; `photo.saved` carries `resolution=full|standard` and its `[PHOTO_SAVED]` line the pixel size and bytes; `PHOTO_QUALITY` shows the Full size.
- Decisions: **(a) no RAW in a Full capture** (a maximum-resolution request cannot also target the default-mode RAW stream; the maximum-resolution RAW would need DngCreator with the maximum-resolution colour and CFA data, which could not be tested): with RAW on the screen says "Saved photo at full resolution – no RAW". **(b) Full at 1× only** (a zoom ratio or crop in maximum-resolution mode is not guaranteed by Camera2; a zoomed Full photo would add nothing through a scope anyway). **(c) Memory**: the app adjusts, crops or zooms a Full photo only when a decode, its rotated copy and one pixel array fit 60 % of the heap (`processInApp`; a 50 MP photo needs ~600 MB); otherwise it is saved as the camera made it, logged (`photo.resolution_as_made`), never an out-of-memory failure.
- Testing without such a sensor: the debug launch switch `diagFakeFullResolution` shows the choice (as a 50 MP sensor would) for the layout matrix (`AND-CARD-SHOOT-MORE-FULL-NOSCOPE` / `-SCOPE`); the capture then logs "the camera refused the maximum-resolution stream" and takes Standard.

### 6.4 Still quality check (`PhotoQuality.plan`)

Checked what each still asks the camera for. All stills use `TEMPLATE_STILL_CAPTURE` (so `CONTROL_CAPTURE_INTENT_STILL_CAPTURE`), logged in every `PHOTO_QUALITY` line (template, nr, edge, zsl). Changes, each with its reason:
- **Scope Single without fast shutter**: now `NOISE_REDUCTION_MODE_HIGH_QUALITY` and `EDGE_MODE_HIGH_QUALITY` set explicitly where offered (was the template's own). Reason: the template's defaults are a recommendation to camera makers, not a rule, and the iPhone asks `.quality` for every Single without fast shutter in both modes. Zero shutter lag kept in Scope (through a scope the frame from the press is the one before the press shakes the mount) and JPEG 95, so the shutter delay is unchanged.
- **Burst frames (both modes)**: now `FAST` noise reduction and sharpening ("speed"), as the iPhone's Burst frames (`.speed`): frames follow each other sooner and the sharpest is chosen from the sensor's detail.
- Unchanged: No scope Single (HIGH_QUALITY, no zero shutter lag, JPEG 100), fast shutter (FAST), 12-frame Stack (the template's: averaging removes the grain, strong per-frame noise reduction would smear detail before it is averaged), long stack and Long exposure frames (FAST, unchanged), live-frame modes.

## 5. Testing

- Mac: `Tools/RawCapture/RawRulesCheck` (rules, sizes, log lines, source scan) and `Tools/RawCapture/StackTIFFCheck` (ImageIO round trip: 16 bits, size, LZW, EXIF), in `Tools/run-mac-checks.sh`.
- Android JVM: `RawAndResolutionTest` (rules port, sRGB 16-bit encoding of the TIFF samples).
- Device: `Tools/DeviceTests/rawcapture.sh` on the iPhone 12: Single 1×, Single 2× (whole sensor, zoom put back), Burst, Stack (TIFF), and the gating lines (ProRAW none, Full not offered).
- **Untested, pending a newer phone (decision A in the release plan):** real ProRAW capture and 48 MP capture (neither test iPhone has them); their choices were checked for layout on the iPhone 17 Pro simulator with `-diagFakeProRAW YES -diagFake48MP YES`. Android Stack TIFF and Scope-zoomed RAW: JVM only (no Android phone was attached). Build 13 Android Burst RAW, long-stack / Long exposure TIFF and Full resolution: JVM rules plus an emulator run (section 6, the emulator's camera has no RAW and no maximum-resolution mode, so the DNG and Full captures themselves wait for a phone).
