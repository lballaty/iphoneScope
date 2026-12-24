# Research: camera-app features worth bringing to justScope

**File:** Design/Research-Camera-App-Features.md
**Description:** Research for the parked "Mount type / scene presets / camera-like functions / reachable controls" idea (Design/Idea-Scope-And-No-Scope-Mode.md), extended with a car (dashcam) mount and an action-camera benchmark. What leading camera, digiscoping, astro, dashcam apps and action cameras offer; what iPhone and Android let third-party apps do; and a ranked, decision-oriented recommendation for both apps. Research only; nothing is built or scheduled.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb)
**Created:** 2026-12-24
**Last Updated:** 2026-12-24
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-f11abb, research sub-agent)

How to read this: sections 1 to 7 are **facts**, each with a link to its source. Where a source is old, secondary or disagrees with another, that is said. Section 8 onwards is **judgment** (ranking, effort, risk), marked as such. Effort is rough and covers **both apps**: **S** = a few days, **M** = one to two weeks, **L** = several weeks or more.

---

## 0. Decision summary (judgment)

**Top 10, in order:**

| # | Feature | Why, in one line |
|---|---|---|
| 1 | **Mount type in framings** (Scope / Tripod / Handheld / Car) | The switch that lets every other item appear only where it helps, without changing anything for today's scope users. |
| 2 | **Level (horizon) indicator** | Cheap, useful in every mount (a tripod scope too), uses only the motion sensor. |
| 3 | **Video pre-roll ("save the last 10–60 s")** | A bird takes off before you press: this catches it. Action cameras sell it as HindSight / Pre-Rec, and it is also the core of a car mode. |
| 4 | **Exposure bracketing (AEB)** | Backlit birds, sky plus dark scope image: three exposures, pick or merge later. Both platforms allow it. |
| 5 | **Hardware buttons you can assign** | Volume up and down doing different things, plus the iPhone 16+ Camera Control as a zoom/EV/focus dial: control without touching the screen. |
| 6 | **Aspect ratio + frame guides** (4:3, 3:2, 16:9, 1:1) | Cheap, expected by everyone who used a real camera; crop at save, guide on screen. |
| 7 | **Reachable layouts**: one-hand portrait, two-hand landscape "grip", left-hand mirror | Needed the moment the phone leaves the scope; the leading apps all design for thumb reach. |
| 8 | **Scene presets as ready-made configurations** | Same mechanism as today's Action preset; little new code once 1, 4, 6 exist. |
| 9 | **Other lenses in no-scope mounts** | Telephoto for birds without a scope; both platforms allow choosing a physical lens, with device-dependent limits on Android. |
| 10 | **Focus bracketing** | Several shots stepping focus: depth through a scope at high magnification, macro without a scope. |

**The 3 to do first:** (1) **Mount type** with nothing but tool hiding behind it, (2) **level indicator**, (3) **video pre-roll**. Reason: the first is the enabler and is invisible to current users; the second is the cheapest visible gain in every mount; the third is the highest new value for birders and is the foundation of the car mount, so it pays twice. Bracketing and aspect ratio come straight after.

**Car (dashcam) mount:** feasible on both phones while justScope stays **on screen** (iPhone cannot use the camera in the background at all; Android can, through a camera foreground service the user starts). Worth doing **only for a wider audience**, built on video pre-roll; see section 6.

---

## 1. What justScope already has (from the iPhone README on `release/build6` and `android/PARITY.md`)

Manual focus with peaking, loupe 4×, focus helper for the scope's knob; auto/manual exposure with EV and "Slowest"; white balance auto/lock/manual; histogram with blown-area marking; Haze, Detail, Contrast, Shadows, Highlights on photos and video; Single, Burst (ranked by sharpness and movement), 12-frame Stack, Video with stabilization, RAW (iPhone: only at 1×); Fast shutter, high-speed burst, **2-second photo pre-capture**; timer 2 s / 5 s / **Steady**; **volume-button and Bluetooth clicker shutter**; Repeat (interval series with timelapse); motion trigger; shake dot and "Moved during the shot"; framings and configurations, with a ready-made **Action** configuration; location and compass direction in photos; heat, battery and storage warnings; night (red) mode; Siri/Shortcuts (iPhone); a second phone or iPad as a remote; Lucky imaging and long star Stack (iPhone; ported on Android, not yet wired).

So several "camera-like" items are **already there**: histogram, highlight warning (close to zebras), peaking, interval timer, pre-capture, burst, remote, shutter on the volume buttons.

---

## 2. Leading third-party camera apps (facts)

### iPhone

| App | What users get (cited) |
|---|---|
| **Halide Mark III** (Lux) | "Process Zero" capture with Apple's computational processing switched off, film-style Looks, a RAW editor, shutter and ISO priority, **adjustable aspect ratios**, composition overlay, focus peaking and loupe, and recently a **zebra** display in a "Levels" menu ([Lux: What's new in Mark III](https://luxoptics.zendesk.com/hc/en-us/articles/46320014892941-What-s-New-in-Halide-Mark-III); [Digital Trends](https://www.digitaltrends.com/phones/halide-mark-iii-brings-artsy-film-magic-to-one-of-the-best-iphone-camera-apps/); [App Store](https://apps.apple.com/us/app/halide-mark-iii-pro-camera/id885697368)). Designed for **one hand**: "all controls fall within easy thumb reach"; gestures like camera dials (swipe up/down exposure, left/right focus) ([Halide Mark II intro](https://medium.com/halide/introducing-halide-mkii-30f9f2bceac3); [Halide for iPad post, thumb-reach map and left-handed switch](https://www.lux.camera/halide-pro-camera-for-ipad/); [dpreview hands-on](https://www.dpreview.com/news/1736260080/hands-on-with-halide-a-new-gesture-based-iphone-camera-app/)). Lux itself wrote that landscape was once "merely fun" and reworked it ([Halide 1.9](https://www.lux.camera/halide-1-9-bleeding-edge/)). |
| **Blackmagic Camera** (free) | Video-first: focus assist and peaking, **zebra**, false colour, frame guides, histogram, 3D LUTs, anamorphic de-squeeze, Apple Watch control ([App Store](https://apps.apple.com/us/app/blackmagic-camera/id6449580241); [Videomaker review](https://www.videomaker.com/reviews/software/blackmagic-camera-review-todays-best-camera-app-for-professionals/); [ProVideo Coalition](https://www.provideocoalition.com/new-blackmagic-camera-and-app-for-iphone/)). |
| **ProCamera** | vividHDR (3 or 5 merged frames, five styles), **manual exposure bracketing** keeping separate RAW frames for Lightroom, low-light / "LowLight HDR" modes, Anti-Shake, Rapid Fire, **custom camera presets** ([ProCamera blog: vividHDR](https://procamera-app.com/en/blog/vividhdr-procamera-first-5-picture-processing/); [v9.3](https://procamera-app.com/en/blog/whats-new-in-procamera-v9-3/); [App Store](https://apps.apple.com/in/app/procamera-raw-manual-camera/id694647259)). Blog posts are older versions. |
| **Moment Pro Camera** | Manual sliders, **zebras, peaking**, timelapse, **slow-shutter motion blur**, a "3D Shutter" with **half press to focus**, Camera Control support for manual settings and **lens choice**, Apple Watch remote ([PetaPixel](https://petapixel.com/2023/11/07/moments-pro-camera-ios-app-adds-prores-log-and-48mp-heif-support/); [App Store](https://apps.apple.com/cy/app/moment-pro-camera/id927098908); [PetaPixel 2018](https://petapixel.com/2018/07/10/moments-pro-camera-app-gives-your-phone-a-dslr-shooting-experience/)). |
| **Obscura** | Clearly labelled **quick-settings menu**, tap / gesture / long-press-to-reset on every control, **spirit level** and grid, **alternative aspect ratios**, highlighting of over/under-exposed areas, separate focus and exposure points ([9to5Mac: Obscura 4](https://9to5mac.com/2023/08/31/obscura-4-launches-as-a-powerful-yet-intuitive-iphone-camera-app/); [TechCrunch](https://techcrunch.com/2023/08/31/iphone-camera-app-obscura-releases-a-new-version-with-ipad-support/); [Stuff: Obscura 2](https://www.stuff.tv/review/app-of-the-week-obscura-2-review/)). |
| **Lightroom Mobile camera** | DNG capture, **HDR capture** (three DNG exposures, aligned, deghosted, merged), live presets; an older "Long Exposure" preview blended a burst into a long exposure without a tripod ([Adobe help: HDR](https://helpx.adobe.com/lightroom/mobile/add-and-capture-photos/capture-photos/capture-hdr-photos.html); [dpreview](https://www.dpreview.com/news/3028095904/lightroom-mobile-update-brings-raw-hdr-capture-mode); [Lightroom Killer Tips, 2018](https://lightroomkillertips.com/technology-previews-come-lightroom-cc-mobile/)). Long Exposure's current status is unknown. |

### Android

| App | What users get (cited) |
|---|---|
| **Open Camera** (free, open source) | **Auto-level** (rotates and crops so the horizon is straight), **exposure bracketing** (choose frame count and stops), **focus bracketing**, HDR with alignment and ghost removal, histogram, **zebra**, peaking, RAW, noise-reduction/night, vendor extensions as "X-" modes; **UI placement** (left-handed, right-handed, icons along top) and **configurable volume keys** (shutter, or focus with both keys = shutter "like a physical camera button", zoom, EV) ([Open Camera help](https://opencamera.sourceforge.io/help.html); [opencamera.org.uk](https://www.opencamera.org.uk/); [history](https://opencamera.org.uk/history.html); [extensions blog](https://sourceforge.net/p/opencamera/blog/2022/06/open-camera-now-supports-camera-vendor-extensions---including-night-sight-on-pixel-6-bokeh-on-samsung-galaxy/)). |
| **Blackmagic Camera for Android** | Same monitoring tools as iOS (focus assist, zebra, frame guides, histogram); supports Pixel 6–9 and recent Galaxy phones; high frame rates (120/240 fps at 720p) on Pixels ([Newsshooter](https://www.newsshooter.com/2024/06/24/blackmagic-camera-for-android/); [Y.M.Cinema 1.3](https://ymcinema.com/2024/09/13/blackmagic-introduces-camera-for-android-1-3-anamorphic-and-high-fps/); [Android Central](https://www.androidcentral.com/apps-software/blackmagics-camera-app-comes-to-more-android-phones)). |
| **MotionCam Pro** | Continuous RAW burst with motion-aware stacking (no shutter lag), RAW video, RAW histogram, clipping map, false colour, peaking; device-dependent ([Play Store](https://play.google.com/store/apps/details?id=com.motioncam.pro&hl=en); [Y.M.Cinema](https://ymcinema.com/2024/07/09/meet-motioncam-real-raw-video-capture-from-android-phones/)). |
| **Lightroom (Android)** | As on iOS; HDR is still a "technology preview" on some Android phones ([Adobe help, Android](https://helpx.adobe.com/si/lightroom-cc/using/capture-photos-mobile-android.html)). |

ProShot and FiLMiC-style apps were not researched in depth; Blackmagic covers the "FiLMiC" video-pro role on both platforms. **Pixel Camera's own modes** (Night Sight, astrophotography, Portrait) are only partly reachable by apps: see section 7.

**What recurs across these apps (fact, from the rows above):** zebras, peaking, histogram, level, aspect ratios, bracketing/HDR, presets, half-press or volume-key focus, one-hand reach. justScope already has peaking, histogram and highlight marking; it lacks level, aspect ratios, bracketing, assignable buttons and one-hand layouts.

---

## 3. Digiscoping, birding and astro apps (facts)

- **PhoneSkope Cam App** exists mainly to **lock the phone to one lens** (the one behind the adapter's hole), because Apple's camera makes this hard; it also turns off autofocus and other controls; it has a spotting-scope/binocular mode. A PhoneSkope staff member said in February 2025 that "the Android app is down at this time"; forum users report poor reviews ([PhoneSkope: dual-lens phones](https://phoneskope.com/dual-lens-smartphone-cameras-part-2/); [Rokslide forum](https://rokslide.com/forums/threads/digiscoping-apps.274964/); [Clifton Cameras](https://www.cliftoncameras.co.uk/Blog/phoneskope-digiscoping-system)). Forum users otherwise recommend general apps (ProCamera, ProCam, Moment) for lens locking.
- **Merlin Bird ID** has **no camera integration** with scopes; Cornell explicitly says Photo ID works on a photo taken through binoculars or a scope, or of a camera's screen, and works offline. The only hardware link found is Swarovski's dG digital-guide binocular ([eBird/Merlin help](https://support.ebird.org/en/support/solutions/articles/48000966225-merlin-tips-and-tricks); [Birda review](https://birda.org/merlin-bird-id-a-comprehensive-app-review/)).
- **NightCap** (iPhone): handheld long exposure by continuous capture and alignment, daylight long exposure **without ND filters**, light trails, star trails with unlimited time, meteor and ISS modes, ISO boost, noise reduction ([NightCap site](https://www.nightcapcamera.com/nightcap-camera/); [App Store](https://apps.apple.com/us/app/nightcap-camera/id754105884); [BBC Sky at Night review](https://www.skyatnightmagazine.com/reviews/accessories/nightcap-camera-app-for-iphone-ipad-review)).

**Gap (inference):** no app found combines one-lens locking with real scope tools (shake detection, Steady, stack, focus helper, remote). justScope's niche is unoccupied; adding general features should not dilute it.

---

## 4. Dedicated-camera features: what each platform lets an app do (facts)

### iPhone (AVFoundation and related)

| Feature | API, and limits | Source |
|---|---|---|
| **Exposure bracketing** | `AVCapturePhotoBracketSettings` with auto brackets (EV bias) or manual (shutter + ISO); count ≤ `maxBracketedCapturePhotoCount`; RAW brackets allowed; no flash or auto still stabilization in brackets; one delegate call per frame | [Apple: Photo capture](https://developer.apple.com/documentation/avfoundation/photo-capture); [WWDC16 501](https://developer.apple.com/videos/play/wwdc2016/501/); [header](https://github.com/theos/sdks/blob/master/iPhoneOS10.3.sdk/System/Library/Frameworks/AVFoundation.framework/Headers/AVCapturePhotoOutput.h) |
| **Hardware buttons** | `AVCaptureEventInteraction` (iOS 17.2+): primary action = volume down, **Action button**, Camera Control; **secondary action = volume up** (if not set, volume up does the primary). Phases began / cancelled / ended, so a "press and hold" can be distinguished | [WWDC25 253](https://developer.apple.com/videos/play/wwdc2025/253/); [dev.to summary](https://dev.to/arshtechpro/wwdc-2025-enhancing-your-camera-experience-with-capture-controls-3mfo) |
| **Camera Control (iPhone 16+)** | `AVCaptureControl` family: `AVCaptureSystemZoomSlider`, `AVCaptureSystemExposureBiasSlider`, custom `AVCaptureSlider` (e.g. focus) and `AVCaptureIndexPicker` (e.g. mode or preset); check `AVCaptureSession.supportsControls` | [WWDC25 253](https://developer.apple.com/videos/play/wwdc2025/253/); [MszPro tutorial](https://mszpro.com/ios-camera-control-button) |
| **Launch from Lock Screen / Action button** | Locked Camera Capture extension, launched from a Control Center, Lock Screen or Action-button control; must use `AVCaptureEventInteraction` | [WWDC24 10204](https://developer.apple.com/videos/play/wwdc2024/10204/) |
| **Lens choice / no auto-switching** | Pick a physical device, or a virtual one with `setPrimaryConstituentDeviceSwitchingBehavior(.restricted …)` or the newer **locked-to-device** behaviour; `AVCaptureDevice.default(for: .video)` is a single lens with no switching | [Apple: .unsupported](https://developer.apple.com/documentation/avfoundation/avcapturedevice/primaryconstituentdeviceswitchingbehavior-swift.enum/unsupported); [Apple forum](https://developer.apple.com/forums/thread/756796); [divine-mobile PR](https://github.com/divinevideo/divine-mobile/pull/11747) |
| **Quality / speed** | `photoQualityPrioritization`; **deferred photo processing** (`isAutoDeferredPhotoDeliveryEnabled`, final image appears later in Photos), **zero shutter lag**, responsive capture (iOS 17+) | [WWDC23 10105](https://developer.apple.com/videos/play/wwdc2023/10105/) |
| **Depth and portrait matte** | Depth data open to apps since iOS 11, **portrait effects matte** since iOS 12; needs depth delivery on; may be nil without a clear subject; the live "Portrait effect" in video is user-controlled from Control Center only | [WWDC17 507](https://developer.apple.com/videos/play/wwdc2017/507/); [Apple forum](https://developer.apple.com/forums/thread/706236) |
| **Animal detection** | `VNRecognizeAnimalsRequest` recognises **cats and dogs only**; other animals need a general classifier (no boxes) or a custom Core ML model | [AppCoda](https://www.appcoda.com/animal-recognition-vision-framework/); [CatDog demo](https://github.com/dingtianran/CatDog) (secondary sources) |
| **Video stabilization** | `cinematicExtendedEnhanced` (iOS 18), `lowLatency` (iOS 26, Center Stage front camera); nothing found saying the Camera app's **Action mode** is available to apps | [WWDC25 319](https://developer.apple.com/videos/play/wwdc2025/319/); [WWDC26 341](https://developer.apple.com/videos/play/wwdc2026/341/) |
| **Two cameras at once** | `AVCaptureMultiCamSession`, A12 and later; must keep `hardwareCost` and `systemPressureCost` below 1 | [WWDC19 225](https://developer.apple.com/videos/play/wwdc2019/225/); [WWDC Notes 249](https://www.wwdcnotes.com/notes/wwdc19/249/) |
| **Heat** | `AVCaptureDevice.systemPressureState`; the session never lowers the frame rate itself; the app should | [WWDC21 10047](https://developer.apple.com/videos/play/wwdc2021/10047/) |
| **Background camera** | **Not allowed**: `videoDeviceNotAvailableInBackground`; multitasking camera access is iPad-only (Stage Manager) | [Apple docs](https://developer.apple.com/documentation/avfoundation/avcapturesession/interruptionreason/videodevicenotavailableinbackground); [Apple: multitasking on iPad](https://developer.apple.com/documentation/avkit/accessing-the-camera-while-multitasking-on-ipad) |

**Not available to iPhone apps (facts):** Apple's **Night mode** multi-frame pipeline. A developer reports Apple's DTS said so; an older developer statement agrees ([FieldCam issue](https://github.com/DSH-user-2312/fieldcam/issues/18); [Gadget Hacks](https://ios.gadgethacks.com/how-to/get-night-mode-older-iphone-models-shoot-low-light-scenes-like-iphone-11-12-0384372/)). Apps get some of Apple's multi-frame fusion through `photoQualityPrioritization = .quality`, but this is from memory, not verified in this research. Action-mode video was not found as an API.

### Android (Camera2 / CameraX)

| Feature | API, and limits | Source |
|---|---|---|
| **Extensions** (Night, HDR, Auto, Bokeh, Face Retouch) | CameraX `ExtensionsManager.isExtensionAvailable()`; **not with `ImageAnalysis`**; strength control where supported; "night mode indicator" needs CameraX 1.7 + Android 16. CameraX ≤ 1.5 loses extensions on some devices from 1 Nov 2026 | [Android: Extensions API](https://developer.android.com/media/camera/camerax/extensions-api); [AOSP](https://source.android.com/docs/core/camera/camerax-vendor-extensions) |
| **Pixel 8 Pro extensions** | Reports say Google implements **only Night** on Pixels (Night Sight via CameraX from Pixel Camera Services 1.2, Android 14); bokeh/HDR/face retouch apparently not. **Not confirmed on the device** | [Android Authority via Mishaal Rahman feed](https://t.me/s/MishaalAndroidNews?after=1129); [Open Camera blog](https://sourceforge.net/p/opencamera/blog/); [SamMobile (2022)](https://www.sammobile.com/news/samsung-supports-3rd-party-camera-app-devs-better-than-google/) |
| **Lens choice** | Camera2 logical multi-camera with `setPhysicalCameraId`; CameraX through `Camera2Interop.Extender.setPhysicalCameraId`; which lenses are exposed is **up to the maker** (an S21 Ultra exposed no telephoto) | [Android: Multi-camera API](https://developer.android.com/media/camera/camera2/multi-camera); [CameraX group](https://groups.google.com/a/android.com/g/camerax-developers/c/BsXJGFjGFQg); [Samsung forum](https://forum.developer.samsung.com/t/accessing-telephoto-lens-using-camera2-or-camerax-in-s21-ultra/13843) |
| **Bracketing** | No dedicated API; a burst of requests with manual `SENSOR_EXPOSURE_TIME`/`SENSOR_SENSITIVITY` (how Open Camera does AEB with Camera2) | [Open Camera help](https://opencamera.sourceforge.io/help.html); [CaptureRequest](https://developer.android.com/reference/android/hardware/camera2/CaptureRequest) |
| **Ultra HDR photos** | `ImageCapture.OUTPUT_FORMAT_JPEG_ULTRA_HDR` (CameraX 1.4+, Android 14+); with Night extension on Pixel 9/10 (CameraX 1.5) | [ImageCapture reference](https://developer.android.com/reference/androidx/camera/core/ImageCapture); [CameraX 1.5 blog](https://android-developers.googleblog.com/2025/11/introducing-camerax-15-powerful-video.html) |
| **Face detection** | Camera2 `STATISTICS_FACE_DETECT_MODE` (per-device support) or ML Kit face detection; no built-in animal/bird detector | [ML Kit](https://developers.google.com/ml-kit/vision/face-detection/android); [vision-camera issue](https://github.com/margelo/react-native-vision-camera/issues/4174) |
| **Preview stabilization** | `CONTROL_VIDEO_STABILIZATION_MODE_PREVIEW_STABILIZATION` (Android 13+), crop up to 20 %; no horizon-lock API found | [AOSP](https://source.android.com/docs/core/camera/camera-preview-stabilization) |
| **Two cameras at once** | CameraX `ConcurrentCamera` (1.3+), dual only, 720p or 1440p max; Pixel 9 yes, Pixel 4a no; check at runtime | [ConcurrentCamera](https://developer.android.com/reference/androidx/camera/core/ConcurrentCamera); [CameraX group](https://groups.google.com/a/android.com/g/camerax-developers/c/2yo8L4CT97k) |
| **Background camera** | A **camera foreground service** (`FOREGROUND_SERVICE_CAMERA`, Android 14+ type rules); cannot be **started** from the background or at boot (while-in-use rule); Play Console declaration needed | [Android: FGS types required](https://developer.android.com/about/versions/14/changes/fgs-types-required); [FGS service types](https://developer.android.com/develop/background-work/services/fgs/service-types) |

**Not available to Android apps (facts / strong inference):** Pixel's Night Sight internals and astrophotography mode beyond the Night extension; Portrait (bokeh) on Pixels, reportedly; telephoto on some phones.

---

## 5. Action cameras as a benchmark (facts, then comparison)

- **GoPro HERO13 Black:** **HindSight** (up to 30 s before you press), **Scheduled Capture**, **Duration Capture** (15 s to 2 h), HyperSmooth 6.0, **360° Horizon Lock**, TimeWarp 3.0, **Looping video**, **voice control** (about 13–14 commands, 11 languages) ([Newsshooter](https://www.newsshooter.com/2024/09/04/gopro-hero-13-black/); [GoPro datasheet copy](https://cdn.e-misija.si/pdf/GoPro13-Black.pdf)). **QuikCapture**: one press of the shutter turns the camera on and records with the last settings ([GoPro support](https://community.gopro.com/s/article/What-is-QuikCapture-and-How-Does-it-Work?language=en_US)).
- **DJI Osmo Action 5 Pro:** **Pre-Rec** (5 s to 1 min per reviews; up to 5 min per one guide, unconfirmed), **Loop recording** (DJI suggests it for driving; it does **not** auto-start on power), four stabilization modes including **HorizonSteady** (360°) and HorizonBalancing (±45°), scheduled recording ([DJI user manual](https://dl.djicdn.com/downloads/DJI_Osmo_Action_5_Pro/UM/20250523/DJI_Osmo_Action_5_Pro_User_Manual_v1.0_en.pdf); [360rumors](https://360rumors.com/dji-osmo-action-5-pro-the-new-best-action-camera/)).
- **Insta360 Ace Pro 2:** **Loop recording** and a separate **Dashcam** mode (loop by storage size, time watermark), **Auto Dash** (powers on and records when external power appears), **Pre-recording up to 120 s**, gesture and voice control (not together with pre-recording), QuickCapture ([Insta360 manual](https://res.insta360.com/static/affce54abdcb36e121573fa1034e18bf/Ace%20Pro%202_UserManual_EN.pdf); [product page](https://www.insta360.com/product/insta360-ace-pro2)).

### Comparison table

"Possible" names the API and a judgment of value for justScope users (birders/digiscopers first, then general handheld/car use).

| Action-camera feature | Phone apps today | justScope today | justScope possible (API) | Value for our users (judgment) |
|---|---|---|---|---|
| HindSight / Pre-Rec (video before the press) | Dashcam apps keep loops; no general camera app found with video pre-roll | Photo pre-capture 2 s only | **Yes**: ring buffer of short encoded segments. iPhone `AVAssetWriter` segments; Android `MediaCodec`/`MediaMuxer` or CameraX `Recorder` segments | **High**: take-offs, landings, feeding |
| Looping video | Dashcam apps (AutoBoy, DailyRoads) | No | Yes, same mechanism, oldest segment deleted | High for car mount only |
| Stabilization (HyperSmooth-like) | Phone OS stabilization | Video stabilization on/off | Already uses the OS (iPhone `cinematicExtendedEnhanced`; Android `PREVIEW_STABILIZATION`) | Medium; scope mount needs none |
| Horizon levelling / lock | Open Camera auto-level for photos | No | Photos: yes (rotate+crop from gravity, `CMMotionManager` / `SensorManager`). Video ±small tilt: own GPU step (justScope has one for video adjustments). 360° lock: no (needs wide over-capture) | Medium; level **indicator** is the cheap part |
| TimeWarp / hyperlapse | Apple Camera timelapse | Repeat + timelapse (still camera) | Stabilized moving hyperlapse: hard, low value | Low |
| Scheduled capture | NightCap / few | No (Repeat starts on press) | Yes: start a Repeat run or recording at a set time while the app is open (both) | Medium: dawn at a nest |
| Duration capture | Some | Repeat has stop-after-time | Extend to Video: stop after N minutes | Low–medium, S |
| Voice control | iPhone Siri | iPhone: Siri/Shortcuts (App Intents) | Android: Play-Store-only Assistant actions; on-device speech recognition possible but noisy outdoors | Low; remote and clicker already solve it |
| QuikCapture (one press from off) | iPhone Lock Screen camera extensions | No | iPhone: Locked Camera Capture extension + Action button control; Android: secure camera intent from lock screen | Low–medium, M |
| Presets per activity | Pro apps' presets | Configurations + Action preset | Scene presets via Mount type | High (cheap) |
| GPS / telemetry | Dashcam apps (SRT subtitles, overlays) | Location + direction in metadata | Per-second track as subtitle sidecar or burned-in overlay | Car only |
| Burst / night lapse / star trails | NightCap, Pixel | Burst, Stack, Lucky, star stack, star trails (iPhone) | Already ahead | — |
| Slow motion (high frame rate) | Blackmagic 120/240 fps (Pixel) | No | iPhone high-fps formats; Android CameraX high-speed / Camera2 constrained high-speed | Medium: wing beats; but scope shake gets slower too |
| Flat / log profile | Blackmagic, Moment (Apple Log on recent Pro iPhones) | No | Apple Log only on recent Pro models (not the test phones); Android 10-bit HLG device-dependent | Low |
| Mounts and orientation lock | Phones rotate UI | Portrait UI | Landscape grip layout, orientation lock per mount | Medium–high off-scope |
| Remote from phone / watch | Blackmagic, Moment: Apple Watch | Second phone, iPad, browser remote (Android, not wired) | Apple Watch: WatchConnectivity (iPhone only) | Low (remote exists) |
| Live streaming | Blackmagic, others | No | Possible, large | Out of scope |

---

## 6. Car (dashcam) mount (facts, then fit)

### What dashcam apps offer (facts)

- **Phone-only apps** such as **AutoBoy** (Android): loop recording with deletion of the oldest files at a maximum size, crash (G-) sensor, **auto start/stop on car dock, power, Bluetooth, GPS**, background recording with a small floating preview, SRT subtitles with time, GPS and address ([AutoBoy on APKMirror](https://www.apkmirror.com/apk/autoboy/autoboy-dash-cam-blackbox/); [tech.co roundup](https://tech.co/dash-cams/best-dash-cam-app)). DailyRoads Voyager: loop, G-sensor, GPS logging ([mobilemarketingreads](https://www.mobilemarketingreads.com/best-dash-cam-apps-for-android-and-iphone/)). These roundups are secondary sources.
- **Nexar** (iPhone and Android) is a companion app for Nexar's own dash cameras: loop on the card, g-sensor clips protected and uploaded, parking mode; its cameras do not work with CarPlay ([Nexar Beam](https://www.getnexar.com/the-dash-cams/nexar-beam-gps-dash-cam-b); [Nexar Classic, App Store](https://apps.apple.com/us/app/nexar-classic/id996931497)).
- **Google's Dashcam** app is for cars running Android Automotive OS, not for phones or Android Auto ([AOSP: Integrate Dashcam](https://source.android.com/docs/automotive/hmi/dashcam)).

### What the phones allow (facts)

- **iPhone:** no camera use in the background; the app must stay on screen (section 4). Starting automatically: a **Shortcuts personal automation on "CarPlay connects" or a Bluetooth device** can now run without asking ([Apple Shortcuts guide](https://support.apple.com/en-au/guide/shortcuts/apd602971e63/ios)); justScope already has App Intents, so "open justScope and start car recording" is reachable that way. Heat: `systemPressureState`; justScope already warns and cools the live view.
- **Android:** a camera **foreground service** keeps recording with the screen off or another app (navigation) in front, but it must be started from a visible activity; it cannot be started from a Bluetooth broadcast or at boot (while-in-use rule) ([Android FGS types](https://developer.android.com/develop/background-work/services/fgs/service-types)). Android Auto connection can be read with the `CarConnection` API, documented for car apps ([Android: Connection API](https://developer.android.com/training/cars/apps/library/connection-api)).
- **Front plus rear at once** on one phone: `AVCaptureMultiCamSession` / CameraX `ConcurrentCamera` (section 4), but a phone at the windscreen sees forward and the driver, not the road behind; a rear view needs a **second phone at the rear window**.

### Law and safety in the Czech Republic / EU (facts; popular-legal sources, not the primary texts)

- **Holding the phone while driving is an offence**, § 7(1)(c) of Act 361/2000: the driver must not hold a phone or "other recording device" in the hand or otherwise; a phone fixed in a holder is not a breach, but the driver must still pay full attention. Fine 2 500–3 500 CZK on the spot, 4 000–10 000 CZK in proceedings, plus 4 points (2024 rates) ([chybelomalo.cz](https://chybelomalo.cz/auto/telefon-za-volantem/); [tiscali.cz](https://www.tiscali.cz/telefon-v-drzaku-chytre-hodinky-a-sluchatka-co-je-za-volantem-legalni-a-co-uz-je-prestupek-v-cr-a-zemich-eu-833042)).
- **Recording** with a dashcam is legal in Czechia; no special law, general GDPR and Civil Code § 88 apply. **Passing footage** to police, an insurer or a court is a legitimate purpose; **publishing** footage with recognisable faces or plates without a legal ground breaches GDPR, and ÚOOÚ has fined a driver for it (decision UOOU-02771/22-34, as reported). ÚOOÚ's older position recommended keeping ordinary footage **no longer than about two days**, i.e. loop recording ([tipcars](https://magazin.tipcars.com/nase-tema/palubni-kamera-auto-pravidla-pouzivani-532025.html); [arecenze.cz](https://www.arecenze.cz/clanky/dal-na-site-zaznam-z-autokamery-urad-mu-naparil-pokutu-gdpr-bohuzel-chrani-i-zlodeje-lide-ty-pravidla-neznaji/); [ebolestne.cz](https://www.ebolestne.cz/clanky/palubni-kamera-gdpr)). Sources disagree on whether GDPR applies to a private dashcam at all; most say it does (the EU court's Ryneš ruling, 2014).
- **Other EU countries differ** (some restrict or ban dashcams); check before travelling ([banky.cz](https://www.banky.cz/clanky/palubni-kamera-v-aute-na-cestach-po-evrope-kde-ji-radeji-vypnout/)). This was not researched per country.

### How a car mount would fit justScope (judgment)

- **Framings:** "Car front" and "Car rear" framings with Mount = Car, each with a **fixed zoom** (e.g. 1× front for the road, 1.5–2× rear through a small window), locked focus at infinity, auto exposure with a short Slowest (motion), stabilization on, Video mode, loop length and storage cap. This is exactly what framings already store; Mount = Car adds loop and event settings and a **driving screen** (big "Saved" button, nothing else to touch).
- **Event clip:** a sharp jolt from the accelerometer (the shake detection already reads it) or a press of a Bluetooth clicker/volume button **locks** the current segment plus the previous one(s), i.e. the video pre-roll feature with a trigger. Clips stay in the app's own storage, not Photos, until saved on purpose; loop footage older than the cap is deleted, matching ÚOOÚ's "short retention" advice.
- **Safety by design:** everything set before driving; starting by Shortcuts (CarPlay/Bluetooth) on iPhone, by one tap on Android; no settings reachable while moving (GPS speed > ~10 km/h hides them); a plain notice in the car framing about not holding the phone and about sharing footage.
- **Rear window:** a second phone with justScope; the existing remote link could show it on the front phone later. Not needed for a first version.
- **Value:** small for birders, real for a wider audience. **Effort:** M on top of video pre-roll (loop management, event lock, driving screen, heat handling for a hot windscreen), L with GPS overlay and Android foreground service. **Risks:** heat on a sunny windscreen (iOS stops the camera when critical); battery and storage; legal exposure if the app encourages sharing; App Store/Play review of a background-camera service on Android; "safety" claims the app cannot back.

---

## 7. One-handed and orientation ergonomics (facts, then judgment)

**Facts:** Halide designed all controls "within easy thumb reach" at the bottom, uses dial-like swipes, lets users customise its Quick Bar, and on iPad added a one-tap left-handed layout ([Halide Mark II](https://medium.com/halide/introducing-halide-mkii-30f9f2bceac3); [Halide for iPad](https://www.lux.camera/halide-pro-camera-for-ipad/)). Open Camera offers left-handed, right-handed and "icons along top" layouts, and configurable volume keys including focus-on-volume with both keys as the shutter ([Open Camera help](https://opencamera.sourceforge.io/help.html)). Moment has a half-press-to-focus on-screen shutter ([PetaPixel](https://petapixel.com/2018/07/10/moments-pro-camera-app-gives-your-phone-a-dslr-shooting-experience/)). On iPhone, volume up and down can be given different actions, and the Camera Control can be a dial ([WWDC25 253](https://developer.apple.com/videos/play/wwdc2025/253/)). justScope is tested at 320 × 693 pt (Display Zoom), so space is tight.

**Judgment:**
- **Portrait, one hand:** shutter, zoom and one user-chosen control (EV by default) in the bottom third; everything else one level deeper; a left/right mirror switch.
- **Landscape, two hands:** the screen rotates with the phone; shutter and zoom under the right thumb near the volume buttons (like a camera grip), settings under the left; picture full width.
- **Buttons:** volume down = shutter (today), **volume up = assignable** (focus lock / AF-ON "back-button focus", EV step, Steady, save pre-roll); hold = half-press focus. iPhone 16+ Camera Control: zoom, EV and a custom **focus** slider. Android has no Camera Control equivalent.
- **Scope and tripod keep today's layout**, rotating in landscape.

---

## 8. Ranked recommendation (judgment; facts it rests on are in sections 2–7)

Columns: **Birders** = value with a scope or for wildlife; **Handheld** = value for general use without a scope; **Fit** = fit with "one lens, full control"; **iPhone / Android** = feasibility and API.

### Quick wins

| Feature | Birders | Handheld | Fit | iPhone | Android | Effort | Risks |
|---|---|---|---|---|---|---|---|
| Mount type field (hide/show tools only) | Med | High | Good (scope default unchanged) | App logic | App logic | S–M | Scope users must see no change; migration of saved framings |
| Level indicator | Med (tripod horizon) | High | Good | `CMMotionManager` gravity | `SensorManager` gravity/rotation vector | S | Wrong when the phone sits at an angle on an angled eyepiece: show only in tripod/handheld or relative to calibration |
| Aspect ratio + frame guides | Low–Med | High | Neutral | Crop at save; guide overlay | Same; `ViewPort`/crop | S | RAW stays full-frame; record the ratio in the setup record |
| Configurable zebra threshold (extend blown marking) | Med | Med | Good | Existing analysis | Existing analysis | S | Little; naming ("Exposure warnings" vs "zebras") |
| Volume-up assignable + hold for focus | High (no screen touch) | High | Good | `AVCaptureEventInteraction` secondary action | `onKeyDown` volume keys | S | Bluetooth clickers send "volume up": the default must stay shutter |
| Scheduled start of Repeat/Video | Med (dawn) | Low | Good | Timer while app open | Same (FGS if screen off) | S | App must stay open on iPhone |

### Worth doing

| Feature | Birders | Handheld | Fit | iPhone | Android | Effort | Risks |
|---|---|---|---|---|---|---|---|
| **Video pre-roll (10–60 s)** | **High** | High | Good | `AVAssetWriter` segment ring | `MediaCodec`/`MediaMuxer` or CameraX `Recorder` segments | M | Heat and battery while buffering; storage; must not drop frames (video adjustments already on GPU) |
| **Exposure bracketing** | Med–High (backlit) | High | Good | `AVCapturePhotoBracketSettings` (EV or manual) | Camera2 burst with manual exposure | S iPhone / M Android | Movement between frames through a scope; optional merge later (M) |
| Camera Control dials (iPhone 16+) | Med | High | Good | `AVCaptureSystemZoomSlider`, `…ExposureBiasSlider`, custom `AVCaptureSlider` for focus, `AVCaptureIndexPicker` for mode | — (no equivalent) | S | Parity gap (Android has none); test devices are iPhone 12/13, which lack it |
| Reachable layouts (portrait one-hand, landscape grip, left-hand) | Low (on scope) | High | Good | SwiftUI layout | Compose layout | M–L | Two layouts to test at 320 pt; regression risk in the panel |
| Scene presets (Portrait, Backlit, Landscape, Sports, Macro, Night handheld) | Med | High | Good if offered once like Action | Configurations | Configurations | S each, after Mount | Over-promising: "Portrait" without real blur on Pixel (see below) |
| Other lenses in no-scope mounts | Med (telephoto birds) | High | Breaks "one lens" only off-scope | Physical device or locked constituent switching | `setPhysicalCameraId`; maker-dependent | M | Tele lens missing or hidden on some Androids; macro auto-switch must stay off |
| Focus bracketing | Med (depth at high magnification) | Med (macro) | Good | Manual `lensPosition` steps | `LENS_FOCUS_DISTANCE` steps | S–M; merge L | Merging (focus stacking) is the hard part; offer frames only first |
| Long-exposure / ND simulation (average frames) | Low | Med (water, crowds) | Good (reuses Stack/star stack) | Existing stack code | Existing `StarStack.kt` | S–M | Needs a still mount; naming |
| Slow motion | Med (wing beats) | Med | Neutral | High-fps `activeFormat` | Constrained high-speed / CameraX high-speed | M | Lower resolution; makes scope shake obvious |

### Only if a wider audience is the goal

| Feature | Birders | Handheld | Fit | iPhone | Android | Effort | Risks |
|---|---|---|---|---|---|---|---|
| **Car (dashcam) mount**: loop, event lock, fixed zoom per window, driving screen | Low | Med–High (drivers) | Weak (a different product) | Foreground only; start by Shortcuts CarPlay/Bluetooth automation | Camera foreground service started by the user; `CarConnection` for Android Auto | M on top of pre-roll; L with GPS overlay | Heat on windscreen, legal/GDPR exposure, distraction; see section 6 |
| Face/eye focus | None | Med | Neutral | Vision face rectangles / landmarks | ML Kit or Camera2 face statistics | M | Useless for birds |
| Bird/animal detection and tracking AF | High in principle | Med | Good | Custom Core ML model (Vision only knows cats/dogs) | Custom TFLite model (ML Kit custom object detection) | L | Model size, licence, accuracy on blurred scope images, battery |
| Own HDR merge (Lightroom/ProCamera style) | Med | Med | Neutral | From brackets | From brackets; Ultra HDR output via `OUTPUT_FORMAT_JPEG_ULTRA_HDR` | M | Ghosting; adds a second "look" pipeline |
| Horizon-locked video (small tilt) | Low | Med | Neutral | Own rotate+crop on the existing GPU step | Same | M | Crop; heat |
| Lock-screen / Action-button launch (QuikCapture-like) | Low–Med | Med | Neutral | Locked Camera Capture extension | Secure camera intent | M | Extension sandbox limits |
| Apple Watch remote | Low | Med | Neutral | WatchConnectivity | — | M | Parity gap; remote already exists |
| Flash / torch | None | Low | Neutral | `flashMode` / torch | `FLASH_MODE` | S | Trivial but low value |

### Not feasible (or not worth it)

| Item | Why |
|---|---|
| Apple's Night mode in justScope | Not available to apps (section 4). justScope's own Stack and Lucky already do multi-frame low light. |
| Pixel Portrait blur through the extension | Pixels reportedly expose only the Night extension; and extensions cannot run with `ImageAnalysis`, which justScope uses for peaking/shake/trigger. iPhone portrait matte is possible but needs a dual-camera device and makes no sense through a scope. |
| Night Sight on Pixel as a justScope mode | Possible only as the Night extension, without `ImageAnalysis` (no shake dot, peaking or trigger while on); iPhone has no equivalent: a parity break. |
| Camera in the background on iPhone (dashcam with another app in front) | Not allowed. |
| 360° horizon lock | Needs a much wider capture than a phone's main lens. |
| Live streaming, log video | Off-identity; heavy. |

---

## 9. Uncertainties and what to verify before building

- **Pixel 8 Pro extensions:** run `ExtensionsManager.isExtensionAvailable` for every mode on the test phone; the "Night only" statement is from secondary reports.
- **Pixel 8 Pro physical lenses:** check which physical camera IDs (main, ultrawide, 5× tele) are exposed to apps.
- **Camera Control and `photoQualityPrioritization` behaviour** were not tested; test phones (iPhone 12/13) have no Camera Control.
- **Czech legal points** come from popular-legal articles; read the ÚOOÚ position and the decision before writing any in-app legal notice.
- **Video pre-roll heat cost** must be measured on the iPhone 12 and Pixel before promising 60 s.
- Several app facts come from reviews or older developer posts (dates noted above); features may have changed.
