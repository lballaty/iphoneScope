# Mac as the remote (as built)

**File:** Design/Mac-Remote.md
**Description:** How the justScope Mac app (Mac Catalyst) works as the remote of an iPhone camera, next to its Review role: what was found in the as-is check, what was built on `feat/macremote`, the test switches, how it was tested on the MacBook with the iPhone 13, and what is still open.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
**Created:** 2026-12-11
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build10-verify): page-sized sheets on the iPad too (`roomySheet`). Before that (Mac remote): rewritten to the as-built state (the 2026-12-11 survey was for the iPad app on the Mac; the app has been Mac Catalyst since build 6)

Operator, 2026-12-25: "the macbook should also be able to be a remote that was in our plans = not sure why that wasn't built". Build 6 made the Mac app Mac Catalyst for Review only (commit 933cda7), and the remote was never wired in.

## 1. As-is check (2026-12-25, `feat/photonaming`, throwaway copy in /tmp)

| Finding | Effect | Fixed by |
|---|---|---|
| A Mac Catalyst app reports the Mac idiom, not `.pad`, so `DeviceKind.isPad` is false on a Mac. Forced past Review, the Mac opened the **camera screen**: "Camera access is off. Turn it on in Settings → justScope." (no camera prompt: the sandbox has no camera entitlement) | The Mac must never reach the camera screen | `ContentView` sends every Mac to `MacRootView` (Remote, Review, or the start choice) |
| With `isRemoteMode` the remote screen opened, upright layout (a small picture above the panel) in a 1024 x 768 window | Wasted window | `DeviceKind.isLargeRemote` (iPad or Mac): the wide layout (picture left, controls right) whenever the window is wider than tall |
| Peer name "iPad (arm64)" (uname gives only `arm64`) and log line "device: iPad, iPhone: camera" | Untidy name on the camera phone, wrong log | `MacModelName` from `hw.model` ("Mac16,5" → "MacBook Pro 16-inch"); start-up line names model, identifier and mode |
| `UIDevice` battery on the Mac: "1%, full" | A false reading in the log (no warning, because "full" counts as charging) | Battery from macOS (`IOPSCopyPowerSourcesInfo`): warning only on battery power and low |
| Browsing failed with NSNetServices error -72008 for an unlisted link name; the remote showed only a spinner | Silent failure | Link names limited to those listed in `NSBonjourServices`; on any browse failure the remote shows "Local network access is off for justScope" with the System Settings path |

## 2. What was built (`feat/macremote`, from `release/build9`)

- **Start choice and switching.** First launch on a Mac: "How do you want to use justScope on this Mac?" with **Remote** and **Review**. Stored in `macAppMode`; View menu: **Remote: Control an iPhone Camera** (⌘1) and **Review and Edit Photos** (⌘2), ticked for the current one; remote **⋯ → Review and edit photos**; review **⋯ → Use this Mac as remote**. Leaving the remote stops the link, so the camera phone is free for another remote. Log: `Mac mode: remote (chosen from the View menu, was review)`.
- **The remote screen in a resizable window**: minimum 900 x 600 pt, full screen allowed; the wide layout; the iPad's loupe mini-map and full-text warnings; sheets at page size on the Mac and the iPad (`roomySheet`, was `macRoomySheet`: the default form sheet scrolled its lists in a small box; on an upright iPad it showed 20–33 % of About, Save photos on, Settings and Repeat with half the screen empty, layout matrix 2026-12-26).
- **Remote menu (keys)**: Take Photo (Space), Loupe On/Off (L), Focus Closer / Farther one step (← / →, the control panel's −/+ rule), Full-Screen Picture (⇧⌘F), Close Sheet (Esc). Items are disabled while a sheet is open (except Esc) or no camera is connected. The Photo (review) menu shows only in Review, so the keys never clash (`MacRemoteKeys.clashes`, checked). Each key is logged with the values sent: `Mac key: focus farther (→): lens 0.5000 (position 128 of 255) → position 129, asking 0.5049`.
- **Mac texts**: "Looking for an iPhone in Camera mode… keep it close to this Mac"; "Save photos on this Mac"; Photos pre-prompt says macOS; **Open System Settings** opens Privacy & Security › Photos; the camera phone's ack names System Settings; Local Network off names System Settings › Privacy & Security › Local Network.
- **Display awake**: a power assertion (`PreventUserIdleDisplaySleep`) while the remote is open, released on leaving it (`isIdleTimerDisabled` is the iPhone/iPad path).
- **Diagnostics**: device model `Mac16,5` in the log and summary, role `Mac remote` / `Mac review`, battery lines from macOS.

### Test switches (all need `-diagCapture YES`, none is saved)

| Switch | Does |
|---|---|
| `-diagLinkService digiscope-t` | Test link name on devices and the Mac (listed in `NSBonjourServices`, with `_digiscope-t-nw._tcp`). Only devices launched with the same name meet, so a test pair never sees the phones in use. An unlisted name is refused and logged |
| `-diagMacMode remote\|review\|ask` | Opens the Mac that way for one launch |
| `-diagMacWindow 1280x800` | Window size for layout screenshots (`full` asks for full screen; does not work while the Mac is locked) |
| `-diagMacKeysTest YES` | Once connected, runs each Remote-menu key's action in turn (L, → → ←, L, ⇧⌘F twice, Esc on About, Space) through the same closures the menu calls |
| existing: `-diagFakeRemote YES`, `-diagRemoteControlsTest YES`, `-diagLoupeTest YES -diagLoupeScript remote`, `-diagTransferSetting remote` (camera) | Work on the Mac remote unchanged |

### Files

`DigiScope/MacRemote.swift` (mode store, root, start choice, menus, display awake, power, window), `DigiScope/MacRemoteRules.swift` (UIKit-free rules), `ContentView.swift`, `RemoteScreen.swift`, `LinkAttempts.swift`, `RemoteLink.swift` (`lookingFailedCode`), `DeviceWarnings.swift`, `DiagnosticsLog.swift`, `DiagnosticsSend.swift`, `PhotoTransferService.swift`, `PhotoDestinationView.swift`, `Review/ReviewCommands.swift`, `Review/ReviewEntry.swift`, `Review/ReviewRootView.swift`, `DigiScope-Info.plist`, Czech in `Localizable.xcstrings`.

Tests: `Tools/MacTests/MacRemoteCheck` (in `Tools/run-mac-checks.sh`), `Tools/MacTests/MacRemoteLayout/run.sh` (screenshots of every state, 3 sizes, EN and CS), `Tools/MacTests/MacWindow` (window id, screenshot, click/key helper).

## 3. Tested on this MacBook (Mac16,5) with the iPhone 13

Night of 2026-12-25/26, the MacBook locked (operator asleep): clicks and key presses cannot reach a locked Mac, so everything was driven by the test switches above; window screenshots (`screencapture -l`) still work. Camera: the iPhone 13 (iOS 27.2.1) with this branch's build, both on the test link name `digiscope-t`, so the iPhone 12 (build 9 device suite, link name `digiscope`) never saw the Mac; its logs from the night name no MacBook. The iPhone 13 lay in a dark room: live picture black, auto focus hunting, phone warm (amber).

| What | Result | Evidence (Mac log ↔ iPhone 13 log) |
|---|---|---|
| Connect | PASS: found and connected in 0.56–0.71 s on every launch; the camera shows the remote as "MacBook Pro 16-inch" | Mac 00:19:26.111 "iPhone 13 CONNECTED +564 ms" ↔ camera "MacBook Pro 16-inch connected" |
| Every remote control once (`-diagRemoteControlsTest`, twice) | 109/114 and 111/116 PASS; log cross-check 0 problems (119 steps seen on the camera); layout check 0 problems (the photo one size, 519 x 692 pt at 1280 x 800, on every tab and with the More… cards) | The 5 FAILs are the same both times and depend on a still lens: the 4 taps beside the photo ("lens unchanged: expected 0.0000, got 0.1882") and loupe off ("focus aid reading cleared") while the camera's auto focus hunted in the dark (lens 0.0 → 1.0 within a second in the state stream). The same steps PASS in the 42 earlier iPad runs, lens 0.502 steady. Re-run in daylight to close |
| Keys (`-diagMacKeysTest`, 5 runs) | PASS: L, → → ← (lens 0.6039 → asking 0.6069 → 0.6108 → 0.6069), L, ⇧⌘F on/off, Esc closes About, Space takes a photo, ⌘2 Review (link stopped, display assertion released), ⌘1 Remote (reconnected in 0.5 s) | Mac 00:25:35.123 "shutter (Space) → shutter(delay: 0)" ↔ camera 00:25:35.293 "link received shutter(delay: 0)", photo saved 00:25:38 |
| Loupe drag, tap, double-click (`-diagLoupeScript remote`) | PASS: drag moves the area, tap middle and off-centre focus at the right picture point, clamped at the edge, double-click centres | Mac 00:27:16–00:27:21 "loupe script (remote): PASS (all checks)" |
| Photos to the Mac (Save photos on: Remote) | PASS: 2 photos, hashes matched, saved in the Mac's Photos library 0.09–0.12 s after arrival, deleted on the camera after the confirmation | Mac 00:26:52.639 "photo 0FD0721B saved in Photos" ↔ camera 00:26:52.678 "confirmed by the remote (hashes match)" |
| Disconnect / reconnect | PASS: camera relaunched: the Mac noticed after 10 s (MultipeerConnectivity's timeout) and reconnected in 0.7 s; Mac relaunched: the camera replaced the stale connection at once | camera 00:27:14.014 "invitation from MacBook Pro 16-inch replaces its stale connection" |
| Quit / relaunch | PASS (about 30 relaunches); mode remembered; settings put back at the end (found-state diff 0 on both) | |
| Display awake | PASS: `pmset -g assertions` shows "PreventUserIdleDisplaySleep named: justScope remote is showing the camera's live picture" while the remote is open; released in Review | |
| Battery | PASS: "Mac battery 77%, on mains power", no warning (UIDevice said "1%, full") | |
| **Crash found and fixed** | View › Review while connected crashed the Mac app (EXC_BAD_ACCESS in `session(_:peer:didChange:)`, 00:30:55): a released MCSession reported its disconnect from its own deallocation. Fixed for every platform (`RemoteLink.retire`); 3 keys-test runs with the Review/Remote switch since, no crash | `~/Library/Logs/DiagnosticReports/DigiScope-2026-12-26-003055.ips` |
| Layout | 1280 x 800, 1440 x 900, 1728 x 1117, English and Czech, 12 states: no clipping or overlap found by eye; the app's layout self-checks 0 failures; Setups and "Save photos on" sheets now page size (the default form sheet scrolled them in a small box with cut footers) | screenshots `/tmp/macremote-layout-1`, `-2`, `-3`; live `/tmp/macremote-state/live-*.png` |
| Czech | `check-czech.py` PASS (1099 texts) after the build 9 merge; every new text has Czech | |
| Mac checks | `Tools/run-mac-checks.sh`: all PASS after the colour fix (FixedColourCheck caught a fixed black on the start screen) | |

Logs: Mac `~/Library/Containers/com.liborballaty.digiscope/Data/Documents/Diagnostics/app-log.jsonl` (always-on) and `log.jsonl` (test log); iPhone 13 copies in `/tmp/macremote-state/` (`iphone13-app-log-final.jsonl`, `run1/controls-camera.jsonl`).

Test photos: in the **Mac's Photos library** 4 (2026-12-26 00:26:52, 00:26:55, 00:29:15, 00:30:46 UTC; black frames); in the **iPhone 13's Photos** 6 (00:25:38, 00:40:08, 00:41:00, 00:41:52, 00:50:48, 00:50:50 UTC). Add-only access cannot delete them; the operator may delete them by hand.

## 4. Open

- **Real mouse and keyboard on the Mac** (the Mac was locked): click, drag and double-click on the loupe, press and hold with the mouse, sliders, Space and the arrow keys typed, the View and Remote menus by click, the start screen's buttons, ⋯ menus. The code paths are the ones the scripts drove; the input itself is untested.
- **Full screen** (green button) and resizing by dragging the window edge: allowed in code, not tried (locked Mac).
- **Local Network permission on the Mac**: browsing and connecting worked, so access is on for this signing identity. The as-is copy in /tmp got error -72008 for an unlisted link name; the remote now says so if it ever happens.
- **The 5 controls-test FAILs** that need a still lens: re-run `-diagRemoteControlsTest` from the Mac with the camera in daylight.
- **Siri/Shortcuts on the Mac** (`AssistantIntents` treats a Mac like a camera phone when no link is attached): not changed or tested.
- The camera phone's own messages and warnings show in the camera phone's language on the remote (Czech Mac, English iPhone: English warnings): by design, as on the iPad.
- The Photos naming note in "Save photos on" says "iOS asks once…" also on the Mac (it is about the device that saves).
- Not distributed: whether the Mac remote goes to testers is the operator's decision.
