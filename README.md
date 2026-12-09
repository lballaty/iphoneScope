# DigiScope

**File:** README.md
**Description:** User guide and build instructions for DigiScope, an iPhone camera app for digiscoping (taking photos through a spotting scope or binoculars).
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
**Created:** 2026-12-09
**Last Updated:** 2026-12-09
**Last Updated By:** Claude Opus 5.5 (iphonescope lead-364b67)

DigiScope is a camera app built for one job: taking sharp photos with an iPhone held to the eyepiece of a spotting scope or binoculars.

The built-in Camera app is hard to use for this. It switches lenses on its own, turns on macro mode, refocuses at the wrong moment, and makes you press the screen, which shakes the scope. DigiScope stays on one lens and gives you full manual control. A second iPhone can act as a remote with a live view, so you never have to touch the phone on the scope.

## Contents

- [What you need](#what-you-need)
- [Quick start](#quick-start)
- [The camera screen](#the-camera-screen)
- [The control panel](#the-control-panel)
- [Taking a photo](#taking-a-photo)
- [Using a second iPhone as a remote](#using-a-second-iphone-as-a-remote)
- [Digiscoping tips](#digiscoping-tips)
- [Troubleshooting](#troubleshooting)
- [Building and installing](#building-and-installing)
- [How it works](#how-it-works)

## What you need

- An iPhone on iOS 18 or later. It's tested on an iPhone 12 (iOS 26) and an iPhone 13 (iOS 27).
- A phone adapter that holds the iPhone's main camera centred on the eyepiece. This is strongly recommended; hand-holding works but is much harder.
- A second iPhone if you want the remote (optional).
- A Mac with Xcode and an Apple developer account to install the app. See [Building and installing](#building-and-installing).

## Quick start

1. Mount the iPhone on the scope so the **main (1x) camera** lines up with the eyepiece.
2. Open DigiScope. Allow **Camera** access the first time.
3. Point the scope at your subject and centre it in the eyepiece.
4. Open the **Zoom** tab and zoom in until the dark ring around the picture is gone.
5. Tap your subject on the screen. DigiScope focuses there, sets the exposure, and locks both.
6. Press the round **shutter** button, or a **volume button**. With the default 2-second timer, the phone waits 2 seconds, then takes the photo once any shake has settled.
7. The photo is saved to your **Photos** app. Allow Photos access the first time.

## The camera screen

From top to bottom:

**Top bar**

| Item | What it means |
|---|---|
| **AF** | Turns yellow when focus is locked or set by hand. |
| **AE** / **M** | **AE** turns yellow when exposure is locked. It changes to **M** when exposure is set by hand. |
| **WB** | Turns yellow when the colour (white balance) is locked or set by hand. |
| Green antenna | A remote phone is connected. |
| Magnifier button | Turns the **loupe** on or off: a 4× enlarged view of the centre, for judging focus. It only changes what you see, not the photo. |
| **⋯** menu | **Grid** on/off, and **Use this phone as remote**. |

**Picture**

- Shows exactly what the photo will contain.
- **Tap** anywhere to focus and set the exposure at that spot. A yellow square marks the spot, and focus and exposure stay locked until you change them.
- The **grid** shows rule-of-thirds lines and a crosshair in the centre, for aiming.

**Control panel** — see below.

## The control panel

The panel has four tabs. The **timer** and **shutter** sit underneath and are always visible.

### Focus

| Control | What it does |
|---|---|
| **Focus slider** | Sets focus by hand. Left is closest, right is furthest. The number is the lens position, from 0 to 1. |
| **−** / **+** | Moves focus by a very small step, for fine-tuning. |
| **∞** | Moves focus to the far end of its range. Through a scope, the sharpest point is often *near* this end but not exactly at it, so check with the loupe. |
| **AF centre** | Focuses once on the centre, then locks. |
| **Auto** | Goes back to continuous automatic focus and exposure. |

### Exposure

Choose **Auto** or **Manual** at the top.

**Auto**
- **EV slider:** makes the picture brighter (+) or darker (−) while the app keeps controlling exposure. Use it when a bright sky or dark plumage fools the meter.
- **EV 0:** resets brightness.
- **Lock AE / Unlock AE:** freezes the current exposure.
- The grey text shows the shutter speed and ISO the camera is using right now.

**Manual**
- **Shutter:** how long each exposure lasts, from very fast (1/8000 s or so) up to 1 second. Each step along the slider is an equal change in brightness. Faster speeds freeze movement and scope shake.
- **ISO:** the sensor's sensitivity. Higher ISO is brighter but noisier.

Tip: switching to Manual starts from whatever Auto was using, so let Auto find a good exposure first, then switch over and adjust.

### Colour

Choose **Auto**, **Lock** or **Manual**.

| Mode | What it does |
|---|---|
| **Auto** | Adjusts colour continuously. Shows the colour temperature it measured. |
| **Lock** | Keeps the current colour, so it doesn't change between shots. |
| **Manual** | **Temp** sets the colour temperature in kelvin: lower is bluer, higher is warmer/yellower. **Tint** shifts the colour between green (−) and magenta (+). |

Tip: many scopes add a slight colour cast. Set Auto on a neutral subject, switch to **Lock**, and every shot in the session will match.

### Zoom

- **Zoom slider** from 1× up to the camera's limit (at most 15×), plus **1×, 1.5×, 2×, 3×, 4×** buttons.
- Zoom in just far enough to remove the dark ring (vignette) from the eyepiece. This is a digital crop: every extra step of zoom costs detail, so use no more than you need.

### Timer and shutter

- **Off / 2s / 5s:** the delay between pressing the shutter and the photo being taken. Use 2s or 5s whenever you touch the camera phone, so the scope stops shaking first. A large countdown appears on screen.
- **Shutter button:** takes the photo. It turns grey while a photo is being saved.
- **Volume buttons** also act as the shutter, and so do cheap Bluetooth shutter clickers, which press "volume up". The timer applies.
- Photos are saved to **Photos** at the camera's full resolution, with the flash always off.

## Taking a photo

A routine that works well:

1. Find and centre the subject through the scope, with the phone mounted.
2. **Zoom** until the dark ring disappears.
3. **Tap the subject** to focus and lock exposure. On a remote, tap the live picture.
4. Turn on the **loupe** and check the focus. If it isn't sharp, use the **Focus slider** or **−/+** to fine-tune.
5. If the picture is too bright or dark, adjust **EV**. For moving subjects, use **Manual** with a faster shutter.
6. Optionally **Lock** the colour.
7. Turn the loupe off, wait for the scope to settle, and shoot: with the timer, the volume button, or the remote.
8. Take several shots. Heat shimmer and tiny vibrations vary from frame to frame, so keep the sharpest.

## Using a second iPhone as a remote

With a remote, you do everything from a second iPhone, including watching a live picture, so the phone on the scope is never touched.

**Setting up**

1. Install DigiScope on both phones.
2. **Camera phone** (on the scope): open DigiScope and leave it on the camera screen.
3. **Remote phone:** open DigiScope, tap **⋯**, then **Use this phone as remote**.
4. Allow **Local Network** access on both phones the first time they ask.
5. Within a few seconds the remote shows **"Connected to …"** and the live picture. A green antenna appears on both phones.

**On the remote**

- **Live picture** from the camera phone, about 10 frames per second. It's a lower-quality preview; the photo itself is full quality.
- **Tap the picture** to focus and set the exposure at that spot.
- **Magnifier button:** the camera sends the **centre of the picture at full resolution**, so focus can be judged properly. Tap it again for the whole picture.
- **⋯ → Grid** shows or hides the grid. **⋯ → Use this phone as camera** switches the phone back to being the camera.
- The **status line** shows whether focus, exposure and colour are locked, plus the shutter speed, ISO and colour temperature.
- The **control panel** is the same as on the camera: Focus, Exposure, Colour, Zoom, timer and shutter.
- The remote's timer starts at **Off**, because pressing the remote doesn't shake the scope.
- Messages such as **"Saved to Photos"** appear on the remote too. The photo is saved on the **camera phone**.

**Connection notes**

- No Wi-Fi network or internet is needed. The phones connect to each other directly, as AirDrop does.
- Keep **Wi-Fi and Bluetooth switched on** in Control Center on **both** phones. They don't need to be joined to a network. Airplane mode is fine as long as you turn Wi-Fi and Bluetooth back on.
- The range is similar to AirDrop, roughly 10–30 m in the open.
- One remote can be connected at a time. Any nearby phone running DigiScope as a remote can connect, so close the app on phones you don't want connected.

## Digiscoping tips

- **Align the camera first.** Most dark rings and blurry edges come from the main lens being off-centre on the eyepiece. An adapter fixes this; zoom then removes what's left.
- **Focus the scope by eye first**, then fine-tune with the app.
- **Let things settle.** Use the timer or the remote, and wait a moment after touching the scope.
- **Use faster shutter speeds** (1/250 s or faster) for birds and wind. Raise ISO to keep the picture bright enough.
- **Heat shimmer** over warm ground ruins sharpness at long range. Shoot early in the day, and take bursts of shots.
- **Lock colour** at the start of a session so a series of shots matches.
- **The screen stays on** while DigiScope is open, so carry a power bank on long sessions.

## Troubleshooting

| Problem | What to do |
|---|---|
| "Camera access is off" | Settings → DigiScope → turn on **Camera**. |
| Photos don't save | Settings → DigiScope → **Photos** → choose **Add Photos Only** or **Full Access**. |
| Remote stays on "Looking for a phone…" | Check that Wi-Fi and Bluetooth are on for both phones. Check that both phones run the **same version** of DigiScope. Check Settings → Privacy & Security → **Local Network** → DigiScope is on, on both phones. Then switch the remote to camera and back to remote. |
| Remote is connected but has no picture | Wait a few seconds. If nothing appears, switch the remote to camera and back. |
| Picture is too soft | Use the loupe and adjust Focus by hand. Reduce zoom. Try a faster shutter. |
| Dark ring around the picture | Zoom in a little more, or re-centre the phone on the eyepiece. |
| Volume buttons don't take photos | They only work while DigiScope is open on the camera screen. |
| "Untrusted Developer" when opening | Settings → General → VPN & Device Management → your developer account → **Trust**. |

## Building and installing

DigiScope isn't in the App Store. You build it from this source code with Xcode and install it on your own phone.

**Requirements:** a Mac with Xcode 26 or later, and an Apple developer account. A free account works, but apps signed with it expire after 7 days; with a paid account they last a year.

1. Download or clone this repository.
2. Set up your signing details. These stay on your Mac and are never committed:
   - Copy `Config/Local.example.xcconfig` to `Config/Local.xcconfig`.
   - In it, set `DEVELOPMENT_TEAM` to your Apple Team ID. Find it at developer.apple.com → Account → **Membership details**.
   - Set `PRODUCT_BUNDLE_IDENTIFIER` to something unique, such as `com.yourname.digiscope`.
   - Alternatively, skip this file and choose your team in Xcode under **Signing & Capabilities**. Xcode then saves the team into the project file, so don't commit that change if you share the code.
3. Double-click **`DigiScope.xcodeproj`** to open it in Xcode.
4. On the iPhone, turn on **Developer Mode**: Settings → Privacy & Security → Developer Mode → On, then restart and confirm.
5. Connect the iPhone with a cable, unlock it, and tap **Trust** if it asks.
6. Choose the iPhone in Xcode's device menu at the top of the window, and press **Run** (▶).
7. Repeat for a second phone if you want the remote. **Both phones must run the same version.**

From the command line (replace `<UDID>` with the phone's id from `xcrun devicectl list devices`):

```
xcodebuild -project DigiScope.xcodeproj -scheme DigiScope -destination 'id=<UDID>' -allowProvisioningUpdates -allowProvisioningDeviceRegistration build
```

The camera doesn't work in the iOS Simulator. There, the app shows its controls without a picture, which is only useful for checking the layout.

## How it works

For developers. The source is in `DigiScope/`:

| File | Purpose |
|---|---|
| `CameraModel.swift` | Capture session on the physical 1x wide camera only (`builtInWideAngleCamera`, so iOS can't switch lenses or turn on auto macro). Handles focus, exposure, white balance, zoom, capture and saving, plus encoding the preview frames streamed to the remote. |
| `CameraScreen.swift` | Camera phone UI: preview, loupe, grid, badges, volume-button shutter (`onCameraCaptureEvent`). |
| `ControlPanel.swift` | The shared Focus / Exposure / Colour / Zoom panel. It only reads a `RemoteState` and sends `RemoteCommand`s, so the camera and remote screens use the same code. |
| `RemoteLink.swift` | Phone-to-phone link using MultipeerConnectivity: commands, state and JPEG preview frames. |
| `RemoteScreen.swift`, `RemotePreview.swift` | Remote phone UI: live picture, tap-to-focus, loupe, grid. |
| `CameraPreview.swift` | Camera preview layer with tap handling. |

The live picture is sent as portrait JPEGs, 540 px wide, at up to 12 frames per second. Only one frame is in flight at a time: the camera waits for the remote to acknowledge each frame, so the picture never lags behind on a slow link. In loupe mode the camera sends the centre quarter of the frame at full sensor resolution.
