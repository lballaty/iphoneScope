# Mounting mode

**File:** Design/Mounting-Mode.md (in the justScope repository)
**Description:** Mounting mode on the iPhone, iPad and Mac app: what it does, every capture path it blocks, how it is turned on and off, what is logged, how it is tested, and what Android needs for parity.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
**Created:** 2026-12-26
**Last Updated:** 2026-12-27
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 10 regression fixes): one shared preview layer (the 9 s freeze), switch timing, test and run-all guards against mounting mode left on

## Why

Operator, 2026-12-26 14:35: "the iphone 13 keeps taking pictures as i try to mount it on the scope we need a way to prevent that with some kind of mounting mode where it just focuses on infinity and 1x zoom and just shows what it sees on the screen". 14:45: "making the screen insensitive for when the mounting is happening might be useful". The iPhone 13's log showed the unwanted photos only as "command shutter … (asked by camera phone)", the same line for a tap and for the volume buttons, so a clamp pressing the side buttons could not be told from a finger.

## What it does

| | |
|---|---|
| Turn on | The **Mounting** tile (lock-shield symbol) at the start of the shutter row, one tap, on the camera phone and on the remote (`setMounting(true)`; the remote shows it only for a camera phone whose state has `mountingSupported`). |
| Camera | Saves the user's zoom, focus and exposure, then sets zoom 1×, focus locked at the infinity end of the lens (lens position 1.0), automatic exposure at EV 0. Read back 1.5 s later (`MOUNTING_READBACK`). |
| Camera phone screen | Only the banner "Mounting – shutter off" (Czech "Upevňování – spoušť vypnuta"), the live picture as large as fits, and **Done**. Sheets that were open are closed. The whole screen ignores every touch except Done: taps, swipes, holds and pinches do nothing (no focus, exposure, zoom or capture), counted and logged at most once every 5 s. |
| Turn off | Camera phone: **hold Done 1.5 s** while a ring fills; a short tap does nothing but says "Hold Done to turn the shutter back on" and is logged. Remote: its **Done** button (a tap: the remote is not being clamped). VoiceOver activates Done directly. |
| Restore | The saved zoom, focus and exposure go back the way a launch puts saved settings back; 3 s later `restore SELF-CHECK PASS|FAIL` compares them with what was saved (lens within 1.5/255, zoom 0.01, shutter 2 %, ISO 1, EV 0.05). An exposure lock is set again once automatic exposure has settled, as at launch (it holds today's light). A press-and-hold AE/AF lock in force at "on" is ended and not restored (it is a momentary hold). |
| Survives | Touches, rotation, backgrounding. It is saved (`mountingMode.on`); a launch with it on sets the camera again. While on, no settings are saved, so the user's settings stay saved even if the app is closed. |
| Remote | Its shutter row becomes the banner and Done; its tabs are disabled; its shutter (also in full screen) shows a lock and is off. Commands it still sends (pinch zoom, taps on the picture) are refused by the camera phone and logged. |
| Side buttons | Shoot → More… → **Side buttons take a photo** (camera phone; on by default, as before). Off: the app no longer listens to the volume buttons or Camera Control at all (for a clamp that presses them). On, every capture event is logged with its phase (`SIDE_BUTTON_EVENT`), and while mounting it is ignored. |

Not done, on purpose: no offer to turn it on at launch (a question at every launch for something needed only while mounting); no hold shortcut (the tile is one tap already). Turning it on is refused while the scope focus assistant runs (as Repeat and loading settings are).

## Every capture path, and where it is blocked

Each path asks `CameraModel.mountingBlocks(path, source)` first and stops with `mounting: capture BLOCKED [MOUNTING_CAPTURE_BLOCKED] path=… source=…`:

| Path | Where |
|---|---|
| On-screen shutter, full-screen shutter, remote shutter, Mac connector, timer, Steady | `handle` refuses capture commands (`MountingRules.captureCommands`); `shutter(delay:)` again |
| Side buttons (volume, Camera Control, Bluetooth shutters sending volume up) | `CameraModel.sideButtonEvent` → `handle(from: "camera phone side button")` |
| Video | `startRecording` |
| Repeat and timelapse | `startRepeat`; each Repeat shot in `runCapture` |
| Motion trigger | `motionTriggered` (stays armed, takes nothing) |
| Burst, Stack, high-speed burst, pre-capture, a queued burst, a timer or Steady shot started before mounting | `runCapture` |
| Lucky, long stack | `runLucky`, `runLongStack` |
| Dark frames | `takeDarkFrames` |
| Siri/Shortcuts | `AssistantActions.takePhoto / startVideo / startRepeat` answer that the shutter is off; a command still sent is refused by `handle` |
| Anything else reaching the camera | `takePhoto` throws; logged as an error with `source=unknown` (a path above missed its check) |

Turning mounting on also stops what is running: recording (saved), Repeat, long stack, Lucky; drops a queued burst. A picture already being taken finishes and is saved.

Commands that would change the camera (zoom, focus, exposure, white balance, mode, settings loads…) are refused while mounting (`MOUNTING_COMMAND_REFUSED`); views (loupe, Enhanced, Bright view), night mode, themes, the screen and the last photo's actions still work. `MountingRules` lists every `RemoteCommand` case; an unlisted one is refused.

## Log (always on)

`MOUNTING_ON` / `MOUNTING_ALREADY_ON` / `MOUNTING_OFF` / `MOUNTING_NOT_ON` (who asked: camera phone, its Done hold, the remote, a launch), `MOUNTING_SAVED` and `MOUNTING_SET` (both settings), `MOUNTING_READBACK`, `MOUNTING_RESTORED`, `MOUNTING_RESTORE_CHECK`, `MOUNTING_CAPTURE_BLOCKED` (path and source), `MOUNTING_COMMAND_REFUSED`, `MOUNTING_SCREEN`, `MOUNTING_TOUCH_IGNORED`, `MOUNTING_DONE_SHORT`, `MOUNTING_SWITCH_TIME` (each screen switch timed: a call asked for 0.1 s later; over 1 s late is `SELF-CHECK FAIL`, an error), `SIDE_BUTTON_EVENT`.

Build 10 regression (2026-12-26): every switch to or from the mounting screen froze the camera phone for 8.4–9.2 s, because each screen connected its own preview layer to the running session; the remote's Mounting button then seemed to do nothing. The live picture now has one preview layer for the app's life, moved between screens (`SharedPreview` in CameraPreview.swift; connecting it is timed, `PREVIEW_LAYER_SLOW` over 1 s). A launch with mounting on keeps who first asked (`mountingMode.by`) instead of wrapping it again at each launch. Every command that takes a picture now logs `command … (asked by …) source=<on-screen shutter | side button (volume or Camera Control) | remote | Siri/Shortcuts | Mac connector | test>`.

## Tests

- Mac: `Tools/MountingMode/MountingModeCheck` (in `run-mac-checks.sh`): state machine, save/restore comparison, command lists, source names, and a scan of the app's source that fails when a capture entry or any function starting a capture does not consult mounting mode, when a `RemoteCommand` case is not listed, or when the side buttons, `handle`, the settings save or Siri/Shortcuts skip it. Proven by running it on copies of single files with a guard removed (exit 1, one FAIL per removed guard).
- Device: `Tools/DeviceTests/mounting.sh` (selftest and touch phases, `check-mounting-logs.py`, which also fails a slow screen switch), camera phone only. The touch test keeps its random touches clear of iOS's edge gestures (a top-edge swipe once pulled the Notification Centre over the app, the Done hold never arrived and mounting mode stayed on) and leaves mounting mode in its tearDown. After every run-all part, `mounting_left_on` (lib.sh) FAILs a part that left mounting mode on and ends it; Mac test `Tools/DeviceTests/test-mounting-left-on.sh` (in `run-mac-checks.sh`).
- Layout: `<p>-STATE-MOUNTING` in the layout matrix (camera and remote, English and Czech).

## Android parity (not built yet)

Android needs the same pieces: the `setMounting` command and `mounting` / `mountingSupported` in the link state (same JSON names), a mounting screen that ignores touches except a 1.5 s Done hold, the Mounting tile in the shutter row, the guard at its capture entry points (shutter, volume keys, video, Repeat, motion trigger, Lucky, long stack, dark frames, the browser remote's shutter), zoom 1× / focus at infinity (CameraX: `LENS_FOCUS_DISTANCE` 0 = infinity in Camera2) / auto exposure with save and restore, the "Side buttons take a photo" setting for its volume-key handler, and the strings in `values-cs`.
