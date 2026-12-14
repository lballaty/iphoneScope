# justScope device tests

**File:** /Tools/DeviceTests/README.md (in the justScope repository)
**Description:** How to run the device regression suite on a wired camera phone and remote, what each part
checks, and what to do when something fails.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-02)
**Created:** 2026-12-11
**Last Updated:** 2026-12-12
**Last Updated By:** Claude Opus 5.5 (iphonescope worker-steady): steadiness.sh (picture movement meter)

The tests run on real devices: an iPhone as the camera phone and an iPad or second iPhone as the remote,
both wired to the Mac. Everything is driven from the Mac. The devices are left as they were found.

## Before the first run

1. Copy `config.example.sh` to `config.local.sh` and fill in your device IDs and bundle ID
   (`xcrun devicectl list devices` lists the IDs). `config.local.sh` is git-ignored.
2. On **both** devices:
   - Settings → Developer → **Enable UI Automation** (needed for the user-simulation tests only).
   - Settings → Display & Brightness → **Auto-Lock: Never** while testing. A locked device stops the run.
   - Keep both devices online (a freshly installed development build checks its certificate with Apple).
3. Camera and Photos permissions granted once by hand.

## Running

```
Tools/DeviceTests/run-all.sh
```

Options:
- `--no-ui` skips the UI tests.
- `--only "controls loupe"` runs only the named parts: `regression settings controls loupe shutter overlays screens afhang lucky dark nightsetups longstack trails ui`.

The suite always builds the app from the checkout it is run from (Release, into `DERIVED_DATA`), so each
checkout should have its own `DERIVED_DATA` folder in `config.local.sh`.

Results go to a new folder under `RESULTS_DIR`. It holds `results.txt` (one PASS/FAIL line per part),
`run.log`, each device's pulled log, and the preferences before and after.

**Pulled logs are never judged stale.** `lib.sh`'s `pull` tries a copy up to 3 times and writes devicectl's own error
to `run.log`. If it never succeeds, the old copy is removed and `results.txt` gets `copy-<file> FAIL log not copied`.
A copied log whose newest line is older than the run's start gives `copy-<file> FAIL log stale`. Files that may be
absent (a rotated `app-log.1.jsonl`) use `pull_optional`. Each try is limited to `PULL_TIMEOUT` seconds (default 60)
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
| Overlays on the photo | `overlays.sh` | From each phone, with the camera phone's simulated warnings (heat, battery 15%, storage 300 MB, a failed save): Haze Low (so the Enhanced button shows), a message, then every tab, More… open and closed, edge taps, the loupe and full screen with a message over the photo. `check-layout-logs.py --expect` requires every warning and the Enhanced button reported by name in the always-on "overlays on the photo" lines, and no `overlay ERROR` (nothing the user did not open covers 5% or more of the photo). |
| Lucky mode | `lucky.sh` | A Moon run (200 frames) and a planet run (400 frames) from the live stream: both self-checks PASS (frames handled, brightness kept), combined and saved, no failure. Prints each run's frame rate, frames scored and skipped (the video-stream measurement). Point at anything bright. Adds 2 photos. |
| Dark frames | `dark.sh` | `-diagDarkTest YES`: manual 1/30 s ISO 400 for the launch, dark frames as the room is (refused if lit), then accepted anyway, then a Stack that must subtract them (self-check PASS) and save; the user's own dark frames put back. Adds 1 photo. |
| Night setups | `nightsetups.sh` | `-diagNightSetupsOffer YES`: Moon, Planets, Stars and Night scene each added (read back the same) or kept as the user's own; a plain relaunch offers nothing again. The suite's restore puts the user's setups back. |
| Long stacks | `longstack.sh` | A 300-frame long stack stopped by a second shutter press after 20 s (combined part saved, both self-checks PASS), and one stopped at once by the battery level (`-diagFakeBattery 15 -diagStackBatteryStop 20`). Daytime-safe: indoors it lines frames up by picture. Adds 1 photo. |
| Star trails | `trails.sh` | A 4-photo Repeat every 3 s with Star trails and Timelapse on (`-diagRepeatTrails YES`): each photo added, self-check PASS, the trail photo and the timelapse of it building saved. Daytime-safe. Adds 4 photos, a trail photo and a timelapse. |
| Autofocus hang (optional) | `af-hang.sh` | AF centre 3 times each alone, with a zoom change, with a manual→auto exposure change, and with both: which variants hang (lock only through the 6 s / 12 s recovery). `--only "afhang"`. |
| Picture movement meter (standalone) | `steadiness.sh` | 70 s on the camera phone with the remote linked: 10 picture checks a second (5 while hot) in every 10 s load line, under 2 ms of the checks' own CPU time each and none by the slow path, no `log self-check: picture steadiness` warning, and the drift in every once-a-second picture line. Run it alone: `Tools/DeviceTests/steadiness.sh`. Takes no photos. |
| Pre-capture and high-speed burst (standalone) | `fastframes.sh` | Baseline 60 s, then pre-capture 2 s on for 60 s (`SOAK=` seconds to soak longer): ~100 frames kept per 10 s, the ring at 20 frames, none refused, CPU rise under 10 points; a Single with 1.5 s of pre-capture (13 or more frames saved with it); a high-speed Burst (10 frames at 20 or more a second, 3 kept). Reports thermal state and battery at start and end. Settings by launch argument only. Adds about 20 photos. |
| User simulation | `ui-tests.sh` | XCUITests with real touches (`DigiScopeUITests`): every control, human mistakes, empty areas and a seeded random session. They run on the camera phone, then on the remote (iPad sideways and upright). |
| Found-state diff | `run-all.sh` | Settings equal the found ones (or a pending earlier backup) |
| Crash reports | `run-all.sh` | No new DigiScope crash reports on either device |
| Hand back | `run-all.sh` | Installs `HANDBACK_APP` on both, if set |

## The checks in more detail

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
| `-diagRemoteControlsTest YES` / `-diagCameraControlsTest YES` | The in-app all-controls sweep |
| `-diagUITest YES` | The UI-test bridge (step marks, the camera's readback for the test) |
| `-diagFakeRemote YES` | The remote with a sample camera on the same device (checks the tests themselves; readback says "no camera") |
| `-diagPutBackKeys '<JSON>'` | Puts the screens' own saved choices back as found |
| `-diagSettingsTest backup\|setA\|setB\|check\|restore` | Settings backup, persistence sets and restore |
| `-diagLoupeScript camera\|remote\|remote-hold\|remote-restore` | Loupe scripts |
| `-diagShutterTest YES` (with a controls-test flag) | The fast-shutter and Tap-setting sweep instead of the all-controls one |
| `-diagShutterGiveUp YES` / `-diagGiveUpCapture N` | The sweep's lost-photo run / the camera gives up its Nth capture at once |
| `-diagAFHangTest YES` | The autofocus hang isolation (camera phone) |
| `-diagAutoShoot N`, `-diagAutoShootEvery MS`, `-diagCaptureMode Single`, `-diagAutoExposure YES`, `-diagSinglePriority speed` | Unattended shots for capture experiments |

## Always-on log lines the tests read

These are written in normal use too (not only in tests), so a tester's **Send diagnostics** shows a
layout or loupe problem without anyone reporting it. `ERROR` lines are logged at error level.

| Line | When | Read by |
|---|---|---|
| `layout (<phone>): <what changed>; now tab …, full screen on\|off, screen WxH, panel N; photo x,y WxH pt; loupe on\|off x,y` | Each layout change: tab, full screen, rotation, window or panel size | `check-layout-logs.py`: same photo rectangle on every tab, per screen size and full-screen state |
| `layout ERROR (<phone>): loupe aim changed by layout: a -> b (…)` | A layout change moved the loupe's area in the photo | `check-layout-logs.py` (FAIL) |
| `loupe check (<phone>): area …, box …, photo …, box inside photo: yes` / `loupe ERROR (…): box outside the photo: …` | Loupe area or display changed | `check-layout-logs.py` (FAIL on ERROR) |
| `tap ignored: outside the photo[, loupe on] (x,y pt; photo rect …)` | A tap beside or around the photo | `check-layout-logs.py` counts them (the layout steps tap the screen edges) |
| `tap on the photo at x,y pt (photo rect …): focus at photo point …` | A tap on the photo | Logs, for matching a focus to its tap |
| `overlays on the photo (<phone>): <name> N%[ (opened by the user)], …` | Whenever what is drawn over the photo changes | `check-layout-logs.py --expect …` (overlays part) |
| `overlay ERROR (<phone>): <name> covers N% of the photo` | Something the user did not open covers 5% or more of the photo | `check-layout-logs.py` (FAIL) |
| `More… card opened on the <tab> tab (<source>)[; not at default: …]` / `More… card closed … (Done\|swipe or tap outside)` | The card | Logs |

## When something fails

Every FAIL is worked through with `/troubleshoot`:

1. Reproduce the failing step.
2. Read both devices' logs around its step ID.
3. Write down the expected and actual values and which device.
4. Test the ranked hypotheses one at a time.
5. Fix the root cause and add the log line that would have shown it.
6. Run the step, then the suite, again.
