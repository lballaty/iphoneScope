# DigiScope

**File:** README.md
**Description:** Minimal iPhone camera app for digiscoping (phone held to a spotting scope or binocular eyepiece).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
**Created:** 2026-12-09
**Last Updated:** 2026-12-09
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-364b67)

## What it does (v1 minimum)

- Uses only the physical 1x wide camera, so iOS never switches lenses or turns on auto macro.
- Control panel with four tabs:
  - **Focus:** slider, fine −/+ steps, **∞** (far end of the lens range), AF centre, Auto.
  - **Exposure:** Auto (EV compensation, AE lock, live shutter/ISO readout) or Manual (shutter speed on a stop-even scale up to 1 s, ISO).
  - **Colour:** white balance Auto / Lock / Manual (temperature in kelvin plus tint). Auto shows the measured values.
  - **Zoom:** slider and 1–4× presets, to crop away the dark circle from the eyepiece.
- Tapping the picture focuses (and meters, unless exposure is manual) there, then locks. The AF / AE / WB badges turn yellow when locked or manual.
- Magnifier button: 4× loupe of the preview centre for judging focus (preview only, photo unchanged).
- Rule-of-thirds grid and centre crosshair (⋯ → Grid).
- Shutter timer: Off / 2 s / 5 s, so pressing doesn't shake the scope.
- Volume buttons (and cheap Bluetooth shutter remotes, which send volume-up) fire the shutter.
- Photos are saved to the Photos library at full resolution.

## Remote mode (second iPhone)

Install the app on both phones. On the phone that will be the remote, tap **⋯ → Use this phone as remote**.
The phones find each other over Bluetooth or a direct Wi-Fi link, so no network is needed. The remote has shutter, focus (with fine +/− steps), ∞, AF centre, Auto, zoom, EV and timer.
It shows the camera's settings but not the live picture yet.
Any nearby phone running DigiScope in Remote mode can connect, one at a time.

## Requirements

- iPhone on iOS 18 or later (tested target: iPhone 12, iOS 26.6.2). Xcode 26 or later.
- The camera doesn't work in the Simulator, so test on a real phone.

## Build and install

1. Open `DigiScope.xcodeproj` in Xcode.
2. Signing uses team `YOUR_TEAM_ID`. If you change the team, change the bundle id `com.example.digiscope` too if Xcode complains.
3. Connect the iPhone, turn on Developer Mode (Settings → Privacy & Security), choose the phone in Xcode and press Run.

Command line:

```
xcodebuild -project DigiScope.xcodeproj -scheme DigiScope -destination 'id=<UDID>' -allowProvisioningUpdates build
```
