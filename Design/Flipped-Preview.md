# Flip picture (plan E13): flipped and mirrored picture for star diagonals and refractors

**File:** Design/Flipped-Preview.md
**Description:** How justScope flips the live picture, the frames it measures and the photos together, so a star diagonal or a refractor's view and the phone agree. The operator chose option (a), "flip where the picture leaves the camera", on 2026-12-27.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Last Updated By:** iphonescope lead-f11abb flippreview fork

## The setting

**Where:** ⋯ → Screen and power → Picture aids → **Flip picture** (Czech: **Otočit obraz**). It's the camera phone's own setting, kept between launches.

**The four choices:**

| Choice | Czech | What it does | For |
|---|---|---|---|
| **Off** | Vypnuto | The picture as the camera sees it | — |
| **Mirror (left–right)** | Zrcadlit (vlevo–vpravo) | Swaps left and right | Star diagonal (mirror diagonal) |
| **Upside down** | Vzhůru nohama | Swaps top and bottom | Some erecting setups |
| **Turned round** | Otočit o půl otáčky | Half a turn: swaps both | Refractor or reflector without a diagonal |

**Saved photos follow the setting,** so what was framed is what is saved. There is **no "save the original" option:**
- The flip changes only the photo's orientation tag. The pixels are the camera's own, so any photo editor can undo it in one step (Rotate/Flip), and nothing is lost.
- One fewer setting keeps it simple.

## Where the flip is applied: once, at each place the picture leaves the camera

### iPhone, iPad, Mac (`DigiScope/FlipMode.swift`)

| Output | How | Cost |
|---|---|---|
| **Live preview** (camera screen, mounting screen) | A transform on the preview view (scale −1 on the axis). The camera's own point conversion keeps working, because a tap's location in the view comes back through the transform. | Zero per frame (Core Animation compositing) |
| **Live frames:** analysis, ring, peaking, loupe, tips, drift arrow, remote picture, Lucky, video | The video data output connection's own `isVideoMirrored` and `videoRotationAngle`. The frames are landscape, so a portrait flip F is R⁻¹FR on the frame: Mirror = mirrored + 180°; Upside down = mirrored; Turned round = 180°. At 0° and 180°, mirroring is the frame's own left–right, so there's no rotate-then-mirror ambiguity. | Done by the camera pipeline. Mirroring is close to free. The 180° turn is a buffer rotation inside AVFoundation: to be measured on a device. |
| **Photos** (Single, Burst, Stack, dark frames, RAW) | The EXIF orientation is composed with the flip in the camera's own file writer (`AVCapturePhotoFileDataRepresentationCustomizer`). There is no re-encode. | Zero pixel cost |

The photo output connection isn't mirrored. Mirroring a connection that is also turned 90° (portrait photos) has an order that isn't documented. The orientation tag has exact, documented meaning, and costs nothing.

**What needed changing:**
- **A picture point to a camera point** (`LoupeArea.devicePoint`): it un-flips first. It's used by loupe taps and, on the camera phone, by the remote's taps and holds (`CameraModel.handle` `.focusAt` / `.lockAEAFAt`, which until review E13 2026-12-27 used the plain quarter turn and focused the opposite side). Focus and exposure points are the camera's own, and are never flipped.
- **The camera phone's own tap and hold** (`CameraPreview`): the camera point comes from the preview's un-flipped coordinates, and the focus box is drawn where the finger is (the host view's coordinates).
- **Dark frames** are kept in the camera's own orientation: the shots' flip is undone before the master is made, and `darkForStack()` gives the master the current flip before it is subtracted (`FlipMode.applied(to:)`, a transform with no pixel work of its own). A master then fits a stack taken with any flip.
- **No change mid-run:** `setFlipMode` refuses while recording video, taking photos or running Repeat (a stack, Lucky, dark frames or a timelapse would otherwise mix two flips; between Repeat shots the camera is not busy), with a message (English and Czech) and a log line.
- **Photos held landscape** (`FlipMode.forPhoto(captureAngle:)`): the live frames are flipped on the sensor's picture as the portrait preview shows it, while a photo's flip is composed in its own upright space after the horizon-level turn. At capture angles 0° and 180° the photo's left–right is the portrait picture's top–bottom, so Mirror and Upside down trade places for the photo (and for the dark-frame master); Turned round is unchanged. Before review E13 (2026-12-27) such photos came out turned 180° from Lucky, video and the preview.
- **The Fit to eyepiece hint** (`ControlPanel.ringHint`): it names the side of the black edge **as shown**, because the ring is measured on the flipped frames. It picks the **turn on the unflipped picture**, because turning the phone moves the real image (clockwise moves it right, measured 2026-12-25). Mirror and Turned round therefore swap clockwise and anticlockwise, and the new texts are "Black on the left: … clockwise" and "Black on the right: … anticlockwise". The camera sends its mode in `EyepieceRingInfo.flip`, so a remote picks the same turn. A camera without the field means Off.

**Unchanged, because it reads the flipped frames and agrees by construction:**
- ring detection and metering inside the circle;
- peaking and exposure warnings;
- the grid;
- the loupe picture;
- the drift arrow;
- tips;
- Lucky and Stack alignment;
- the remote's picture;
- video.

**Logged:**
- the mode change (old → new, who asked);
- the preview transform;
- the live-frame connection path: mirrored, the rotation, and anything the camera doesn't support. Unsupported is logged as an error: the preview and photos would flip while the frames don't.
- each photo's orientation change.

### Android (`FlipMode.kt`)

Camera2 mirrors no capture, so Android flips where the picture is shown or saved, and its analysis frames stay the camera's own (as built in `78f2d51`):

| Output | How | Cost |
|---|---|---|
| **Live preview and overlays** | One `graphicsLayer` scale (−1 on the flipped axis) on the preview and on the overlay canvas; taps come back through it. The loupe's mini-map takes the same flip | Zero per frame |
| **Analysis frames** (ring, peaking, motion, tips) | Unflipped; the ring hint and the drift arrow are mapped to the side shown | None |
| **Photos and RAW** | The EXIF orientation tag is composed with the flip (`ExifInterface`, `DngCreator.setOrientation`) | Zero pixel cost |
| **Browser remote** | CSS scale on the picture, overlay and mini-map; taps un-flipped in the page | None |
| **Review, edit, thumbnails, timelapse** | One helper honours all eight EXIF orientations, mirrored ones included (`ReviewLoader.orientationMatrix`); an edit is saved as upright pixels with orientation 1 | One matrix per decode |

Android video is not flipped (MediaRecorder takes a rotation hint only); the iPhone's video is. Dark frames are decoded without the EXIF tag, so the master is in the camera's own orientation, as on the iPhone.

## Checks

- **Mac:** `Tools/FlipMode/FlipModeCheck` covers, in all four modes:
  - points round-trip;
  - a tap reaches the camera's own point;
  - an overlay from the frames lands on the preview's feature;
  - the live-frame connection equals R⁻¹FR;
  - all eight EXIF orientations compose correctly;
  - drift direction;
  - the hint's side and turn.
- **Mac, added after review E13 (2026-12-27):** a remote tap on a star focuses on that star in every mode; the image flip moves a hot pixel to its mirrored place and undoes itself; a dark master taken with any flip lines up with a stack taken with any flip (16 pairs); the logged ring hint names the screen's turn.
- **Android:** `FlipModeTest` with the same cases plus the loupe mini-map; `ReviewModelTest` checks all eight EXIF orientations against their definition and the 100 % view's region for each.

## Needs a real-scope check (star diagonal on the operator's scope)

1. **Preview and eyepiece agree:** with Mirror on, the phone's picture matches the view through the diagonal (left is left).
2. **The ring hint:** with Mirror on and the black edge on the left of the screen, does a clockwise turn fix it?
3. **Taps:** tap a star off-centre. The focus box and the focus land on that star, with and without the loupe.
4. **The drift arrow** points the way the star drifts on screen.
5. **Saved photos** (Single, Stack, Lucky) open flipped the same way in Photos, and RAW does too.
6. **The remote's picture** matches the camera's screen.
7. **The log:** the "flip: live frames … by the camera pipeline" line shows nothing NOT supported.
8. **Load and battery, iPhone 12 and iPhone 13 (to be measured; the coordinator schedules it):** Mirror adds `isVideoMirrored` plus a 180° buffer rotation to every live frame, and Turned round the 180° rotation. Compare dropped frames, the load line and battery drain over 10 minutes against Off. If the rotation costs measurably, the fallback is to flip the analysis copy and the remote picture in the app instead of in the pipeline.
9. **Held landscape:** a Single photo in Mirror and Upside down at capture angles 0° and 180° opens the same way round as a Lucky photo taken the same way.
