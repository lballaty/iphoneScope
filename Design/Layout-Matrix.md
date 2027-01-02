# Layout matrix: every screen, every form factor, every language

**File:** /Users/liborballaty/LocalProjects/GitHubProjectsDocuments/iphoneScope/Design/Layout-Matrix.md
**Description:** The screen inventory of justScope (iPhone camera phone, iPhone and iPad remote, Mac, Android, the Android browser remote) and the automated layout checks run over it at every form factor in English and Czech, before every tester build.
**Author:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, layout-matrix)
**Created:** 2026-12-25
**Last Updated:** 2026-12-31 (morecard411 worker: Android check (h) reads the picture's bottom under the open card as covered, not resized, and also compares the app's own sizes)
**Last Updated By:** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a08f7c27d5a372940, 2027-01-01): `IOS-CAM-STATE-FOCUSWARN` (out-of-focus warning and the No telescope seen chip). Before that (feat/scopemode): E23 Scope / No scope entries (`<p>-STATE-SCOPE-SWITCH`, `<p>-STATE-NOSCOPE-ZOOM` / `-FOCUS`, `<p>-STATE-MOUNTING-PRESETS`) and the Mac remote's `noscope`, `noscopefocus`, `noscopesetups` states. Before that (morecardoverlay): check (h) picture kept: a More… card that shrinks the live picture FAILS (the card is an overlay since 2026-12-29). Before that (android-menu-groups): check (g) fits on Android, the ⋯ menu's pages in the Android inventory (regenerated with `--list`). Before that (merged into build 11 with the Mac remote line): Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode): `<p>-STATE-MOUNTING` (camera and remote). Before that (build10-verify): the overlap check also compares overlays (the drift arrow badge, the loupe box); build 10 remote and camera role runs. Before that (driftarrow worker): the drift arrow on every screen (-diagFakeDrift). Before that (build9-fixes merged into Mac remote): "fits" check, the ⋯ menu's submenus, the hold-hint allowlist entry; the Mac remote's states and sizes
**Last Updated By (also):** Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures, 2026-12-26; merged into build 13 2026-12-30): REVIEW-SELECT, REVIEW-MERGE, REVIEW-MERGE-HINT and `LAYOUT_ONLY=review`

## Why

Operator, 2026-12-25: "I hate to find the same things over and over again." The same kinds of layout defects kept coming back: **Done** cut off at 320 dp, the Review tabs overlapping on the iPhone, the histogram drawn over the cards, and the More… card squeezed into a small scrolling box on the iPad. Each fix had been checked only on the screen and device where the defect was reported. The layout matrix checks every screen the tests can reach, at every form factor, in both languages, with the same checks each time.

**Rule (in force from 2026-12-25):** no tester build leaves without a passing layout matrix for its commit. See `Design/Development-Plan.md` → *Layout matrix before every tester build*.

## Form factors and languages

| Platform | Form factors | Languages |
|---|---|---|
| iPhone (camera phone, remote) | 320 x 693 pt (Display Zoom; pinned with `-diagScreenFrame 320x693` on a wider iPhone), 390 x 844 pt (`LAYOUT_FRAME=window` on a 390 pt iPhone) | EN, CS |
| iPad (remote; camera only where the app offers it) | 12.9-inch, landscape (sideways) and portrait (upright) | EN, CS |
| Mac (remote and review) | windows 1280 x 800, 1440 x 900, 1728 x 1117 (this MacBook's whole screen) | EN, CS (remote: screenshots of every state by `Tools/MacTests/MacRemoteLayout/run.sh`, checked by eye plus the app's self-check lines; review: see Mac below) |
| Android | phone 320 dp wide (density raised so the screen is 320 dp across), phone 411 dp, tablet `wm size 1600x2560` density 320 (800 dp) | EN, CS |
| Browser remote (Edge/Chrome) | 1366 x 768, 1920 x 1080, 820 x 1180 (tablet) | EN, CS |

## Checks

| Check | What fails | Android | Browser | iPhone/iPad |
|---|---|---|---|---|
| (a) overlap | Two visible controls, texts or overlays overlap (not parent and child). On iPhone/iPad an overlay is an accessibility element with no control type (an `.other` with a label, under a quarter of the window, not a scroll view's own scroll bar): the drift arrow badge, the loupe box, the focus aid. Intended overlays are allowlisted with a reason. | FAIL | FAIL | FAIL |
| (b) clipped | A text or control reaches outside its parent or the screen, or a text is cut short | FAIL | FAIL | FAIL (outside the window or the pinned frame); cut-short text comes from the app's own self-check lines |
| (c) tiny scroll box | A scrolling area shows under 40 % of its content while at least 40 % of the screen is free | FAIL | FAIL | FAIL |
| (d) small control | A control smaller than 44 dp / px / pt | WARN | WARN | WARN (the app's `hit.small` readback) |
| (e) Czech only | Czech text cut short where the same text in English fits | FAIL | FAIL | from the app's self-check lines |
| (f) contrast | Text contrast under 3:1 (FAIL); Android also warns under 4.5:1. The browser fails under 4.5:1 for normal text and under 3:1 for large text | FAIL/WARN | FAIL | not measured (no pixel access per element) |
| (g) fits (menus) | A menu that must show whole does not: a row scrolled out of view, cut by the menu's edge or below the screen, or the list scrolls (Android's ⋯ menu ran 16 rows past the bottom at 320 dp, 2026-12-26; the iPhone's Czech ⋯ menu at 320 x 693 pt, build 9). The fix is grouping (pages), not an allowlist entry; Android's allowlist `menu_scroll_ok` is empty and says when an entry is acceptable | FAIL | n/a | FAIL (`fits`, release/build9) |
| (h) picture kept (More… cards) | The live picture changes size or place when a More… card opens (operator 2026-12-29, iPhone 13 with Display Zoom, build 10: "it reduces the display image too tiny, which is useless of course"). The card slides out over the picture instead; the picture's frame before the card and with it open must agree within 1 pt / 1 px. On iPhone/iPad, what lies under the card (the picture's overlays, the status strip) is not an overlap; the panel under it is hidden from accessibility while it is open | FAIL (check (h) "preview kept" on the five card entries; Compose reports the picture less what the card's controls cover, so its bottom may come up inside the open card, while left, top and right must agree and the app's own `layout.more_card_open` previewDp must equal previewBeforeDp) | FAIL (`remote_morecard_check.py`: "picture unchanged with More… open"; wide windows had pushed the picture 196 px left) | FAIL (`picture-kept`; also `check-layout-logs.py` and the app's `layout self-check FAILED: More… card … resized the picture`) |
| self-check logs | The app's own always-on lines: `layout self-check FAILED`, `layout ERROR`, `hit check FAILED`; Android logs `menu.page_fits` for every ⋯ menu page shown | n/a | n/a | FAIL |

Allowlists (each entry carries its reason): `android/tools/layout_matrix_allowlist.json`, `ALLOWLIST` in `android/tools/remote_layout_matrix.py`, and `allowedOverlaps` in `DigiScopeUITests/LayoutMatrixUITests.swift`. An allowlist entry hides a finding on every form factor and language, so add one only for an overlay that is intended design.

## How to run it

| Platform | Command | Needs | Time |
|---|---|---|---|
| Android | `android/tools/layout_matrix.py` (`--self-test` checks the checks without a device; `--list` prints the inventory below) | the Android emulator running (a throwaway test device: the app is installed from this checkout and its data cleared once) | about 45 minutes for 53 screens x 3 form factors x 2 languages; `--forms phone320` takes about 15 |
| Browser remote | `android/tools/remote_layout_matrix.py` | Google Chrome, Python Playwright and Pillow on the Mac; no phone | about 1 minute (162 screens) |
| iPhone and iPad | `Tools/DeviceTests/layoutmatrix.sh`, also a default part of `Tools/DeviceTests/run-all.sh` (`--only layoutmatrix`) | the wired camera iPhone and the iPad remote, unlocked, Enable UI Automation on | about 20 to 30 minutes (estimate) |

Reports: Android writes `android/build/layout-matrix/<commit>-<time>/index.html` (annotated screenshots, PASS/FAIL list) and `android/build/layout-matrix/latest-<commit>.json`, which `android/tools/make_tester_folder.sh` reads. The browser tool writes `report.html` and `results.json` to `--out` (default `/tmp/justscope-remote-layout-matrix`). The iPhone run writes screenshots to `$OUT/layoutmatrix/<run>-shots/` and the findings to `$OUT/layoutmatrix/<run>-findings.txt`.

## Inventory and coverage

Coverage: **auto** = reached and checked by the tool; **gap** = not reached yet, with the reason. Every row is checked at every form factor and language of its platform.

### Android (53 screens, all auto)

Steps start from a freshly started camera screen. This table is generated by `android/tools/layout_matrix.py --list`; regenerate it when entries change.

| ID | Screen or state | adb steps (from a fresh camera screen) | Checks |
|---|---|---|---|
| AND-TAB-FOCUS | Camera screen, Focus tab | tap `tab-Focus` | a b c d e f g |
| AND-TAB-EXPOSURE | Camera screen, Exposure tab | tap `tab-Exposure` | a b c d e f g |
| AND-TAB-COLOUR | Camera screen, Colour tab | tap `tab-Colour` | a b c d e f g |
| AND-TAB-ZOOM | Camera screen, Zoom tab | tap `tab-Zoom` | a b c d e f g |
| AND-TAB-SHOOT | Camera screen, Shoot tab | tap `tab-Shoot` | a b c d e f g |
| AND-CARD-COLOUR-MORE | Colour tab, More… card open | tap `tab-Colour` → tap `colour-view-1` → tap `adjust-more` | a b c d e f g |
| AND-WB-PRESET-MENU | Colour tab, white-balance Light menu open (J7) | tap `tab-Colour` → tap `colour-view-0` → tap `wb-preset` | a b c d e f g |
| AND-WB-PRESET-TUNGSTEN | Colour tab, Tungsten chosen (Temp/Tint shown, menu label); back to Auto after | … → tap `wb-preset-tungsten` | a b c d e f g |
| AND-CARD-SHOOT-MORE | Shoot tab, More… card open | tap `tab-Shoot` → tap `shoot-more` | a b c d e f g |
| AND-CARD-REPEAT | Shoot tab, Repeat card open | tap `tab-Shoot` → tap `repeat` | a b c d e f g |
| AND-CARD-SHOOT-MORE-FULL-NOSCOPE | No scope: Shoot More… card with the Full resolution size choice (fake 50 MP) | relaunch with `diagFakeFullResolution` → No scope → tap `tab-Shoot` → tap `shoot-more` → expect `resolution-1` | a b c d e f g h |
| AND-CARD-SHOOT-MORE-FULL-SCOPE | Scope: Shoot More… card with the Full resolution switch and its note (fake 50 MP) | relaunch with `diagFakeFullResolution` → tap `tab-Shoot` → tap `shoot-more` → expect `full-resolution` | a b c d e f g h |
| AND-CARD-SHOOT-MORE-WARNINGS | Exposure warnings (histogram) on with the Shoot More… card open | tap `menu` → tap `menu-warnings` → tap `tab-Shoot` → tap `shoot-more` | a b c d e f g |
| AND-CARD-COLOUR-MORE-WARNINGS | Exposure warnings (histogram) on with the Colour More… card open | tap `menu` → tap `menu-warnings` → tap `tab-Colour` → tap `colour-view-1` → tap `adjust-more` | a b c d e f g |
| AND-MENU | ⋯ menu open | tap `menu` → `menu-about-diagnostics` shown | a b c d e f g |
| AND-MENU-SCREEN | ⋯ → Screen and power | tap `menu` → tap `menu-screen-power` → `menu-back` shown | a b c d e f g |
| AND-MENU-ABOUT-DIAGNOSTICS | ⋯ → About and diagnostics | tap `menu` → tap `menu-about-diagnostics` → `menu-remote` shown | a b c d e f g |
| AND-MENU-BRIGHT | ⋯ → Screen and power → Bright view choices | tap `menu` → tap `menu-screen-power` → tap `menu-bright` → `bright-4` shown | a b c d e f g |
| AND-MENU-LANGUAGE | ⋯ → Language choices | tap `menu` → tap `menu-language` → `language-cs` shown | a b c d e f g |
| AND-MENU-POWER-AUTO | ⋯ → Screen and power → Auto power saver choices | tap `menu` → tap `menu-screen-power` → tap `menu-power-auto` → `power-auto-50` shown | a b c d e f g |
| AND-STATE-NIGHT | Night mode (red) on, Focus tab | tap `menu` → tap `menu-night` → tap `tab-Focus` | a b c d e f g |
| AND-STATE-WARNINGS | Exposure warnings on (histogram), Exposure tab | tap `menu` → tap `menu-warnings` → tap `tab-Exposure` | a b c d e f g |
| AND-STATE-LOUPE | Loupe on (frame, label, overview) | tap `loupe` | a b c d e f g |
| AND-STATE-FULLSCREEN | Full screen (shutter, loupe, leave) | tap `fullscreen` | a b c d e f g |
| AND-STATE-BRIGHT | Bright view +2 (chip shown) | tap `menu` → tap `menu-screen-power` → tap `menu-bright` → tap `bright-2` | a b c d e f g |
| AND-STATE-POWER-SAVER | Field power saver on (chip shown) | tap `menu` → tap `menu-screen-power` → tap `menu-power-saver` | a b c d e f g |
| AND-STATE-PHONE-WARNINGS | Phone warnings shown: battery 8 % and heat | `settings put global heads_up_notifications_enabled 0` → `dumpsys battery unplug` → `dumpsys battery set level 8` → `cmd thermalservice override-status 2` → `cmd statusbar collapse` | a b c d e f g |
| AND-STATE-SCOPE-FOCUS | Scope focus assistant running (strip, bar, hint) | tap `tab-Focus` → tap `scope-focus` | a b c d e f g |
| AND-STATE-RECORDING | Video recording (REC, stop square) | tap `tab-Shoot` → tap `mode-3` → tap `shutter` | a b c d e f g |
| AND-STATE-TRIGGER-ARMED | Motion trigger armed (ARMED badge) | tap `tab-Shoot` → tap `trigger` → tap `trigger` → tap `armed` | a b c d e f g |
| AND-DIALOG-START-ANYWAY | “Start anyway?” before a video on a red battery | `settings put global heads_up_notifications_enabled 0` → tap `tab-Shoot` → tap `mode-3` → `dumpsys battery unplug` → `dumpsys battery set level 3` → `cmd statusbar collapse` → tap `shutter` | a b c d e f g |
| AND-SETUPS-QUICK | Settings button: quick choice list | tap `setups-open` | a b c d e f g |
| AND-SETUPS | Settings screen (framings, configurations, fields) | Settings (quick choice → All settings) | a b c d e f g |
| AND-SETUPS-BOTTOM | Settings screen scrolled to the end (location, scope aim) | Settings (quick choice → All settings) → scroll to the end | a b c d e f g |
| AND-SETUPS-NEW-CONFIG | Settings: Save as new configuration dialog | Settings (quick choice → All settings) → tap `config-new` | a b c d e f g |
| AND-SETUPS-FRAMING-EDITOR | Settings: New framing editor | Settings (quick choice → All settings) → tap `framing-new` | a b c d e f g |
| AND-ABOUT | About (version, revision, release notes) | tap `menu` → tap `menu-about-diagnostics` → tap `menu-about` → `about` shown | a b c d e f g |
| AND-MANUAL | Manual (in-app, offline) | tap `menu` → tap `menu-about-diagnostics` → tap `menu-manual` | a b c d e f g |
| AND-LOG | View the log | tap `menu` → tap `menu-about-diagnostics` → tap `menu-log` | a b c d e f g |
| AND-DIAGNOSTICS-NOTE | Send diagnostics: the note first | tap `menu` → tap `menu-about-diagnostics` → tap `menu-diagnostics` | a b c d e f g |
| AND-FEEDBACK | Send feedback: kind (Problem chosen) and note | tap `menu` → tap `menu-about-diagnostics` → tap `menu-feedback` → tap `feedback-kind-problem` → `feedback-screen` shown | a b c d e f g |
| AND-ABOUT-FEEDBACK | Send feedback from About | tap `menu` → tap `menu-about-diagnostics` → tap `menu-about` → `about` shown → scroll to the end → tap `about-feedback` → `feedback-screen` shown | a b c d e f g |
| AND-PHOTO-NAMES | Photo names and albums dialog | tap `menu` → tap `menu-names` | a b c d e f g |
| AND-REMOTE-SHEET | Remote from a computer sheet (off) | tap `menu` → tap `menu-about-diagnostics` → tap `menu-remote` | a b c d e f g |
| AND-REMOTE-SHEET-ON | Remote from a computer sheet (on: code, QR, address) | tap `menu` → tap `menu-about-diagnostics` → tap `menu-remote` → tap `remote-switch` | a b c d e f g |
| AND-LAST-PHOTO-MENU | Last photo held: its menu | 3 photos taken once → hold `last-photo` | a b c d e f g |
| AND-LAST-TRASH-DIALOG | Last photo held, Delete…: the app's question | 3 photos taken once → hold `last-photo` → tap `last-menu-delete` | a b c d e f g |
| AND-REVIEW-PHOTO | Review: one photo | 3 photos taken once → tap `last-photo` → allow photo access | a b c d e f g |
| AND-REVIEW-PHOTO-MORE | Review: one photo, its ⋮ menu | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-photo-more` | a b c d e f g |
| AND-REVIEW-INFO | Review: Details sheet | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-info` | a b c d e f g |
| AND-REVIEW-100 | Review: photo at 100 % | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-zoom` | a b c d e f g |
| AND-REVIEW-EDIT | Review: Edit | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-edit` | a b c d e f g |
| AND-REVIEW-GRID | Review: grid | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-back` | a b c d e f g |
| AND-REVIEW-MORE | Review: grid, ⋮ menu | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-back` → tap `review-more` | a b c d e f g |
| AND-REVIEW-SELECT | Review: select mode, two chosen (bar with every action) | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-back` → hold `review-cell-0` → tap `review-cell-1` | a b c d e f g |
| AND-REVIEW-SELECT-MENU | Review: select mode from ⋮ → Select photos (J1, build 13), two chosen | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-back` → tap `review-more` → tap `review-select-photos` → tap `review-cell-0`, `review-cell-1` | a b c d e f g |
| AND-REVIEW-FILTER | Review: Search and filter panel | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-back` → tap `review-more` → tap `review-search-filter` | a b c d e f g |
| AND-REVIEW-COMPARE | Review: two photos compared | 3 photos taken once → tap `last-photo` → allow photo access → tap `review-back` → hold `review-cell-0` → tap `review-cell-1` → tap `review-sel-compare` | a b c d e f g |

Android gaps: the system share sheet after Send diagnostics, the system photo-access and trash questions, the date picker in the filter panel, the manual's web content beyond what uiautomator exposes, Review's info map with a network map, and the Repeat status line during a running Repeat.

### Browser remote (27 entries, auto)

27 entries, all auto, each at 1366 x 768, 1920 x 1080 and 820 x 1180 in English and Czech (162 screens, about 1 minute). Served by the script itself (`page.route`, no port bound): the page, `/api/state` with the shape of `RemoteBridge.state()`, `/api/frame`, `/api/photos` (24 photos, the shape of `RemotePhotos.kt`), `/api/cmd`, `/api/pair`. A self-test runs first: each check must fire on a page made with its defect. Every screen also fails on a JavaScript error in the page.

| ID | What | How reached | Checks |
|---|---|---|---|
| WEB-PAIR | Pairing screen (6-digit code form) | /api/state answers 401 | a b c d f |
| WEB-PAIR-WRONG | Pairing screen after a wrong code | type 123456, Connect; /api/pair answers WRONG_CODE | a b c d f |
| WEB-TAB-FOCUS | Main screen, Focus tab | tab Focus | a b c d e f |
| WEB-TAB-EXPOSURE | Exposure tab, Auto | tab Exposure | a b c d e f |
| WEB-TAB-EXPOSURE-MANUAL | Exposure tab, Manual (ISO and shutter sliders) | tab Exposure, phone in Manual | a b c d e f |
| WEB-TAB-COLOUR | Colour tab, white balance Manual (Temp, Tint), picture sliders | tab Colour, WB Manual | a b c d e f |
| WEB-TAB-ZOOM | Zoom tab, eyepiece ring seen off-centre (ring hint) | tab Zoom, eyepieceRing.side RIGHT | a b c d e f |
| WEB-TAB-SHOOT | Shoot tab, Repeat running (status line), trigger armed | tab Shoot, repeat.status | a b c d e f |
| WEB-TAB-MORE | More… tab (Lucky, Stack, Burst, RAW, options, screen, power saver) | tab More… | a b c d e f |
| WEB-TAB-SETUPS | Settings tab: quick choice with pins, framings, configurations (long names) | tab Settings | a b c d e f |
| WEB-STATE-BUSY | Video recording, trigger armed, heat/storage/battery warnings, error banner | state: VIDEO, recordingSeconds, warnings, error | a b c d e f |
| WEB-STATE-COUNTDOWN | Timer countdown over the picture, Steady waiting badge | state: countdown 5, waitingSteady | a b c d e f |
| WEB-STATE-LOUPE | Loupe on (frame, Loupe 4× tag, overview box), focus locked (Unlock) | state: loupe.on, focus.locked | a b c d e f |
| WEB-STATE-NOCAMERA | Camera not open on the phone (banner, shutter disabled) | state: camera false | a b c d e f |
| WEB-STATE-HOLDHINT | First connection: press-and-hold hint line | fresh storage | a b c d e f |
| WEB-STATE-LASTPHOTO | Last photo thumbnail and Open/Download row | state: photo 7 | a b c d e f |
| WEB-STATE-HOLDMENU | Last photo's hold menu (Delete, Flag, Reject, Download) | photo 7, right-click the thumbnail | a b c d e f |
| WEB-STATE-TOAST | Toast message (phone refused a command) | click shutter; /api/cmd answers 409 BUSY | a b c d e f |
| WEB-PHOTOVIEW | Last photo opened (Whole photo / 100 % / Download) | photo 7, click Open | a b c d e f |
| WEB-PHOTOS-GRID | Photos view: grid of the phone's justScope photos | click Photos | a b c d e f |
| WEB-PHOTOS-SELECT | Photos select mode, 3 chosen (bar with all actions) | Photos, right-click a tile, click two more | a b c d e f |
| WEB-PHOTOS-FILTER | Photos, Search and filter panel open (scrim) | Photos, Search and filter… | a b c d e f |
| WEB-PHOTOS-FILTER-ALL | Filter panel with every section opened | as above, open each closed section | a b c d e f |
| WEB-PHOTOS-FILTERED | Photos filtered ("Filtered: x of y" bar) | saved filter: Flagged | a b c d e f |
| WEB-PHOTOS-VIEW | Photos, one photo opened | Photos, click a tile | a b c d e f |
| WEB-PHOTOS-COMPARE | Photos compare, 3 photos | Photos, choose 3, Compare | a b c d e f |
| WEB-PHOTOS-COMPARE4 | Photos compare, 4 photos (2 × 2) | Photos, choose 4, Compare | a b c d e f |

First run (2026-12-25, commit 6d15c18): **40 FAIL, all contrast, all real**: the Download buttons inside `<a download>` (`#dlPhoto`, `#pvDl`, `#phViewDl`) take the browser's link blue (1.8:1 to 2.2:1); white on `#0a84ff` in the Repeat status line and the hold hint (3.65:1); the grey photo name in the hold menu (4.27:1). No overlap, clipped, tiny-scroll or Czech-only failures. Warnings: many controls under 44 px (fine for a mouse, small for a finger on the 820 px tablet).

Browser gaps: the folder-saving part of Photos (Chrome does not offer the folder picker over plain http, as on the real phone connection, so the "cannot save into a folder" note is what is checked).

### iPhone camera phone and iPhone/iPad remote (21 entries per role, auto)

`LAYOUT_ONLY=review` (runner variable `TEST_RUNNER_LAYOUT_ONLY=review`) walks only the four Review entries, for a short run on Review's screens.

`<p>` is `IOS-CAM` (testCameraScreens, camera role) or `IOS-REM` (testRemoteScreens, remote role, iPad sideways and upright). Each entry is screenshotted (an XCTAttachment named `<ID>-<lang>[-<orientation>]`) and checked on one accessibility snapshot.

Every launch adds `-diagFakeDrift 18,-9` (2026-12-26, drift arrow), so the drift arrow's badge is on every screen with a camera picture and is checked against everything else; the launch step reports `drift arrow badge PASS|FAIL` (the remote SKIPs it when its camera sends no drift arrow). The Mac remote layout tool uses the same fake drift.

| ID | What | How the UI test reaches it | Checks |
|---|---|---|---|
| `<p>-TAB-FOCUS`, `-EXPO`, `-COLOUR`, `-ZOOM`, `-SHOOT` | The five panel tabs | Taps tab 1 to 5 by position in the `panelTabs` row (any language) | a b c d, self-check logs |
| `<p>-TAB-<TAB>-MORE` | More… page (Focus, Colour, Shoot, wherever the button shows) | Taps `more`, closes with `more.done` | a b c d |
| `<p>-SHEET-REPEAT` | Repeat sheet | Shoot tab → Repeat (Opakovat); SKIP in Video mode | a b c d |
| `<p>-MENU` | ⋯ menu open | Taps `menu`, waits for its top row Grid | a b c d, **fits** |
| `<p>-MENU-SCREEN`, `<p>-MENU-AIDS`, `<p>-MENU-ABOUT` | ⋯ → Screen and power, ⋯ → Screen and power → Picture aids (drift arrow, zebra level, level line, tilt, Flip picture, Tips, Suggestions; moved there in the build 13 layout fixes: eleven rows had run past 693 pt, Czech two rows), ⋯ → About and diagnostics | Taps `menu`, then the submenu's row (Picture aids: Screen and power first) | a b c d, **fits** |
| `<p>-STATE-WARNINGS` | Exposure warnings on (histogram) | ⋯ → Exposure warnings, off again afterwards | a b c d |
| `<p>-STATE-NIGHT` | Night mode on | ⋯ → Night mode (red), off again afterwards | a b c d |
| `<p>-SHEET-ABOUT` | About | ⋯ → About justScope, closes with `about.done` | a b c d |
| `<p>-SHEET-DESTINATION` | Save photos on | ⋯ → Save photos on: (SKIP when the remote is not connected) | a b c d |
| `<p>-MENU-QUICK` | Settings quick choice | Settings button, when it shows the quick choice | a b c d |
| `<p>-SHEET-SETTINGS` | Settings sheet | Quick choice → All settings…, or the sheet directly | a b c d |
| `<p>-STATE-LOUPE` | Loupe on | Taps `loupe` | a b c d |
| `<p>-STATE-FULLSCREEN` | Full screen | Full screen, then Leave full screen | a b c d |
| `<p>-STATE-MOUNTING` | Mounting mode (Design/Mounting-Mode.md). Camera: the mounting screen (banner, picture, Done hold), left by holding `mounting.done` 2.2 s. Remote: the banner row and Done while the camera phone mounts, left with `mounting.remoteDone` | Taps `mounting.on` | a b c d |
| `<p>-STATE-MOUNTING-PRESETS` | E23 Q9: the current mode's preset list that Done opens on the phone whose Done ended mounting (the launch passes `-diagPresetsAfterMounting YES`; other suites' test launches never open it) | After `<p>-STATE-MOUNTING`; closed by a tap over the picture | a b c d |
| `<p>-STATE-SCOPE-SWITCH` | E23: the top bar with the Scope / No scope switch (two parts `scopeMode.scope` / `scopeMode.noScope` on the iPad, one button `scopeMode` on a phone; at 320 pt it starts the second top row) | Every walk starts in Scope (`scopeMode` put back absent at launch) | a b c d |
| `<p>-STATE-NOSCOPE-ZOOM`, `-FOCUS` | E23 No scope: the Zoom tab (lens buttons `lens.<n>×`, the lens in use `activeLens`, no `fitToEyepiece`) and the Focus tab (no `scopeFocusStart`); then back to Scope (`<p>-STATE-NOSCOPE back`: Fit to eyepiece shown again) | Taps the switch, then tabs 4 and 1 | a b c d, mode and aids PASS/FAIL |
| `IOS-CAM-STATE-FOCUSWARN` | 2027-01-01 (Design/Focus-Warning.md, Design/Smart-Suggestions.md): the out-of-focus warning (`focusWarning`, top middle of the photo, large) and the "No telescope seen" chip (`suggestion.chip`, bottom) on the same screen, in Scope, at 320 pt | Camera role, last: relaunched with `-diagFakeFocusWarning YES` (fixed values) and `-diagFakeSuggestion noTelescope` (the real rules on fixed values); `shown` (both), `large` (the title at least 20 pt tall), `tap` (a tap hides the warning); the remote shows the camera phone's warning from its state | a b c d, shown / large / tap PASS/FAIL |
| `<p>-REVIEW` | Review module (grid) | Taps the last-photo thumbnail, allows Photos access if asked; SKIP without a photo | a b c d |
| `<p>-REVIEW-SELECT` | Review select mode, two chosen: the bar with six buttons (Delete, Flag, Reject, Share, Compare, Merge) | Long-press on photo 1, tap photo 2; SKIP with fewer than two photos | a b c d |
| `<p>-REVIEW-MERGE` | Merge exposures (experimental): reference and merged pictures, or a refusal, whichever the two newest photos give | Merge in the select bar, waits up to 60 s for the preview or the refusal; back | a b c d |
| `<p>-REVIEW-MERGE-HINT` | Select mode started from ⋯ → Merge exposures (experimental)…, with its hint line over the bar | `review.more` → `review.mergeExposures`; Done | a b c d |

iPhone/iPad gaps: Review's photo, Details, Edit and Compare on the device (the select bar is now REVIEW-SELECT; covered on the simulator by `ReviewModuleTests.testTopFitsAt320InEveryState`, 320 pt, in English only); the Focus helper strip; Send diagnostics' note sheet; View the log; the connector screen; the RAW-unavailable and start-anyway alerts; Settings' dialogs (new configuration, rename, framing editor); the photo-transfer banner (its own self-check line covers cut-off text). Contrast is not measured on iOS.

The ⋯ menu (build9-fixes, 2026-12-26): thirteen rows ran past the bottom of a 320 x 693 pt phone in Czech ("40 %" half hidden: the auto power saver's eight values were inline rows). It is now seven rows on the camera phone and the remote: Grid, Exposure warnings, Night mode, Appearance…, **Screen and power ›** (screen off, field power saver, auto power saver at ›, bright view ›), Save photos on, **About and diagnostics ›** (About, Send diagnostics, View the log, switch role). The "fits" check fails any of the three menus that scrolls. Verified on the iPhone 12: camera role at 320 x 693 pt and 390 x 844 pt, EN and CS; remote role (sample camera) at 320 x 693 pt, EN and CS. The iPad shows the same menu as a popover with room to spare (not run: the iPad was not connected); on `feat/macremote` the Mac remote has the same ⋯ menu plus "Review and edit photos" at the top level, in a window with room for it (not clicked by a test yet: see the Mac remote gaps below).

Overlays in the overlap check (build10-verify, 2026-12-26): with the loupe on, the drift arrow badge sat over the loupe's position box and its "Loupe 4×" label on the iPhone 12, and every check passed; it was seen only in the IOS-CAM-STATE-LOUPE screenshot. Two causes. (1) The check compared controls and texts only; the badge (`driftArrow`) and the box ("Loupe position") are single accessibility elements with no control type, which XCUITest lists as `.other`, so neither was ever compared. (2) The "Loupe 4×" label was inside the box's accessibility element, so it had no frame of its own. Now the check also compares overlays (`.other` elements with a label, under a quarter of the window; `notOverlays` lists the test markers and the loupe's magnified picture, each with its reason), and the label is its own text. Images are left out (a row's icon lies inside its text by design: 9 false findings in the first try), and so are a scroll view's own scroll bars (its direct children: 12 entries in the second try). Each PASS line names the overlays it compared, so an overlay that is not seen shows up as missing from that list.

Regression proof (iPhone 12, camera role, English, 320 x 693 pt, 2026-12-26): with the badge put back in its old place for the run only (a local change, never committed), the matrix gave exactly one FAIL, `IOS-CAM-STATE-LOUPE overlap: driftArrow [79,342 162x24] × "Loupe position" [66,328 37x49]; driftArrow × "Loupe 4×" [110,362 51x13]` (98 PASS; `/tmp/iphonescope-build10verify-results/proof-bad4-123941/`). With the fix in place (build 10 run C, iPhone 12 camera and iPad Air M4 remote, 2026-12-26, `/tmp/iphonescope-build10verify-results/runC-ipadair-131500/`): camera role EN and CS PASS, 22 entries each, 99 PASS, nothing skipped (the loupe entry names `driftArrow`, "Loupe position" and "Loupe 4×" among its overlays); remote role sideways EN and CS PASS (the drift arrow on the remote too; bench camera PASS at launch and at the end); the app's self-checks PASS.

Gaps in the walk, found on the way: (1) the test strip (the UI-test bridge's small window, top left on the iPhone) covered the Send feedback screen's Cancel, so the tap went to the strip, the screen stayed open and every later entry (Settings, loupe, full screen, Review) was SKIP, in every run since Send feedback was added. Cancel is now tapped with the strip moved out of the way (`diag.set` commands `strip:away` / `strip:home`), and every sheet gets a "closed" check: the sheet is gone and the ⋯ button can be tapped again, so a stuck sheet FAILs instead of turning the rest into SKIPs. (2) The remote role can join any camera phone in camera mode nearby: on 2026-12-26 the iPad Air joined another worker's iPhone 13. layoutmatrix.sh now names the bench's camera (`TEST_RUNNER_LINK_PREFER_CAMERA`), the remote waits up to 8 s for it (test only), and a "bench camera" check at launch and at the end of the walk FAILs if the remote drives any other camera. (3) The remote role's camera phone did not drift, so the remote's drift arrow was SKIP and in none of its pictures: it now drifts on purpose (`-diagFakeDrift`). (4) Czech: the Repeat sheet was SKIP in every Czech run (the test looked for "Opakovat"; the app says "Opakování"), and the loupe's magnified picture is now left out by its identifier `loupe.picture`, not its English label. (5) A sheet's Cancel can be covered by something outside the app (the iPad Air's AssistiveTouch button sits in the top-left corner): when Cancel is still there 1.5 s after the tap, the test taps it again at its right end and says so; the "closed" check FAILs if the sheet still stays.

iPad upright sheets (build 9 iPad Air run, 2026-12-26): About, Save photos on, Settings and Repeat opened as a 580 x 660 pt form sheet in the lower middle of an upright iPad and showed 20–33 % of their content with half the screen empty (scrollbox FAIL; sideways passed). Build 10 shows every remote sheet at page size on the iPad (`roomySheet()`, as on the Mac); the Send feedback screen (UIKit) is a tall form sheet, 620 x 900 pt, on the iPad (as a page sheet its Cancel sat in the top-left corner, where both test taps were lost; as the default form sheet it failed scrollbox upright).

Allowlisted overlap: the one-time hold hint ("Tip: …" and its ×) is an overlay by design on every screen, 10 s or until dismissed; first met over the Review grid at 390 pt.

### Mac remote (screenshots, `feat/macremote`)

The Mac app is the remote of an iPhone camera or the review module (Design/Mac-Remote.md). `Tools/MacTests/MacRemoteLayout/run.sh <DigiScope.app>` opens the Mac app once per state, window size (1280 x 800, 1440 x 900, 1728 x 1117) and language (EN, CS) with the sample camera, saves a screenshot of only its window, fails on the app's own `layout self-check FAILED` / `layout ERROR` / `hit check FAILED` lines, and puts the Mac app's settings back as found. No phone needed; the test link name keeps it away from phones in use.

| ID | State | Launch switches |
|---|---|---|
| MAC-START | Start choice: Remote or Review | `-diagMacMode ask` |
| MAC-LOOKING | Remote, no camera (or "Local network access is off") | `-diagMacMode remote` |
| MAC-TAB-FOCUS … MAC-TAB-SHOOT | Remote with the sample camera, each panel tab | `-diagFakeRemote YES -panelTab Focus` (Expo, Colour, Zoom, Shoot) |
| MAC-LOUPE | Loupe on | `-remoteLoupe YES` |
| MAC-FULLSCREEN | Full-screen picture | `-remoteFullScreen YES` |
| MAC-SETUPS | Settings (Setups) sheet, page size | `-diagOpenSetups YES` |
| MAC-SAVEPHOTOS | "Save photos on" sheet, page size | `-diagShowPhotoDestination YES` |
| MAC-REVIEW | Review grid | `-diagMacMode review` |
| MAC-NOSCOPE, MAC-NOSCOPE-FOCUS, MAC-NOSCOPE-SETUPS | E23 No scope (the sample camera's mode by launch argument, never saved): the two-part switch, the Zoom tab with the lens in use, the Focus tab without the scope focus assistant, Settings with a heading per mode. The Mac has no camera lenses, so the sample shows no lens buttons (they are in the iPhone/iPad entries) | `-scopeMode noScope` with `-panelTab Zoom`, `-panelTab Focus`, `-diagOpenSetups YES` (states `noscope`, `noscopefocus`, `noscopesetups`) |

Checks: (a) overlap, (b) clipped, (c) tiny scroll box by eye on every screenshot; self-check lines automatically. Gaps: the More… cards and the ⋯ menu need a click (the Mac was locked during the 2026-12-26 run, so no clicks or keys reached the app); contrast not measured.

### Mac review (gap)

The review module on the Mac (DigiScope/Review/ReviewEntry.swift): grid, photo, Details, Edit, Compare, About and the quick check, in a 1280 x 800 window. Not automated yet. The UI test target builds for iPhone and iPad only (no Mac Catalyst destination), and `Tools/run-mac-checks.sh` runs unsigned checks only. To automate: turn on Mac Catalyst for the `DigiScopeUITests` target, add `testMacReviewWindow` to `LayoutMatrixUITests` that walks those screens with the same snapshot checks, and run it from a separate signed step with `-destination 'platform=macOS,variant=Mac Catalyst'`. The Review top bar's own check (`ReviewTopBarCheck`, in `run-mac-checks.sh`) and its self-check log line already cover the bar.
