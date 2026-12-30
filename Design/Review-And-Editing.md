# Review and editing (Build 6)

**File:** Design/Review-And-Editing.md
**Description:** What the Build 6 review and editing module does and how it is built, the Mac Catalyst trial, and the open-source licence check (research only, nothing adopted).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
**Created:** 2026-12-14
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 Review video frames): section "Videos in Review (build 13, E11)"

The plan and the operator's decisions are in `Design/Development-Plan.md`, section "Build 6: Review and editing in the app". This note records what the branch `feat/build6review` built and what was found along the way.

## Mac Catalyst trial (Part 1)

- The whole app compiles for Mac Catalyst ("Optimize for Mac") in both Debug and Release, with the same warnings as the iOS build. The product is a universal app (Apple silicon and Intel) for macOS 15 and later.
- **Found:** with "Optimize for Mac" the device reports itself as a Mac, not an iPad. Without a guard, the Mac would have opened the camera screen on its webcam. The Mac now shows the review module only: no camera role and no camera prompt (`DigiScope/Review/ReviewEntry.swift`). It also never starts the link, because the link only starts from the camera and remote screens.
- **Bundle id:** the same as iOS (lead decision, 2026-12-14), which keeps one universal-purchase App Store record possible.
- **Mac-only entitlements:** `Config/DigiScope-MacCatalyst.entitlements`, used only by the Mac build (`CODE_SIGN_ENTITLEMENTS[sdk=macosx*]`). It holds App Sandbox, Photos library, and network client/server for the later link.
- **Info.plist:** `NSPhotoLibraryUsageDescription` (read/write, needed for review on every platform) and the category Photography.
- **Not yet done:** a signed Mac run. This Mac first has to be registered for development, which is an operator step.

## The module (Part 2)

All code is in `DigiScope/Review/`. It is not yet wired to the shutter's photo icon or to "Save photos on"; that waits for the Build 5 Assist merge. Today it opens:
- on a Mac, as the whole app;
- in UI tests, with the launch argument `-diagReviewModule YES`, plus `-diagReviewFrame 320x693` to pin the screen to a Display Zoom iPhone 12.

| File | What it does |
|---|---|
| `PhotoEditPipeline.swift` | The edits as one Codable value and one Core Image pipeline. Order: colour fringe, scope vignette, noise reduction, exposure, white balance, haze (the camera's own `HazeFilter`), straighten, crop, sharpening. Core Image only. |
| `ReviewRenderer.swift` | Renders an edit at full size and keeps the photo's whole metadata: setup record (XMP), caption, GPS and camera data. The saved pixels are upright, so orientation is set to 1 and the pixel size is updated. |
| `ReviewPhotoLibrary.swift` | PhotoKit: read/write access; the three sources (photos from the last 24 h, the album named "justScope", the whole library); loading fitted or at 100 %; flag (Photos' Favourite); reject (kept by the app); delete through PhotoKit, so the system asks to confirm; the setup record and location already in a photo; save and revert. |
| `ReviewRootView.swift`, `ReviewPhotoView.swift`, `ReviewEditView.swift` | The browser grid, a single photo (fit or 100 %, previous/next, flag, reject, info, delete), compare two photos (side by side, or stacked on a tall screen), and the editor with a live preview. |
| `ReviewEntry.swift` | The Mac and test entry points. |

**Non-destructive edits.** Each edit is saved as a PhotoKit content-editing output with adjustment data: format `com.liborballaty.digiscope.review-edit`, version 1, the edits as JSON. As a result:
- Photos shows the photo as edited and can revert it.
- The app reopens its own edit from the original, with the same slider values.
- If a photo carries Photos' own edits, the app's settings apply on top of them, and the editor says so.
- "Revert to Original" removes every edit.

**Decisions made in the code (open for the lead or operator):**
- Flag uses Photos' Favourite, so it shows in Photos and on other devices.
- Reject is kept by the app (Photos has no reject state), with "Delete rejected" in the browser's menu.
- "Recent" means taken in the last 24 hours.
- The app does not create an album today, so "justScope album" means an album with that title, if the user has one.

**Measured while building:** Core Image's noise reduction with its own sharpening at 0.4 cancelled the smoothing (noise 0.030 → 0.029). Its sharpening is now off (0.030 → 0.008, edges kept), and sharpening is a separate edit.

### Logging (always on, "review: …")

- **Access:** `photos access <before> -> <after>`.
- **Open:** `open <source>: N photo(s), newest taken S s ago, access …, T ms`. The "newest taken" value is the hook for the later "a photo just taken must already be there" check, once "Save photos on" is wired.
- **Load:** `load <ref> fitted|100 %: W x H px of W x H, T ms`, or `… FAILED: <domain> <code> <message>, in iCloud only: …`.
- **Info:** `info <ref>: setup record N field(s), location present|none, edited …`.
- **Actions:** flag, reject, delete (done, cancelled by user, or FAILED with the error), compare.
- **Editing:** `edit open <ref>: <edits>`, `save <ref>: <edits>, heic|jpeg N bytes, T ms`, revert, and every failure with its error.
- **Self-check:** after each save the adjustment data is read back. `save check … matches` on success; `log self-check: save check …` at error level on any mismatch.

### Tests

- **Mac:** `Tools/ReviewMeasurements/EditPipelineCheck` (build line in its header). Synthetic images go in with known adjustments, and the expected pixels must come out:
  - no edits gives identical pixels;
  - ±1 EV doubles or halves linear light;
  - warmer and cooler white balance, and tint, move in the right direction;
  - a known vignette comes out flat, with the centre unchanged;
  - a known lateral fringe lands back on green (offset 1.25 px before, under 0.15 px after);
  - crop returns the exact region;
  - straighten levels a 4° line and fills the frame;
  - sharpening overshoots an edge and leaves flat areas alone;
  - noise reduction lowers noise and keeps edges;
  - haze lowers the veil;
  - the JSON round trip keeps every field;
  - the saved file keeps the setup record and is upright at the cropped size, also from a sideways camera HEIC.
- **Simulator:** `Tools/ReviewMeasurements/review-ui-simulator.sh`. It creates disposable iPhone 16e and iPad (A16) simulators, adds the synthetic photos from `MakeTestPhotos`, grants Photos access, runs `DigiScopeUITests/ReviewModuleTests` and deletes the simulators afterwards. The tests cover:
  - browse, 100 %, flag/unflag, reject/keep, next/previous, and info with the setup record and location;
  - edit exposure → save → reopen with the same value → Edited: Yes → revert → back to 0;
  - compare two photos (stacked on a phone, no overlap, 100 %);
  - delete through the system confirmation.

  On the iPhone the screen is pinned to 320 × 693 pt, and every control used must lie inside that frame.
- **Results, 2026-12-14:** two consecutive runs on fresh simulators (iOS 26.3), all simulators deleted afterwards:
  - iPhone 16e pinned to 320 × 693 pt: 4 of 4 tests pass, twice.
  - iPad (A16): 4 of 4 tests pass, twice.
  - The app logs, kept by the runner, hold no review error lines. Every save logged `save check … matches`.
  - The existing `SimulatorCompatibilityTests` (camera and remote) still pass, 3 of 3.
- **Found by these tests and fixed:**
  - Grid thumbnails filled beyond their square, so a cell's touch area spilled into its neighbours (a cell 136 pt wide in a 92 pt column).
  - The editor opened full screen and was never laid out at 320 pt; it now opens inside the module's navigation.
- **Simulator facts, measured:**
  - On iOS 26, `simctl privacy grant photos` does not answer the full-access prompt; the tests tap "Allow Full Access" as a user would.
  - The simulator shows a comma decimal mark ("0,00 EV"), and the tests accept either mark.
- **Not covered yet:** a run on this Mac (it needs development signing), on physical devices (out of scope for this lane), and at large text sizes.

## Connected to the app (step 2, 2026-12-15)

Build 5 (`release/build5` at 8194fed) is merged in, so "Save photos on" is available.

**Where review opens.** The rules live in one place: `DigiScope/Review/ReviewRouting.swift`, Mac-tested by `Tools/ReviewMeasurements/ReviewRoutingCheck`.

| "Save photos on" | Camera phone: photo icon | Remote: photo icon |
|---|---|---|
| Camera phone | Opens review | Today's quick sharpness check, once a last photo exists; no icon before that |
| Remote | No icon | Opens review |
| Both | Opens review | Opens review |

- **Remote quick check (lead proposal, not yet confirmed):** when the remote's icon opens review, the module offers the quick check as a toolbar button. So the quick check stays in every mode. Turning `ReviewRouting.remoteKeepsQuickCheck` off removes it.
- **"Arriving" (lead proposal, not yet confirmed):** a photo still in transfer shows on the remote as an "Arriving" tile. Its first file starting to arrive adds the tile; saving it, or a failure, removes it. Turning `ReviewRouting.remoteShowsArriving` off removes the tiles.
- **Camera phone icon:** the camera phone gets a photos symbol in the slot that was already reserved next to the shutter, so the row keeps its layout at 320 pt. The module opens full screen with Done.

**"A photo just taken must already be there"** (`DigiScope/Review/JustTakenCheck.swift`). After each save on the camera phone, and after each save of a transferred photo on the remote, the new item is looked up by its identifier for up to 10 s.
- **Found:** `just-taken: <ref> in Photos on the <device>, N s after the shutter, M s after saving`. The shutter time is the photo's own EXIF time (with sub-seconds and offset), so both devices measure from the same moment.
- **Missing:** an error line `just-taken: <ref> NOT in Photos on the <device> …` and a red warning on the transfer line: "A photo just taken isn't in Photos on this device. Review would not show it."
- **Not checkable:** a device that has never opened review has add-only Photos access, so it cannot look the item up. It logs that the check was not possible, and why.
- The open module reloads when a just-taken photo arrives.

**Tests.**
- **Mac:** `ReviewRoutingCheck` covers every setting × device, the shutter time from EXIF, the verdict and the log lines.
- **Simulator:** `DigiScopeUITests/ReviewWiringTests`, run by `review-ui-simulator.sh` with the module tests. They cover:
  - the camera phone's icon per setting;
  - a seeded save through the app's own save path (`-diagJustTakenSeed`) that must appear in Recent with no warning;
  - the same save with `-diagJustTakenFakeMissing`, which must show the warning;
  - the remote's icon per setting, and two "Arriving" tiles (`-diagReviewArriving 2`).

## Open-source licence check (Part 3, research only)

Checked 2026-12-14 against each project's own repository (licence file and GitHub's licence detection, latest push, latest release, `Package.swift` platforms). **Nothing is adopted;** adoption needs lead approval.

| Project | Licence | Maintenance (2026-12-14) | iOS / Mac Catalyst | What it would replace here |
|---|---|---|---|---|
| **Brightroom** (FluidGroup) | MIT | Active: release 6.1.0 on 2026-10-27, pushed today | `Package.swift`: iOS 17, macOS 14. SwiftPM builds Catalyst against the iOS version unless one is declared, so Catalyst should build, but that is not yet verified. | A complete editor UI with crop, filters and masking on Core Image/Metal. It would replace `ReviewEditView` and the crop margins, **not** the pipeline: the scope corrections (fringe, vignette, haze) are ours either way. |
| **Mantis** (guoyingtao) | MIT | Active: v3.1.1 on 2026-10-23 | Declares iOS 17, **Mac Catalyst 17** and macOS 14 | A crop-and-rotate screen (free and fixed ratios, straighten dial). It would replace the four crop sliders and the straighten slider with direct handles. **Best fit if a crop UI is wanted.** |
| **TOCropViewController** (Tim Oliver) | MIT | Active: 3.3.0 on 2026-11-08 | iOS 12+ UIKit (Catalyst works with UIKit apps; not verified here) | Same role as Mantis; older UIKit design. |
| **OpenCV** | Apache-2.0 (since 4.5) | Very active | iOS framework (C++, needs an Objective-C++ bridge); Catalyst needs a custom build | Methods the app does not have: non-local-means denoise, lens/CA calibration from a target, feature-based alignment for stacks. Large (tens of MB) and a C++ bridge. **Not needed for Build 6.** Revisit for Astro if Core Image/Accelerate stacking falls short. |
| **LibRaw** | Dual LGPL-2.1 or CDDL-1.0 | Active | C/C++, builds for Apple platforms | RAW decoding. **Not needed:** Core Image's `CIRAWFilter` already decodes the iPhone's DNG and Apple ProRAW. CDDL is file-level copyleft, so shipping it is possible, but it carries obligations. |
| **libvips** | LGPL-2.1 | Very active | C library; App Store static linking with LGPL needs relinkable objects | Fast large-image processing. **Not suitable** (LGPL plus the App Store, and no gain over Core Image here). |
| **MetalPetal** | MIT | Stale: last push 2024-04-10 | iOS/macOS Metal | A GPU filter framework. Core Image already covers this. Not recommended (stale). |
| **GPUImage3** (Brad Larson) | BSD-3-Clause | Stale: last push 2024-07-25 | iOS/macOS Metal | As MetalPetal. Not recommended. |
| **darktable** | GPL-3.0 | Very active | Desktop only | **Reference for methods only:** colour-fringe ("defringe", "chromatic aberrations"), haze removal, vignette and denoise (profiled) modules. No code may be copied. |
| **RawTherapee** | GPL-3.0 | Active (pushed 2026-11-29) | Desktop only | **Reference for methods only:** CA auto-correction, capture sharpening (deconvolution), noise reduction. |
| **Siril** (free-astro, GitLab) | GPL-3.0 | Very active (2026-12-14) | Desktop only | **Reference for methods only:** astro stacking, registration, background extraction (for "re-stack or re-run Lucky" later in Build 6). |

**Why GPL is out.** GPL code conflicts with App Store distribution: the App Store's terms add restrictions the GPL forbids. So these projects are used only for reading methods and published algorithms; no code is translated from them.

**Recommendation:**
- Keep Core Image and PhotoKit as the foundation. They are on iPhone, iPad and Mac, the edits stay non-destructive, and every adjustment is Mac-tested.
- If a direct-manipulation crop is wanted, **Mantis (MIT, declares Mac Catalyst)** is the candidate to trial. Its MIT notice would go into the app's acknowledgements.
- Brightroom is worth a look only if the operator wants a full ready-made editor UI. It would still need our scope corrections added.

## Videos in Review (build 13, E11)

Release plan E11; the shared rules are in `Design/Video-Settings.md` ("Review", decision 6). iPhone, iPad and Mac.

**What the person sees.**
- The grid lists videos with the photos: justScope's videos in the justScope source, and every video in Recent and All photos. A video's thumbnail is its poster frame with a camera mark and its length ("0:05") bottom-left. VoiceOver reads "Video 3, …, 0:05".
- The filter's **Kind: Video** now finds every video, also one justScope did not take (no record, no justScope name).
- Tapping a video opens the **frame viewer** where a photo would open. Previous, next, flag, reject, info and delete stay in the bar below; 100 % and Edit are greyed out for a video.
  - The video opens paused on its first frame.
  - Controls: a scrubber that lands on exact frames, "Frame 12 of 150 · 0:00.37", one frame back ◀, play/pause, one frame forward ▶, and **Save this frame as a photo**.
  - Keys: Space plays or pauses; comma and full stop step one frame.
  - One surface with no inner scrolling. At 320 × 693 pt the picture takes the space left after the controls (about 170 pt) and the photo bar.
- Info on a video shows "Video", its size, its length and the setup record from the video's own metadata.

**How it works.**
- The pure part is `DigiScope/Review/VideoFrameRecord.swift` (Foundation, ImageIO and AVFoundation only). The screen and the player are in `ReviewVideoView.swift`. The PhotoKit part is in `ReviewPhotoLibrary.swift`.
- **Stepping.** Frame maths come from `VideoFrameStep`: frame n starts at n/fps, and a seek goes to (n + 0.5)/fps with zero tolerance.
  - A fast scrub keeps only the latest target, so seeks never queue up.
  - Pausing settles on the exact frame under the picture, so the picture, the text and a save always agree.
  - While playing, the frame text follows the picture at most 30 times a second.
- **Save this frame.** `AVAssetImageGenerator` reads the frame with zero tolerance before and after, the track's turn applied, at full size (`maximumSize = .zero`).
  - Measured on the Mac (VideoFrameCheck): with the default tolerance, frame 8 of an H.264 clip came back as frame 1, its keyframe. With zero tolerance every frame tried came back as itself.
  - The file is HEIC, or JPEG when HEIC can't be written. It is encoded with orientation 1, the caption and EXIF GPS, then the DigiScope XMP record is merged in without re-encoding (CaptureStamp's way).
  - The photo is saved through PhotoKit under a new justScope name (mode part `VideoFrame`) and filed in justScope's album the same way as every saved photo (`PhotoAlbums`).
- **The frame photo's record.** The video's QuickTime keys (`SetupRecord.quickTimeMetadata`) are read back and become the photo's caption, XMP fields and framing list.
  - The caption's last part, the video's name, is replaced by "Frame 12 of 150 at 0:00.37 from <video name>", followed by the photo's own name.
  - Fields added: `mode` = `VideoFrame` (Kind: Single in the filter), `photoName` (the new one), `sourceVideoName`, `sourceFrame`, `sourceFrameCount`, `sourceFrameSeconds` and `sourceVideoFPS`.
  - With "Record setup in photos" off, only the frame line and the source fields are written.
- **Location and date.** The photo gets the video's location (Photos item and EXIF GPS). Its date is the moment the frame shows (the video's start plus the frame's time), so it sorts beside its video.
- **Photo index.** justScope's videos are indexed from their QuickTime record (`ReviewPhotoIndex.readVideo`). Other videos are indexed from their name only, as other photos are.
- **Share.** The select bar's Share writes a video's own file.
- **Who sees videos.** Only the review screen lists them (`ReviewPhotoLibrary(includesVideos: true)`). The assistant connector and the shutter's last-photo hold still list photos only, because they act on photos.

**Logs (always on).**
- `review: open <source>: N photo(s), V video(s), …`
- `review: video open <ref>: 1080x1920, 30.00 fps, 5.03 s, 151 frames, setup record N field(s), location present|none, T ms`
- `review: video frame 12 of 150 · 0:00.37 (step +1 | step -1 | scrubber | paused)`, plus `… play from …` and `… played to the end: …`
- `review: frame saved <new ref>: 1080x1920 from video <ref> (frame 12 of 150 · 0:00.37, asked 0.3833 s, read 0.3667 s), heic N bytes, setup record N fields, location present|none, T ms`
- Self-check at error level when the saved frame's size differs from the video's upright size.
- Failures: `video <ref> file for <purpose> FAILED: <error>, in iCloud only: …`, `video open <ref> FAILED: …`, `frame save <ref>: HEIC not written (…); JPEG instead`, and `frame save <ref> FAILED, ref <code>: <error>; …`. The ref also appears on screen in "The frame couldn't be saved (log ref …)".

**Checks.**
- Mac: `Tools/ReviewMeasurements/VideoFrameCheck`, 73 gates. It writes a real 15-frame H.264 clip, turned 90° and carrying the setup record, in which each frame shows its number as black and white bands. It checks:
  - the texts;
  - the record read back from the metadata and from the file;
  - the frame photo's caption and fields, with Record setup on and off;
  - Kind: Video and Single in the filter;
  - the clip's facts;
  - that each frame tried is exactly itself, read inside its own time, upright and at full size;
  - that the saved HEIC and JPEG keep the caption, the record, GPS, the upright size and frame 8's pixels.
- Device (pending): open a justScope video and a library video. Step, scrub and play to the end. Save a frame and check the new photo in Photos: its size, its caption, the Info record, its place in the album, its location and its date. Check the layout at 320 × 693 pt in English and Czech, and the Mac window.

**Not done.** Android's Review has the same feature in the plan (`Design/Video-Settings.md`). Its difference belongs in `android/PARITY.md`, which this lane does not own. The open grid does not reload after a save: the new photo shows after Reload or the next opening.
