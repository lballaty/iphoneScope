# justScope device tests

**File:** /Tools/DeviceTests/README.md (in the justScope repository)
**Description:** How to run the device regression suite on a wired camera phone and remote, what each part
checks, and what to do when something fails.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
**Created:** 2026-12-11
**Last Updated:** 2027-01-01 (worktree-agent-aa3393fb1cae6c56d: off-limits devices refused before a claim; camera-only runs never touch the remote). Before that 2026-12-31 (worktree-agent-afcdf55e167454309: offmainui.sh, the hot-phone Stack crash; before that worktree-agent-a206325089ad82cf3: phonehold.sh, the phone hold in Scope and No scope)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 cpu report): resource reports (iOS CPU use reports) told apart from crash reports
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a206325089ad82cf3): phonehold.sh (a photo in Scope and No scope at each fake hold, pre-capture held sideways; Design/Phone-Hold.md), in the default and camera-only runs
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket): bracketing.sh (exposure bracketing and Spot metering, deletes only its own photos). Before that (feat/onesession): the passcode for automated testing (warm-up, one session per device, --dry-run, ONE-SESSION.md). Before that (feat/batterypackage): Battery measurement section; powersaver.sh PS_RUNS, PS_DRAIN and the power: line. Before that (build 10 regression fixes): mounting_left_on after every part; reviewselect counts its tests; holds-themes runs the camera tests only. Before that (mountingmode): mounting.sh (mounting mode: every capture path blocked, touches ignored, settings restored). Before that (build10-verify): the remote drives the bench's own camera (bench camera check). Before that (device evidence): holds-remote.sh (the remote's last-photo hold against a real camera phone). Before that (build 9): crashlog.sh, reviewselect.sh and holds-themes.sh in the default run; DEVICE_CAMERA_ONLY=1 for run-all.sh. Before that (build7-devicefix2): Do Not Disturb while testing; peaking judged on medians over several launches. Before that (iphone-holds-themes): holds-themes.sh; (worker-steady): steadiness.sh (picture movement meter)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-ae4bf219993be8a40): preroll.sh (video pre-roll, J11). Before that (feat/onesession): the passcode for automated testing (warm-up, one session per device, --dry-run, ONE-SESSION.md). Before that (feat/batterypackage): Battery measurement section; powersaver.sh PS_RUNS, PS_DRAIN and the power: line. Before that (build 10 regression fixes): mounting_left_on after every part; reviewselect counts its tests; holds-themes runs the camera tests only. Before that (mountingmode): mounting.sh (mounting mode: every capture path blocked, touches ignored, settings restored). Before that (build10-verify): the remote drives the bench's own camera (bench camera check). Before that (device evidence): holds-remote.sh (the remote's last-photo hold against a real camera phone). Before that (build 9): crashlog.sh, reviewselect.sh and holds-themes.sh in the default run; DEVICE_CAMERA_ONLY=1 for run-all.sh. Before that (build7-devicefix2): Do Not Disturb while testing; peaking judged on medians over several launches. Before that (iphone-holds-themes): holds-themes.sh; (worker-steady): steadiness.sh (picture movement meter)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a6f9e1a7a0e84436a): slowshutter.sh (slow shutter with a smooth live view, ISO Auto). Before that (feat/onesession): the passcode for automated testing (warm-up, one session per device, --dry-run, ONE-SESSION.md). Before that (feat/batterypackage): Battery measurement section; powersaver.sh PS_RUNS, PS_DRAIN and the power: line. Before that (build 10 regression fixes): mounting_left_on after every part; reviewselect counts its tests; holds-themes runs the camera tests only. Before that (mountingmode): mounting.sh (mounting mode: every capture path blocked, touches ignored, settings restored). Before that (build10-verify): the remote drives the bench's own camera (bench camera check). Before that (device evidence): holds-remote.sh (the remote's last-photo hold against a real camera phone). Before that (build 9): crashlog.sh, reviewselect.sh and holds-themes.sh in the default run; DEVICE_CAMERA_ONLY=1 for run-all.sh. Before that (build7-devicefix2): Do Not Disturb while testing; peaking judged on medians over several launches. Before that (iphone-holds-themes): holds-themes.sh; (worker-steady): steadiness.sh (picture movement meter)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14): focusbracket.sh (focus bracketing, merged bracket); mergeexposures.sh (optional part, from feat/mergeexposures 2026-12-26)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb): macro.sh (Macro and the autofocus range, J16/J17). Before that (worktree-agent-a6f9e1a7a0e84436a): slowshutter.sh (slow shutter with a smooth live view, ISO Auto). Before that (feat/onesession): the passcode for automated testing (warm-up, one session per device, --dry-run, ONE-SESSION.md). Before that (feat/batterypackage): Battery measurement section; powersaver.sh PS_RUNS, PS_DRAIN and the power: line. Before that (build 10 regression fixes): mounting_left_on after every part; reviewselect counts its tests; holds-themes runs the camera tests only. Before that (mountingmode): mounting.sh (mounting mode: every capture path blocked, touches ignored, settings restored). Before that (build10-verify): the remote drives the bench's own camera (bench camera check). Before that (device evidence): holds-remote.sh (the remote's last-photo hold against a real camera phone). Before that (build 9): crashlog.sh, reviewselect.sh and holds-themes.sh in the default run; DEVICE_CAMERA_ONLY=1 for run-all.sh. Before that (build7-devicefix2): Do Not Disturb while testing; peaking judged on medians over several launches. Before that (iphone-holds-themes): holds-themes.sh; (worker-steady): steadiness.sh (picture movement meter)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c): livelong.sh (watch a long exposure build up, J18)

The tests run on real devices: an iPhone as the camera phone and an iPad or second iPhone as the remote.
The Mac can use a wired or paired local-network connection. Confirm that Core Device can reach both test
devices before starting. The devices are left as they were found.

## Before the first run

1. Copy `config.example.sh` to `config.local.sh` and fill in your device IDs and bundle ID
   (`xcrun devicectl list devices` lists the IDs). `config.local.sh` is git-ignored.
   It must have an `OFF_LIMITS_IDS="…"` line (devices never to test on; `""` if none) and may have
   `OPERATOR_PHONE_IDS="…"` (the operator's own phones). Before any device is claimed, a run stops (exit 2) when
   `CAMERA_ID`, `REMOTE_ID` or any `JUSTSCOPE_TEST_*_ID` is off-limits, or is an operator's phone without
   `JUSTSCOPE_ALLOW_OPERATOR_PHONE=1` set for that run, and when the config has no `OFF_LIMITS_IDS` line at all (an old
   or copied config). The STOP line names the device's model and why. Checked by `test-off-limits.sh`.
2. On **both** devices:
   - Settings → Developer → **Enable UI Automation** (needed for the user-simulation tests only).
   - Settings → Display & Brightness → **Auto-Lock: Never** while testing. A locked device stops the run.
   - Control Centre → Focus → **Do Not Disturb** on while testing. A notification banner covers the top of the
     screen for a few seconds; the UI tests wait for it to leave (each wait is logged as "covered for a moment"),
     but a banner that stays, or one every few seconds, still makes steps fail.
   - Keep both devices online (a freshly installed development build checks its certificate with Apple).
3. Camera and Photos permissions granted once by hand.

## Running

```
Tools/DeviceTests/run-all.sh
```

Options:
- `--no-ui` skips the UI tests.
- `--only "controls loupe"` runs only the named parts: `regression settings controls loupe peaking shutter overlays screens afhang assistant connector lucky dark nightsetups longstack trails phonehold offmainui layoutmatrix crashlog linkstop reviewselect holdsthemes mergeexposures slowshutter focusbracket transfer link linknw linkdecoy linknwdecoy script:<path> ui`.
- `phonehold` (Design/Phone-Hold.md): a Single in Scope and No scope with each `-diagFakeHold` (0, 90, 180, 270), then No scope held sideways with pre-capture; checks each press's `[PHONE_HOLD]` line and every saved photo's `[PHOTO_ORIENTATION]` (landscape for 0 / 180, portrait for 90 / 270; camera photo EXIF 1 / 6 / 3 / 8). About 4 minutes, 10–15 test photos (TEST_ names).
- `offmainui` (Design/Off-Main-UI.md; the build 12 hot-phone Stack crash): in Scope and No scope, a launch with `-diagFakeThermal serious` in Stack presses the shutter three times 25 s apart (a Stack, a second Stack that waits to cool down with "Phone hot – waiting…", a press that cancels the wait), with `-diagOffMainProbe YES`. PASS needs the stack saved, the wait, its message and its cancel, an `[OFF_MAIN_UI] message from …` hop line, `SELF-CHECK PROBE OK`, no `SELF-CHECK FAIL` and no new crash report. About 3 minutes, 2 test photos. `OFFMAIN_PROBE=0` for a build without the probe.
- `DEVICE_CAMERA_ONLY=1 Tools/DeviceTests/run-all.sh` (remote out of reach): only the camera phone's parts (`peaking crashlog reviewselect holdsthemes phonehold offmainui layoutmatrix ui`, or your `--only` list; the layout matrix then checks the camera role only), with the camera's found state, restore and crash-report check; the remote is not touched. A partial run: a tester build still needs the full run with both devices.
  Every part honours it, also in an `--only` list: lib.sh's helpers refuse the remote (`remote: <step> SKIP (camera-only
  run …)` in run.log), a part's remote half is a SKIP result, a part that needs the remote throughout is one SKIP result,
  and any xcrun/xcodebuild still naming the remote is blocked with a `camera-only-guard FAIL`. Checked by
  `test-camera-only.sh`, which runs every part that names the remote against stubs.
- `--only peaking` runs the focus-peaking performance check and the usual settings restore and hand-back steps. It is part of the default run.
- `--dry-run` prints the planned `xcodebuild` runs for each device and how many UI-automation sessions each device starts (now, and the old way). It touches no device and takes no device lock.

### The passcode for automated testing (one session per device)

iOS and iPadOS sometimes ask for the device passcode before UI tests may run ("Enter iPad Passcode for XCTest"), usually after a restart, an update or some hours. The run now builds the UI tests once, then runs a tiny warm-up test on each device before anything else. If the device is waiting for its passcode, the terminal shows, for example:

```
iPad Air needs your passcode for automated testing: type it on the iPad now
```

You also get a Mac notification with a sound, and a line in `/tmp/iphonescope-device-attention.txt`. The run waits up to 15 minutes, with a reminder every 2 minutes. Once you have typed the passcode it carries on by itself. The layout matrix and the user-simulation UI tests now run all their combinations in one session per device: the iPhone starts 7 sessions instead of 12, and the iPad 3 instead of 14. If a later session still meets the passcode sheet, it waits the same way. Design, trade-offs and what still needs a device: [ONE-SESSION.md](ONE-SESSION.md). `ONESESSION=0` brings back one session per combination.

### Two runs at once (two device pairs on one network)

Each run gets its own pair group (a random token in `JUSTSCOPE_TEST_PAIR_GROUP`, passed as `-diagPairGroup` and copied into
the app as `Documents/Diagnostics/test-pair-group.txt` for the UI tests), so its remote only connects to its own camera.
Give each run its own devices, build folder and results folder:

```
JUSTSCOPE_TEST_CAMERA_ID=<camera A> JUSTSCOPE_TEST_REMOTE_ID=<remote A> JUSTSCOPE_TEST_DERIVED_DATA=/tmp/js-run-a OUT=/tmp/js-run-a-results Tools/DeviceTests/run-all.sh
JUSTSCOPE_TEST_CAMERA_ID=<camera B> JUSTSCOPE_TEST_REMOTE_ID=<remote B> JUSTSCOPE_TEST_DERIVED_DATA=/tmp/js-run-b OUT=/tmp/js-run-b-results Tools/DeviceTests/run-all.sh
```

A run locks its devices (`/tmp/justscope-devicetest-<device ID>.lock`, with its process ID) and stops with exit 4 if
another live run holds one of them; a lock left by an ended run is taken over. Checked by `test-device-locks.sh`
(in `Tools/run-mac-checks.sh`).

The suite always builds the app from the checkout it is run from (Release, into `DERIVED_DATA`), so each
checkout should have its own `DERIVED_DATA` folder in `config.local.sh`.

Set `JUSTSCOPE_TEST_CAMERA_ID` or `JUSTSCOPE_TEST_REMOTE_ID` for one run to use an assigned device without
changing the checkout's default device configuration.

**The remote drives the bench's own camera.** A remote joins any camera phone in camera mode on the same link name,
and every run leaves justScope open as camera and remote at hand-back. On 2026-12-26 an iPad Air under test joined
another worker's iPhone 13 (its hold test took a photo there), and an iPad Pro left open as a remote held the iPhone 12
so another run's remote could not stay connected. The scripts name the bench camera's model (`CAMERA_LINK_NAME`, from
the camera phone's device ID) to the remote: `rem` passes `-diagLinkPreferCamera`, and the layout matrix and
holds-remote.sh pass `TEST_RUNNER_LINK_PREFER_CAMERA`. The remote then waits up to 8 s for that camera (test only;
"link: waiting up to 8 s for the test's camera …"), and a "bench camera" check fails the run if the remote drives
any other. Before a run, close justScope on devices that are not part of it.

The camera backs up the saved settings captured before installation. If an earlier run left a setting changed,
set `JUSTSCOPE_TEST_CAMERA_BASELINE` to that run's original `found-camera.plist` to restore it during handback.
An existing on-device backup takes precedence during a normal run.

Results go to a new folder under `RESULTS_DIR`. It holds `results.txt` (one PASS/FAIL line per part),
`run.log`, each device's pulled log, and the preferences before and after.

**Pulled logs are never judged stale.** `lib.sh`'s `pull` tries a copy up to 3 times and writes devicectl's own error
to `run.log`. If it never succeeds, the old copy is removed and `results.txt` gets `copy-<file> FAIL log not copied`.
A copied log whose newest line is older than the run's start gives `copy-<file> FAIL log stale`. Files that may be
absent (a rotated `app-log.1.jsonl`) use `pull_optional`. A copy of `app-log.jsonl` fetches `app-log.2.jsonl` and
`app-log.1.jsonl` too and puts them in front, oldest first (`PULL_RAW=1` copies the live part alone). Each try is limited to `PULL_TIMEOUT` seconds (default 60)
and a hung copy is killed with its helpers ("timed out"). The phone rotates its test log (`log.jsonl`: over 1 MB at a
launch's first line, 3 MB while running, the newest 2 MB kept as `log.1.jsonl`), and a copy of `log.jsonl` fetches
`log.1.jsonl` too and puts it in front. `test-lib-pull.sh` (Mac, devicectl stubbed) checks all of this; the rotation
itself is checked by `Tools/LogTests/run.sh`. Test mode's capture copies on the phone (each photo's bytes, video
copies) are capped at 50 MB, oldest removed first, and the restore step removes them all (`-diagClearCaptures YES`,
checked as `captures-cleared-<phone>`).

| Part | Script | What it checks |
|---|---|---|
| Found state | `run-all.sh` | Both devices' preferences and crash-report lists, before anything runs |
| Backup / restore | `run-all.sh` | The app's `-diagSettingsTest backup` / `restore`, plus `-diagPutBackKeys` for the screens' own choices (tab, timer, loupe, …) |
| Capture regression | `regression.sh` | Single, RAW, burst, stack, video, Repeat (burst, stack, battery stop): photos and videos saved, no failure |
| Settings | `settings.sh` | Every camera setting (Tap setting included) survives a relaunch and an app update, for two sets. Then a launch with `-diagRaw YES -diagCaptureMode burst` and a plain relaunch: the saved RAW and mode stay the user's, and the log says which value gets saved (`settings-diag-switches`). |
| All controls, both ways | `controls.sh` | The in-app sweep, driven from the remote and from the camera phone. Each step is checked three ways: (a) the camera's own readback (the capture device itself), (b) what the screen shows within 1 s, (c) the step ID in both phones' logs. A control with no log line on the phone that carries it out is a FAIL. The controls in the **More…** card (RAW, Stabilize, Temp, Tint, Detail, Contrast, Shadows, Highlights) are reached through the card. Ends with the **layout** steps: with the loupe aimed off-centre, every tab, both Colour views, More… open and closed, taps at the four screen edges, and full screen in and out. The photo frame must not change (full screen aside), and the loupe's aim and, on the remote, the camera's crop must not move. Then `check-layout-logs.py` reads the always-on layout lines (result `layout-remote` / `layout-camera`). |
| Loupe | `loupe.sh` | The camera phone's and the remote's loupe scripts, and a reconnect keeping the remote's area |
| Fast shutter and Tap setting | `shutter.sh` | From each phone: Single ×8 as fast as the button allows, Burst ×2, RAW ×4 at 1×, haze changed between two shots, a 3-shot Repeat with its timelapse; then each Tap choice with a picture and a loupe tap, manual focus kept, a Focus-only configuration loaded back. Then the same 8 presses with the camera launched with `-diagGiveUpCapture 3`: one photo given up, the other 7 saved, the "Photo not saved" warning on both screens, the shutter never stuck. `check-shutter-logs.py` counts the camera's lines (pressed, ignored with reason, saved, RAW, frame order, speed priority, press→sensor time). Adds about 50 photos and 2 timelapses to Photos. |
| Save photos on (optional) | `transfer.sh` | The in-app transfer self-test; the banner on both screens; Remote singles ×2, video with Both, 2 photos queued with no remote and the camera relaunched, RAW sent, the link dropped while a RAW arrives. `check-transfer-logs.py`: every item confirmed with matching hashes and saved once, the queue reloaded, the dropped item resent, no `self-check FAILED` line, the banner fitting; prints the transfer times. Adds 7 items to the remote's Photos (1 video also on the camera phone). `--only "transfer"`. |
| Link connection (optional) | `link.sh [launches] [mc\|nw]` | The remote relaunched 6 times next to the running camera phone, on MultipeerConnectivity (`mc`, default) or the Network.framework prototype (`nw`, `-diagLinkTransport nw` on both): every launch connects, median time to connect within 5 s, no `link self-check FAILED`. Prints each launch's attempts, time, network state and the link used. Part 1 is not fixed yet: in the no-network case Multipeer fails today. `--only "link"` runs `mc`, `linknw` the prototype; see `Design/Link-Transports.md`. The prototype's own Mac test: `Tools/MacTests/NWLinkLoopback/run.sh`. |
| Silent camera (optional) | `link.sh [launches] [mc\|nw] decoy` | A camera on this Mac that never answers ("Decoy Camera", `Tools/MacTests/LinkDecoy`), tried first on purpose (`-diagLinkPreferCamera`): the remote must log "camera Decoy Camera didn't answer in 2 s; trying …" and still connect with a median within 3 s, no `link self-check FAILED` (time lost on silent cameras over 5 s). **The decoy advertises on the real link: only in your own device slot.** `--only "linkdecoy linknwdecoy"` (4 launches each). |
| Overlays on the photo | `overlays.sh` | From each phone, with the camera phone's simulated warnings (heat, battery 15%, storage 300 MB, a failed save): Haze Low (so the Enhanced button shows), a message, then every tab, More… open and closed, edge taps, the loupe and full screen with a message over the photo. `check-layout-logs.py --expect` requires every warning and the Enhanced button reported by name in the always-on "overlays on the photo" lines, and no `overlay ERROR` (nothing the user did not open covers 5% or more of the photo). |
| More… card size | `morecard.sh` | The More… card opened at launch (`-diagShowMoreCard YES`) on the Colour, Shoot and Focus tabs, on the camera phone and then on the remote. `check-morecard-logs.py`: one `More… card layout …` line per tab and device, no `layout self-check FAILED: More… card` (content that fits but is cut), the room measured, and on an iPad or Mac no scrolling at all (operator 2026-12-25: "compressed into a tiny window that scrolls" on the iPad Pro). `check-layout-logs.py` on the same logs. Results `morecard-camera`, `morecard-remote`. Takes no photos. `--only "morecard"`. |
| Lucky mode | `lucky.sh` | A Moon run (200 frames) and a planet run (400 frames) from the live stream: both self-checks PASS (frames handled, brightness kept), combined and saved, no failure. Prints each run's frame rate, frames scored and skipped (the video-stream measurement). Point at anything bright. Adds 2 photos. |
| Dark frames | `dark.sh` | `-diagDarkTest YES`: manual 1/30 s ISO 400 for the launch, dark frames as the room is (refused if lit), then accepted anyway, then a Stack that must subtract them (self-check PASS) and save; the user's own dark frames put back. Adds 1 photo. |
| Night setups | `nightsetups.sh` | `-diagNightSetupsOffer YES`: Moon, Planets, Stars and Night scene each added (read back the same) or kept as the user's own; a plain relaunch offers nothing again. The suite's restore puts the user's setups back. |
| Long stacks | `longstack.sh` | A 300-frame long stack stopped by a second shutter press after 20 s (combined part saved, both self-checks PASS), and one stopped at once by the battery level (`-diagFakeBattery 15 -diagStackBatteryStop 20`). Daytime-safe: indoors it lines frames up by picture. Adds 1 photo. |
| Slow shutter (optional, camera phone only) | `slowshutter.sh` (part `slowshutter`) | Manual 1/4 s ISO 100 and 1 s ISO 50, two Single photos each: the live view runs at 1/15 s with ISO raised (`[SLOW_SHUTTER] live view` line), each press asks a bracketed manual still and the photo's EXIF exposure keeps the asked shutter ("kept"), live-picture fps ≥ 10 before and after the second photo (load lines); then ISO Auto at 1/500 s (`[AUTO_ISO]` loop started). Settings backed up and put back, preferences compared before and after. Adds 4 photos. |
| Macro and autofocus range (optional, camera phone only) | `macro.sh` (part `macro`) | No scope with the range Far: `[MACRO] capability` from the lenses the phone reports, and `[FOCUS_RANGE] … camera restriction now far` read back from the camera (or "not supported"). Macro on: on a phone without a macro lens the message "Macro: closest focus of the main lens (this phone has no macro lens)", lens 0 locked, Near in effect; with a macro lens the ultra wide held; `[MACRO] self-check PASS`. Macro and the range come back from the saved settings on the next launch, then off; the mode put back as found. Settings backed up and put back, preferences compared. Takes no photos. |
| Watch a long exposure build up (optional, camera phone only) | `livelong.sh` (part `livelong`) | A 6 s Long exposure (6 frames at the phone's longest shutter): `[LIVE_COMPOSITE]` start, at least 3 refreshes with every gap ≥ 0.98 s and their render times, the cadence and preview-mean self-checks PASS, saved; then a 50-frame long stack stopped by `-diagStopAndKeepAfter 6`: Stop and keep asked, stopped for it, what was combined saved. Mounting mode found on is ended for the run and put back; settings backed up and put back, preferences compared. Adds 2 photos (recorded by id; not deleted, iOS asks for a tap). |
| Smart suggestions (optional, camera phone only) | `suggestions.sh` (part `suggestions`) | One launch per kind (power, handheldShake, lowLightHandheld, lowLightMounted, shimmer, backlit) with `-diagFakeSuggestion <kind>`: the real rules get fixed measurements, `SUGGEST_SHOWN` names the expected action and the measured values, `SUGGEST_CHIP drawn` on the camera phone, and `-diagSuggestionAnswer accept` carries out the action (its own `command … (asked by suggestion)` line). Then × (the kind suppressed for the session) and "Don't suggest this again" (stored). Mounting mode found on is turned off for the run and back on; settings backed up and put back, preferences compared. Takes no photos. |
| Star trails | `trails.sh` | A 4-photo Repeat every 3 s with Star trails and Timelapse on (`-diagRepeatTrails YES`): each photo added, self-check PASS, the trail photo and the timelapse of it building saved. Daytime-safe. Adds 4 photos, a trail photo and a timelapse. |
| Autofocus hang (optional) | `af-hang.sh` | AF centre 3 times each alone, with a zoom change, with a manual→auto exposure change, and with both: which variants hang (lock only through the 6 s / 12 s recovery). `--only "afhang"`. |
| Picture movement meter (standalone) | `steadiness.sh` | 70 s on the camera phone with the remote linked: 10 picture checks a second (5 while hot) in every 10 s load line, under 2 ms of the checks' own CPU time each and none by the slow path, no `log self-check: picture steadiness` warning, and the drift in every once-a-second picture line. Run it alone: `Tools/DeviceTests/steadiness.sh`. Takes no photos. |
| Pre-capture and high-speed burst (standalone) | `fastframes.sh` | Baseline 60 s, then pre-capture 2 s on for 60 s (`SOAK=` seconds to soak longer): ~100 frames kept per 10 s, the ring at 20 frames, none refused, CPU rise under 10 points; a Single with 1.5 s of pre-capture (13 or more frames saved with it); a high-speed Burst (10 frames at 20 or more a second, 3 kept). Reports thermal state and battery at start and end. Settings by launch argument only. Adds about 20 photos. |
| Video pre-roll (standalone, J11) | `preroll.sh` | Camera phone only (`DEVICE_CAMERA_ONLY=1` by default), installs the build in `DERIVED_DATA` first (`INSTALL=0` skips). Video mode, pre-roll 10 s, a press 25 s after launch and the stop 5 s later: `pre-roll armed`, `pre-roll press` with 10 s kept, `pre-roll clip: S s saved` about 15 s and within 0.5 s of the expected length, `video saved`, armed again, exactly one new item on the test record. Then the heat and battery run (`SOAK_MINUTES`, default 10; `BASELINE_MINUTES`, default 3): the once-a-minute `pre-roll measure` lines and CPU against the baseline; PASS without serious heat, automatic disarm or over 1 % of frames lost. Settings by launch argument only; pre-roll keys compared before and after. Adds 1 video; `DELETE=1` removes the test record's items (iOS asks at the phone). Design/Pre-Capture.md. |
| Siri and Shortcuts | `assistant.sh` | First, on the Mac, `check-intents-metadata.py` reads the built app's App Intents metadata: all 12 actions open the app and need the phone unlocked, none deletes or sends, at most 10 App Shortcuts, every phrase names the app. Then the in-app assistant sweep (`-diagAssistantSweep YES`) runs each action's handler as Siri would, on the camera phone and from the remote: status, each mode, zoom (and past the most), focus ∞ / AF centre / auto, EV +1 / −0.5 / auto, trigger on/off, Repeat start/stop, a photo, video start/stop, a photo refused while recording, an unknown and a real configuration, a framing. Each step is checked against the camera's own readback. Then the preflight run (camera phone with `-diagFakeThermal critical`): a stack photo, a video and Repeat each ask "Phone too hot – start anyway?" and start nothing on Cancel; a Single photo asks nothing. `check-assistant-logs.py` checks that every request has an answer line and every step is in the camera phone's log with its source. The sweeps also take a long photo (Stack after a 5 s timer): Siri's answer must come within about 5 s ("started"), and the follow-up must report it taken, with the status answer saying so. Then two cold starts (`-diagAssistantColdStart YES`: a request the moment justScope launches, on the camera phone and on the remote): PASS needs the request done and a "cold start" camera-ready line with the wait time. The Mac test `Tools/LogTests/run.sh` checks that the requests' log lines never carry a typed setup name. Adds about 5 photos and 2 short videos. `--only "assistant"`. The spoken test is by hand: `Design/Assistant-Siri-Checklist.md`. |
| Mac connector (only in a device slot) | `connector.sh` | Builds the Mac connector, opens the camera phone on the Network.framework link (`-diagLinkTransport nw`), and drives the MCP tools as Claude Code would (`connector-session.py`): status, setups, zoom, mode, focus ∞ and auto, one Single photo and one burst, then `latest_photo` (the burst with its settings and "10 frames, 3 kept"; `back` 1 the Single photo; 2 JPEG images each), `burst_or_stack_frames` (10 frame pictures) and `live_frame` (1), zoom and mode put back, then `health_check`, `log_summary` and `log_search` (the camera's Send diagnostics package over the Network.framework link). PASS needs every answer as expected, at least 6 commands logged on the camera phone "asked by Claude (Mac connector)", a "log read by Mac connector" line, a "photo review sent to the remote Mac connector" line, and the connector's link ID nowhere in that log. Mac-only tests (no phone): `Tools/MacConnector/test.sh`. Adds 4 photos (1 Single, a burst's 3). `--only "connector"`. |
| Mounting mode | `mounting.sh` | Camera phone only (Design/Mounting-Mode.md). **selftest**: `-diagMountingTest YES` sets test settings, turns mounting on (camera read back at zoom 1×, lens at ∞), tries every capture path (on-screen shutter, side button, remote, timer, Steady, video, Repeat, Siri/Shortcuts, motion trigger, Burst, Stack, Lucky, long stack, dark frames): each must log one `capture BLOCKED` line with its source and start no capture; camera commands are refused; off restores the test settings; the app then puts the phone's own settings back. **touch**: `MountingUITests` taps, swipes, holds and pinches across the mounting screen (no change, nothing taken, mounting stays on), a short tap on Done does not leave, holding Done does. `check-mounting-logs.py` judges both from the log, including both screen switches' timing (`MOUNTING_SWITCH_TIME`, a freeze over 1 s FAILs). In the touch part a command from a remote left open that only shapes its own live pictures (`MountingRules.remoteViewCommands`: loupe crop, frame ack, live look) is noted, not failed; any camera change (zoom, focus, exposure, shutter, mode) or a command asked by the camera phone still FAILs (`test-mounting-touch-commands.sh`). Takes no photos. `--only "mounting"`. After **every** part, run-all reads the camera phone's saved mounting state: a part that left it on gets `mounting-left-on-<part> FAIL` and mounting mode is ended, so later camera tests are not blocked (build 10 regression). |
| Layout matrix | `layoutmatrix.sh` | `LayoutMatrixUITests` (Design/Layout-Matrix.md) walks every tab, More… page, the Repeat, Settings, About and Save photos on sheets, the ⋯ menu, warnings, night mode, loupe, full screen and Review: on the camera phone (pinned to 320 x 693 pt on a wider iPhone), then on the remote (iPad sideways and upright), in English and Czech. Each is screenshotted and fails on overlapping controls or texts, anything outside the screen, or a scroll box showing under 40 % of its content while 40 % of the screen is free. Then both logs must hold no `layout self-check FAILED`, `layout ERROR` or `hit check FAILED` line. Screenshots: `$OUT/layoutmatrix/<run>-shots/`. Standalone: `Tools/DeviceTests/layoutmatrix.sh [--langs en] [--orientations sideways] [--fake-camera]`. Takes no photos. |
| User simulation | `ui-tests.sh` | XCUITests with real touches (`DigiScopeUITests`): every control, human mistakes, empty areas and a seeded random session. They run on the camera phone, then on the remote (iPad sideways and upright). |
| Crash and its logging (build 9) | `crashlog.sh` | XCUITests `CrashLoggingTests` on the camera phone. `crashlog-wbcheck`: the test strip's `wbcheck` command hands the real camera the gains that crashed build 8 on the iPhone 13 (green 0.99, red max + 0.2, blue NaN) through `safeTemperatureAndTint`; PASS needs `test.wbcheck=PASS`, the app alive and the log line `white balance self-check: PASS – …`. `crashlog-exception`: `raise:<token>` raises an NSException on purpose (UI-test launches only); the app must end, its log must hold `uncaught exception JustScopeUITestException: crash-log test <token> – the app ends now. Stack (first N frames): …` at error level, and the next launch's `previous session … ended UNEXPECTEDLY … uncaught exception JustScopeUITestException: …` must name it. `crashlog-crashreport`: exactly one new crash report (the deliberate one, listed in `expected-crashes-camera.txt` so the suite's crash-report check does not count it). Takes no photos. |
| Link stop while connected (build 9) | `linkstop.sh` | XCUITest `LinkStopTests` on the remote (the camera phone running): connected, ⋯ → Use this phone as camera, twice. PASS needs the test, two `link: stopped while connected to …` lines in the remote's log and no new crash report on the remote (the crash fixed in 0847b60: a session released with its delegate still set). Needs both devices. |
| Field power saver savings (feat/powersaver, battery package) | `powersaver.sh` | Camera phone only, no photos: 3 min with the power saver off, then 3 min on (simulated 15 % battery, 30 % threshold; launch arguments only), `PS_RUNS` times each, alternating (default 1; the battery protocol uses 3). Compares the mean of the app's `load: CPU %` lines and the live picture's fps, and summarises the `power:` lines (screen, location mode, camera cap, still scene, camera pressure, live picture asked and sent, KB/s) and the battery %/h; the log must hold `camera frame rate: capped at 15 fps` (or 10 for a still scene), `motion sensors: 15 readings a second` and `dimmed by the power saver`. PASS when CPU is at least 25 % lower (`PS_MIN_SAVING`). `PS_DRAIN=1`: the 30-minute drain arms instead. Not in the default run (6 minutes or more). See Battery measurement below. |
| Exposure bracketing and Spot metering (build 13) | `bracketing.sh` | Camera phone only, 4 photos. In-app `-diagBracketTest YES` (BracketTest.swift): a 3-photo bracket at 1 EV whose EXIF exposures must lie 0, −1, +1 EV (±0.4) from the metered one; Spot's point of interest at each quarter of the picture, the camera exposing the brightest quarter shorter than the darkest (skipped, not failed, in an even scene); one spot-metered photo. `check-bracketing-logs.py` reads the `bracket test:`, `[BRACKET]` and `[METERING]` lines. The camera settings of both modes and the zebra level must be as found. Only this run's photos (new ids in the test-photo record) are offered for deletion (`-diagDeleteTestPhotoIDs`); iOS asks a person to confirm, so an unattended run leaves them on record: `bracketing.sh delete <ids file>` later. Not in the default run. |
| Review select and filter (build 9) | `reviewselect.sh` | XCUITests `ReviewSelectDeviceTests` on the camera phone, Review on the justScope albums: long-press starts select mode (`1 selected`), Select all / none, the select bar's Delete, Flag, Reject, Share, Compare; ⋯ → Search and filter… → Marked: Unmarked → `Filtered: X of Y` → ✕. Swipe (build 10): on the fitted photo, swipe left → `2 of N`, swipe right → `1 of N`, swipe right on the first stays `1 of N`; the log holds `review: photo swipe left (…) -> 2 of N`. Then delete several: the test takes 2 photos, checks the total grew by 2, selects the two newest and deletes them through the app's and the system's confirmations (nothing is deleted unless exactly those two arrived); the log must hold `review: select: delete done, 2 moved to Recently Deleted`. |
| Focus bracket and Merge bracket (build 13 E14/E3; optional part `focusbracket`) | `focusbracket.sh` | Camera phone only, 7 to 10 photos. In-app `-diagFocusBracketTest YES` (FocusBracketTest.swift): a focus bracket of 3 in Scope (each photo's lens where asked within 1.5 of 255 stops, near to far; no fallback allowed on the main lens), one in No scope (as asked, or the fallback to one photo with its reason, where the virtual camera refuses a lens position), the focus put back after each; then a 3-photo bracket at 1 EV with Merge on (the merged photo saved with its time and memory, or a refusal said and not failed). `check-focusbracket-logs.py` reads the `focus bracket test:`, `[FOCUS_BRACKET]` and `[MERGE_BRACKET]` lines. Both modes' bracket settings, Scope mode and mounting mode must be as found (mounting mode found on is turned off for the run and on again). Only this run's photos are offered for deletion (`focusbracket.sh delete <ids file>` later when iOS asks a person). |
| Merge exposures (experimental; optional part `mergeexposures`, not in the default run) | `mergeexposures.sh` | XCUITest `MergeExposuresDeviceTests` on the camera phone: three test photos at -2, 0 and +2 EV (the Expo tab's EV slider through the test strip, EV back to 0 after), ticked in Review (Recent), Merge, the reference beside the merged picture, Save. The log must hold the three inputs, both alignments, the preview, the save and `review: merge: save check ok` (the saved photo read back with its provenance); the merge lines are kept in `mergeexposures-merge-lines.txt`, screenshots in the .xcresult. Adds 4 test photos (TEST_ names, the justScope Tests album, recorded for deletion); deletes nothing. |
| Press and hold, themes | `holds-themes.sh` | XCUITests `HoldsThemesUserTests` on the camera phone: a hold on the picture sets the AE/AF lock (`shown.aeafLock`, the yellow label) and a tap ends it; a hold on ⋯ turns Night on and off and must not open the menu; a hold on the last-photo slot opens its menu (closed with Cancel, never deletes); ⋯ → Appearance chooses Daylight and Standard (`shown.theme`), and the editor refuses an unreadable Action colour. Then `check-holds-themes-logs.py` reads `hold.*` and `theme.*` lines (no delete, no layout ERROR). Written 2026-12-25 without devices: not yet run. |
| Remote's last-photo hold (optional) | `holds-remote.sh` | XCUITest `HoldsThemesUserTests/testRemoteHoldOnLastPhotoOpensItsMenu` on the remote with a real camera phone, twice: a photo taken from the remote, a hold on its thumbnail opens the menu (closed without choosing, never deletes) and does not open the photo, a tap still opens it. Camera on Save photos on Camera phone: the menu acts on the camera phone's photo ("Last photo on the camera phone"); on Remote: on the remote's own copy (the camera keeps none; Mac remote device run 2026-12-26: Flag reached an older photo on the camera phone). The remote's log must name the side (`hold.lastPhoto: menu acts on …`) and hold no delete line. Results `holds-remote-camera`, `holds-remote-here`. Takes 2 photos (one on each phone). `--only "script:$PWD/Tools/DeviceTests/holds-remote.sh"`. |
| Found-state diff | `run-all.sh` | Settings equal the found ones (or a pending earlier backup) |
| Crash reports | `run-all.sh` | No new DigiScope crash reports on either device |
| Resource reports | `run-all.sh` | No new iOS CPU, wake-up or disk-write report (`DigiScope.cpu_resource-…` and the other `*_resource` kinds; not crashes, so not counted under Crash reports). A FAIL names each report in plain words with what iOS measured against its limit, the time window, where the samples were (main thread, screen updates, Swift tasks, dispatch queues) and the heaviest app frames, symbolicated with the run's dSYM (`summarize-resource-report.py`; all lines in `resource-reports.txt`). Kept a FAIL: `Design/Main-Thread-Load.md` |
| Hand back | `run-all.sh` | Installs `HANDBACK_APP` on both, if set |

## Battery measurement (battery package, 2026-12-27)

From the research `RESEARCH-camera-link-display-power.md` (d). CPU alone can't see the screen, the camera sensor or the
radio, which are most of what the battery package saves, so judge it by the drain rate and the Power Profiler, not by
`powersaver.sh`'s CPU figure alone.

1. **Fixed conditions.** The same phone, battery between 90 and 30 %, not charging, Auto-Brightness off at a recorded
   brightness, the same Wi-Fi and location setting in both arms, room temperature noted, the phone out of its case.
   Note the thermal state at the start.
2. **Short A/B:** `PS_RUNS=3 zsh Tools/DeviceTests/powersaver.sh` (3 + 3 min per run, arms alternating). For each arm
   also record an **Instruments Power Profiler** trace: on the phone, Settings → Developer → Performance Trace (passive),
   or tethered with Attach for per-process CPU, GPU, Display and Networking. Average three traces per arm.
3. **Long run, what people feel:** `PS_DRAIN=1 PS_RUNS=1 zsh Tools/DeviceTests/powersaver.sh` with a remote connected:
   30 min per arm. Compare the battery %/h it prints (the field figure to beat: 40 %/h on the iPhone 13, 2026-12-26).
   Repeat with the power saver on plus Screen off and the location mode at When I move.
4. **The remote's side:** on the remote, a 60 s Instruments SwiftUI + Time Profiler trace with the live picture running.
   Count `RemoteScreen.body` per second (target: about 0 per picture after E21) and main-thread decode time (target: 0).
   The app's own check: no `REMOTE_SCREEN_REDRAWS` error line.
5. **MetricKit:** after a field day, the daily payload in Documents/Diagnostics: `cpuMetrics`, `gpuMetrics`,
   `displayMetrics.averagePixelLuminance`, `locationActivityMetrics` (time at each accuracy level: checks the location
   modes) and `networkTransferMetrics`.
6. **The app's `power:` line** (every 10 s with diagnostics on, beside `load:`): screen (dark means the preview is not
   drawn), location mode and what Core Location is doing, low power mode, camera cap, still scene, camera pressure, the
   live picture asked for and sent per second, and KB/s sent (radio airtime).

## The checks in more detail

For the focus-peaking A/B check, run `Tools/DeviceTests/run-all.sh --only peaking` on the timing baseline and again on the buffer-reuse candidate. Use the same iPhone 12 and iPad, scene, camera format, and starting thermal state. Keep each run's `results.txt`, `run.log`, and both `peaking-*.jsonl` logs. The run log prints total, edge-detection, and overlay-image times for the whole picture, loupe, and remote. The grey-conversion stage is measured on the camera phone. On the remote it is included in the total only.

The candidate must peak at least 100 frames in each camera window, stay under 6 ms per frame for the whole picture (raised from 5 ms on 2026-12-26 with the operator's agreement) and under 3 ms for the loupe, and raise the camera phone's CPU by less than 15 percentage points. The remote must peak at least 20 frames while the camera log shows zero peaking work in the same window. Require zero unusable camera frames and no peaking self-check on either device. Capture the baseline measurements even if it exceeds the budget.

Peaking itself costs about 6 % of a core, so one 10 s reading swings with whatever else the phone is doing. `peaking.sh` therefore launches each camera condition (no peaking, whole picture, loupe) `PEAKING_ROUNDS` times (default 3), interleaved, drops the first reading after each launch (it includes the app's start-up), and judges the **median** of the rest against the targets above. The result line gives each median with its spread (lowest–highest); every reading is kept in `peaking-readings.txt`.

- **Step IDs.** In-app sweep steps are `R01-…` (driven from the remote) and `C01-…` (from the camera
  phone). UI-test steps are `UR<n>` and `UC<n>`.
  - The camera phone logs each step's begin and its readback.
  - The remote logs the readback it received and what it showed then and 1 s later.
  - `check-controls-logs.py CAMERA_LOG REMOTE_LOG --since <UTC>` lines them up.
- **Slow frames.** The camera applies focus and exposure changes at a frame boundary. At long exposures
  (1 s indoors at night) that is 1–2 s after the command, and the tests wait two frames before they read
  back.
- **Human mistakes (UI tests).** Each of these is a test:
  - double taps on buttons, the shutter and the picture;
  - holds of 1.5–3 s;
  - a slider released below the slider, then ∞ (the slider must follow the camera);
  - taps on a slider track, and five quick taps on +;
  - the app sent to the background and reopened.
- **Empty areas (UI tests).** Taps, double taps, 1.5 s holds and drags beside and above the picture, in the
  gap above the tabs and at the bottom edge. The camera's state must not change at all.
- **Random session.** `UISIM_SEED` and `UISIM_MINUTES` (defaults `20261211` and 5). The same seed replays the
  same gestures.

## Diagnostics launch arguments used

| Argument | Effect |
|---|---|
| `-diagCapture YES` | Diagnostics log `Documents/Diagnostics/log.jsonl` (all tests) |
| `-diagPairGroup <token>` | The run's pair group: only devices with the same token connect (two runs at once); also read from `Documents/Diagnostics/test-pair-group.txt` |
| `-diagRemoteControlsTest YES` / `-diagCameraControlsTest YES` | The in-app all-controls sweep |
| `-diagUITest YES` | The UI-test bridge (step marks, the camera's readback for the test) |
| `-diagFakeRemote YES` | The remote with a sample camera on the same device (checks the tests themselves; readback says "no camera") |
| `-diagPutBackKeys '<JSON>'` | Puts the screens' own saved choices back as found |
| `-diagSettingsTest backup\|setA\|setB\|check\|restore` | Settings backup, persistence sets and restore |
| `-diagLoupeScript camera\|remote\|remote-hold\|remote-restore` | Loupe scripts |
| `-diagShutterTest YES` (with a controls-test flag) | The fast-shutter and Tap-setting sweep instead of the all-controls one |
| `-diagShutterGiveUp YES` / `-diagGiveUpCapture N` | The sweep's lost-photo run / the camera gives up its Nth capture at once |
| `-diagAFHangTest YES` | The autofocus hang isolation (camera phone) |
| `-diagLinkPreferCamera NAME` | The remote tries this camera first, ahead of the last one used (the decoy test) |
| `-diagLinkTransport mc\|nw` | The link: MultipeerConnectivity (default) or the Network.framework peer-to-peer prototype (both phones the same) |
| `-diagTransferTest YES` / `-diagTransferCleanup YES` | The transfer queue and self-check test / removes the transfer keys after a device test (never a waiting item) |
| `-diagTransferSetting camera\|remote\|both`, `-diagTransferRaw YES`, `-diagTransferVideo YES` | "Save photos on" for that launch only (never saved) |
| `-diagFakeTransfer storage\|waiting\|problem\|reminder\|prompt` | A sample banner or pre-prompt (layout checks) |
| `-diagAutoShoot N`, `-diagAutoShootEvery MS`, `-diagCaptureMode Single`, `-diagAutoExposure YES`, `-diagSinglePriority speed` | Unattended shots for capture experiments |

## Always-on log lines the tests read

These are written in normal use too (not only in tests), so a tester's **Send diagnostics** shows a
layout or loupe problem without anyone reporting it. `ERROR` lines are logged at error level.

| Line | When | Read by |
|---|---|---|
| `layout (<phone>): <what changed>; now tab …, full screen on\|off, screen WxH, panel N, more on\|off; photo x,y WxH pt; loupe on\|off x,y` | Each layout change: tab, full screen, rotation, window or panel size, the More… card | `check-layout-logs.py`: same photo rectangle on every tab, per screen size and full-screen state; with the More… card open (`more on`) the photo may be smaller on purpose and is compared per tab |
| `layout ERROR (<phone>): loupe aim changed by layout: a -> b (…)` | A layout change moved the loupe's area in the photo | `check-layout-logs.py` (FAIL) |
| `loupe check (<phone>): area …, box …, photo …, box inside photo: yes` / `loupe ERROR (…): box outside the photo: …` | Loupe area or display changed | `check-layout-logs.py` (FAIL on ERROR) |
| `tap ignored: outside the photo[, loupe on] (x,y pt; photo rect …)` | A tap beside or around the photo | `check-layout-logs.py` counts them (the layout steps tap the screen edges) |
| `tap on the photo at x,y pt (photo rect …): focus at photo point …` | A tap on the photo | Logs, for matching a focus to its tap |
| `overlays on the photo (<phone>): <name> N%[ (opened by the user)], …` | Whenever what is drawn over the photo changes | `check-layout-logs.py --expect …` (overlays part) |
| `overlay ERROR (<phone>): <name> covers N% of the photo` | Something the user did not open covers 5% or more of the photo | `check-layout-logs.py` (FAIL) |
| `More… card opened on the <tab> tab (<source>)[; not at default: …]` / `More… card closed on the <tab> tab (Done\|tap outside\|swipe down\|tab changed\|VoiceOver escape); preview WxH pt` | The card | Logs |
| `More… card open over the picture\|in the side column on the <tab> tab (<phone>): preview WxH pt[, before opening WxH pt], card WxH pt, reaches N pt above the panel` / `layout self-check FAILED: More… card … resized the picture: …` | Once per opening, 0.6 s after it settles (operator 2026-12-29: the card is an overlay, the picture keeps its size) | `check-morecard-logs.py` (FAIL when missing for a wanted tab, or on FAILED); `check-layout-logs.py` (FAIL on FAILED, and on any layout with the card open whose photo differs) |
| `More… card layout on the <tab> tab (<phone>): content N pt, card N pt, limit N pt (<room>), scrolls yes\|no` / `layout self-check FAILED: More… card … cut while it fits: …` | 0.6 s after the card opens, and when its size changes | `check-morecard-logs.py` (FAIL on FAILED, on an unmeasured room, on any scroll on an iPad or Mac); `check-layout-logs.py` (FAIL on FAILED) |

## When something fails

Every FAIL is worked through with `/troubleshoot`:

1. Reproduce the failing step.
2. Read both devices' logs around its step ID.
3. Write down the expected and actual values and which device.
4. Test the ranked hypotheses one at a time.
5. Fix the root cause and add the log line that would have shown it.
6. Run the step, then the suite, again.

## Scope focus device check

Run `zsh Tools/DeviceTests/run-all.sh --only focushelper` in an authorized device slot. The camera and remote sweeps check that Scope focus opens the loupe, receives camera measurements, holds the lens, and restores continuous auto or the same locked lens position on Done. The suite backs up and restores the camera settings. Check the physical knob, audible pitch, and haptic feedback in the operator's field test.
