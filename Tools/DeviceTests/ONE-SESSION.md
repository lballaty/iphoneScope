# One XCTest session per device, and the automation warm-up

**File:** /Tools/DeviceTests/ONE-SESSION.md (in the justScope repository)
**Description:** Why the device runs met the "Enter iPad Passcode for XCTest" sheet so often, what the runner now does about it (fewer XCUITest sessions per device, a warm-up that waits for the passcode and tells the operator), the trade-offs, and what still needs a device to prove.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession)
**Created:** 2026-12-29
**Last Updated:** 2026-12-29
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession)

## The problem

Every `xcodebuild test-without-building` starts a new XCUITest runner on the device, and the device turns UI automation on for it. On a device with a passcode, iOS and iPadOS sometimes decide that the last permission has run out and show **"Enter iPad Passcode for XCTest — Enable UI Automation"**. This happens after a restart, an update or some hours, and the device does not have to be locked. If nobody types the passcode, xcodebuild gives up after about 60 s with "The test runner failed to initialize for UI testing. (Underlying Error: Timed out while enabling automation mode.)".

The runner started one session for each part, and for each language and orientation of the layout matrix and of the UI tests. A full run started 12 sessions on the iPhone and 14 on the iPad, so the operator had to stay by the iPad.

## What the research says

Facts, with sources:

- **The prompt is a security gate, and Apple supports no way around it on a device.** Apple's forum answer: the unlock prompt to start UI automation was added "to prevent potential attackers from accessing private user data on a device without their consent". There is no supported way to automate entering the passcode. The only workaround offered is to remove the device passcode, and passcode entry is not required on simulators ([Apple Developer Forums 707040](https://developer.apple.com/forums/thread/707040), [693850](https://developer.apple.com/forums/thread/693850)).
- **Settings → Developer → Enable UI Automation** gives the permission, and iOS asks for the passcode or Face ID once when it is switched on. iOS can still ask again later: after an update, after many hours, and in one report on a phone that had already run UI tests the same day (collected reports: [iphone-use PR 89](https://github.com/leeguooooo/iphone-use/pull/89), [dev.to summary of 1,547 posts](https://dev.to/runfoundry/6-ways-an-iphone-automation-fails-without-throwing-an-error-from-1547-real-posts-1kio)).
- **The device's own log names it:** the daemon "requires authentication to enable automation mode" (then a LocalAuthentication request "Enable UI Automation"). xcodebuild prints "Timed out while enabling automation mode" after about 60 s, and sometimes "Unlock … to Continue" while the sheet is up.
- **`automationmodetool enable-automationmode-without-authentication`** removes the prompt for the **Mac's own** UI tests. It does not help a physical iPhone or iPad: on the forum, the tool said "DOES NOT REQUIRE" and the iPad still timed out ([693850](https://developer.apple.com/forums/thread/693850); [jaemyeong.com on automationmodetool](https://jaemyeong.com/en/blog/xcode-ui-automation-automationmodetool/)).
- **How other teams cope:** they keep one long-lived runner. Appium and WebDriverAgent start one XCTest session and drive it over HTTP for hours, so the permission is asked for at most once. Teams that run xcodebuild directly collapse their runs: one invocation with many `-only-testing` flags, not one per test ([Tembra-Audio PR 35, "an iOS round runs one xcodebuild invocation per journey"](https://github.com/vshpyrka/Tembra-Audio/pull/35)). Others take the passcode off their dedicated test devices.
- **xcodebuild:** `-only-testing:<target>/<class>/<method>` may be repeated, and all the selected tests then run in one test run. A **test plan with several configurations runs the whole selection once per configuration** ([Apple: Running tests and interpreting results](https://developer.apple.com/documentation/xcode/running-tests-and-interpreting-results), [Organizing tests into test plans](https://developer.apple.com/documentation/xcode/organizing-tests-to-improve-feedback)). Apple does not say whether each configuration starts a new runner. Configurations are therefore not relied on here to save sessions. Within one run, each test may launch, terminate and relaunch the app with its own launch arguments through `XCUIApplication`, and change the orientation with `XCUIDevice.shared.orientation`. The runner itself stays.

Inference: the number of prompts is at most the number of runner starts. Fewer starts means fewer chances to meet the sheet. A warm-up that waits for the passcode, instead of failing after 60 s, means the operator needs to be there only once, at the start.

## What the runner does now

### 1. Build once

`run-all.sh` builds the UI tests once (`build-for-testing` into `$DERIVED_DATA-uitests`) and exports `JUSTSCOPE_UI_BUILT`. Every part that used to build them again (`layoutmatrix`, `ui`, `crashlog`, `reviewselect`, `mounting`, `holdsthemes`, `linkstop`) now calls `ui_build`, which skips the build when the run has already made it. A part run on its own still builds.

### 2. Automation warm-up (`automation_warmup` in `uisession.sh`)

Before the run's own build is installed (after the found-state snapshot and the build), `run-all.sh` runs `AutomationReadyTests/testAutomationReady` on each device. It is a tiny test that only reads the device's orientation through the automation service. While it runs, the script reads xcodebuild's output every second:

- When the output shows the device waiting for authentication ("requires authentication", "enabling automation mode", "Enable UI Automation", "Unlock … to Continue", "passcode"), or nothing has started within **20 s** (`AUTOMATION_START_SECONDS`):
  - prints a loud block in the terminal (and run.log), for example `iPad Air needs your passcode for automated testing: type it on the iPad now`;
  - shows a Mac notification (`osascript display notification`, sound "Glass") and plays a sound (`afplay`);
  - writes `<UTC time> <message> (run <results folder>)` to `/tmp/iphonescope-device-attention.txt`;
  - writes each signal it saw, with its time and the device's lock state, to `<results>/automation-<role>.log`;
  - reminds every 2 minutes (`AUTOMATION_REMIND_SECONDS`).
- xcodebuild still gives up after about 60 s, so the warm-up starts it again (5 s apart) until it passes or **15 minutes** have gone (`AUTOMATION_WAIT_MINUTES`). Each new try puts the passcode sheet up again.
- When it passes: the line `automation-ready-<role> PASS …` in results.txt ("iOS asked for the passcode first" when it did), and a "no need to stay by it" line in the attention file.
- When nobody comes: `automation-ready-<role> FAIL …`. The parts still try their own sessions, but each then waits only 3 minutes (`AUTOMATION_WAIT_MINUTES_AFTER_FAIL`), not 15.
- Three failures that show no automation signal at all (a build, install or device error) end the warm-up at once with a FAIL that names the first error.

The same wait protects **every later session**. `ui_session_run` (used by `xcui_test`, `ui_group`, and so every part) sees a session that timed out enabling automation before any test started. It then runs the warm-up's wait (with the alerts) and tries that session once more into `<bundle>-retry`. This replaces the old blind retry: open the app, wait 15 s, try again. After a device has failed its wait in a part, that part's later sessions on that device are reported as not run, not started again.

### 3. Fewer sessions: every combination in one session

The language and orientation used to come from the runner's environment (`TEST_RUNNER_LAYOUT_LANG`, `TEST_RUNNER_UISIM_ORIENTATION`), which is fixed for a whole session. They are now named in the test method (`DigiScopeUITests/OneSessionVariants.swift`): the words after the first `_`.

| Test method | Means |
|---|---|
| `LayoutMatrixUITests/testCameraScreens_en`, `_cs` | camera role, English or Czech |
| `LayoutMatrixUITests/testRemoteScreens_<en\|cs>_<sideways\|upright>` | remote role, language and orientation |
| `RemoteUserTests/test<Sweep>_<sideways\|upright>` | remote user tests in that orientation |

A word in the method name wins over the same setting in the runner's environment. The original methods (`testCameraScreens`, `testRemoteScreens`, `RemoteUserTests/testFocusExposureColour` …) are unchanged, so earlier commands still work. `AutomationReadyTests` also checks the name parsing on the device.

`ui_group` (in `uisession.sh`) runs a list of `name=test` pairs in **one** `test-without-building` run, with one `-only-testing` per test. Afterwards it writes each test's own part of the output to `<name>.txt` (the same file names as before, for example `layoutmatrix/camera-cs.txt` and `ui-remote-upright-EmptyAreas.txt`). It also records each test's pass or fail, its result bundle, and its start and end time (from a timestamped copy of the "Test Case … started/passed/failed" lines, `<session>.txt.marks`). The parts judge each test exactly as before, so **results.txt keeps its format and its line names**. Only `automation-ready-camera` and `automation-ready-remote` are new.

- **layoutmatrix.sh**: one session for the camera role (both languages) and one for the remote role (both orientations × both languages). Screenshots are exported per test from the session's bundle (`xcresulttool export attachments --test-id "<Class>/<method>()"`).
- **ui-tests.sh**: one session for the camera phone's six tests and one for the remote's ten. Both devices' logs are copied **as each test ends**, while the next one runs (the app rotates its log at each launch once it is over 1 MB, keeping 2 MB, so waiting until the session's end could lose the first tests' lines). Each test's log check uses only its own time window. The app is opened again once per device after its session. It is no longer opened between tests, because a launch from the Mac while the runner is working would take the app away from the test.
- The test lists live in one place, `onesession_pairs` in `uisession.sh`, used by the parts and by `run-all.sh --dry-run`. The Mac check `OneSession` fails if a listed test does not exist in `DigiScopeUITests`.

### Sessions per device, full default run

| Device | Before | Now | Where they are now |
|---|---|---|---|
| Camera phone (iPhone) | 12 | 7 | warm-up, mounting, layoutmatrix, crashlog, reviewselect, holdsthemes, ui |
| Remote (iPad) | 14 | 3 | warm-up, layoutmatrix, ui (linkstop is skipped on an iPad; an iPhone remote adds 1) |

Retries come on top in both columns. Before, each part retried once on a timeout; now a session retries once, after the wait. `Tools/DeviceTests/run-all.sh --dry-run` prints the planned runs and these counts. `ONESESSION=0 run-all.sh --dry-run` shows the old layout (one session per combination, plus the warm-up).

## Why some separate sessions remain

- **mounting, crashlog, reviewselect, holdsthemes (camera) and linkstop (remote)** each run one session already. Each sits between the part's own device steps, which must happen before or after it on that same device. mounting runs its self-test launch first, crashlog lists crash reports before and after the deliberate crash, linkstop starts the camera phone first, and reviewselect reads the app log right after. Folding them into the `ui` session would mean the Mac launching the app or copying from it while the runner drives it, and that would change what the tests prove. With the warm-up, these sessions reuse the permission given at the start. If iOS asks again, they wait and alert instead of failing.
- **The camera and remote halves of a part** are separate sessions on separate devices. Each device needs its own runner, and the other device is set up in between (the remote watching, or the camera running with a fake drift).
- **xcodebuild installs the runner and the app again at every session.** There is no xcodebuild option to skip that. The only way to keep one runner alive across parts is a long-lived runner, such as WebDriverAgent, that the scripts drive over the network. That would replace every part's xcodebuild call and the result bundles the checks read. Not done here; it is the next step if the 7 sessions on the camera phone are still too many.
- A further reduction is possible without a new runner: move every camera-side UI part into one "UI phase" at the end of the run. The part steps that read logs or crash lists would run after the session, using the time windows from the marks file, as `ui-tests.sh` now does. The camera phone would then start 2 or 3 sessions. This changes the order of the run and when crashlog's deliberate crash happens, so it needs its own device check first.

## Trade-offs and risks

- **Test order inside a session is XCTest's (alphabetical by class, then method), not the order listed.** For example, the remote's `testEmptyAreas_sideways` now runs before `testFocusExposureColour_sideways`, and the orientations interleave. Each test launches the app itself and sets its own orientation, and results.txt still lists the tests in the old order. A test that depended on the one before it would now show up. None is known to.
- **One failure no longer stops only one combination.** If the runner itself crashes mid-session, the remaining tests of that session are "not run" (FAIL, with the whole output in their files). Before, the next combination got a fresh runner.
- **Log windows are to the second.** A line written in the same second that one test ended and the next began can count for both. The old per-test `--since` had the same resolution.
- **Logs are copied during the next test.** devicectl copies from the app's container while XCTest drives the app. The old runner never did that, so it still needs to be proven on a device (below).
- **The attention file** (`/tmp/iphonescope-device-attention.txt`) is shared by every run on the Mac. Each line names its results folder.

## What still needs a device to prove

1. On a device that wants the passcode (after a restart): the warm-up's alert fires within about 20 s. Typing the passcode lets the next try pass, and the rest of the run asks no more. Check whether xcodebuild's own output carries a signal before the 60 s timeout, by reading `automation-<role>.log`. Without such a signal, the 20 s rule is what alerts.
2. That iOS does not ask again for the 6 later camera sessions and 2 iPad sessions within one run. Expected from the reports, not yet seen here.
3. `layoutmatrix` in one session per role gives the same verdicts and screenshots as a run with `ONESESSION=0` on the same build. Compare results.txt and the `-shots` folders.
4. `ui-tests` in one session per device: the per-test log copies during the next test succeed, and the log cross-checks pass as before.
5. The alphabetical order inside the sessions does not change any verdict.

Mac checks without a device: `zsh -n` on every script, `zsh Tools/DeviceTests/test-onesession.sh` (also run by `Tools/run-mac-checks.sh` as OneSession, with stubs for xcodebuild, xcrun, osascript and afplay), `Tools/DeviceTests/run-all.sh --dry-run`, and `xcodebuild build-for-testing` for `generic/platform=iOS`.
