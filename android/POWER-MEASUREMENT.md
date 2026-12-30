# Measuring justScope's battery use on Android

**File:** android/POWER-MEASUREMENT.md
**Description:** How to measure what the battery package (branch feat/batterypackageandroid) saves on a real Android phone: the 30-minute drain, Battery Historian on the Samsung (Galaxy S21 FE), the Android Studio Power Profiler on a Pixel, and the app's own log lines to read alongside. Based on the research report's section (d) (RESEARCH-camera-link-display-power.md).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, batterypackageandroid)
**Created:** 2026-12-27
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, focusstreamrate: the browser's rate row)

## What the battery package changes, and what to look for

| Change | Expected saving | Log line that shows it working |
|---|---|---|
| Preview left out of the camera's request while the screen is dark, and the window at its lowest brightness | Screen and compositing while a browser remote is used | `battery.preview` (shown false/true, why), `battery.screen` (dark / lit) |
| Location updates: **When I move** (default) | GPS mostly off on a tripod | `location.updates` (mode, quality, minDistanceM), `location.single_fix` (why: start, refresh, shutter press) |
| Location updates: **Once per session** | GPS off after the first good fix | `location.once_done` (accuracy, seconds) |
| Browser asks for the rate it needs (12 / 4 / 1 a second, nothing when its tab is hidden; 12 while peaking, the loupe or the focus assistant is shown, within 20 s of a touch or of the picture changing, and always with "slower live picture when idle" off), capped by the saver and the heat, paused during Lucky and long stacks | Encoding, Wi-Fi, the browser's decoding | `remote.stream_rate` (fps, size, quality, why) |
| Power saver on with Android's Battery saver | As the saver | `power_saver.system_saver`, `power_saver.change` (why: "Android Battery saver on") |
| Camera at 10 fps when the picture has been still 10 s (saver on) | Camera sensor and processing | `battery.still_picture`, `power_saver.camera_rate` ("picture still 10 s") |
| Cool-down between Lucky or long-stack runs on a warm phone | Avoids throttling | `battery.heat`, `battery.cool_down` |

## 30-minute drain (both phones)

Fixed screen brightness (Settings → Display → brightness at about 50 %, adaptive brightness off), Wi-Fi on, the same scene, the phone on a tripod, unplugged, charged above 80 %.

1. `adb shell dumpsys batterystats --reset`
2. Unplug the USB cable (or `adb shell dumpsys battery unplug` while it stays connected for logging, then `adb shell dumpsys battery reset` at the end).
3. Run one arm for 30 minutes:
   - **A:** build 12 without this branch, browser remote connected and watched, saver on.
   - **B:** this branch, same set-up.
   - **C:** this branch, browser tab hidden for the last 15 minutes.
4. `adb bugreport bugreport-<arm>.zip`
5. Note the battery percentage at the start and end, and copy the app's diagnostics log (⋯ → About and diagnostics → View the log, or Send diagnostics).

Run each arm three times on a cool phone, letting it cool for 15 minutes between runs. Compare the percentage used and the per-app breakdown.

## Battery Historian (Samsung Galaxy S21 FE)

Google no longer maintains Battery Historian, but it still reads a bugreport and shows the camera, GPS, screen, Wi-Fi and CPU per app over time ([setup](https://developer.android.com/topic/performance/power/setup-battery-historian)).

1. Start it with its Docker image, as in the guide.
2. Open `bugreport-<arm>.zip`.
3. Read: the app's **Camera** bar (on all the time while the camera runs), **GPS** (B should show short bursts, not a solid bar), **Screen brightness**, **Wi-Fi** traffic (B and C lower), and **CPU**.

## Android Studio Power Profiler (Pixel 6 or later)

The Power Profiler reads the phone's on-device power rails (display, camera, GPS, Wi-Fi, CPU) live ([Power Profiler](https://developer.android.com/studio/profile/power-profiler)).

1. Connect the Pixel by USB with USB debugging on.
2. Android Studio → Profiler → the justScope process → **Power**.
3. Record 2 minutes in each state:
   - the screen lit;
   - the screen dark with the remote watching;
   - the remote tab hidden;
   - the picture still with the saver on.
4. Compare the display, camera, GPS and Wi-Fi rails between the states.

## Heat

Log the heat while the test runs: the app already writes `battery.heat` and `analysis.rates` with the thermal status and `getThermalHeadroom(10)` whenever the heat rule changes state. For a continuous trace, also run `adb shell dumpsys thermalservice` every minute in a second terminal.

## What is not measured yet

None of this has been run on a phone: the branch was built and unit-tested only (2026-12-27). The figures in the table above are expected effects from the research, not measurements.
