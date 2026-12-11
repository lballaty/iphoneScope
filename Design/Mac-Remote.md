# Mac with an Apple chip as the remote

**File:** Design/Mac-Remote.md
**Description:** Read-only survey of what justScope's iPad remote needs to run as the remote on a Mac with an Apple chip (the iPad app on the Mac, "Designed for iPad"): what already works from the code, what differs on the Mac, proposed changes, and how to test it without disturbing the real devices. No Mac copy of the app was run for this note.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
**Created:** 2026-12-11
**Last Updated:** 2026-12-11
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-fieldlink)

Build 4 item: "Mac with an Apple chip as remote (iPad app on the Mac)" (Design/Development-Plan.md). The plan says the lead's as-is check comes first; this note prepares it and lists what to change afterwards.

Each point says where it comes from: **code** (read in this repo, branch `feat/link`), or **to check** (Apple-platform behaviour I have not verified on a Mac; the as-is check settles it).

## 1. What already works, from the code

- **The Mac would open as a remote.** An iPad app on a Mac reports itself as an iPad (to check), and `DeviceKind.isPad` (`ContentView.swift`) sends every iPad straight to `RemoteScreen`. The camera screen, and so the Mac's camera, is never opened.
- **The link is the same.** The remote uses MultipeerConnectivity with the `digiscope` service (`LinkTuning.serviceType`); the iPad's Info.plist entries (`NSBonjourServices`, `NSLocalNetworkUsageDescription`) go with the app. The Mac reaches the camera phone over the same Wi-Fi network, or directly over its own peer-to-peer Wi-Fi (AWDL, as AirDrop uses) when there is no shared network (to check: that the direct link works from an iPad app on the Mac).
- **Layout.** The iPad remote already handles both orientations (wide: picture beside the controls; upright: picture above). A Mac window is wide.
- **Photos.** "Save photos on: Remote / Both" saves into the Photos library of the device running the remote, using add-only access (`PhotoTransferService`). On the Mac that is the Mac's Photos library (to check: the add-only prompt and saving work for an iPad app on the Mac).

## 2. What differs on the Mac

| Area | On the Mac | Effect | Source |
|---|---|---|---|
| Device name in the link | `uname` gives a value our model list doesn't know, so the camera phone shows "Camera: <name> (<code>)" in its log, and the remote's own name falls back to the device name | Untidy name in the link and logs | code: `LinkTuning.peerName`; the exact value is to check |
| Telling the Mac apart from an iPad | `ProcessInfo.processInfo.isiOSAppOnMac` is true; nothing in the app reads it today | The start-up log says "iPad: remote only" on a Mac | code: the device line in `ContentView.swift` |
| Window size | `UIRequiresFullScreen = YES` (project settings). On the Mac this is expected to give a fixed-size window | The picture can't be made larger | code; the Mac behaviour is to check |
| Input | Mouse or trackpad instead of touch. The loupe's drag (`DragGesture`), double-tap and tap become drag, double-click and click; sliders work with the pointer | Should work; the double-click timing and drag start distance (8 pt) need a try | code: `Loupe.swift`; behaviour to check |
| Keyboard | No keyboard shortcuts today | A Mac user expects Space for the shutter | code |
| Screen staying on | `isIdleTimerDisabled` is set on the remote | May not keep a Mac's display awake | to check |
| Battery | The remote shows its own battery (`UIDevice` battery monitoring) | Unknown on a Mac; must not show a false "battery low" | to check |
| Settings link | "Open Settings" after Photos access is refused opens the app's settings page | On a Mac the place to change it is System Settings > Privacy & Security > Photos; the text must say so | code: `openSettings()`; the URL's behaviour on the Mac is to check |
| Local network permission | Recent macOS versions ask before an app uses the local network | One more prompt on first use; the remote must say what to do if it was refused | to check |
| Distribution | Whether the iPad app is offered on Mac is an App Store Connect setting | The operator decides; nobody in the fleet changes it | fleet rule |
| Diagnostics | The log lives in the app's container under `~/Library/Containers/<bundle id>/Data/Documents/Diagnostics/`; `devicectl` doesn't reach it | The test scripts need a Mac variant for pulling the log | to check the path |

## 3. Proposed changes (after the as-is check)

Small, and each with its own log line:
1. **Name and log:** detect the Mac with `isiOSAppOnMac`; name it from its model (`hw.model`, e.g. "Mac mini") in the link and the start-up log ("Mac: remote only").
2. **Window:** let the window resize on the Mac (keep the iPad as it is), if the as-is check shows a fixed window.
3. **Keyboard:** Space = shutter, plus a few others if the operator wants them (for example the arrow keys for fine focus). These also work with an iPad keyboard.
4. **Mac wording:** where the app says "Settings > justScope > …", say the Mac's place on a Mac.
5. **Battery and screen:** hide the remote's own battery when the Mac reports none; leave screen sleep to the Mac if the idle-timer setting has no effect there.

No change to the camera phone or the link protocol is expected.

## 4. Testing it

- **Fleet rule:** no Mac copy of the app runs as a remote while the real devices are on the network, except in a device slot reserved for the Mac test. A Mac copy joins the real camera phone exactly as the simulator did on 2026-12-11.
- **As-is check (lead):** build for "My Mac (Designed for iPad)" in Xcode, Release, and try the remote with the iPhone 12 as camera: connect over shared Wi-Fi, then with the Mac and phone not on a shared network; every control once; loupe drag and double-click; "Save photos on: Remote" with one photo.
- **Then (worker-fieldlink):** the same as an automated pass where possible: the remote's in-app controls sweep (worker-loupe's `-diagRemoteControlsTest`) can run on the Mac with launch arguments set in the Xcode scheme; the log is read from the container path above.
- Photos from the test go into the Mac's Photos library: few, with their times listed for the operator.

## 5. Open questions for the operator (through the lead)

1. Should the Mac be offered to App Store users with build 4, or be TestFlight-only first?
2. Which keyboard shortcuts beyond Space for the shutter?
3. Is a resizable window wanted, or is a fixed iPad-sized window acceptable?
