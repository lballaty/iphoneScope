# justScope development plan

**File:** Design/Development-Plan.md
**Description:** What is built, being built and planned for justScope (formerly DigiScope), build by build, with the operator's decisions and the actions only the operator can take. The single plan document; update it when scope or order changes.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
**Created:** 2026-12-11
**Last Updated:** 2026-12-30
**Last Updated By:** Libor Ballaty, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3): Merge Exposures brought onto build 13 and joined to exposure bracketing (Design/Merge-Exposures.md). Before that (merge exposures, 2026-12-26): Merge Exposures first version (experimental) built on `feat/mergeexposures`, entry point and evidence recorded under Later. Before that (driftarrow worker): the drift arrow built (build 5 item 3). Before that (czech-parity): Czech and English stay at parity. Before that (layout-matrix): the layout matrix before every tester build. Before that, Libor Ballaty, with Codex (iPhoneScope fleet lead): versioning, release notes, and battery levels on the remote

Product: **justScope by SearchingFool Publishing** (operator, 2026-12-11). Website: `justscope.searchingfool.com` (to be set up by the SearchingFool Publishing lead; no separate domain). The code, project, folders and bundle ID keep the working name DigiScope.

Rules for every build:
- Every issue leaves logging that would reveal it next time.
- Nothing goes on a device untested.
- Devices are returned to the state they were found in.
- Defects found are fixed right away.
- Every TestFlight or App Store upload, and every directory submission, needs the operator's explicit OK.
- No tester build without a passing layout matrix for its commit (see below).

### Working on the installed app

For authorized justScope changes, work in the existing development checkout for the assigned feature or release. Run the required checks, then rebuild and reload the operator's installed development app on the assigned device when the change needs it. Verify the changed behavior directly there and record the checkout, installed revision, and observed result. Use one build and verification run when that covers the required checks. Avoid creating a parallel copy or repeating a run solely for isolation.

Preserve other agents' edits and commit coherent increments. Follow the shared-device schedule and agreed handback. Existing real-answer approvals and external release gates apply.

Use this workflow during private use. Revisit it with the operator after public deployment and continue under the existing workflow until the operator agrees to a change.

### Versions and release notes

Give each distributed update a new visible version and a higher build number in `Config/Base.xcconfig`. Use a patch version for a fix-only update. Add a matching first entry in `DigiScope/ReleaseNotes.plist` in the same commit, with plain-language notes for the changes and fixes. Keep earlier entries so users can read the history offline. The build checks that the current version and build number have a matching entry.

The next development candidate is 1.1.0 (8). About shows the version, build number, UTC build date and Git revision. A revision ending in `-dirty` means the app was built with local changes. Open **Release Notes** from About to read the history. Use the same version, build and revision when reporting a result from the camera or remote.

On the camera phone or remote, open **⋯ → Field power saver** to switch the live view to Original without Bright view. With a remote connected, the mode also darkens the camera phone and caps the remote preview at six frames per second. Thermal protection can reduce that rate further. The camera phone display stays available in direct use. **Auto power saver at** saves a threshold on the camera phone and applies the same mode at or below that charge while unplugged. A manual override lasts for the camera app session or until the threshold is changed. After a depleted phone is charged above the threshold, automatic activation is available again. Camera commands, photo and video settings, and save destinations keep working as selected. Airplane Mode and Low Power Mode are set on the iPhone. Verify runtime gains with a matched battery test that includes recording and saving video.

## Released and in testing

| Build | State | Contents |
|---|---|---|
| 1 | TestFlight, approved, external tester | First test build. Crashes on a RAW photo while zoomed (testers told to keep RAW off). |
| 2 | Uploaded, never submitted; skipped | Superseded. |
| 3 | In TestFlight (recorded 2026-12-16 08:14 UTC) | RAW crash fixed; settings kept across launches and updates; hot-phone handling; battery tips; one Enhanced/Original setting for both phones; tap keeps manual focus; camera-phone screen off; iPad upright and sideways; saved setups (framings and configurations); video start fix (no skipped frames); renamed justScope. |
| 4 | 1.0 (4), `release/build4integration` `e82659e`. **Uploaded to App Store Connect by the operator 2026-12-16 08:19:45 UTC** (Xcode Organizer, no errors). TestFlight processing and beta-review state **not yet confirmed** (operator to report). Installed on the iPhone 12, iPhone 13 and M4 iPad Air. | Build 4 items below, plus the loupe tap fix: with the loupe on, the enlarged preview no longer takes taps meant for the top bar and the panel, and it is hidden from VoiceOver (`d410ac3`, `58b3050`; found on the operator's iPhone 13 on 2026-12-15). **What to Test (draft; the operator confirms before submitting):** "Use the movable loupe: drag it, double-tap to centre, tap to focus, and check that every button still responds while it is on. Try Steady and the shake dot, saving photos on the camera phone, the remote or both, and connecting without a shared Wi-Fi network. Use Send diagnostics from the ⋯ menu if anything sticks." |
| 5 | 1.0 (5), `release/build5` `d828548`. Archived, **not uploaded**. Simulator-verified, including the loupe tap fix. **On no device** (checked 2026-12-16, see below). | Build 5 section below (astronomy, assistant and Siri), plus location, direction and elevation in photos (off by default). |
| 6 | 1.0 (6), `release/build6` `e8b7836` (built 2026-12-17 00:51 UTC). **Device-tested overnight 2026-12-16/17; not archived, not uploaded.** Installed on the iPhone 12, the M4 iPad Air and (2026-12-17 08:3x UTC) the iPhone 13. **Mac:** `f9fe1ca` built 2026-12-17 for Mac Catalyst and run on this Mac (About shows 1.0 (6)); that build fixes the Mac menu bar name (it said DigiScope; `Tools/run-mac-checks.sh` AppName check added). | Everything in Build 5; the review and editing module and the Mac version (Build 6); the Mac connector for AI assistants (Build 6); the first three languages (Build 7 work, drafts needing review); edge (halo) protection; **focus peaking**; the **scope focus helper**; test-photo clean-up for device tests; the **About screen** (version, build and build date). |

**What is installed (checked 2026-12-17 ~01:15 UTC with `devicectl`):** the iPhone 12 and the M4 iPad Air have justScope **1.0 (6)**, built 2026-12-17 00:51 UTC (the device suite's handback). The iPhone 13 still has **1.0 (4)** (Xcode-installed `e82659e`). The iPad Pro was not reachable.

**Build 6 device run, 2026-12-16 23:20 – 2026-12-17 01:12 UTC** (iPhone 12 camera, M4 iPad Air remote, `Tools/DeviceTests/run-all.sh`; results in `/tmp/iphonescope-build6-devicetests-results/`):
- **Passed:** controls both ways (113/113 each), focus helper on both, loupe, all six shutter tests, overlays, Lucky, dark frames, night setups, long stacks, star trails, settings put back on both devices, no new crash reports. All 16 Mac check groups (`Tools/run-mac-checks.sh`) and the translatability check pass.
- **Found and fixed the same night** (each with logging and a regression check; rerun on the devices and passing):
  1. A Repeat stack started while the camera was paused (the app had been sent to the background) hung without a word. The shutter and Repeat now refuse while the camera is paused, and the capture regression fails when a capture starts without ending.
  2. Settings saved the unlocked moment of a tap's one-off exposure; closing the app in that second lost the exposure lock. Saves now wait for it to settle (new check `settings-tap-settled`).
  3. Starting the scope focus helper moved and shrank the photo (its strip was a row below it). The strip now lies over the photo's bottom edge.
  4. With the peaking button, the full-screen controls were 332 pt wide on a 320 pt phone. Tighter spacing: about 308 pt.
  5. Beside a full-text warning, the "to send" transfer line was squeezed to 3 pt. It now gives way until the warning shrinks.
- **Still open:**
  - **Peaking on the whole picture costs 5.7–6.1 ms a frame** on the iPhone 12 against what was a 5 ms target; the target is 6 ms since 2026-12-26 (operator agreed; the difference is not visible in use) (the peaking branch measured 6.04 ms on 2026-12-12; not a merge regression). It runs at full rate with no measurable CPU rise; the grey conversion step (about 2.6 ms) is where to speed it up.
  - **On-screen (UI) tests did not run:** Enable UI Automation is off on both devices (Settings → Developer). Operator step, then `run-all.sh --only ui`.
  - **Twice in about 40 launches the iPhone 12 sent the app to the background about 2 s after it opened**, with no cause visible from the Mac (no device system-log tool here). The app now handles it; the cause is unknown.

**`main`** now holds the Build 4 code exactly (`release/build4integration` merged 2026-12-16), plus the plan and the release-plan draft (`Design/DigiScope-Release-Plan.md`).

## State on 2026-12-16: fleet wound down, work integrated

- **Fleet:** at the operator's request (2026-12-16 ~21:00 UTC) every agent handed off and every seat, the lead included, was vacated. The handoffs are in the fleet mailbox status files.
- **Branch and worktree clean-up (operator request, 2026-12-17).** Local branches left: `main`, `release/build6`, `feat/logging`. Release points tagged `build-4` (`e82659e`) and `build-5` (`d828548`). The eleven superseded branches are kept as tags `archive/<branch>` (docs/mergeexposures, feat/build6review, feat/fastshoot, feat/focushelper, feat/peakingbuild3, feat/setups, feat/simulatorcompat, feat/stabilize, feat/steadyb4, fix/framingedit, fix/rawnotice); `git branch <name> archive/<name>` restores one. Worktrees left: the primary checkout, `iphoneScope-release-build6`, and `iphoneScope-feat-logging` (five stale untracked script copies await the operator's own delete; then retire it). Branches on GitHub are untouched (17 old ones; deleting them needs the operator's OK).
- **Integration branch `release/build6`** (worktree `iphoneScope-release-build6`), in merge order:
  1. `feat/build7lang` `967682f`: Build 5, the Build 6 review module and Mac version, Build 7 languages (steps 1–3 and the 44 pt More button);
  2. `feat/edgeprotection`: edge (halo) protection, Colour → Picture → More;
  3. `feat/build6connector`: the Mac connector for AI assistants and `Design/Assistant-Relay-Options.md`;
  4. `feat/testphotos`: test mode records the photos it saves, and the device suite can delete exactly those;
  5. the About screen (below).
- **Merged later the same night:** focus peaking (`fix/b3logcheck`) and the scope focus helper (`fix/b3rawcheck`), conflicts resolved by keeping both sides; then the fixes from the device run (`fix/camerapause`, merged as `e8b7836`). Build number 6.
- **Not merged, superseded or already carried forward:** `feat/fastshoot`, `feat/setups`, `feat/stabilize`, `feat/steadyb4`, `fix/framingedit`, `fix/rawnotice`, `feat/simulatorcompat` (their work reached later branches in other commits); `feat/peakingbuild3` and `feat/focushelper` (older versions of the two above).
- **About screen** (operator 2026-12-16: "there is no about for the app"): "About justScope" in the ⋯ menu on the camera phone and the remote, and in the Mac's app menu. It shows the version, the build number and the build date (UTC), which a build step stamps into every build. The diagnostics log and Send diagnostics carry the same text.
- **Location, direction, elevation and temperature in photos** (operator 2026-12-16: "I would really like to have the elevation logging, the location logging, if possible direction like north south etc. and also the temp if available"). Built in Build 5 (`8159b00`, `Design/Capture-Location-And-Direction.md`), switch "Record location and direction", **off by default**. It records the GPS position and altitude, the compass direction the camera points (true or magnetic north) and its angle above the horizon, in standard photo and video fields. Not yet on a device: the devices have Build 4. **Outside temperature is not recorded:** a phone has no air thermometer, and the code has a place for it waiting for a source. **Operator decision needed:** a weather service (Apple WeatherKit: needs an internet connection, which the remote phone could supply) or a Bluetooth temperature sensor.

## Tonight (2026-12-11 evening): build 3 hardening, overnight with the operator offline (history)

Found by the operator on the devices and fixed on `main` (device test pending in the overnight suite):
- **Focus:** a tap or AF centre left the camera in "auto once", so no position was saved and the next launch hunted. The fix locks after the scan has run (`ebaaf83`, `cad72c3`).
- **The remote's sliders didn't follow the camera** (∞ and ± changed the phone but not the iPad's slider). Fixed in `cad72c3`.
- **Correlated logging on both devices** for camera controls (`cad72c3`).
- A simulator running the app as a camera **hijacked the iPad remote**. Process rule now; product fix on `feat/link` (simulators use their own link; the remote names its camera).

Explained, not defects:
- a 1 s manual shutter made the live picture refresh once a second (looked like focus hunting);
- EV −3 plus a locked exposure made the picture black.

Both get on-screen notes and logging (worker-logging).

**Overnight (workers, wired devices):**
- the all-controls test both ways;
- **user-simulation touch tests (XCUITest)**: double taps, long holds, sliders released off the track, empty-area taps, both devices at once, a random seeded session;
- the device regression suite moved into `Tools/DeviceTests/` with `run-all.sh`;
- every FAIL through `/troubleshoot`;
- **added to build 3 by the operator (21:25–21:40 UTC):** the fast shutter (`7560fb6`), and the always-on log with **Send diagnostics** for testers (worker-logging; device order loupe → fieldlink → steady → logging → lead);
- **focus, added to build 3 by the operator (21:55 UTC):** the Tap setting (Focus + exposure / Focus only / Exposure only, `625ce80`), **focus peaking** (worker-steady), and the ± fix (worker-loupe: one real lens step per tap, screen shows the real lens position). Decided against for now: focus that follows a moving subject (the scope's own focus does the work; revisit after field tests). Later: quick recall of focus positions;
- then build 3 = passing `main`, build number 3, archive checked. **Upload only with the operator's OK.**

**Waiting for the operator:**
- the Apple Camera low-light comparison (worker-steady's probe is done without it);
- the iPad reinstall for the Photos permission test;
- the daylight checks (dot/Steady, AF, shimmer at 2–3×);
- the decisions on tap behaviour ("Focus only" vs "Focus and exposure"), the support email address, user-triggered direct sending of diagnostics, and free vs. tip jar.

## Build 4 plan as of 2026-12-11 (history; the workers named here have since left)

What actually shipped in 1.0 (4) is the table at the top. Branches that never reached a build are listed under *State on 2026-12-16*.

| Item | Worker | State |
|---|---|---|
| Fast connection without a shared network; "Connecting… attempt N" | worker-fieldlink | Being measured on the devices. The iOS link framework gives up at 10–11 s per attempt, and success falls the longer a device is offline. The field case (both offline) is next. |
| "Save photos on: camera phone / remote / both", with a hash check, a queue that survives relaunch, a storage warning, and a reminder when a setup loads | worker-fieldlink | Design confirmed by the operator (`Design/Photo-Destination.md`); being built. |
| Mac with an Apple chip as remote (iPad app on the Mac) | worker-fieldlink, after the above | Lead's as-is check first. **2026-12-26: built on `feat/macremote` (Mac Catalyst: start choice Remote/Review, Remote menu keys, Mac texts; tested with the iPhone 13): Design/Mac-Remote.md.** |
| Picture-based movement meter for the shake dot and Steady (the sensors can't see the tremor) | worker-steady | Built; CPU fix being verified on the device. |
| Burst ranked by sharpness and picture movement (instead of a Sharpest-of-N mode) | worker-steady | Next. |
| Setup recorded in every photo and video (caption plus XMP; QuickTime keys for video) | worker-steady | Design confirmed (`Design/Setup-Metadata-In-Photos.md`); groundwork done. |
| Movable loupe (drag, double-tap to centre, tap to focus; phone, remote, iPad) | worker-loupe | Device pass 1 passed; pass 2 running. |
| Patch-by-patch (local) alignment for shimmer | — | Not built: no gain on the 2026-12-11 material. The movement meter's shimmer log decides later. |
| Fast shooting for moving subjects: shutter never held up, configurable burst, pre-capture (see below) | worker-steady, with the burst ranking item | Asked by the operator 2026-12-11 21:20 UTC. After build 3 ships. |

### Fast shooting for moving subjects (operator, 2026-12-11)

Operator: "we want to fire as quickly as possible": more photos in a burst, configurable; nothing stopping another shot as fast as the button is pressed; and pre-capture, also configurable.

What holds it up today (read from `CameraModel.swift`, build 3):
- The shutter stays grey from the press until the photo is **processed and saved to Photos**, not just until the sensor has taken it. A second press in that time is ignored.
- Single photos ask for the best quality, which adds processing time per shot.
- Burst takes its 10 photos one after another, each waiting for the previous one to finish, and the count (10, keep 3) is fixed.
- There is no pre-capture.

Operator, 2026-12-11 21:30 UTC: "yes let's put that into build 3"; "we need to minimize blocking of ability to shoot quickly"; "someone can set up a profile that will then optimize for that kind of thing … and the user preconfigures for it".

What to build:
1. **Build 3 (lead):** shutter free again as soon as the sensor has the picture (Single and Burst). Processing and saving run behind, in order, up to 6 waiting (yellow number on the shutter). Burst frames overlap: each starts when the sensor has the previous one. iOS responsive capture and fast-capture prioritization on. A press that cannot be taken is logged with the reason. Stack is unchanged (its frames are combined at once). **Build 4:** a "Fast shutter" switch that trades a little per-photo quality for speed.
2. **Burst, configurable:** number of shots, and keep the sharpest N or keep all. Two speeds: **full-quality burst** (full-size photos, requests overlapped) and **high-speed burst** (frames from the video stream, many per second at a lower resolution). The measured rate on the iPhone 12 goes in the info text.
3. **Pre-capture, configurable** (off, or 0.5 to 2 s): the last moments before the press, kept in memory from the video stream and saved with the shot. The same applies to the motion trigger, so a take-off isn't missed. Heat and battery cost are measured before it can be left on.
4. **An "Action" profile the user prepares in advance:** a saved configuration (setups) that sets everything for moving subjects in one tap: fast shutter, burst size and speed, pre-capture length, a fast shutter speed, continuous focus, Steady off. The app offers it as a ready-made configuration the user can adjust and save under their own name.
5. All of these settings are part of a configuration (setups). Remote and phone show and change them the same way, and the regression suite covers them: rapid taps by user simulation, counting photos taken against taps.

Also before build 4 ships:
- Outdoor re-tests: shake dot and Steady against real tremor, daylight 30 fps video, the setups AF-centre rerun.
- A new shimmer recording at 2–3× zoom.
- The test tools' backup to cover screen state (open tab), not only camera settings.

## Build 5 overview

**When:** started 2026-12-11 23:25 UTC, in parallel with builds 3 and 4 (operator, ~23:24 UTC: "if we feel there are things we can do in parallel on builds we should do them - rather than wait I'd like to get build 5 done soonest so that we have as much as possible tested by Monday and we can start propagating the beta"). This replaces the earlier "wait until build 4 is done" (~21:53 UTC). Workers: **worker-astro** (`feat/astro`: lucky imaging, focus aid, brighter framing view, dark frames, night setups; the drift arrow waits for worker-steady's movement meter) and **worker-assist** (`feat/assist`: App Intents, Siri and Shortcuts; the Mac connector and Claude plugin wait for the Mac remote). Code first; device slots after build 3's; clear-night tests need the operator. Goal: as much as possible tested by Monday 2026-12-14 for the beta.

Build 5 has two parts (operator, 2026-12-11: "put the plan for build 5 on github as well"; the README roadmap gives the user-facing summary):
1. **Night & astro:** Moon and planets by lucky imaging, the focus aid and the drift arrow first; then long astro stacks for stars and night scenes, dark frames, a brighter live view for framing, star trails, and ready-made Moon / Planets / Stars / Night-scene setups.
2. **AI assistants, phase 1:**
   - App Intents and Siri app skills;
   - a local MCP connector in the Mac remote;
   - the **Claude plugin**, submitted to Anthropic's directory once build 5 is live on the App Store (the operator OKs the submission).

**Prerequisites from build 4:**
- the picture-movement meter (used by the drift arrow and lucky-imaging frame selection);
- the always-on log;
- the Mac remote (where the local connector runs);
- the low-light findings (used by the night features).

**Each feature needs** a clear-night device test with the scope mounted (night & astro) and a test with each assistant (AI). Items that miss build 5 move to build 6, and the README is updated to match.

## Build 5, part 1: Night & astro

Operator, 2026-12-11: "let's think more night scenes, night sky, moon, planets and stars overall"; night wildlife is "a long shot" (focus and light). Likely owner: worker-steady (stacking and picture-movement work).

1. **Moon and planets ("lucky imaging"):** many fast frames, keep the sharpest few percent, line them up, combine. Patch-by-patch alignment (prototyped for shimmer) is likely worthwhile on the Moon's surface. The daytime "no gain" result doesn't apply: planets through moving air are this method's purpose.
2. **Focus aid:** a live sharpness number in the loupe (star size, Moon-edge detail), with the best value so far remembered.
3. **Drift arrow:** the object's drift speed and direction from the picture-movement meter, and the time until it leaves the field (no tracking mount at 40–60×). Built 2026-12-26 on `feat/driftarrow` (from `feat/macremote`): camera phone and remote, ⋯ → Screen and power → Drift arrow; Mac check, device test and layout matrix in `Design/Night-and-Astro.md` section 8. The clear-night test with the scope is still to do.
4. **Long astro stacks:** a chosen number of frames (50–300+), up to 1 s each (the iPhone's limit), combined as they arrive (no memory limit), each aligned on the stars. Also for **night scenes**.
5. **Dark frames:** capped-scope frames subtracted from the stack (hot pixels, sensor glow).
6. **Brighter live view for framing:** on-screen gain only; photos unaffected.
7. **Star trails / lighten combining** in Repeat.
8. **Ready-made setups:** Moon, Planets, Stars, Night scene.

Limits to keep in mind:
- The iPhone's 1 s shutter and small sensor make deep-sky results modest; the Moon and planets suit this setup best.
- Apple's Night mode can't be controlled by apps.
- Every item needs a clear-night test with the scope outside on a stable mount.

## Build 5, part 2: AI assistants, phase 1 (see `Design/AI-Assistant-Control.md`)

- The command layer exposed as **App Intents and Siri app skills** (Siri, Shortcuts, Spotlight; ChatGPT and Claude via user Shortcuts).
- A **local MCP server in the Mac remote**, plus a **Claude plugin** in this repository; works with Claude Code, Claude Desktop, Gemini CLI, LM Studio and others.
- **Submit the Claude plugin to Anthropic as soon as build 5 is live on the App Store** (operator's goal; the operator's OK for the submission).

## Build 6: AI assistants, phase 2

- **Online relay connector** (HTTPS, OAuth, pairing) with the iPhone, iPad or Mac remote as the bridge; the scope phone stays offline.
- Submissions: Anthropic Connectors Directory, OpenAI app directory, Google Connected Apps, others as relevant.
- Needs:
  - hosting and its running cost;
  - accounts;
  - website pages (privacy, terms, support);
  - reviewer test accounts;
  - the operator's go for every live deployment and every submission.
- **Purpose (operator, 2026-12-15 ~11:28 UTC):** "we are making this so that a user can be in a claude, chatgpt or gemini session and have agents take actions monitor and so on so this is an MCP implementation and connector/plugin implementation that will allow users with their existing accounts to add the connector ... so primarily for subscrption based LLM, for local of course ti will be different but let's leave local to build 7 or build 8".
  - One MCP server, offered as a connector or plugin in Claude, ChatGPT and Gemini. Users add it with their existing subscriptions; justScope does not pay for or resell any model use.
  - Agents can act (take photos, change settings, run Lucky, stacks and timelapses) and monitor (status, alerts, photo arrival).
  - Local models are out of this build; see Build 7.
  - **Lead's note, for the operator's decision on hosting:** the web and phone apps of Claude, ChatGPT and Gemini reach a connector only over the internet, so this needs a small hosted relay (HTTPS and OAuth) and its running cost. The desktop apps on a Mac can also use a connector that runs locally inside the justScope Mac app, with no hosting. A possible order: the local Mac connector first, with no running cost, then the hosted relay. To be confirmed against each vendor's current connector rules before work starts.
  - **Decided (operator, 2026-12-15 ~11:37 UTC: "for macos we can combine as you suggested no reason not to"):** the justScope Mac app carries the connector itself, so desktop assistants on the Mac reach justScope locally with no hosting. The hosted relay covers the web and phone apps. Both use one set of tools and one approval model.
  - **Status, 2026-12-15 17:38 UTC (branch `feat/build6connector` 94d7678, not merged):**
    - The Mac local connector is built and tested unsigned. It has read tools, reversible tools, and an undo-edit action that always asks first. It also has the Assistants screen, the approval card, and Stop.
    - **The hosting options for the operator's decision** are in `Design/Assistant-Relay-Options.md` on that branch.
      - The recommendation is Cloudflare Workers with Durable Objects, in the EU jurisdiction: about $5 a month at 10 or 1,000 active users and about $10 at 10,000.
      - The runner-up is Supabase, at about $25 a month.
      - ChatGPT's public apps need OAuth 2.1, not fixed tokens, so the relay runs its own sign-in server. The website needs support, privacy and terms pages, and a demo video and test account are needed for review.
    - **Still needed:** the operator's hosting choice, Mac registration for the signed helper, and a decision on camera control from the Mac.
  - **Model to follow: the operator's Safari AI Agent** (operator, 2026-12-15 ~11:33 UTC: "we can provide a service that will work similarly to our safari-agent"). From that repo's architecture and data-flow document and its D-055 decision and addendum:
    - **A gateway holds the public address.** The assistant's cloud calls it over HTTPS with a token.
    - **The device dials out.** The gateway never pushes: it queues work until the device polls for it. That is how an iPad or iPhone can be reached at all.
    - **Approvals and limits sit on the device.** Actions are classed as routine, needs approval, or refused. There is a Stop control. Credentials never leave the host.
    - **On the Mac, a local connector needs no address at all.**
    - For justScope, the **remote** is the device that dials out. The scope phone stays offline behind it.
  - **What changes for a product.** Safari Agent runs on the user's own Mac through Tailscale Funnel, which is fine for one person but not for App Store users. justScope needs one hosted relay that we run, with pairing for each user's devices and token revocation. That is the hosting and cost decision above.
  - **Lower risk than a browser agent.** The tools are a fixed list inside our own app, with no web pages feeding text into the model. Irreversible actions (delete, send, share) still ask on the device.
  - **All Safari Agent variants, as they apply to justScope** (its options table, Variants C and D, and the relay design):

    | Variant | justScope use |
    |---|---|
    | Today's rig: the gateway on the user's own Mac, made public through Tailscale | No. It needs an always-on computer and a public address for each user. |
    | Device plus a hosted relay: the device dials out | **Yes, the main route**, with the remote dialling out |
    | Self-hosted on the user's own computer | Optional later, for privacy: no third party sees the traffic |
    | Variant D: the gateway inside the app, the assistant's own app as the client | Yes. This is what justScope already is. |
    | Local connector on macOS | **Yes, decided**, inside the Mac app |
    | On-device model | Build 7/8 (local models) |
    | Variant C: the app signs in with ChatGPT and calls the model itself | Not the primary route. Only ChatGPT offers that sign-in; Claude does not (Safari Agent D-055). |

    Carried over from the relay design:
    - make it "thick": the server enforces context-free policy, while the device classifies actions;
    - keep one policy so both hosts give the same decision, pinned by a test;
    - the relay ends the encryption, so a third party (the host) can see what passes through: send status and small previews, not full photos, unless the user asks;
    - check the host's time limits against the measured approval wait.
  - **Lead's assessment, asked for by the operator (2026-12-15 ~11:38 UTC: "you should suggest if somethign else is better"): MCP is the right choice.** It is the one route that reaches Claude, ChatGPT and Gemini with users' own subscriptions:
    - Claude connectors;
    - ChatGPT apps, which are built on MCP;
    - Gemini "custom apps", reported rolling out in late 2026: set up on the web, US first. This comes from third-party reports, so check Google's own documentation before relying on it.

    The alternatives are weaker:
    - **An in-app assistant** works only with ChatGPT sign-in.
    - **Siri, through App Intents,** is already built (Build 5) and stays as the Apple route, with no hosting. Reports conflict on whether Siri speaks MCP; the better-supported answer is no.
    - **Siri on hold until tested (operator, 2026-12-15 ~11:40 UTC: "before we do too much with siri we should test it I don't have very good experiences with it").**
      - State: the automatic test (assistant.sh) passed 32/32 on each device. It checks that each action changes the camera, but it does not use the voice. The spoken checklist (`Design/Assistant-Siri-Checklist.md`, about 15 minutes, with the operator speaking) has never been run.
      - No new Siri work (phrases, skills) until that checklist has been run on the iPhone 12 and the M4 iPad. Its results decide how much Siri gets.
      - The MCP connector does not depend on Siri. Both call the same command layer, which the automatic test already covers.

    - **The order:** the Mac local connector first, to prove the tools and approvals at no cost; then the hosted relay and the directory submissions.
  - **Possible enhancements, later, not in the first version** (operator, 2026-12-15 ~11:43 UTC). Photos already reach the Photos library in the standard way, and "Save photos on" can also save them on the remote, so neither of these is needed to start:
    1. **Alerts from justScope itself.** Assistants respond only when the user writes, so they cannot raise an alert. If wanted later, justScope sends alerts (for example "stack done" or "subject in frame") as its own notifications on the remote, and the assistant reads status when asked.
    2. **Let the assistant see the picture.** Operator: "cameras often stream things and if the user wants and has sufficient connectivity it might be a great enhancement to have the lLM able to view the actual photo or screen before the photo si taken".
       - The user switches it on; it is off by default.
       - It sends the actual photo, or a frame of the live view before the shot, to the assistant, so it can judge framing, focus and exposure, or say what is in view.
       - Likely form: a still frame on request, returned as an image from the tool, not a continuous video stream, since connectors pass images rather than video. Check each assistant's image support before building.
       - Shown to the user when it is on: the relay host and the assistant's provider both see the picture. It is sized for the connection, with a full-size photo only on request.
       - First version: status and small previews only.

## Build 7 (operator agreed, 2026-12-15 ~11:28 UTC: "ok that sounds fine")

- **Languages, first three: German, Portuguese (Portugal), Czech** (order and reasons under *Later → Other languages*).
  - **Built to make each new language a translation only, with no code change** (operator asked, 2026-12-15). State on 2026-12-15 (release/build5): English only, no string catalog, about 106 on-screen texts written as literals (picked up automatically) and about 83 built in code (need marking).
  - Steps:
    1. Add one string catalog for the whole app, and mark every text built in code.
    2. Add a check that fails when a new on-screen text is not translatable.
    3. Add a layout test with an artificially long test language, at 320 × 693 pt and on the iPad.
    4. Then add each language as its own entry in the catalog, with a native-speaker review (the operator reviews Czech).
  - Numbers, units and dates follow the phone's settings. Logs stay in English.
- **iPhone 13 compared with the iPhone 12 as the scope camera** (see *Later*), in a device slot from the controller.
- **Local models** (operator: "build 7 or build 8"): assistants running on the user's own computer, connected the same way as Build 6. The scope is to be decided.
- **Proposed for Build 8:** the cross-platform link, the foundation for the Android and Windows apps.

## Build 6: Review and editing in the app (operator, 2026-12-14 ~09:35 UTC)

Operator: "there should be an editing and review module so that the user doesn't have to go to photos I think that should open if the user clicks on the photo icon next to the shutter button - we should talk about the functions there and what we can leverage from opensouce sw out there, it should also run both on iphone and ipad and on macos - put that into build 6".

**Status: functions under discussion with the operator. Nothing is decided below this line except what the operator said above.**

- **Where it opens:** the photo icon next to the shutter. Today that icon is on the remote only. It opens `ReviewView`, which shows the last photo whole or its centre at 100%, with no editing.
- **Runs on:** iPhone, iPad and macOS.
- **Lead's starting proposal (for discussion):**
  - **Review:** browse this session's shots. Zoom to 100% and compare two side by side. Flag, reject or delete. Pick the best frame of a burst or stack. Show the setup record and location.
  - **Edit:** crop and straighten, exposure and white balance, scope vignette correction, colour-fringe removal, sharpening, noise reduction, haze.
  - **Astro:** re-stack or re-run Lucky with different settings.
  - **Export and share.**
  - **Edits are non-destructive:** saved through PhotoKit so Photos shows them and can revert them.
- **Operator decisions, 2026-12-14 ~10:35 UTC:** "it should be able to open on either remote or the camera phone, it should use the photos library if it is on an iphone or mac but we want to make sure photos just taken are already there, if not we have a problem, if on android it will need to work differently but we are not yet at the android development phase".
  - Opens on **both** the remote and the camera phone.
  - Source: the **Photos library** on iPhone and Mac. Android will work differently and is out of scope until the Android phase.
  - **Requirement:** a photo just taken must already be there. If it isn't, that is a defect. It needs an always-on log line and a regression check.
  - **Open issue found by the lead:** the camera phone saves to *its own* Photos library. The remote's and the Mac's libraries receive the photo only through iCloud Photos, which needs the same Apple ID, iCloud Photos switched on and a network connection, and arrives after a delay. Today the remote gets only a preview and a 100% centre crop over the link, not the photo itself. A decision is needed on how a just-taken photo reaches the remote (see the options in the lead's status, 10:36 UTC).
  - **Resolved by the operator, 2026-12-14 ~10:38 UTC:** "since there is a configuration that says save photo to remote vs camera phone we can say that the review must happen only where ever the save configuration is pointed". Review and editing run on the device or devices that "Save photos on" saves to. That setting comes from Build 5 Assist, feat/assist PhotoRouting / PhotoDestinationView, and offers camera phone only, remote only, or both. Its transfer is direct, checked on arrival and saved to the remote's Photos, so iCloud is not involved. Build 6 depends on Assist being merged.
  - **Confirmed (operator, 2026-12-14 ~10:49 UTC: "both"):** with "Both", review and editing are on both devices.
  - Lead's proposals, not yet confirmed by the operator:
    - the existing quick sharpness check (last photo, whole or centre 100%) stays on the remote in every mode;
    - a photo still in transfer shows as "arriving" on the remote.
  - **Mac: Mac Catalyst (operator, 2026-12-14 ~10:41 UTC: "ok then let's plan that for build 6").** The same code builds as a real Mac app using "Optimize for Mac", with a Mac menu bar, keyboard shortcuts, several windows and drag to and from Finder. It runs on Apple silicon and Intel Macs. On the Mac it is for review and editing only; there is no camera role. Reasons: the app's screens are built with Apple's iPhone/iPad toolkit (UIKit and UIImage), which Catalyst carries over, whereas a native Mac app would need those parts rewritten.
    - **First step, after Assist is merged:** a trial Catalyst build to list what compiles and what needs `#if targetEnvironment(macCatalyst)` adjustments. The trial changes nothing in the shipped iPhone/iPad app.
    - **Then:** the Mac menu and shortcuts for review (next/previous, flag, reject, compare), and a test pass on this Mac.
- **Foundation (proposal):** Apple's own Core Image (RAW and DNG, all adjustments) and PhotoKit, which are available on all three platforms. Open-source parts only under MIT, BSD or Apache licences. GPL projects such as darktable, RawTherapee and Siril are used as references for methods, not as shipped code, because GPL code conflicts with App Store distribution. Licences are to be verified before any adoption.

## Later

- **Battery levels on the remote.** Keep two compact circular percentage indicators visible on the remote while controlling a scope phone. Identify which is the **Scope phone** and which is the **Remote**, including for VoiceOver. Show when the scope phone's reading is unavailable instead of carrying forward a stale percentage.

- **Merge Exposures** (operator request, 2026-12-12; from `docs/mergeexposures` `e61b424`). Planned after Build 5. Assign a release number once the image-quality and alignment checks pass on representative scope photos.

  **First version.** Choose two to five existing HEIC or JPEG photos of the same scene in the system Photos picker. Align and merge them on the device to recover highlight and shadow detail and improve local contrast. Show the standard dynamic range (SDR) result beside a reference original. Save a separate photo at full resolution within the shared aligned crop, preserving the originals.

  **Before scheduling a build.** Compare against a reference exposure on photos with clipped highlights, dark detail and different exposure settings. Include images with missing exposure metadata. Verify alignment and predictable results with subject motion.

  **First version built, experimental (2026-12-26, branch `feat/mergeexposures` from `feat/macremote`; operator 2026-12-26 ~09:40 UTC: "continue working and testing as much as possible without me including any planned enhancements").** Not merged and no release number yet.
  - *Entry point (decision, recorded here):* Review's own select mode instead of the system Photos picker. Review already shows the whole library (Recent · justScope · All) and already chooses several photos for Compare, so a second way to choose photos would add nothing. With 2–5 photos ticked, the select bar's sixth button **Merge** (VoiceOver: "Merge exposures (experimental)") opens the screen; ⋯ → **Merge exposures (experimental)…** starts select mode with the hint "Choose 2 to 5 photos of the same scene, then tap Merge." The screen is titled "Merge exposures" with "Experimental: check the result before relying on it." under the title. Only HEIC and JPEG photos (the current version) are used; videos and other types are refused with a reason.
  - *How it works:* `DigiScope/Review/ExposureMerge.swift` (checks, reference = middle brightness, alignment, shared crop, motion, save) and `ExposureFusion.swift` (Mertens exposure fusion in a Laplacian pyramid). Alignment reuses the stabiliser's `TileCorrelator` (phase correlation): a whole-frame coarse shift, then up to 140 tiles on a 2048 px copy with each photo's brightness equalised, and a shift + rotation + scale fitted to the tiles that agree. Where a photo disagrees with the reference (local correlation after brightness matching), it is left out, so moving things come from the reference alone. SDR output, cropped to the area every photo covers, full resolution, saved as a new photo with the reference's date, place and metadata plus a caption and `digiscope:merge…` provenance fields; the originals are never changed. Refusals: count, different shapes, too little detail, photos that don't line up, framing changed (over 5°, over ±7 % zoom, over 20 % shift), shared area under 60 %, more than 30 % of a photo moved. "Doesn't line up" means neither of these holds: at least 8 small tiles and 20 % of those with a clear match agree on one shift, turn and zoom; or the big tiles agree clearly (at least 6 and 60 %) and at least 8 small tiles agree. Unrelated synthetic photos reach 3 of 10 big tiles, a 12° turn 2; the first real bracket (a soft, out-of-focus hallway on the iPhone 12) reached 12 of 13 big tiles but only 23–37 of 121 small ones, and was refused twice under earlier rules (35 %, then plain-wall noise counted as detail). A photo whose shape is exactly the others' turned a quarter (the phone's orientation guess flipped between shots: iPhone 13 bracket of a sunlit room, 2026-12-26) is turned back, whichever way lines up. That bracket, merged on the Mac from the photos the device run brought back: 103 of 110 and 99 of 103 tiles agree on a 5.6 px shift; the curtain blown out in the reference shows its flower pattern, the dark ceiling beams their wood grain, no ghosts. Test runs now keep the chosen photos in the app's diagnostics folder; the device script brings them to the Mac (`MERGE_CHECK_INPUTS=<folder>` merges them in the Mac check).
  - *Evidence:* the Mac check `Tools/MergeExposures/MergeExposuresCheck` (in `Tools/run-mac-checks.sh`) on synthetic -2/0/+2 EV brackets: alignment within 0.4 px of known shifts, turns and scale; a clipped highlight 99.7 % → 0.7 % clipped with its texture back (detail correlation 0.00 → 0.98); shadow detail correlation 0.33 → 0.67; whole frame clipped 12.6 % → 0.1 %; a moving thing 3.7 levels from the still result (14.3 without the motion mask); a photo without exposure metadata merges; refusals for 1 and 6 photos, different shapes, an unrelated scene, a 12° turn; the saved HEIC upright at the crop size with caption and provenance. 12 MP on the Mac: plan 0.24 s, blend 0.19 s, memory +590 MB for the plan (mostly Core Image's own working memory) and +320 MB for the blend. Device run and layout matrix: see `Tools/DeviceTests/mergeexposures.sh` and `Design/Layout-Matrix.md` (REVIEW-SELECT, REVIEW-MERGE, REVIEW-MERGE-HINT).
  - *Before it can leave "experimental":* the comparison on representative scope photos above (real brackets through the scope, with haze and shimmer); the time and memory of a 5-photo 12 MP merge on the iPhone 12 and the iPad (the app logs available memory before and after each step); German and Portuguese texts (Czech and English done); photos with too little detail to line up (a Moon or planet on black) need their own alignment path; local tone mapping by the iPhone's own processing can make exposures disagree locally (watch the motion percentages on real brackets); fixed-pattern sensor noise could pull alignment towards zero shift on very flat photos.

- **Other languages** (operator, 2026-12-11 ~23:00 UTC: "multi-language for the app … will need to be researched for later").

  **PLAN OF RECORD (operator, 2026-12-11 23:11 UTC: "consider your suggestions for the languages as the plan of record"). Order of translation:**

  | Order | Language | Reason |
  |---|---|---|
  | 1 | German | Largest European birding and optics market; also Austria and Switzerland; operator's scope is German. |
  | 2 | Portuguese (Portugal) | Operator spends much time in Portugal. Brazilian Portuguese only if sales show demand. |
  | 3 | Czech | One of the operator's own languages: the operator reviews it. |
  | 4 | French | France, Belgium, Switzerland, Quebec; lower English skill. |
  | 5 | Japanese | 60% iPhone share; established phone-digiscoping culture. Needs a layout check and a plan for support in Japanese. |
  | 6 | Spanish | Spain and Latin America (strong on eBird); lower iPhone share. |
  | 7 | Dutch | Dense birding market, but very high English skill. |
  | 8 | Italian | Moderate market. |

  English stays the base language and covers the US, UK, Nordics and others. The order is checked against App Store Connect sales by country after launch, and any change is recorded here. Not yet scheduled in a build. Before scheduling:
  - **Which languages first:** operator, 2026-12-11 23:05 UTC: **German, Portuguese and Czech** to start, for Europe. Research where the most likely users are (birding and digiscoping communities, scope makers' markets, iPhone share) to confirm the order and pick the next languages; check App Store Connect sales regions once live. Operator's reasons: Czech is one of the operator's own languages (can review it); much time spent in Portugal (so **European Portuguese** first, Brazilian later if the research supports it); many Germans digiscope, and the operator's own scope is German.
  - **Research, 2026-12-11** (birding organisation sizes, StatCounter iPhone share Nov 2026, EF English index 2025; no source counts digiscopers by country): German strongly supported (largest European birding membership and optics market; Austria and Switzerland are high-iPhone). Portugal and Czechia are small markets with mid-to-low iPhone share; chosen for the operator's own reasons (review, presence), which is fine. English already covers the largest pool (US, UK, Nordics). **Next after the first three: French, Japanese (60% iPhone, established phone-digiscoping culture), Spanish; then Dutch, Italian.** Re-rank against App Store Connect sales by country after launch.
  - **The app's text:** Apple's string catalog in Xcode. SwiftUI labels written as text literals (about 66 today) are picked up automatically. Messages built in code (about 30 on-screen messages, warnings and info texts) need marking for translation. Numbers, units and dates use the phone's own format. Fit check for longer words at 320 pt width (German).
  - **Outside the app:** App Store listing and screenshots per language, What to Test, the README/website, the walkthrough video, support replies.
  - **Translation:** machine draft plus a native-speaker check per language; who reviews, and the cost.
  - **Cheap groundwork now:** new on-screen text goes through translatable strings, so later work stays small.
  - Logs and diagnostics stay in English (for support).

- **Android app** (camera and remote) and a **Windows app** (remote, for laptops); operator, 2026-12-11: "eventually we need to also do android anyway and windows for laptops too". Today's link (Apple MultipeerConnectivity) exists only on Apple devices, so both need a **cross-platform link**: local Wi-Fi with a documented message format. Build it as one general link, so the Windows/LAN option in the assistant design is the same work, not a second mechanism. Decide the platform approach (native or cross-platform toolkit) when the work is scheduled.
- **Live streaming** (operator, 2026-12-11: "I want to be able to stream so that others can watch what I'm looking at"):
  1. try iOS screen broadcast from the remote (no work);
  2. "Go live" with the clean picture from the remote to YouTube/Twitch (scope phone stays offline);
  3. nearby view-only watchers;
  4. a hosted watch link: not planned.
- **Logs from testers:** email via "Send diagnostics" now; later one upload service used by a website form and, when online, a user-triggered direct send from the app.
- **Cheap devices as the remote** (operator, 2026-12-11: "it might be interesting to have a cheap old phone potentially be the remote since it doesn't have to do much … or an android tablet or phone"):
  - **Old iPhones:** with today's minimum (iOS 18), an iPhone XR, XS or SE 2nd gen works as remote without changes. Confirm on such a phone. Supporting the iPhone 8/X needs the minimum lowered to iOS 16 (moderate work; test on a real iPhone 8). Decide after the first check.
  - **Android remote app (phone and tablet), remote only**, as the first Android product: smaller than the camera app, on the cross-platform link. In the field, the Android device creates a local-only hotspot and the iPhone joins it (Apple's direct link and Android's Wi-Fi Direct don't interoperate; Bluetooth is too slow for the live picture).
  - A **"light remote" setting** (smaller, slower live picture) for old devices' batteries and heat.
- **Batch metadata correction tool** (small Mac tool on ExifTool, works on exported files), only if field use shows it's needed. Apple Photos owns captions and keywords; DFF only reads the metadata (controller research, 2026-12-11).
- **iPhone 13 as the scope camera, compared with the iPhone 12** (operator, 2026-12-11: "once we do what we can with the iphone 12 we will do some more with iphone 13 and compare results"). Same scenes and settings on both: daylight detail, dusk/night noise, Stack and Burst, heat and battery over a long session, and the adapter's fit with the 13's diagonal lenses. Expected from the specs, to be measured: larger pixels (1.7 µm vs 1.4 µm) for night work; the A15 for heat and battery. Start with the full test round on the 13 (regression, settings, setups), devices returned to their found state.
- Repo standards per aidevops (agent guide, operating facts, version and changelog files, tracker).
- Licence for the public repo. Release plan (branch `release/releaseplan`, worker-c76746): operator to decide merge or keep.

## Operator actions (only the operator can do these)

- **App Store Connect:** set the app name **justScope** and the subtitle (e.g. "Spotting scope camera & remote"); later the Support and Marketing URLs `https://justscope.searchingfool.com`.
- **Uploads:** OK each TestFlight/App Store upload. Build 4 is uploaded; confirm its TestFlight state.
- **Decide:** the source of outside temperature (weather service or Bluetooth sensor); the hosting for the assistant relay (Build 6 recommendation: Cloudflare); Mac registration for the signed Mac app.
- **Translations:** the texts added on 2026-12-16 (About, Edge protection, the assistant screens) are in English only; Czech, German and Portuguese drafts are needed, with the operator reviewing Czech.
- **Website:** launch a SearchingFool Publishing lead so the site assignment can start (filed by the controller as `gfc-justscope-site-01`).
- **Clean-up:**
  - Delete test photos on the iPhone 12, 2026-12-10: about 15:29, 16:54–17:09 and 17:52–18:01 UTC.
  - Delete test photos on the iPhone 12, 2026-12-11: 14:01–14:03, 14:12–14:14, 15:28–15:32 and today's later worker sessions (the workers list the times).
  - Remove the three stale inbox files in the fleet mailbox (`worker-link.md`, `worker-stabilize.md`, `assignment-feat-setups.md`).
  - Delete `/tmp/tf-export/organizer.png`: a screenshot that accidentally captured a private WhatsApp window.
  - Free disk space (about 69 GB of old test output and simulators, listed by the lead on 2026-12-16).
- **Directory submissions:** OK each one (Anthropic plugin at build 5; others at build 6).

### Layout matrix before every tester build

Operator, 2026-12-25: "I hate to find the same things over and over again." Layout fixes had been checked only where the defect was reported, so the same kinds of defect kept returning. Before any build is handed to a tester, run the layout matrix over every screen at every form factor in English and Czech (`Design/Layout-Matrix.md`). It must pass for the commit being handed over:

- **Android tester folder:** `android/tools/layout_matrix.py` on the emulator (about 40 minutes), then `android/tools/make_tester_folder.sh`. The script refuses unless the newest layout matrix run for that commit passed, covered every form factor and language, and ran on committed Android sources. The only override is `--skip-layout-matrix "<reason>"`; the reason, who and when are written into the tester folder as `Layout-matrix.txt`, so a skip is always visible.
- **Browser remote** (shipped inside the Android app): `android/tools/remote_layout_matrix.py` on the Mac, no phone needed.
- **iPhone and iPad (TestFlight candidate):** `Tools/DeviceTests/layoutmatrix.sh` on the wired camera iPhone and the iPad remote. It is part of the default `Tools/DeviceTests/run-all.sh`, whose RESULT must be PASS.
- A failure is a defect: fix it in the same build. An overlay that is intended design goes into the tool's allowlist with its reason, never to silence a real defect. A screen the tools cannot reach yet is listed as a gap in `Design/Layout-Matrix.md` and checked by hand at 320 pt / 320 dp in Czech.

### Czech and English stay at parity

Operator, 2026-12-25: "let's make sure our testing keeps it current and without drifting". A person who chooses Czech sees everything in natural, correct Czech; only justScope and SearchingFool Publishing stay as they are. **New or changed English text must ship with reviewed Czech in the same change; the parity checks block otherwise.** Words and form of address (polite "vy") come from `Design/Czech-Glossary.md`; entries a native speaker should still confirm are in `Design/Czech-Review-Notes.md`.

- **iPhone, iPad, Mac:** `Tools/Localization/check-czech.py`, run by `Tools/run-mac-checks.sh` (CzechParity) and by the translatability check `Tools/Localization/check.sh`. It fails when a text has no Czech, Czech still marked new or needs review, Czech identical to the English, placeholders that differ, or English plural forms without Czech one/few/many/other. Deliberate exceptions: `Tools/Localization/czech-allowlist.txt`, one line each with its reason.
- **Android, browser remote, manual:** `LanguageTest` (JVM, part of `testDebugUnitTest`). It fails on a missing Czech text, Czech identical to the English, differing placeholders, quantity strings without Czech plural forms, remote page keys missing from or still English in `T.cs`, and manual sections present in English but missing or still English in Czech. Exceptions: `android/app/src/test/resources/czech-allowlist.txt`, with reasons.
