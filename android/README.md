# justScope for Android

**File:** android/README.md
**Description:** What the Android (Google Pixel) version of justScope does, how to build and test it, how a tester installs it, and what is still to come.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
**Created:** 2026-12-24
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb, playaab): Google Play build and version numbers

justScope for Android is the camera app for digiscoping, built natively for Android (Kotlin, Camera2, Jetpack Compose). It is a separate app from the iPhone version with the same behaviour and the same words. It is written first for the **Google Pixel 8 Pro** (Android 17) and works on Android 11 or later. English and Czech: it follows the phone's language, and Android 13+ also offers **Settings → Apps → justScope → Language**.

## What it does

The same features as the iPhone app's camera, described in the main [README](../README.md):

- **Camera:** stays on the main lens (zoom stops just below the telephoto switch, about 4.9× on a Pixel 8 Pro); tap to focus and expose and lock (Tap: Focus + expo / Focus / Expo); manual focus with −, +, ∞; AF centre; All auto; peaking.
- **Exposure:** Auto with EV, Lock AE, EV 0, Slowest (Any, 1/250, 1/500, 1/1000 s); Manual ISO and shutter.
- **Colour:** white balance Auto / Lock / Manual (Temp, Tint, measured temperature); Picture: Haze, Detail, Contrast, Shadows, Highlights, Enhanced / Original live view.
- **Shoot:** Single, Burst (5–30, keep 1–10 or all, high-speed burst from live frames), Stack (12 frames, 9 combined), Video (up to 1920 px, stabilization), RAW (DNG) too, Fast shutter, Pre-capture, Repeat with timelapse, motion trigger (Low / Med / High, Armed), timer 2/5/10 s and Steady.
- **Screen:** loupe 4× (drag, double-tap, overview), full screen, grid, exposure warnings (histogram, blown areas), shake dot, night mode, screen off, phone warnings (heat, battery, storage), last-photo review (Fit / Centre 100%).
- **Setups:** framings and configurations, the Action preset, setup caption in each photo (EXIF and UTF-8 XMP).
- **Location and direction** (Setups › Location, off by default; asks for location once): GPS position and altitude, the compass direction the scope points (true north, or magnetic without location access) and its angle above the horizon, in each photo (EXIF GPS and XMP), RAW (DNG position) and video (MP4 location). Coordinates are never written to the log. **Calibrate aim…** (after each mounting): aim the scope at a landmark and enter its bearing from a map (or leave it empty and aim the scope level, tilt only); from then on the **scope's** direction and angle are recorded instead of the phone camera's, which matters when the phone sits at an angle to the scope (angled eyepiece). Each photo records whose aim it is and how it was calibrated.
- **Diagnostics:** always-on log; Send diagnostics shares the log and a camera report (every camera characteristic of the phone).

- **Astro:** Lucky (Moon, Planet), long Stack (50–300 frames) with dark frames, star trails, the night configurations Moon, Planets, Stars, Night scene; scope focus helper and the loupe's focus number.
- **Screen extras:** Bright view (+1…+4 stops, screen only), zoom buttons 1×–4×, Edge protection, live-picture notes (very dark, long shutter, slow, manual exposure far off), "… start anyway?" before a video, stack or Repeat on a red warning, yellow dot on More… for hidden changes, "?" buttons into the manual, View the log.
- **Review:** the last-photo thumbnail opens the Review module (Recent, justScope album, all photos; Flag, Reject, Delete, Compare, 100 %, Info with map, Edit with Revert); every save is checked to be in the gallery.
- **Video:** picture adjustments on every frame (GPU), setup record and location as XMP.
- **Remote from a computer** (⋯ menu): a browser on the same Wi-Fi (Windows, Mac, tablet) sees the live picture and controls the camera, with a pairing code; nothing installed.

Not on Android: the iPhone's phone/iPad remote (Apple-only link) and **Siri/Shortcuts** (iPhone only). Every difference from the iPhone, with its reason, is in [PARITY.md](PARITY.md).

## For the tester: installing on the Pixel (Czech below)

1. Get the file **justScope-android.apk** (for example by e-mail or WhatsApp) and open it on the phone.
2. Android asks to allow installing apps from that app (e-mail, WhatsApp or Files). Tap **Settings**, turn on **Allow from this source**, go back, tap **Install**.
3. Open **justScope**, allow the **camera**.
4. After testing: **⋯ → Send diagnostics** and send it back. This sends the app's log and the camera report, which lets development show the Pixel's exact camera limits.

### Pro testera: instalace na Pixel

1. Získejte soubor **justScope-android.apk** (např. e-mailem nebo přes WhatsApp) a otevřete ho v telefonu.
2. Android se zeptá, zda povolit instalaci aplikací z tohoto zdroje (e-mail, WhatsApp nebo Soubory). Klepněte na **Nastavení**, zapněte **Povolit z tohoto zdroje**, vraťte se a klepněte na **Instalovat**.
3. Otevřete **justScope** a povolte **fotoaparát**.
4. Po testování: **⋯ → Odeslat diagnostiku** a pošlete ji zpět. Odešle se záznam aplikace a zpráva o kameře, podle které se v emulátoru nastaví přesné limity kamery Pixelu.

## Building

Needs Android Studio (for the SDK and its Java runtime). From this folder:

```
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
./gradlew testDebugUnitTest assembleDebug
```

The APK is `app/build/outputs/apk/debug/app-debug.apk`. It is signed with the debug key: fine for testers installing it directly, not for the Play Store.

**Google Play build:** `./gradlew bundleRelease` makes `app/build/outputs/bundle/release/app-release.aab`, signed with the same permanent key as the GitHub APKs (`~/.android/justscope-signing.properties`; without it the bundle is unsigned). Version numbers: `versionCode` = major × 10000 + minor × 100 + patch (1.0.0 → 10000), one number line for Play and GitHub, so every later build from either place is newer than the GitHub 0.3.0 APK (4). For the GitHub testers to move to Play without uninstalling, Play App Signing must use this same key as the app signing key (Play Console: change app signing key, export and upload from Java keystore with Google's PEPK tool) rather than a Google-generated one. Play requires target API 36 for new apps from 31 Aug 2026; `targetSdk` is 36.

## Testing

- **Unit tests:** `./gradlew testDebugUnitTest` (camera maths, settings, analysis, adjustments, white balance, burst/stack, Repeat, motion trigger, Setups, captions, profiles, Czech completeness).
- **Emulator:** create a Pixel 8 Pro emulator in Android Studio, install the APK, then `python3 tools/emulator_ui_test.py`. It drives the app by control name, checks each result in the app's own log, and saves screenshots to `/tmp/justscope-ui-test`. It starts from a clean app.
- **Real camera limits on the emulator:** `tools/load_camera_profile.sh profiles/pixel-8-pro-estimate.json` (an estimate), or the tester's `camera-report.json` from Send diagnostics (exact). `--clear` removes it. An orange label shows when a profile is in use.
- **What only a real phone can check:** focus and sharpness through a scope, real manual focus/exposure/white balance, RAW files, the motion trigger firing on a real subject, heat behaviour.
- **Logs:** `adb logcat -s justScope` shows the same JSON lines as the log file.

## Tools

| Tool | What it does |
|---|---|
| `tools/emulator_ui_test.py` | End-to-end emulator test (every control, Review, video XMP, remote pairing and commands) |
| `tools/make_tester_folder.sh` | Signed release APK, manual HTML + PDF (Czech, English) and install steps in a new folder in Downloads |
| `tools/load_camera_profile.sh` | Load or clear a camera profile |
| `tools/make-scope-scene.py` | Outdoor through-the-scope test picture |
| `tools/emulator_scene.py` | Turn the emulator's camera (gRPC); posters do not show on emulator 37.3 |
