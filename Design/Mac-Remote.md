# Mac as the remote (as built)

**File:** Design/Mac-Remote.md
**Description:** How the justScope Mac app (Mac Catalyst) works as the remote of an iPhone camera, next to its Review role: what was found in the as-is check, what was built on `feat/macremote`, the test switches, how it was tested on the MacBook with the iPhone 13, and what is still open.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-fieldlink)
**Created:** 2026-12-11
**Last Updated:** 2026-12-26
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, Mac remote): rewritten to the as-built state (the 2026-12-11 survey was for the iPad app on the Mac; the app has been Mac Catalyst since build 6)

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
- **The remote screen in a resizable window**: minimum 900 x 600 pt, full screen allowed; the wide layout; the iPad's loupe mini-map and full-text warnings; sheets at page size on the Mac (`macRoomySheet`: the default form sheet scrolled its lists in a small box).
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

RESULTS-PLACEHOLDER

## 4. Open

OPEN-PLACEHOLDER
