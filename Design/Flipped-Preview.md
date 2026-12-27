# Flip picture (plan E13): flipped and mirrored picture for star diagonals and refractors

**File:** Design/Flipped-Preview.md
**Description:** How justScope flips the live picture, the frames it measures and the photos together, so a star diagonal or a refractor's view and the phone agree. The operator chose option (a), "flip where the picture leaves the camera", on 2026-12-27.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
**Created:** 2026-12-27
**Last Updated:** 2026-12-27
**Last Updated By:** iphonescope lead-f11abb flippreview fork

## The setting

**Where:** ⋯ → Screen and power → **Flip picture** (Czech: **Otočit obraz**). It's the camera phone's own setting, kept between launches.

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
- **A picture point to a camera point** (`LoupeArea.devicePoint`): it un-flips first. It's used by loupe taps and by the remote's taps. Focus and exposure points are the camera's own, and are never flipped.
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

CameraX mirrors only the preview and video, not image capture or analysis, so Android flips at its own single sources:

| Output | How | Cost |
|---|---|---|
| **Live preview** | A scale transform on the `PreviewView` (scaleX / scaleY −1) | Zero per frame |
| **Analysis frames** (ring, peaking, motion, tips, browser remote) | The luma copy is taken flipped: the index mapping is reversed during the copy the analyser already makes | Close to zero (same copy, different index order) |
| **Photos** | The EXIF orientation tag is composed with the flip (`ExifInterface`) | Zero pixel cost |

Taps on the preview un-flip before the focus point is set. The eyepiece hint picks its turn the same way as on the iPhone.

## Checks

- **Mac:** `Tools/FlipMode/FlipModeCheck` covers, in all four modes:
  - points round-trip;
  - a tap reaches the camera's own point;
  - an overlay from the frames lands on the preview's feature;
  - the live-frame connection equals R⁻¹FR;
  - all eight EXIF orientations compose correctly;
  - drift direction;
  - the hint's side and turn.
- **Android:** `FlipModeTest` with the same cases, plus the flipped luma copy.

## Needs a real-scope check (star diagonal on the operator's scope)

1. **Preview and eyepiece agree:** with Mirror on, the phone's picture matches the view through the diagonal (left is left).
2. **The ring hint:** with Mirror on and the black edge on the left of the screen, does a clockwise turn fix it?
3. **Taps:** tap a star off-centre. The focus box and the focus land on that star, with and without the loupe.
4. **The drift arrow** points the way the star drifts on screen.
5. **Saved photos** (Single, Stack, Lucky) open flipped the same way in Photos, and RAW does too.
6. **The remote's picture** matches the camera's screen.
7. **The log:** the "flip: live frames … by the camera pipeline" line shows nothing NOT supported. Turned round costs no extra dropped frames (compare the load line with Off).
