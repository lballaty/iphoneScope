# Research: dedicated-camera modes and the newest phones' cameras, checked against justScope

**File:** Design/Research-Camera-Modes-And-Newest-Phones.md
**Description:** A checklist of the standard and advanced modes of dedicated digital cameras (mirrorless, DSLR, bridge) and of the camera hardware and developer APIs in the newest phones (late 2026: iPhone 17 / 17 Pro / Air, iPhone 18 Pro, Pixel 10 / 11 Pro, Galaxy S26 Ultra, Chinese "Ultra" phones, Xperia 1 VIII). For each item: does justScope have it, can a third-party app reach it on iPhone and Android, on which phones, and is it worth adding. Extends Design/Research-Camera-App-Features.md and Design/Research-User-Valued-Features.md (24 Dec) without repeating them. Research only; nothing is built or scheduled.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, research sub-agent)
**Created:** 2026-12-30
**Last Updated:** 2026-12-30
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb, research sub-agent)

How to read this: section 0 is **judgment**. Sections 1 to 4 are **facts**, each with a link; where a source is secondary (a review, a blog, a forum, a spec aggregator) or disagrees with another, that is said. Section 5 is the big checklist (facts in the API columns, judgment in the "worth it" and effort columns). Section 6 is the ranked recommendation (judgment), section 7 the things to check on a phone.

Effort covers **both apps** and uses the earlier documents' scale: **S** = a few days, **M** = one to two weeks, **L** = several weeks or more.

The operator's phones: **iPhone 12, iPhone 13** (both non-Pro: 12 MP sensors, no ProRAW, no Camera Control, no Action button), **Pixel 8 Pro** (Android 16/17 eligible), **Galaxy S21 FE**.

Already decided and being built, so not re-argued here: slow shutter with a smooth live view and stacked long exposure beyond the device maximum; video controls (resolution, frame rate, sound, Photo/Video switch). Done: aspect ratio, level and front/back tilt, full-screen exposure and shutter drags.

---

## 0. Decision summary (judgment)

**What this research changes, in short:**

1. **Most of a dedicated camera's "advanced" list is already in justScope or already decided.** Interval, self-timer, pre-capture, burst, stacking, histogram, highlight warning, peaking, loupe, manual focus, manual exposure, Kelvin white balance, AE lock, saved configurations (= C1/C2 custom modes), pinned quick choice (= My Menu), remote, geotag, star trails (= live composite's output), dark frames (= long-exposure noise reduction), level. The gaps that remain are small and mostly cheap.
2. **The real gaps worth filling are exposure-side, not gadget-side:** a **metering choice** (spot / centre / "protect highlights" for white birds and the Moon), **semi-automatic exposure** (shutter priority with Auto ISO and an ISO ceiling; a wider "Slowest" list), **exposure bracketing**, and a **silent shutter** on iPhone. All four work on the operator's phones.
3. **The newest phones add little that matters *through a scope*.** A scope delivers far less resolution than a 48–200 MP sensor can record, the phone's aperture should stay wide open behind an eyepiece, and log/RAW video and Cinematic mode do not suit a shaky afocal image. The new hardware matters mostly in **No scope**: 48 MP capture (iPhone 14 Pro and later), the 4×/5× telephotos, and the iPhone 18 Pro's variable aperture.
4. **New platform APIs that do help, and reach some of the operator's phones:** Android 16's **hybrid auto-exposure** (shutter or ISO priority done by the camera itself) and **Kelvin + tint white balance**; Android 15/CameraX's **low-light boost** for a brighter live view; iOS's **focus range restriction (far)** as a focus limiter; iOS 18's **shutter-sound suppression**; iOS 17+ **deferred photo processing** for speed (the users' top complaint, per the 24 Dec research).
5. **Not reachable by any third-party app (facts, section 4):** Apple's Night mode pipeline and Photonic Engine choices, Pixel's Night Sight beyond the Night extension, Pixel's Pro Res Zoom, Samsung's 200 MP "Expert RAW" multi-frame RAW, telephoto RAW on some Samsungs, and the Camera app's Action-mode video.

**Top 10 (judgment; details in section 6):**

| # | Feature | Works on the operator's phones? | Effort |
|---|---|---|---|
| 1 | **Metering choice**: whole picture / centre / spot / protect highlights (app-side, built on the ring metering) | Yes, all four | S–M |
| 2 | **Exposure bracketing** (3/5 frames, ±0.3–2 EV) | Yes, all four | S iPhone, M Android |
| 3 | **Shutter priority + Auto ISO with an ISO ceiling**, wider "Slowest" list (1/15 … 1/2000) | Yes (app control loop); native on Android 16 where offered | M |
| 4 | **Silent shutter** (iPhone) | iPhone on iOS 18+, not in Japan/Korea; Android already silent | S |
| 5 | **Shutter on volume-up = AF-ON / AE-L ("back-button focus")** | Yes, all four | S |
| 6 | **Focus limiter** (far / near) for No scope birds | iPhone yes (hint, not a hard limit); Android app-side only | S |
| 7 | **White-balance presets** (Daylight, Cloudy, Shade, Tungsten) beside Kelvin | Yes; Android 16 adds exact Kelvin + tint | S |
| 8 | **Zebras with a chosen level + highlight blinkies in Review** | Yes, app-side | S |
| 9 | **Live composite / ND-simulation preview** (see the result build up while it runs) | Yes, reuses Stack/star-trail code | M |
| 10 | **Faster capture**: deferred processing (iPhone), postview / zero shutter lag (Android) | iPhone 12/13 on iOS 17+ (check at run time); Pixel yes | S–M |

**Newest-phone-only items worth doing later:** 48 MP capture in No scope (iPhone 14 Pro and later, iPhone 17 base and Air; Android "maximum resolution" mode where exposed); Camera Control dials (iPhone 16 and later); variable aperture in No scope (iPhone 18 Pro only; for Scope keep it at f/1.48 and say why); wind-noise removal for video sound (runtime check).

---

## 1. Dedicated cameras: the full mode checklist (facts)

What a current mirrorless camera offers, grouped as the task asked. Common features found in every maker's manual are stated without a link; distinctive ones are linked. Bird-relevant examples come from the OM System OM-1 Mark II and the Nikon Z8, both popular with bird photographers.

### 1.1 Exposure

- **P / A / S / M** (program, aperture priority, shutter priority, manual), plus **Auto ISO** with a **minimum shutter speed** and an **ISO ceiling**; **manual with Auto ISO** (shutter and aperture fixed, ISO floats, exposure compensation still works). OM System's downloadable expert settings for birds put "Bird in flight" in **shutter priority** and Pro Capture in **manual** ([OM System: Test & Wow, wildlife birding](https://explore.omsystem.com/gb/en/test-and-wow-wildlife-birding)).
- **Exposure compensation** (usually ±3 or ±5 EV), **AE lock**.
- **Metering modes**: matrix/evaluative, centre-weighted, spot (often linked to the focus point), and **highlight-weighted** (Nikon) which protects bright areas. Bird photographers use highlight-weighted to keep white plumage from blowing; this is forum advice, not Nikon's ([DPReview forum, Nikon Z8 bird settings](https://www.dpreview.com/forums/threads/nikon-z8-settings-for-bird-pics.4759301/), weak source).

### 1.2 Focus

- **AF-S** (focus once and lock) and **AF-C** (track), **manual focus** with **peaking** and a **magnifier**, **focus-by-wire** speed settings.
- **AF area modes**: single point, zone, wide, tracking (3D). **Subject detection**: people (eye), animals, **birds**, vehicles. The OM-1 Mark II detects birds, people, pets, cars, aircraft and trains ([OM System: OM-1 Mark II](https://explore.omsystem.com/c/en/om-1-mark-ii)). Nikon added a dedicated **bird** mode in Z8 firmware 2.0 (Feb 2024), working only in zone, auto-area or 3D tracking ([DPReview: Nikon Z8 review](https://www.dpreview.com/reviews/nikon-z8-review/); [Nikon Z8 firmware 2.00 supplement](https://download.nikonimglib.com/archive6/vDzyO00d9YDk0602ULM38vhFDm66/Z8_FU_addendum_(En)02.pdf)).
- **Focus limiter** (restrict the AF range, e.g. "far" so it does not hunt on branches close by): on lenses as a switch, and in Z8 firmware 3.0 as a menu item (per a settings guide, [PhotographyTalk](https://www.photographytalk.com/nikon-z8-settings-guide/), secondary).
- **Back-button focus** (AF-ON on the back, shutter only releases), **AF/AE lock** button.
- **Focus bracketing** and in-camera **focus stacking**.

### 1.3 Drive

- Single, **continuous low/high**, and **pre-capture**: the OM-1 Mark II's **Pro Capture** keeps a rolling buffer from the half-press and saves the frames before the full press ([Ken Rockwell: OM-1 Mark II user's guide](https://www.kenrockwell.com/om/om-1-ii-users-guide.htm)); Nikon's **Pre-Release Capture** at up to 120 fps, and firmware 2.0 raised its buffer from 30 s to 300 s ([Nikon: Z 8](https://imaging.nikon.com/imaging/lineup/mirrorless/z_8/); [Nikon firmware 2.00 supplement](https://download.nikonimglib.com/archive6/vDzyO00d9YDk0602ULM38vhFDm66/Z8_FU_addendum_(En)02.pdf)).
- **Self-timer** (2/10 s, multiple shots), **interval timer** and **timelapse**, **bracketing**: exposure (AEB), focus, white balance, sometimes flash and ISO.

### 1.4 Shutter

- **Mechanical, electronic first curtain, fully electronic** (silent), **flicker reduction** (detects mains-light flicker and times the shot) and **high-frequency flicker** tuning for LED screens. Nikon added flicker presets in Z8 firmware 3.0 (same secondary guide as above).
- Phones have only an electronic rolling shutter; there is no mechanical shutter to emulate. "Silent" on a phone means the **shutter sound** (section 3.4).

### 1.5 Image settings

- **RAW / JPEG / HEIF**, RAW+JPEG, compressed/lossless RAW.
- **Picture profiles** (standard, vivid, neutral, monochrome), **white balance** presets, **Kelvin**, fine-tune (amber–blue, green–magenta), **custom WB from a grey card**.
- **Highlight and shadow tone**, **dynamic range modes** (Fujifilm DR200/400, Sony DRO, Nikon Active D-Lighting), **high-ISO noise reduction** strength, **long-exposure noise reduction** (a dark frame after each long shot).

### 1.6 Display aids

- **Histogram** (luminance and RGB), **zebras** (set level, e.g. 95 % or 100 %), **highlight blinkies** in playback, **level** (two-axis), **grid** options, **false colour** (mostly video cameras), **exposure simulation** in the viewfinder on/off, **peaking** colour and strength, **magnifier**.

### 1.7 Long exposure

- **Bulb** (open while held), **Time** (press to open, press to close), long-exposure timer.
- **Live ND**: OM System's in-camera ND simulation, 1 to 7 stops (ND2–ND128), S or M mode only, shutter 1/60 s or slower, ISO ≤ 800 (per Ken Rockwell's guide, secondary but detailed). **Live GND** (graduated).
- **Live Composite**: adds only new brightness to a base frame, so star trails or light trails build up and can be watched live; a timer stops it after up to 6 hours (same guide).
- **Live Bulb / Live Time**: shows the exposure building up while open.

### 1.8 Video

- Resolution and frame rate, **high frame rate / slow motion**, **log** profiles and **LUT preview** (view a normal picture while recording log), **audio levels** and manual gain, wind filter, headphone monitoring, **stabilisation** (optical, sensor, electronic), **shutter angle** (shutter as a fraction of the frame time, 180° = 1/(2 × fps)), **timecode**, tally light, zebras and false colour.

### 1.9 Custom modes, review, connectivity

- **C1/C2/C3** saved settings on the mode dial; OM System sells bird settings as loadable C1–C3 presets (Test & Wow page above). **My Menu** (a short list of favourite items), **custom buttons**.
- **Review**: zoom to 100 %, zoom to the focus point, compare two, rating, protect, delete, highlight blinkies, histogram in playback.
- **Connectivity**: phone remote with live view, Bluetooth always-on remote, **geotag from the phone**, auto-transfer.

---

## 2. The newest phones (facts, as of 30 December 2026)

### 2.1 iPhone

| Model (release) | Rear cameras relevant here | Source |
|---|---|---|
| **iPhone 18 Pro / Pro Max** (announced 9 Sep 2026, iOS 27 out 14 Sep) | **48 MP main with a variable aperture, f/1.48 to f/4**, six blades; Apple's Camera offers four stops (f/1.48, 1.8, 2.8, 4); the aperture also covers the 2× crop; ultra wide and telephoto keep fixed apertures. **48 MP 4× (100 mm) tetraprism telephoto, f/2.8**, with a 12 MP 8× crop, unchanged from the 17 Pro. A "Pro controls" layout in Apple's Camera with aperture, shutter, white balance and a histogram. DXOMARK 172; it noted occasional autofocus instability with the variable aperture | [Apple: iPhone 18 Pro](https://www.apple.com/iphone-18-pro/); [PetaPixel](https://petapixel.com/2026/09/09/iphone-18-pro-has-apples-fastest-lens-yet-thanks-to-variable-aperture/); [MacRumors](https://www.macrumors.com/2026/09/09/iphone-18-pro-gains-manual-aperture-and-more/); [DXOMARK](https://www.dxomark.com/apple-iphone-18-pro-camera-test/) |
| **iPhone 17 Pro / Pro Max** (Sep 2025) | 48 MP main 24 mm f/1.78; 48 MP ultra wide 13 mm; **48 MP 4× (100 mm) tetraprism telephoto f/2.8**, 12 MP 8× (200 mm) crop, 3D sensor-shift stabilisation; 40× digital. Video: **ProRes RAW, Apple Log 2, genlock** | [Apple: iPhone 17 Pro tech specs](https://support.apple.com/en-us/125090); [Apple Newsroom: Final Cut Camera 2.0](https://www.apple.com/newsroom/2025/09/apple-announces-final-cut-camera-2-0/) |
| **iPhone 17 / iPhone Air** (Sep 2025) | iPhone Air: a **single 48 MP main** (2× crop, no ultra wide, no telephoto); both have the 18 MP square-sensor Center Stage front camera and Dual Capture video | [DIYPhotography comparison](https://www.diyphotography.net/iphone-17-camera-features/) (secondary) |
| iPhone 18 (non-Pro) | **Not announced** at the September 2026 event (Pro models and a foldable only, per PetaPixel's report). Not researched further | PetaPixel (above) |

**Fact worth noting:** every iPhone from the 14 Pro on has a 48 MP main sensor; the operator's iPhone 12 and 13 have 12 MP sensors and are capped at 12 MP for any app.

### 2.2 Android

| Model (release) | Rear cameras relevant here | Source |
|---|---|---|
| **Pixel 11 Pro / Pro XL** (announced 12 Aug 2026) | 50 MP main, Type 1/1.3, f/1.68 (spec lines identical to the Pixel 10 Pro's); 48 MP ultra wide; **48 MP 5× telephoto, now Type 1/1.95**, f/2.8, Google says 30 % more light than the Pixel 10 Pro's 1/2.51; 120× "Pro Res Zoom". Selfie camera specs disputed between sources | [DPReview](https://www.dpreview.com/news/google-pixel-11-pro-announcement-camera-improvements/); [PhotographyTalk](https://www.photographytalk.com/pixel-11-pro-camera-upgrades/) |
| **Pixel 10 Pro / Pro XL** (Aug 2025) | Same hardware as the Pixel 9 Pro per PetaPixel; 50 MP main (Samsung GNV); third-party apps such as MotionCam Pro can record **12-bit** video from the main camera | [PetaPixel review](https://petapixel.com/2025/08/27/google-pixel-10-pro-review-for-photographers-the-most-minor-update-yet/); [Android Authority](https://www.androidauthority.com/pixel-10-pro-12-bit-video-3593605/) |
| **Galaxy S26 Ultra** (early 2026) | **200 MP main, 1/1.3", f/1.4** (was f/1.7); 50 MP ultra wide; 10 MP **3×** f/2.4; 50 MP **5×** f/2.9 (was f/3.4), whose crop gives 10×; photos 12 MP by default, 50/200 MP selectable, 200 MP on the main camera only | [Amateur Photographer review](https://amateurphotographer.com/review/samsung-galaxy-s26-ultra-review/); [HotHardware](https://hothardware.com/reviews/samsung-galaxy-s26-ultra-review) |
| **Oppo Find X9 Ultra** (2026) | 200 MP main (Sony LYT-901, 1/1.12"), **200 MP 3×**, **50 MP 10× optical**, optional grip and **300 mm teleconverter**; DXOMARK photo 185 | [Digital Camera World review](https://www.digitalcameraworld.com/tech/android-phones/oppo-find-x9-ultra-review); [Android Authority shoot-out](https://www.androidauthority.com/oppo-vs-xiaomi-ultra-camera-shootout-3666587/) |
| **Vivo X300 Ultra** (2026) | 200 MP main 1/1.12"; **200 MP 3.7× (85 mm)** telephoto; teleconverters to about 8.7× and 17× | [Notebookcheck review collection](https://www.notebookcheck.net/Vivo-X300-Ultra.1256358.0.html) (aggregator; GSMArena figures quoted there) |
| **Xiaomi 17 Ultra** (2026) | **1-inch 50 MP main with LOFIC** (a sensor design that holds more charge per pixel for wider dynamic range); **200 MP periscope with continuous optical zoom 3.2×–4.3×** | [DXOMARK](https://www.dxomark.com/xiaomi-17-ultra-camera-test/); Android Authority (above) |
| **Sony Xperia 1 VIII** (May 2026) | Dropped the continuous optical zoom of the 1 IV–1 VII; now a fixed **70 mm (2.9×)** 48 MP periscope on a much larger 1/1.56" sensor | [PhotographyTalk](https://www.photographytalk.com/sony-xperia-1-viii-bigger-photo-sensor-less-zoom-range/); [Wikipedia: Xperia 1 VII](https://en.wikipedia.org/wiki/Sony_Xperia_1_VII) |

**Digiscoping note (inference):** the Oppo and Vivo teleconverters are, in effect, the same idea as a phone on a scope: optics in front of the phone's lens. They confirm the market, but they make the phone's own camera app the competitor for "no scope" long-zoom users.

---

## 3. What the platforms let third-party apps do (facts)

Items already covered on 24 Dec (bracketing API, hardware buttons, Camera Control API, lens choice, Lock Screen capture, depth, Vision animal detection, stabilisation modes, multi-cam, heat, background camera, Android extensions, Ultra HDR, face detection, preview stabilisation, foreground service) are **not repeated**; see Design/Research-Camera-App-Features.md section 4.

### 3.1 iOS 26 (2025) and iOS 27 (2026) additions

| Feature | API, limits | Phones | Source |
|---|---|---|---|
| **Variable aperture** | iOS 27: `setExposureModeCustom(lensAperture:duration:iso:)`, with `AVCaptureDevice.autoExposureDuration` / `autoISO` constants to leave shutter or ISO automatic (so aperture priority is possible); `supportsExposureModeCustom(lensAperture:duration:iso:)`, `recommendedLensApertureStops`, `min/maxLensAperture` on the format; `lensAperture` reports the real position. Apps can reach stops between Apple's four | iPhone 18 Pro / Pro Max main camera only | [MacRumors](https://www.macrumors.com/2026/09/09/iphone-18-pro-gains-manual-aperture-and-more/); [theswift.dev](https://www.theswift.dev/posts/add-aperture-priority-controls-for-iphone-18-pro/) (developer blog: type-checked against the SDK, **not run on a device**; method names to be confirmed in Apple's docs); [Final Cut Camera 2.4 needs iPhone 18 Pro + iOS 27 (CineD)](https://www.cined.com/apple-final-cut-camera-2-4-and-final-cut-pro-12-4-released-iphone-18-pro-aperture-control-clean-sdi-out-cinematic-refocus-in-post/) |
| **Shutter or ISO priority** on older phones via the same call with `autoISO` / `autoExposureDuration` | **Unknown.** The only source covers aperture priority on the 18 Pro; whether iOS 27 accepts a fixed duration with automatic ISO on an iPhone 12/13 was not found | ? | (none: verify, section 7) |
| **48 MP / 24 MP photos** | `maxPhotoDimensions` on the output and per photo; WWDC26 session 304 on high-resolution capture, RAW, brackets, and keeping responsiveness with deferred processing | 48 MP sensors: iPhone 14 Pro and later Pro, iPhone 15 and later | [WWDC26 304](https://developer.apple.com/videos/play/wwdc2026/304/) |
| **Fast capture / deferred processing** | iOS 27: rapid quality captures can drop to balanced; balanced fast captures can be processed later (deferred) on iPhone 16 and 17. Responsive capture lets the next shot start when the previous capture stage ends | Deferred and responsive capture: run-time checks (`isAutoDeferredPhotoDeliverySupported`, `isResponsiveCaptureSupported`) | [WWDC26 304](https://developer.apple.com/videos/play/wwdc2026/304/); [WWDC23 10105](https://developer.apple.com/videos/play/wwdc2023/10105/) |
| **Timecode** | iOS 27: time code from an external source as a capture output, attachable to movie frames (from the group lab, not a full session) | Not stated | [WWDC26 lab 8018](https://developer.apple.com/videos/play/wwdc2026/8018/) |
| **New RAW engine** | An ML-based RAW processing engine (e.g. denoising) "on the 27th version of the OS" (lab remark; API not identified) | Not stated | WWDC26 lab 8018 (above) |
| **Cinematic video** | iOS 26: `AVCaptureDeviceInput.isCinematicVideoCaptureEnabled`, a format that supports it; Dual Wide back camera or TrueDepth front; focus tracking and racking | Phones with a Dual Wide camera / TrueDepth | [WWDC25 319](https://developer.apple.com/videos/play/wwdc2025/319/); [Apple: Capturing Cinematic video](https://developer.apple.com/documentation/AVFoundation/capturing-cinematic-video) |
| **AirPods as a remote shutter** | iOS 26: comes free to apps using `AVCaptureEventInteraction` | AirPods with H2 (Apple's list) | [WWDC25 253](https://developer.apple.com/videos/play/wwdc2025/253/) |
| **ProRes RAW, Apple Log 2, genlock** | Apple says APIs are available to developers (named in the press material, classes not identified in this research) | iPhone 17 Pro and later Pro | [Apple Newsroom](https://www.apple.com/newsroom/2025/09/apple-announces-final-cut-camera-2-0/) |
| **Center Stage front camera** | `dynamicAspectRatio`, `AVCaptureSmartFramingMonitor` (iOS 26) | iPhone 17 family, 18 Pro | [WWDC26 341](https://developer.apple.com/videos/play/wwdc2026/341/) |
| **Lens smudge detection** | iOS 26 `AVCaptureDevice` smudge detection with a status to observe; names only from a third-party project; Vision has a separate after-the-fact `DetectCameraLensSmudgeRequest` | Not established | [third-party issue](https://github.com/seooyoon/POSING/issues/17) (weak); WWDC25 Vision session 272 |
| **Spatial audio / wind-noise removal** | iOS 18: `multichannelAudioMode` (`.firstOrderAmbisonics`, stereo) and `isWindNoiseRemovalEnabled`, which needs a multichannel mode; built-in microphones only | Run-time check | [Xcode 16 header diff](https://github.com/dotnet/macios/wiki/AVFoundation-iOS-xcode16.0-rc); [WWDC25 251](https://developer.apple.com/videos/play/wwdc2025/251/) |
| **Shutter-sound suppression** | iOS 18: `isShutterSoundSuppressionSupported` / `isShutterSoundSuppressionEnabled`; not supported where law requires the sound (Japan, Korea per developers) | iOS 18 and later | [objc2 binding docs (header text)](https://docs.rs/objc2-av-foundation/latest/objc2_av_foundation/struct.AVCapturePhotoSettings.html); [react-native-vision-camera PR](https://github.com/margelo/react-native-vision-camera/pull/4228) (secondary) |
| **Constant colour** | iOS 18: flash-based photos with consistent colour and a confidence map; needs flash, not with locked/manual WB | iPhone 14 and later | [WWDC24 10162](https://developer.apple.com/videos/play/wwdc2024/10162/) |
| **Focus limiter** | `autoFocusRangeRestriction` `.near` / `.far` (since iOS 7), check `isAutoFocusRangeRestrictionSupported`; a hint ("primarily"), developers report it can still converge outside the range | Most iPhones with autofocus | [Apple: autoFocusRangeRestriction](https://developer.apple.com/documentation/avfoundation/avcapturedevice/1624622-autofocusrangerestriction) |
| **Auto ISO with min shutter** | `activeMaxExposureDuration` caps how slow auto exposure goes (justScope's "Slowest" already uses it) | All | (in justScope's code) |

### 3.2 Android 16 (2025), Android 17 (2026) and CameraX 1.5–1.8

| Feature | API, limits | Phones | Source |
|---|---|---|---|
| **Hybrid auto-exposure** (shutter priority, ISO priority) | Android 16: `CONTROL_AE_PRIORITY_MODE` = `SENSOR_EXPOSURE_TIME_PRIORITY` or `SENSOR_SENSITIVITY_PRIORITY`, offered modes in `CONTROL_AE_AVAILABLE_PRIORITY_MODES` | Android 16 phones whose camera offers it (not checked on the Pixel 8 Pro or S21 FE) | [Android 16 features](https://developer.android.com/about/versions/16/features) |
| **Kelvin + tint white balance** | Android 16: `COLOR_CORRECTION_MODE_CCT` with `COLOR_CORRECTION_COLOR_TEMPERATURE` and `COLOR_CORRECTION_COLOR_TINT`, range in `COLOR_CORRECTION_COLOR_TEMPERATURE_RANGE` (before: presets or a raw colour matrix) | Android 16, device-dependent | Android 16 features (above) |
| **Night mode indicator** | Android 16 Camera2 `EXTENSION_NIGHT_MODE_INDICATOR`; CameraX 1.7 (stable 18 Nov 2026) `CameraInfo.getNightModeIndicator()` for normal capture too | Device-dependent | Android 16 features; [CameraX release notes](https://developer.android.com/jetpack/androidx/releases/camera) |
| **Ultra HDR in HEIC** | Android 16 `ImageFormat.HEIC_ULTRAHDR` | Device-dependent | Android 16 features |
| **Low-light boost** | `CONTROL_AE_MODE_ON_LOW_LIGHT_BOOST_BRIGHTNESS_PRIORITY` (Android 15+), CameraX `enableLowLightBoostAsync`; brightens preview, video and analysis in the dark; Pixel 10 named as supported. CameraX 1.8 alpha adds an effects-based boost through Play services | Android 15+, device-dependent | [CameraX 1.5 blog](https://android-developers.googleblog.com/2025/11/introducing-camerax-15-powerful-video.html); CameraX release notes |
| **RAW (DNG) in CameraX** | `OUTPUT_FORMAT_RAW`, `OUTPUT_FORMAT_RAW_JPEG` (CameraX 1.5) | Where the camera offers RAW | CameraX 1.5 blog |
| **Slow motion** | `Recorder.getHighSpeedVideoCapabilities()`, `setSlowMotionEnabled` (CameraX 1.5) | Device-dependent | CameraX 1.5 blog |
| **Feature groups** | Ask for a prioritised set (HDR, 60 fps, preview stabilisation, Ultra HDR; 1.6 adds stabilisation and 4K, 1.7 QHD) and get the first combination the phone supports; 1.6 allows `ImageAnalysis` with a feature group | CameraX 1.5+ | CameraX 1.5 blog; CameraX release notes |
| **Physical cameras** | CameraX 1.7: bind use cases directly to a physical camera | Whatever the maker exposes | CameraX release notes |
| **Maximum-resolution sensor mode** | Camera2 `SENSOR_PIXEL_MODE_MAXIMUM_RESOLUTION` with the `ULTRA_HIGH_RESOLUTION_SENSOR` capability (Android 12); CameraX 1.8 alpha (16 Dec 2026) adds ultra-high-resolution capture | Only phones that declare the capability | [CameraMetadata reference](https://developer.android.com/reference/android/hardware/camera2/CameraMetadata); CameraX release notes |
| **RAW14** | Android 17 `ImageFormat.RAW14` | Device-dependent | [Android 17 is here](https://android-developers.googleblog.com/2026/06/Android-17.html) |
| **Switch Photo ↔ Video without closing the session** | Android 17 `CameraCaptureSession.updateOutputConfigurations()` | Android 17 | Android 17 blog (above); [Android 17 release notes](https://developer.android.com/about/versions/17/release-notes) |
| **Vendor-defined extensions** | Android 17: makers can define their own extension modes (e.g. "super resolution"), queried with `isExtensionSupported(int)`; only helps if makers ship them | Android 17, maker-dependent | Android 17 blog |
| **Metering regions, antibanding, noise reduction, tone curve, aperture** | Long-standing Camera2 controls: `CONTROL_AE_REGIONS` (weighted rectangles), `CONTROL_AE_ANTIBANDING_MODE`, `NOISE_REDUCTION_MODE`, `TONEMAP_CURVE`, `LENS_APERTURE` (with `LENS_INFO_AVAILABLE_APERTURES`) | Per device | [CaptureRequest reference](https://developer.android.com/reference/android/hardware/camera2/CaptureRequest) |
| **Shutter sound** | Camera2 plays no sound; the app may play `MediaActionSound`, and `CameraInfo.mustPlayShutterSound()` says when the law requires it | All | [Camera.CameraInfo reference](https://developer.android.com/reference/android/hardware/Camera.CameraInfo) |

### 3.3 Samsung and Pixel specifics

- **Samsung telephoto RAW:** users report that on the S25 Ultra the 3× and 5× cameras give third-party apps no proper RAW stream, unlike the S22–S24 Ultra; Open Camera dropped to another lens when RAW was chosen. No Samsung statement found ([Samsung Community thread](https://eu.community.samsung.com/t5/galaxy-s25-series/limited-raw-access-3x-5x-lens-on-s25-ultra/td-p/12612295/page/2), weak, about 18 months old). On a base S25, Open Camera reached all three lenses and RAW ([Android Authority](https://www.androidauthority.com/samsung-default-app-open-camera-comparison-3726024/)). Older precedent: the S21 Ultra hid both telephotos from apps (cited on 24 Dec).
- **Samsung Expert RAW** (multi-frame RAW, astro) is Samsung's own app; no API for other apps was found.
- **Pixel:** whether the Pixel 10/11 Pro's 5× telephoto and full 50 MP mode are open to third-party apps was **not found** in any source. A modding project says Google's own app downsamples to 12 MP by default (weak).

### 3.4 Not reachable by third-party apps (facts and strong inferences)

| Feature | Platform | Why we say so |
|---|---|---|
| Night mode multi-frame pipeline, Photonic Engine tuning, Photographic Styles as a capture option | iPhone | No API; Apple DTS statement reported by a developer (24 Dec research); apps get some fusion through `photoQualityPrioritization` |
| Action-mode video | iPhone | No API found (24 Dec) |
| Apple's 4 aperture presets UI, "Pro controls" | iPhone | Camera-app features; apps get the aperture API instead (above) |
| Night Sight beyond the Night extension, astrophotography mode, Pro Res Zoom (generative 100–120×), Portrait on Pixels | Pixel | Not in any public API; extensions on Pixels reported as Night only (24 Dec, unconfirmed on the phone) |
| Expert RAW multi-frame RAW, 200 MP multi-frame, Samsung Log as an app API | Samsung | Samsung apps only; no API found |
| Telephoto RAW, sometimes the telephoto at all | Some Samsungs | Maker hides physical cameras (section 3.3) |
| Teleconverter modes (Oppo, Vivo) | Oppo, Vivo | Vendor camera apps; no API found (not researched in depth) |
| Shutter sound off in Japan/Korea | Both | Legal requirement; the APIs refuse |

---

## 4. What justScope already covers (from README, android/PARITY.md, Design/Scope-Modes.md, Design/Night-and-Astro.md)

Auto/manual exposure with EV, AE lock and **Slowest** (Any, 1/250, 1/500, 1/1000 s: this is Auto ISO with a minimum shutter speed); ring-based metering correction inside the eyepiece circle; manual focus, **∞**, **AF centre** (AF-S), Auto (AF-C), tap modes, peaking, 4× loupe, scope focus assistant, pinch focus; white balance auto/lock/manual **Kelvin + tint**; histogram and blown-area marking; Haze, Detail, Contrast, Shadows, Highlights; Single, Burst ranked by sharpness, Stack, long astro Stack with **dark frames**, Lucky, Video with stabilisation; RAW (at 1×); Fast shutter, high-speed burst, **2 s photo pre-capture**; timer 2/5 s and Steady; volume and Bluetooth clicker shutter; Repeat (**interval**) with timelapse; **star trails** (lighten blend); motion trigger; shake dot; drift arrow; **configurations and framings** with ready-made scenes per mode and **five pinned** in a quick choice; Scope / No scope with lens buttons in No scope; grid, **level, front/back tilt**; **aspect ratio**; Review with flag/reject/delete/share and 100 % view; location and compass direction in the photo record; remotes (phone, iPad, Mac, browser); themes and night red; mounting mode.

Not found in the code (checked by text search, 30 Dec): no exposure bracketing, no shutter-sound handling on iPhone (the system sound plays as iOS decides), no focus range restriction, no Android 16 priority modes or CCT white balance.

---

## 5. The checklist

Columns: **justScope today** (Has / Partly / No / Building); **iPhone API** and **Android API** (facts from sections 1–3; "app" = the app computes it from frames, no camera API needed); **Worth it** (judgment: High / Med / Low / No, for digiscopers first, then No scope); **Effort** for both apps.

### 5.1 Exposure

| Feature | Dedicated cameras | justScope today | iPhone API (models) | Android API (models) | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| Program auto | All | Has (Auto) | Continuous AE (all) | AE on (all) | — | — | |
| Shutter priority | All | Partly (Slowest caps the slowest speed only) | No native mode before iOS 27; app loop: fixed `exposureDuration`, ISO chosen by the app from the metered brightness; iOS 27 `autoISO` constant may do it natively (unverified off the 18 Pro) | Android 16 `SENSOR_EXPOSURE_TIME_PRIORITY` where offered; else app loop with manual sensor | **High** | M | The bird-in-flight mode (OM System's own bird preset uses it). Fixed 1/1000 s while light changes is exactly what manual cannot do |
| ISO priority | Some | No | App loop; iOS 27 `autoExposureDuration` (unverified on old phones) | Android 16 `SENSOR_SENSITIVITY_PRIORITY` | Low | S once shutter priority exists | Mostly a night/astro aid; Stack covers noise |
| Aperture priority | All | No | iPhone 18 Pro main camera only (iOS 27) | `LENS_APERTURE` on the few phones with more than one aperture | **No (Scope)**, Low (No scope) | S | Behind an eyepiece the phone's aperture should stay wide open; stopping down only darkens or vignettes (inference from afocal optics). In No scope: depth of field, iPhone 18 Pro only |
| Auto ISO with min shutter | All | Has (Slowest 1/250–1/1000) | `activeMaxExposureDuration` (all) | Target FPS range / app loop | **High** to widen | S | Add 1/15, 1/30, 1/60, 1/125, 1/2000; Android's list is shorter than the iPhone's need for Night (PARITY 0c) |
| ISO ceiling in auto | All | No | No direct API: app watches `iso` and switches to custom exposure at the cap | No direct API: same, or Android 16 priority mode | Med | S–M | Prevents ISO 7600 mush (seen in the 30 Dec iPhone 13 log) |
| Exposure compensation | All | Has | `setExposureTargetBias` (all) | `CONTROL_AE_EXPOSURE_COMPENSATION` (all) | — | — | |
| Metering: matrix / centre / spot | All | Partly (ring metering; tap = spot-like point) | `exposurePointOfInterest`; iOS 26 rectangle of interest reported (third-party source only); otherwise app-side correction via EV bias | `CONTROL_AE_REGIONS` with weights (all) | **High** | S–M | App-side: measure the chosen area in the analysis frames, push EV bias; same method on both phones, so parity is easy |
| Highlight-weighted metering | Nikon | No (blown marking only) | App-side (histogram top end → EV bias) | App-side | **High** | S | White birds, gulls, egrets, the Moon. Natural extension of the eyepiece-ring metering correction already built |
| AE lock | All | Has | — | — | — | — | |

### 5.2 Focus

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| AF-S / AF-C | All | Has (AF centre / Auto) | `.autoFocus` / `.continuousAutoFocus` | AF modes | — | — | |
| AF area modes (zone, wide) | All | Partly (tap point) | Point only (rect reported in iOS 26, unverified) | `CONTROL_AF_REGIONS` rectangles | Low | S | Scope: focus at ∞ by default |
| Subject / bird-eye detection AF | All new | No | Vision: people, cats, dogs; birds need an own Core ML model | ML Kit faces; birds need an own model | Low (Scope), Med (No scope) | L | Already ranked low on 24 Dec; scope users focus by hand |
| Tracking AF (3D) | All new | No | No public tracking AF except Cinematic video focus tracking (Dual Wide only) | None | No | L | |
| Manual focus + peaking + magnifier | All | Has | — | — | — | — | |
| Focus limiter (near/far) | Lenses, Nikon menu | No | `autoFocusRangeRestriction` `.far` / `.near` (hint, most iPhones) | No API; app could refuse AF results nearer than X by clamping with manual focus | Med (No scope birds) | S iPhone / M Android | Stops hunting on branches in front of a bird. Parity gap: Android needs an app-side rule |
| Back-button focus / AF-ON | All | No (volume = shutter) | `AVCaptureEventInteraction` secondary action = volume up | Volume key events | **High** | S | Recommended on 24 Dec; keep volume-up = shutter as default for clickers |
| Focus bracketing | Many | No | Manual `lensPosition` steps | `LENS_FOCUS_DISTANCE` steps | Med | S frames / L merge | 24 Dec #10 |

### 5.3 Drive

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| Continuous low/high | All | Partly (Burst count, high-speed burst) | Repeated captures / video frames | Repeating burst | Low | S | A rate choice adds little over Burst |
| Pre-capture (photo) | OM, Nikon, Canon | Has (2 s) | Ring of video frames | Same | Low to extend | S | Nikon offers up to 300 s, but memory and heat limit phones; video pre-roll (24 Dec #1) is the better extension |
| Self-timer | All | Has (2/5 s, Steady) | — | — | — | — | Steady is better than a camera's timer |
| Interval / timelapse | All | Has (Repeat) | — | — | — | — | |
| Exposure bracketing (AEB) | All | **No** | `AVCapturePhotoBracketSettings` (all) | `captureBurst` with manual exposure (manual-sensor phones) | **High** | S iPhone / M Android | Backlit birds, Moon with landscape |
| White-balance bracketing | Some | No | App-side (adjust the saved image) | App-side | No | — | RAW makes it pointless |

### 5.4 Shutter

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| Silent shutter | All (electronic) | iPhone: no (system sound); Android: silent | iOS 18 `isShutterSoundSuppressionEnabled` (not Japan/Korea) | Already silent; respect `mustPlayShutterSound()` | **High** (iPhone) | S | Birders do not want a click next to a nest; check whether the ring/silent switch already mutes it on the test phones |
| Flicker reduction | Most | No | Automatic in iOS; no control | `CONTROL_AE_ANTIBANDING_MODE` | Low | S | Indoor/LED only |
| Mechanical / EFCS | All | — | n/a | n/a | No | — | Phones have none |

### 5.5 Image settings

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| RAW | All | Has (1× only) | Bayer RAW (all); ProRAW (Pro models from 12 Pro, not the test phones) | DNG via Camera2 / CameraX 1.5 | Med for ProRAW in No scope | S | ProRAW not available on the operator's phones |
| RAW14 | — | No | — | Android 17 | No | — | |
| HEIF vs JPEG choice | Most | No (camera default) | `AVVideoCodecType.hevc` / `.jpeg` | JPEG, Ultra HDR JPEG, Android 16 HEIC Ultra HDR | Low–Med | S | Helps people who share to Windows/older software |
| 48 MP / 200 MP capture | n/a | No (12 MP on test phones) | `maxPhotoDimensions` (48 MP sensors only) | Maximum-resolution mode where declared; CameraX 1.8 alpha | Low (Scope), Med (No scope) | S iPhone / M Android | **Newest phones only.** Through a scope the optics limit detail; in No scope it allows cropping a distant bird |
| Picture profiles / looks | All | Partly (adjustments) | App-side | App-side | Low | — | |
| WB presets | All | No (Auto/Lock/Manual Kelvin) | Kelvin → gains via `deviceWhiteBalanceGains(for:)` (all) | Presets `CONTROL_AWB_MODE_*` (all); exact Kelvin + tint on Android 16 | Med | S | Cheap; "Cloudy" is quicker than finding 6500 K |
| Custom WB from grey card | All | Partly (Lock on a neutral subject) | — | — | — | — | Lock already does this |
| Highlight / shadow tone | Most | Has | — | — | — | — | |
| Dynamic range modes / HDR | Most | Partly (camera's own Smart HDR in No scope default) | Smart HDR is automatic in the photo pipeline; no fine control | Ultra HDR output (Pixel 8 Pro and later, Samsung S24+) | Low | S Android | iPhone HDR is not an app choice; parity would be uneven |
| High-ISO NR strength | Most | Partly (Detail includes NR) | No camera NR control | `NOISE_REDUCTION_MODE` | Low | S | Stack is the better noise answer |
| Long-exposure NR (dark frame) | All | Has (Stack dark frames) | — | — | — | — | |
| Constant colour | — | No | iPhone 14+, flash | — | No | — | Needs flash; useless through a scope |

### 5.6 Display aids

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| Histogram (luminance) | All | Has | app | app | — | — | |
| RGB histogram | Most | No | app | app | Low | S | Shows a clipped red channel on sunlit plumage; minor |
| Zebras with chosen level | All video, many photo | Partly (blown = pure white) | app | app | Med | S | Offer 90/95/100 %; same analysis |
| Highlight blinkies in Review | All | No | app | app | Med | S | Review exists; blink the blown parts of the saved photo |
| Level, grid | All | Has | — | — | — | — | |
| False colour | Video cameras | No | app | app | Low | M | Video-pro tool |
| Exposure simulation on/off | All | Has (live view is the exposure); Bright view as the "off" | — | — | — | — | |
| Peaking colour / strength | All | Partly (red only) | app | app | Low | S | |

### 5.7 Long exposure

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| Bulb / Time | All | **Building** (slow shutter, stacked beyond the maximum) | Max single exposure is the format's `maxExposureDuration` | `SENSOR_INFO_EXPOSURE_TIME_RANGE` | — | — | Decided |
| ND simulation (Live ND) | OM System | Partly (Stack averages, but fixed 12 frames) | app (average N frames) | app | Med (No scope: water, crowds) | S–M | Reuse the long Stack with "mean" and a strength in stops |
| Live composite (lighten) | OM System | Partly (star trails, result at the end) | app | app | Med | M | Show the build-up live, the way OM System does; meteor/aurora presets exist already |
| Live bulb (watch it build) | OM System | No | app | app | Low–Med | S after the above | Same mechanism |

### 5.8 Video

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| Resolution / fps / sound | All | **Building** | — | — | — | — | Decided |
| Slow motion | Most | No | High-fps formats | CameraX 1.5 slow motion | Med | M | 24 Dec: wing beats, but shake slows too |
| Shutter angle (180° rule) | Video cameras | No | Manual `exposureDuration` = 1/(2 × fps) | Manual `SENSOR_EXPOSURE_TIME` | Low–Med | S | Fits naturally into the video controls being built: a "Natural motion" switch |
| Audio level meter, gain | All | No (sound being added) | `AVCaptureAudioDataOutput` levels | `AudioRecord` levels | Med | S | Once sound exists, a level bar prevents clipped or silent clips |
| Wind-noise removal | Many | No | iOS 18 `isWindNoiseRemovalEnabled` (needs a multichannel mode; run-time check) | No platform switch found; app DSP possible | Med | S iPhone | Hides wind on exposed hides; parity gap |
| Log, LUT preview, ProRes RAW, Apple Log 2 | Pro | No | iPhone 15 Pro and later (Log), 17 Pro (Log 2, ProRes RAW) | 10-bit HLG; some 12-bit through Camera2 on Pixel 10 Pro | No | L | Off-identity, huge files |
| Timecode, genlock | Pro | No | iOS 27 external timecode; genlock on 17 Pro | — | No | — | |
| Cinematic (depth) video | — | No | iOS 26, Dual Wide / TrueDepth | — | No | — | Needs two lenses; meaningless through one eyepiece |
| Stabilisation | All | Has | — | — | — | — | |
| Photo ↔ video without a pause | — | Building (switch) | Session change | Android 17 `updateOutputConfigurations()` | Low | S | Use on Android 17 when present |

### 5.9 Custom modes, review, connectivity

| Feature | Dedicated cameras | justScope today | iPhone API | Android API | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|---|
| C1/C2/C3 | All | Has (configurations, framings, scenes) | — | — | — | — | Already richer than a camera's |
| My Menu | All | Has (five pinned in the quick choice) | — | — | — | — | |
| Custom buttons | All | Partly (volume = shutter) | Volume up/down, Action button (15 Pro+), Camera Control (16+) | Volume keys | **High** (volume up) | S | Overlaps "back-button focus" |
| Camera Control dial | — | No | iPhone 16 and later | none | Med (newest only) | S | Test phones lack it |
| Zoom to 100 %, compare, rating, protect | All | Has 100 %, flag/reject; no compare | app | app | Low | M | Review-Select doc covers selection |
| Phone remote, Bluetooth remote | All | Has | AirPods remote free on iOS 26 | — | — | — | Check that AirPods presses arrive (iOS 26, H2 AirPods) |
| Geotag | All | Has | — | — | — | — | |

### 5.10 New-phone capabilities

| Feature | justScope today | iPhone | Android | Worth it | Effort | Notes |
|---|---|---|---|---|---|---|
| Low-light boost (brighter live view) | iPhone probe only; Bright view own | Old `isLowLightBoostSupported` (few devices) | Android 15+, device-dependent (Pixel 10 named) | Med | S | Brighter framing at dusk on Android; check Pixel 8 Pro support; affects analysis frames, so check the shake dot and trigger with it on |
| Night mode indicator | No | none | Android 16 / CameraX 1.7 | Low | S | Could prompt "use Stack" in the dark; justScope can judge darkness itself |
| Deferred processing / responsive capture | No | iOS 17+, run-time check; iOS 27 more on 16/17 | CameraX postview, `CAPTURE_MODE_ZERO_SHUTTER_LAG` | **Med–High** | S–M | Speed is the top user complaint (24 Dec) |
| Lens smudge warning | No | iOS 26 (names unverified) | none | Low–Med | S | Through a scope, smudges are usually on the eyepiece, which this does not see |
| Vendor extensions (super resolution etc.) | No | — | Android 17, maker-dependent | Low | M | Wait for real makers |
| Physical telephoto in No scope | Has (lens buttons) | — | CameraX 1.7 binding to a physical camera | Low | S | Could make "locked lens" real on Android (PARITY 0c gap) |

---

## 6. Ranked recommendation (judgment)

### 6.1 Works on the operator's phones (iPhone 12/13, Pixel 8 Pro, Galaxy S21 FE)

| Rank | Feature | Why | Effort | Risks |
|---|---|---|---|---|
| 1 | **Metering choice** incl. **protect highlights** | White birds and the Moon blow out; the ring metering already proves the app-side method | S–M | Choosing the meaning of "spot" through an eyepiece circle; must agree with tap-to-expose |
| 2 | **Exposure bracketing** | Cheap on iPhone, common on every camera, backlit scenes | S / M | Movement between frames through a scope |
| 3 | **Shutter priority + Auto ISO + ISO ceiling**, wider Slowest list | Birds in flight in changing light; prevents ISO blow-ups seen in the 30 Dec log | M | App control loop must be smooth (no exposure pumping); Android 16 native where offered, loop elsewhere |
| 4 | **Silent shutter** (iPhone) | Wildlife; Android is already silent, so this is also parity | S | Illegal in Japan/Korea (the API refuses); say so in the setting |
| 5 | **Volume-up assignable (AF-ON / AE-L)** | Camera-like control without touching the screen | S | Clickers send volume up: default stays shutter |
| 6 | **Focus limiter** (No scope) | Stops AF hunting on near branches | S iPhone / M Android | iOS treats it as a hint; Android needs app logic (parity) |
| 7 | **WB presets** | Faster than finding a Kelvin value | S | Few |
| 8 | **Zebra level + Review blinkies** | Extends an existing tool | S | Naming |
| 9 | **Live composite / ND preview** | Reuses Stack and star-trail code; visible result while waiting | M | Heat on long runs (already handled for long stacks) |
| 10 | **Faster capture** (deferred / zero shutter lag / postview) | Speed is the most repeated complaint | S–M | Deferred photos appear later in Photos; justScope's re-encoding with adjustments must still work |
| 11 | Audio meter + wind-noise removal (when video sound lands) | Small, prevents ruined clips | S | iPhone-only wind removal |
| 12 | Shutter-angle switch in video | Natural-looking motion | S | |
| 13 | Low-light boost (Android) | Brighter dusk framing | S | Device support unknown; may change analysis behaviour |

### 6.2 Newest phones only

| Feature | Phones | Worth it | Note |
|---|---|---|---|
| 48 MP capture in No scope | iPhone 14 Pro+, 15+, 17, Air, 18 Pro; Android where declared | Med | Not in Scope (optics limit); bigger files, slower saves |
| Camera Control dials | iPhone 16 and later | Med | User reviews were negative (24 Dec); optional |
| Aperture control | iPhone 18 Pro | Low (No scope only) | In Scope, force widest aperture and log it, so the iPhone 18 Pro never stops down behind an eyepiece; this is the one must-do for that phone |
| ProRAW in No scope | Pro iPhones | Low–Med | |
| AirPods shutter | iOS 26, H2 AirPods | Low (free if `AVCaptureEventInteraction` is used) | Check it works |
| Android 16 hybrid AE / CCT | Android 16 phones that offer them | Med (as the native path for rank 3 / 7) | Check Pixel 8 Pro; S21 FE may not have Android 16 |

### 6.3 Not reachable by apps, or not worth it

Night mode / Night Sight internals, Pro Res Zoom, Expert RAW, Action-mode video, teleconverter modes (not reachable). Log and ProRes RAW video, Cinematic video, timecode/genlock, constant colour, subject tracking AF, WB bracketing, false colour (not worth it for justScope).

---

## 7. Uncertainties to check on a phone

1. **iPhone shutter sound today:** does the photo output's sound follow the ring/silent switch on the iPhone 12 and 13 (Czech region)? Then test `isShutterSoundSuppressionSupported`.
2. **iOS 27 on iPhone 12/13:** does `setExposureModeCustom(lensAperture:duration:iso:)` with `autoISO` work on a fixed-aperture phone (giving native shutter priority)? Method names come from a developer blog and must be confirmed in the SDK.
3. **Pixel 8 Pro:** `CONTROL_AE_AVAILABLE_PRIORITY_MODES`, `COLOR_CORRECTION_COLOR_TEMPERATURE_RANGE`, low-light boost support, night mode indicator, `ULTRA_HIGH_RESOLUTION_SENSOR`, which physical cameras are exposed (from 24 Dec: still open).
4. **Galaxy S21 FE:** its Android version (Android 16 features need it), hardware level (manual sensor for bracketing and the shutter-priority loop), RAW, and which physical cameras are exposed.
5. **Deferred processing on iPhone 12/13:** `isAutoDeferredPhotoDeliverySupported` and `isResponsiveCaptureSupported`; whether justScope's adjustment step can work on a deferred photo.
6. **Focus range restriction:** `isAutoFocusRangeRestrictionSupported` on the test iPhones; whether `.far` actually stops near-focus hunting.
7. **Low-light boost on Android:** does it alter the analysis frames enough to confuse the shake dot, motion trigger or ring finder?
8. **iPhone 18 Pro** (no device): confirm the aperture API and that justScope keeps the widest aperture in Scope; Apple's own documentation pages were not reached in this research.
9. **Secondary sources:** phone specs for the Vivo, Xiaomi and Pixel 11 selfie camera come from aggregators or reviews that disagree in places; the Samsung telephoto-RAW limit is a user report.
