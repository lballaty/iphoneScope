//
// File: DigiScopeUITests/LayoutMatrixUITests.swift
// Description: The layout matrix for iPhone and iPad (Design/Layout-Matrix.md, operator 2026-12-25: "I hate to find the
//              same things over and over again"). Walks every screen, card, sheet, menu and notable state the UI tests
//              can reach in one role and language, takes a screenshot of each (XCTAttachment named by the inventory ID,
//              kept in the .xcresult), and checks one accessibility snapshot of the screen:
//                overlap   no two visible controls, texts or overlays overlap (ancestor/descendant pairs excepted; frames are
//                          clipped to their scroll views first, so scrolled-away content never counts)
//                bounds    no visible control or text lies outside the window, or outside the pinned 320 x 693 pt test
//                          frame for the camera/remote screen itself (1 pt tolerance)
//                scrollbox no scroll view shows less than 40 % of its content while 40 % or more of the screen height is
//                          free (not covered by anything but the live picture, which may give up room): the iPad More…
//                          page squeezed into a small scrolling box
//                hitsize   HitCheck's tap-area size readback (diag.state "hit.small="): a WARN, not a FAIL
//                picture-kept  (each More… entry) the live picture's frame (picture.visible) is the same with the card
//                          open as before it, within 1 pt: the card slides out over the picture and never resizes it
//                          (operator 2026-12-29: "it reduces the display image too tiny, which is useless")
//              The app's own always-on layout self-check lines ("layout self-check FAILED", "layout ERROR",
//              "hit check FAILED") are read from the device log by Tools/DeviceTests/layoutmatrix.sh after the run.
//              Roles: testCameraScreens (iPhone camera phone) and testRemoteScreens (iPad or iPhone remote, connected to
//              the camera phone; TEST_RUNNER_UISIM_FAKE_CAMERA=1 uses the built-in sample camera instead).
//              Environment (set through the runner with the TEST_RUNNER_ prefix):
//                LAYOUT_LANG   en (default) or cs: -AppleLanguages (cs) -AppleLocale cs_CZ
//                LAYOUT_FRAME  "window" (no pinning), "WxH" (pin the screen to that size), or unset: an iPhone wider than
//                              320 pt is pinned to 320 x 693 pt (Display Zoom), so a 390 pt phone also checks 320
//                UISIM_ORIENTATION  sideways or upright (default upright; the iPad remote is run both ways)
//              Prints "UISIM LayoutMatrix <entry> <check> PASS|FAIL|WARN|SKIP – <detail>" lines and a SUMMARY line.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, layout-matrix)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               the ⋯ menu is recognised by its first item (About justScope), not Send diagnostics (below the fold at 320 pt); a row's own title inside its combined row element is not an overlap
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build9-fixes):
//               "fits" check for the ⋯ menu: every row wholly on screen, none cut by the menu's scrolling or below the fold
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb driftarrow worker):
//               the drift arrow badge on every screen (-diagFakeDrift) and checked present after launch
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               send-feedback): SHEET-FEEDBACK (the Send feedback screen with a kind chosen; Send enabled; Cancel)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): overlap also compares overlays (labelled .other elements: the drift arrow badge, the loupe box),
//               which it never did (the badge on the loupe box passed, iPhone 12 run 2026-12-26); each sheet's "closed" check; the
//               Send feedback screen's Cancel tapped with the test strip moved away (the strip took the tap, every later entry SKIP)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode):
//               STATE-MOUNTING: the camera phone's mounting screen (left by holding Done), the remote's banner row (its Done)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 regression fixes): STATE-MOUNTING prints the banner's delay and turns a late banner off again
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/onesession): testCameraScreens_<lang> and testRemoteScreens_<lang>_<orientation> (OneSessionVariants.swift),
//               so the device script runs every combination in one XCTest session
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): picture-kept for every More… entry; overlap leaves out what lies under the More… card
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopemode): E23: every walk starts in Scope; STATE-SCOPE-SWITCH, STATE-NOSCOPE-ZOOM / -FOCUS (lens
//               buttons, the lens in use, Fit and the scope focus assistant hidden) and back; STATE-MOUNTING-PRESETS (Q9)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               merge exposures): Review's select bar, Merge exposures and its ⋯ hint (REVIEW-SELECT, REVIEW-MERGE,
//               REVIEW-MERGE-HINT); LAYOUT_ONLY=review walks only Review (merged into build 13 2026-12-30)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb, J16/J17): STATE-NOSCOPE-FOCUS checks the Macro button; STATE-NOSCOPE-FOCUS-MORE
//               the Autofocus range on the No scope Focus More… page
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): MENU-AIDS (Screen and power → Picture aids); the level line and its tilt chip may
//               overlap (by design); STATE-MOUNTING "closed" with the preset list open; Merge's back button and Review's
//               close tapped clear of the strip, and a missing close no longer ends the test before its SUMMARY
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a3417d015d3a76998, regression 2): the transfer reminder's allowance covers the tab buttons
//               inside panelTabs (it named the row, which the overlap check never compares: IOS-CAM-STATE-TRANSFER-REMINDER FAIL)
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 iPad run fixes): the Scope / No scope parts are touched until selected (tapModePart): the iPad's
//               AssistiveTouch button over the Scope part's middle took the touch (IOS-REM-STATE-NOSCOPE back FAIL)
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate3): the preset list after mounting is closed by a tap outside it (outside(_:screen:)); the
//               fixed point it used fell on a row and loaded a preset that later tests inherited
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): STATE-FOCUSWARN (the out-of-focus warning and the No telescope seen
//               chip at 320 pt, the title's size, a tap hides the warning)
//
import XCTest

final class LayoutMatrixUITests: XCTestCase {
    private let app = XCUIApplication()
    /// The runner's environment, with the test method's own language and orientation on top (OneSessionVariants.swift:
    /// testCameraScreens_cs, testRemoteScreens_en_sideways …), so every combination runs in one XCTest session.
    private var env: [String: String] { OneSessionVariant.environment(forTestName: name) }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var lang: String { env["LAYOUT_LANG"] == "cs" ? "cs" : "en" }
    private var role = "camera"
    private var counts = ["PASS": 0, "FAIL": 0, "WARN": 0, "SKIP": 0]
    private var entries = 0
    /// Frames of the containers allowedOverlaps names as "inside:<id>" on the screen being inspected.
    private var insideFrames: [String: CGRect] = [:]
    /// The containers allowedOverlaps names as "inside:<id>" (every one must be listed here, or its entry matches nothing).
    static let insideContainers = ["levelPitch", "transferReminder", "panelTabs"]

    /// Overlaps that are intended, each with its reason: (identifier or label of one element, of the other, reason).
    /// "*" matches anything. The live picture ("picture.visible") is not a control or a text, so the badges, histogram,
    /// countdown and loupe frame drawn over it never count; the UI-test bridge strip (identifiers "diag.…") is left out
    /// entirely (test-only, drawn over the app on purpose). Add an entry only with a reason a reviewer can check.
    /// A pattern ending in "*" (longer than "*" alone) matches by prefix.
    private let allowedOverlaps: [(String, String, String)] = [
        // The one-time hold hint (PressAndHoldViews.swift HoldHintModifier, Design/Press-And-Hold.md: "a one-line hint
        // at the top, once per hold, dismissable") is an overlay by design on every screen, gone after 10 s or its ×;
        // found over the Review grid's first row at 390 pt (build9-fixes run 2026-12-26), the same as over the picture.
        ("Tip: *", "*", "one-time hold hint: an overlay by design, 10 s, dismissable"),
        ("hold.hint.dismiss", "*", "the one-time hold hint's × button, part of that overlay"),
        // The front/back tilt sits on a chip just below the level line's middle and stays upright while the line turns with
        // the phone's roll, so held sideways the line runs through it (ScopeModeSwitch.swift LevelIndicator, operator
        // 2026-12-30: the chip keeps it readable). A turned line's frame is its bounding box, so any nearby place
        // overlaps it at some roll (build 13 run, phone on its side: levelIndicator 11x138 × levelPitch).
        ("levelIndicator", "levelPitch", "the tilt reading's chip over the turning level line, by design"),
        ("levelIndicator", "inside:levelPitch", "the tilt reading's own text (inside the levelPitch chip)"),
        // The level line turns with the phone; held on its side it runs down the photo's middle, where a smart suggestion
        // (E29, bottom centre, dismissable, user-actionable) may lie over its lower end (build 13 device run, phone on its side).
        ("levelIndicator", "suggestion.*", "a smart-suggestion chip over the turned level line's end, by design"),
        // "Photos are saved on: … – right for …?" sits over the top of the panel by design (TransferReminder, once per
        // session and destination, closed with OK); the walk inspects it once and closes it (build 13 device run).
        // The tab bar is compared by its buttons (Focus, Expo, Colour, Zoom, Shoot), never by the row itself, so the row's
        // identifier alone matched nothing (regression 2, 2026-12-31: 7 overlaps in EN and CS): "inside:panelTabs" matches
        // each tab button wholly inside the row.
        ("inside:transferReminder", "inside:panelTabs", "the transfer reminder over the panel's tab buttons, by design, closed with OK"),
        ("transferReminder", "inside:panelTabs", "the transfer reminder over the panel's tab buttons, by design, closed with OK"),
        ("inside:transferReminder", "panelTabs", "the transfer reminder over the panel's tab bar, by design, closed with OK"),
        ("transferReminder", "panelTabs", "the transfer reminder over the panel's tab bar, by design, closed with OK"),
    ]

    /// Texts the tests look up by what they say, in Czech (DigiScope/Localizable.xcstrings).
    private let czech: [String: String] = [
        "About justScope": "O aplikaci justScope", "Save photos on:": "Ukládat fotky na:", "Exposure warnings": "Upozornění na expozici",
        "Night mode (red)": "Noční režim (červený)", "Done": "Hotovo", "Full screen": "Celá obrazovka",
        // "Opakování" as in Localizable.xcstrings (it said "Opakovat", so IOS-CAM-SHEET-REPEAT was SKIP in every Czech run).
        "Leave full screen": "Ukončit celou obrazovku", "Repeat": "Opakování", "Send diagnostics": "Odeslat diagnostiku",
        "Settings:": "Nastavení:", "Settings": "Nastavení", "All settings…": "Všechna nastavení…",
        "Grid": "Mřížka", "Screen and power": "Displej a napájení", "About and diagnostics": "O aplikaci a diagnostika",
        "Field power saver": "Úspora energie v terénu", "View the log": "Zobrazit protokol",
        "Send feedback": "Odeslat zpětnou vazbu",
        "Picture aids": "Pomůcky v obraze", "Drift arrow": "Šipka pohybu",
    ]
    private func L(_ english: String) -> String { lang == "cs" ? (czech[english] ?? english) : english }

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = env["UISIM_ORIENTATION"] == "sideways" ? .landscapeLeft : .portrait
    }

    override func tearDown() {
        // Leave no tab, loupe, full screen, warnings or night mode behind (the device suite also puts back the found state).
        let keys = ["absent": ["panelTab", "cameraLoupe", "remoteLoupe", "cameraFullScreen", "remoteFullScreen",
                               "exposureWarnings", "nightMode"]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-diagPutBackKeys", json,
                               "-isRemoteMode", role == "remote" ? "YES" : "NO"]
        app.launch()
        app.terminate()
        XCUIDevice.shared.orientation = .portrait
    }

    // MARK: Tests

    func testCameraScreens() throws {
        role = "camera"
        try XCTSkipIf(isPad, "An iPad is the remote only")
        launch(remote: false)
        walk(prefix: "IOS-CAM")
        summary()
    }

    func testRemoteScreens() throws {
        role = "remote"
        launch(remote: true)
        checkBenchCamera("launch")
        walk(prefix: "IOS-REM")
        checkBenchCamera("end of the walk")
        summary()
    }

    // One XCTest session per device (Tools/DeviceTests/ONE-SESSION.md): each language and orientation as its own test,
    // so layoutmatrix.sh lists them all in one test-without-building run and iOS turns automation on once.
    func testCameraScreens_en() throws { try testCameraScreens() }
    func testCameraScreens_cs() throws { try testCameraScreens() }
    func testRemoteScreens_en_sideways() throws { try testRemoteScreens() }
    func testRemoteScreens_cs_sideways() throws { try testRemoteScreens() }
    func testRemoteScreens_en_upright() throws { try testRemoteScreens() }
    func testRemoteScreens_cs_upright() throws { try testRemoteScreens() }

    /// LINK_PREFER_CAMERA (runner; layoutmatrix.sh: the bench camera's model, "iPhone 12"), remote role with a real camera
    /// only: the remote tries that camera first, and the matrix fails if it drives any other. iPad Air run 2026-12-26:
    /// another worker's iPhone 13 was in camera mode on the same link name, and one of the remote's sessions joined it.
    private var benchCamera: String? {
        guard role == "remote", env["UISIM_FAKE_CAMERA"] != "1", let name = env["LINK_PREFER_CAMERA"], !name.isEmpty else { return nil }
        return name
    }

    private func checkBenchCamera(_ when: String) {
        guard let bench = benchCamera else { return }
        let shown = app.descendants(matching: .any)["remote.camera"].firstMatch
        let label = shown.waitForExistence(timeout: 10) ? shown.label : ""
        report("bench camera", when, label.hasSuffix(bench) ? "PASS" : "FAIL",
               label.isEmpty ? "the remote shows no connected camera (remote.camera)" : "the remote drives “\(label)”, the bench camera is \(bench)")
    }

    // MARK: Launch

    private var pinnedSize: String? {
        if let f = env["LAYOUT_FRAME"] { return f == "window" ? nil : f }
        return !isPad && UIScreen.main.bounds.width > 320.5 ? "320x693" : nil
    }

    private func launch(remote: Bool, extra: [String] = []) {
        // Every walk starts in Scope (E23: scopeMode removed; STATE-NOSCOPE switches to No scope and back).
        let keys: [String: Any] = ["present": ["panelTab": "Focus", "cameraLoupe": false, "remoteLoupe": false, "cameraFullScreen": false,
                                               "remoteFullScreen": false, "exposureWarnings": false] as [String: Any],
                                   "absent": ["scopeMode"]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-diagPutBackKeys", json,
                               "-isRemoteMode", remote ? "YES" : "NO",
                               // E23 Q9: Done of mounting opens the preset list (test launches only when asked).
                               "-diagPresetsAfterMounting", "YES"]
        app.launchArguments += lang == "cs" ? ["-AppleLanguages", "(cs)", "-AppleLocale", "cs_CZ"]
                                            : ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let size = pinnedSize { app.launchArguments += ["-diagScreenFrame", size] }
        if remote && env["UISIM_FAKE_CAMERA"] == "1" { app.launchArguments += ["-diagFakeRemote", "YES"] }
        if let bench = benchCamera { app.launchArguments += ["-diagLinkPreferCamera", bench] }
        // The drift arrow on every screen (a steady fake drift up and right, -diagFakeDrift on the camera phone's model;
        // the remote shows the camera's): its badge is checked against everything else on each screen.
        app.launchArguments += ["-diagFakeDrift", "18,-9", "-driftArrow", "YES"]
        app.launchArguments += extra
        app.launch()
        let ready = remote ? app.segmentRow("panelTabs").waitForExistence(timeout: 45)
                           : app.buttons["menu"].waitForExistence(timeout: 20)
        report("launch", "screen", ready ? "PASS" : "FAIL",
               "\(role) screen ready (\(lang), \(pinnedSize.map { "pinned \($0) pt" } ?? "full window"), \(isPad ? "iPad" : "iPhone"))")
        pause(2)
        // The badge must be there (on the remote only with a camera's state: connected or the sample camera).
        let badge = app.descendants(matching: .any)["driftArrow"].firstMatch
        if !remote || env["UISIM_FAKE_CAMERA"] == "1" || badge.waitForExistence(timeout: 10) {
            let shown = badge.waitForExistence(timeout: 10)
            report("drift arrow", "badge", shown ? "PASS" : "FAIL",
                   shown ? "shown: \(badge.label), \(badge.value as? String ?? "")" : "the drift arrow badge (driftArrow) is not on screen")
        } else { skip("drift arrow", "no camera state on the remote (camera phone's build without the drift arrow?)") }
    }

    // MARK: The walk

    private func walk(prefix p: String) {
        if env["LAYOUT_ONLY"] == "review" { walkReview(prefix: p); return }
        let tabs = ["FOCUS", "EXPO", "COLOUR", "ZOOM", "SHOOT"]
        let row = app.segmentRow("panelTabs")
        for (i, tab) in tabs.enumerated() {
            let b = row.buttons.element(boundBy: i)
            guard row.exists, b.exists else { skip("\(p)-TAB-\(tab)", "tab \(i + 1) not on screen"); continue }
            b.tap(); pause(0.8)
            inspect("\(p)-TAB-\(tab)", "\(tab.capitalized) tab")
            // More… (Focus, Colour, Shoot), when the tab has one.
            let more = app.buttons["more"].firstMatch
            if more.exists && more.isHittable {
                // The live picture's frame before the card: the card slides out over it and must not resize it
                // (operator 2026-12-29: "it reduces the display image too tiny, which is useless of course").
                let picture = app.descendants(matching: .any)["picture.visible"].firstMatch
                let before = picture.exists ? picture.frame : nil
                more.tap()
                if app.buttons["more.done"].waitForExistence(timeout: 3) {
                    pause(0.6)
                    if let before {
                        let open = picture.exists ? picture.frame : .zero
                        let kept = abs(open.minX - before.minX) <= 1 && abs(open.minY - before.minY) <= 1
                            && abs(open.width - before.width) <= 1 && abs(open.height - before.height) <= 1
                        report("\(p)-TAB-\(tab)-MORE", "picture-kept", kept ? "PASS" : "FAIL",
                               "live picture \(Self.rect(before)) before the card, \(Self.rect(open)) with it open"
                               + (kept ? "" : ": the More… card resized or moved the picture (it must slide out over it)"))
                    } else { report("\(p)-TAB-\(tab)-MORE", "picture-kept", "SKIP", "no live picture marker (picture.visible) before the card") }
                    inspect("\(p)-TAB-\(tab)-MORE", "\(tab.capitalized) More… page")
                    app.buttons["more.done"].firstMatch.tap(); pause(0.6)
                } else {
                    // Build 10 regression runs 1 and 2 (iPad remote, every More… in every language and orientation): the
                    // camera phone was left in mounting mode, which disables the remote's panel; the reason was not said.
                    let mounting = app.descendants(matching: .any)["mounting.banner"].firstMatch.exists
                    report("\(p)-TAB-\(tab)-MORE", "open", "FAIL", "More… did not open its page"
                           + (mounting ? " (the camera phone is in mounting mode: the panel is disabled)"
                              : more.exists && !more.isEnabled ? " (the More… button is disabled)" : ""))
                }
            }
            if tab == "SHOOT" {
                let repeatRow = app.buttons[L("Repeat")].firstMatch
                if repeatRow.exists && repeatRow.isEnabled {
                    repeatRow.tap()
                    if app.navigationBars.firstMatch.waitForExistence(timeout: 4) {
                        inspect("\(p)-SHEET-REPEAT", "Repeat sheet", anchor: { $0.type == .navigationBar })
                        closeWithDone()
                    } else { report("\(p)-SHEET-REPEAT", "open", "FAIL", "Repeat sheet did not open") }
                } else { skip("\(p)-SHEET-REPEAT", "Repeat row not available (Video mode or Repeat running)") }
            }
        }
        if row.buttons.element(boundBy: 0).exists { row.buttons.element(boundBy: 0).tap(); pause(0.5) }

        // The ⋯ menu.
        if openMenu() {
            inspect("\(p)-MENU", "⋯ menu open", anchor: { $0.label == self.L("Grid") }, wholeLayer: true)
            dismissMenu()
        } else { report("\(p)-MENU", "open", "FAIL", "the ⋯ menu did not open") }
        // Its two submenus, each opened (MenuGroups): they must fit too.
        // Picture aids is inside Screen and power (build 13 regression fix): eleven rows had run past a 320 pt phone.
        for (key, group, row) in [("SCREEN", "Screen and power", "Field power saver"),
                                  ("AIDS", "Picture aids", "Drift arrow"),
                                  ("ABOUT", "About and diagnostics", "Send diagnostics")] {
            if openMenu(), app.menuRow(L(row)) != nil {
                inspect("\(p)-MENU-\(key)", "⋯ → \(group)", anchor: { $0.label == self.L(row) }, wholeLayer: true)
                dismissMenu()
            } else { dismissMenu(); report("\(p)-MENU-\(key)", "open", "FAIL", "⋯ → \(L(group)) did not show \(L(row))") }
        }

        // States from the menu: exposure warnings (histogram), night mode.
        for (key, label, what) in [("WARNINGS", "Exposure warnings", "exposure warnings on (histogram)"),
                                   ("NIGHT", "Night mode (red)", "night mode on")] {
            if menuToggle(L(label)) {
                pause(1.0)
                inspect("\(p)-STATE-\(key)", what)
                _ = menuToggle(L(label)); pause(0.5)
            } else { skip("\(p)-STATE-\(key)", "menu toggle “\(L(label))” not found") }
        }

        // Sheets: About, Save photos on (photo destination), Settings (quick choice, then all settings).
        if openMenu(), let about = app.menuRow(L("About justScope")) {
            about.tap(); pause(0.8)
            if app.buttons["about.done"].waitForExistence(timeout: 4) {
                inspect("\(p)-SHEET-ABOUT", "About sheet", anchor: { $0.id == "about.done" })
                app.buttons["about.done"].firstMatch.tap(); pause(0.8)
                expectBack("\(p)-SHEET-ABOUT", gone: app.buttons["about.done"], "About")
            } else { report("\(p)-SHEET-ABOUT", "open", "FAIL", "About did not open") }
        } else { dismissMenu(); skip("\(p)-SHEET-ABOUT", "About not in the menu") }

        // Send feedback (build 10): its screen with a kind chosen (the check mark shown), then Cancel (nothing is sent).
        if openMenu(), let feedback = app.menuRow(L("Send feedback")) {
            feedback.tap(); pause(0.8)
            if app.buttons["feedback.cancel"].waitForExistence(timeout: 4) {
                let kind = app.buttons["feedback.kind.problem"].firstMatch
                if kind.exists { kind.tap(); pause(0.4) }
                inspect("\(p)-SHEET-FEEDBACK", "Send feedback screen (Problem chosen)", anchor: { $0.type == .navigationBar })
                // The title is a heading below the bar: in the bar between Cancel and Send it was cut to "Odeslat z…"
                // at 320 pt (device run 2026-12-26), which no other check here notices.
                let title = app.staticTexts["feedback.title"].firstMatch
                let bar = app.navigationBars.firstMatch.frame
                report("\(p)-SHEET-FEEDBACK", "title", title.exists && title.frame.minY >= bar.maxY - 1 && title.frame.width > 0 ? "PASS" : "FAIL",
                       title.exists ? "title at \(Int(title.frame.minX)),\(Int(title.frame.minY)) \(Int(title.frame.width))×\(Int(title.frame.height)) pt, bar ends at \(Int(bar.maxY))"
                                    : "title (feedback.title) not found")
                let send = app.buttons["feedback.send"].firstMatch
                report("\(p)-SHEET-FEEDBACK", "send-enabled", send.exists && send.isEnabled ? "PASS" : "FAIL",
                       "Send \(send.exists ? (send.isEnabled ? "enabled" : "still disabled") : "missing") after choosing a kind")
                tapClearOfStrip(app.buttons["feedback.cancel"].firstMatch, "Cancel"); pause(0.8)
                expectBack("\(p)-SHEET-FEEDBACK", gone: app.buttons["feedback.cancel"], "Send feedback")
            } else { report("\(p)-SHEET-FEEDBACK", "open", "FAIL", "Send feedback did not open its screen") }
        } else { dismissMenu(); report("\(p)-SHEET-FEEDBACK", "open", "FAIL", "Send feedback not in ⋯ → \(L("About and diagnostics"))") }

        if openMenu(), tapButton(prefix: L("Save photos on:")) {
            if app.navigationBars.firstMatch.waitForExistence(timeout: 4) {
                inspect("\(p)-SHEET-DESTINATION", "Save photos on sheet", anchor: { $0.type == .navigationBar })
                closeWithDone()
                expectBack("\(p)-SHEET-DESTINATION", gone: app.navigationBars.firstMatch, "Save photos on")
            } else { report("\(p)-SHEET-DESTINATION", "open", "FAIL", "Save photos on did not open") }
        } else { dismissMenu(); skip("\(p)-SHEET-DESTINATION", "Save photos on not in the menu (remote not connected?)") }

        let settings = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", L("Settings:"))).firstMatch
        if settings.exists && settings.isHittable {
            settings.tap(); pause(0.8)
            let all = app.buttons[L("All settings…")].firstMatch
            if all.exists {
                inspect("\(p)-MENU-QUICK", "Settings quick choice", anchor: { $0.label == self.L("All settings…") })
                all.tap(); pause(0.8)
            }
            if app.navigationBars[L("Settings")].waitForExistence(timeout: 4) {
                inspect("\(p)-SHEET-SETTINGS", "Settings sheet", anchor: { $0.type == .navigationBar })
                closeWithDone()
                expectBack("\(p)-SHEET-SETTINGS", gone: app.navigationBars.firstMatch, "Settings")
            } else { report("\(p)-SHEET-SETTINGS", "open", "FAIL", "Settings did not open") }
        } else { skip("\(p)-SHEET-SETTINGS", "Settings button not on screen") }

        // Loupe on, full screen.
        let loupe = app.buttons["loupe"].firstMatch
        if loupe.exists && loupe.isHittable {
            loupe.tap(); pause(1.0)
            inspect("\(p)-STATE-LOUPE", "loupe on")
            app.buttons["loupe"].firstMatch.tap(); pause(0.6)
        } else { skip("\(p)-STATE-LOUPE", "loupe button not reachable") }
        let full = app.buttons[L("Full screen")].firstMatch
        if full.exists && full.isHittable {
            full.tap(); pause(1.0)
            inspect("\(p)-STATE-FULLSCREEN", "full screen")
            let leave = app.buttons[L("Leave full screen")].firstMatch
            if leave.exists { leave.tap(); pause(0.6) }
        } else { skip("\(p)-STATE-FULLSCREEN", "Full screen button not reachable") }

        // Mounting mode (Design/Mounting-Mode.md): the camera phone's mounting screen (picture, banner, Done hold), left by
        // holding Done; on the remote, the banner row while the camera phone mounts, left with its Done.
        let mount = app.buttons["mounting.on"].firstMatch
        let banner = app.descendants(matching: .any)["mounting.banner"].firstMatch
        if mount.exists && mount.isHittable {
            let tapped = Date()
            mount.tap()
            // 6 s on both (the remote's banner comes with the camera phone's next state, normally well under 1 s). Build
            // 10 regression (iPad Air, 2026-12-26 22:53): the camera phone froze 9.1 s on its screen switch, so the banner
            // came after the wait, and the FAIL path left the camera phone in mounting mode for the next tests.
            let shown = banner.waitForExistence(timeout: 6)
            print(String(format: "LAYOUTMATRIX mounting banner %@ %.1f s after the Mounting button (%@)",
                         shown ? "shown" : "NOT shown", Date().timeIntervalSince(tapped), role))
            if shown {
                pause(2.5)
                if role == "camera" {
                    inspect("\(p)-STATE-MOUNTING", "mounting mode (picture, banner, Done hold)", anchor: { $0.id == "mounting.done" })
                    app.buttons["mounting.done"].firstMatch.press(forDuration: 2.2); pause(1.5)
                } else {
                    inspect("\(p)-STATE-MOUNTING", "remote while the camera phone mounts (banner row, Done)", anchor: { $0.id == "mounting.remoteDone" })
                    app.buttons["mounting.remoteDone"].firstMatch.tap(); pause(2.5)
                }
                // E23 Q9: the phone whose Done ended mounting opens the current mode's preset list; closed without a
                // choice by a tap outside it (over the picture). That list covers the ⋯ button by design, so "closed" is
                // judged with it open: the banner gone and the list shown (build 13 run: FAIL "the ⋯ button cannot be
                // tapped" while the list was up); the list's own entry then checks the screen comes back.
                let list = app.descendants(matching: .any)["presets.list"].firstMatch
                let bannerGone = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                                                                object: banner)], timeout: 4) == .completed
                if bannerGone && list.waitForExistence(timeout: 5) {
                    report("\(p)-STATE-MOUNTING", "closed", "PASS", "mounting mode closed; the preset list opened (E23 Q9)")
                } else {
                    expectBack("\(p)-STATE-MOUNTING", gone: banner, "mounting mode")
                }
                if list.exists {
                    pause(0.8)
                    inspect("\(p)-STATE-MOUNTING-PRESETS", "preset list after mounting (current mode's, pinned first)",
                            anchor: { $0.id == "presets.list" })
                    // Outside the list, never on a row: a fixed point over the picture (0.5, 0.3) fell inside the list
                    // and loaded a preset (build 13 gate rounds 2 and 3: Moon or Night scene, whichever row was there;
                    // Night scene's 1/4 s ISO 800 then stayed for the UI tests, "shown ISO: expected 2999, got 800").
                    app.coordinate(withNormalizedOffset: .zero).withOffset(Self.outside(list.frame, screen: app.frame)).tap(); pause(1.0)
                    expectBack("\(p)-STATE-MOUNTING-PRESETS", gone: list, "preset list")
                } else {
                    report("\(p)-STATE-MOUNTING-PRESETS", "open", "FAIL", "Done did not open the preset list within 5 s")
                }
            } else {
                report("\(p)-STATE-MOUNTING", "open", "FAIL", "the Mounting button did not show the mounting banner within 6 s")
                // Never leave it on: a late banner is still turned off (on the remote with its Done, on the camera phone
                // by holding Done), so the next tests start on the camera screen.
                if banner.waitForExistence(timeout: 15) {
                    if role == "camera" { app.buttons["mounting.done"].firstMatch.press(forDuration: 2.2) }
                    else { app.buttons["mounting.remoteDone"].firstMatch.tap() }
                    pause(2.5)
                    print("LAYOUTMATRIX mounting banner came late; mounting mode turned off again (\(banner.exists ? "STILL ON" : "off"))")
                }
            }
        } else { skip("\(p)-STATE-MOUNTING", "Mounting button not on screen (a camera phone without mounting mode?)") }

        walkNoScope(prefix: p)

        walkReview(prefix: p)

        walkFocusWarning(prefix: p)
    }

    /// The out-of-focus warning and the "No telescope seen" suggestion chip together (operator 2027-01-01,
    /// Design/Focus-Warning.md), camera role: relaunched in Scope with -diagFakeFocusWarning (the warning with fixed
    /// values) and -diagFakeSuggestion noTelescope (the real rules on fixed values; the chip after the 5 s start and 3 s
    /// hold), both checked against everything else at 320 pt in this language; then a tap on the warning hides it. The
    /// remote shows the camera phone's warning from its state and is checked in the remote role's device run.
    private func walkFocusWarning(prefix p: String) {
        guard role == "camera" else { skip("\(p)-STATE-FOCUSWARN", "camera role only (the remote shows the camera phone's)"); return }
        app.terminate()
        launch(remote: false, extra: ["-diagFakeFocusWarning", "YES", "-diagFakeSuggestion", "noTelescope"])
        closeTransferReminder(p)
        let warning = app.descendants(matching: .any)["focusWarning"].firstMatch
        let chip = app.descendants(matching: .any)["suggestion.chip"].firstMatch
        let warned = warning.waitForExistence(timeout: 10)
        let chipShown = chip.waitForExistence(timeout: 20)
        report("\(p)-STATE-FOCUSWARN", "shown", warned && chipShown ? "PASS" : "FAIL",
               "out-of-focus warning \(warned ? "shown: \(warning.label)" : "NOT shown"); No telescope chip \(chipShown ? "shown" : "NOT shown")")
        let title = app.descendants(matching: .any)["focusWarning.title"].firstMatch
        if warned, title.exists {
            // Readable at a glance: the title is drawn at least 20 pt tall.
            report("\(p)-STATE-FOCUSWARN", "large", title.frame.height >= 20 ? "PASS" : "FAIL",
                   "title \(Self.rect(title.frame)) (at least 20 pt tall)")
        }
        inspect("\(p)-STATE-FOCUSWARN", "out-of-focus warning (top) and the No telescope seen chip (bottom)")
        if warned {
            warning.tap(); pause(1.0)
            report("\(p)-STATE-FOCUSWARN", "tap", warning.exists ? "FAIL" : "PASS",
                   warning.exists ? "a tap did not hide the warning" : "a tap hid the warning")
        }
        if chip.exists, app.buttons["suggestion.dismiss"].firstMatch.exists {
            app.buttons["suggestion.dismiss"].firstMatch.tap(); pause(0.8)
        }
    }

    /// Review module from the last-photo thumbnail (only after a photo was taken): the grid, then with two photos or
    /// more the select bar (six buttons at 320 pt), Merge exposures for the two newest photos (preview or refusal,
    /// whichever the photos give) and ⋯ → Merge exposures (experimental)… with its hint line.
    /// LAYOUT_ONLY=review walks only this part (a short run for Review's screens).
    private func walkReview(prefix p: String) {
        let review = app.buttons["shutter.review"].firstMatch
        guard review.exists && review.isEnabled && review.isHittable else {
            skip("\(p)-REVIEW", "no Review thumbnail (no photo taken yet)"); return
        }
        review.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 3) { allow.tap() }
        guard app.buttons["review.close"].waitForExistence(timeout: 15) else {
            report("\(p)-REVIEW", "open", "FAIL", "Review did not open from the thumbnail"); return
        }
        pause(1.5)
        inspect("\(p)-REVIEW", "Review module (grid)", anchor: { $0.id == "review.close" })
        let cell0 = app.buttons["review.cell.0"], cell1 = app.buttons["review.cell.1"]
        if cell0.exists && cell1.exists {
            cell0.press(forDuration: 0.8)
            if app.staticTexts["review.select.count"].waitForExistence(timeout: 4) {
                cell1.tap(); pause(0.6)
                inspect("\(p)-REVIEW-SELECT", "Review select mode, two chosen (bar with Merge)", anchor: { $0.id == "review.select.count" })
                let merge = app.buttons["review.select.merge"].firstMatch
                if merge.exists && merge.isEnabled {
                    merge.tap()
                    // The preview, a refusal or a failure, whichever these two photos give.
                    let start = Date()
                    while Date().timeIntervalSince(start) < 60, app.otherElements["merge.working"].exists
                            || !(app.buttons["merge.save"].exists || app.staticTexts["merge.refused"].exists || app.staticTexts["merge.failed"].exists) {
                        pause(0.5)
                    }
                    let state = app.buttons["merge.save"].exists ? "preview" : app.staticTexts["merge.refused"].exists ? "refused" : "other"
                    inspect("\(p)-REVIEW-MERGE", "Merge exposures (\(state))", anchor: { $0.id == "merge.experimental" })
                    // Back to the grid (the system back button; its first-button position missed it on the iPhone 12).
                    // The test strip's window sits over the top-left corner, over most of the back button (its centre tap
                    // landed on the strip, iPhone 12, 2026-12-26): tap the button's top edge, above the strip.
                    // Build 13 run (iPhone 12, 2026-12-31): the strip covered the whole back button, the edge tap went
                    // to the strip and the walk stopped at review.close: the strip is moved away for the tap now.
                    let back = app.navigationBars.buttons["BackButton"].firstMatch
                    let button = back.exists ? back : app.navigationBars.buttons.firstMatch
                    tapClearOfStrip(button, "Merge exposures back button")
                    if !app.buttons["review.select.done"].waitForExistence(timeout: 3) {
                        // The edge swipe a person uses, slowly.
                        app.coordinate(withNormalizedOffset: CGVector(dx: 0.005, dy: 0.6))
                            .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.6)),
                                   withVelocity: .slow, thenHoldForDuration: 0.1)
                    }
                    if !app.buttons["review.select.done"].waitForExistence(timeout: 4) {
                        let bar = app.navigationBars.buttons.allElementsBoundByIndex.map { "\($0.identifier)/\($0.label)" }
                        report("\(p)-REVIEW-MERGE", "back", "FAIL", "neither the back button nor the edge swipe returned to the grid (bar buttons: \(bar))")
                    }
                    pause(0.8)
                } else { report("\(p)-REVIEW-MERGE", "reach", "FAIL", "Merge not offered for two photos") }
                let done = app.buttons["review.select.done"].firstMatch
                if done.exists { done.tap(); pause(0.6) }
            } else { report("\(p)-REVIEW-SELECT", "open", "FAIL", "a long-press did not start select mode") }
            // ⋯ → Merge exposures (experimental)… : select mode with the hint line over the bar.
            let more = app.buttons["review.more"].firstMatch
            if more.exists && more.isHittable {
                more.tap()
                let item = app.buttons["review.mergeExposures"].firstMatch
                if item.waitForExistence(timeout: 3) {
                    item.tap(); pause(0.8)
                    inspect("\(p)-REVIEW-MERGE-HINT", "Review select mode from ⋯ → Merge exposures (hint line)", anchor: { $0.id == "review.select.count" })
                    let done = app.buttons["review.select.done"].firstMatch
                    if done.exists { done.tap(); pause(0.6) }
                } else {
                    report("\(p)-REVIEW-MERGE-HINT", "reach", "FAIL", "⋯ has no Merge exposures item")
                    app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); pause(0.6)
                }
            }
        } else { skip("\(p)-REVIEW-SELECT", "fewer than two photos in Review") }
        // Only when it is there: tapping a missing button ends the whole test, so the walk's SUMMARY was never printed
        // (build 13 run: "no summary (xcodebuild exit 1)" after REVIEW-MERGE back FAIL).
        let close = app.buttons["review.close"].firstMatch
        if close.waitForExistence(timeout: 3) { tapClearOfStrip(close, "Review close"); pause(0.8) }
        else { report("\(p)-REVIEW", "closed", "FAIL", "Review's close button is gone (still on a page inside Review?)") }
    }

    /// E23 Scope / No scope (Design/Scope-Modes.md): the switch (two parts on the iPad, one button on a phone, at the start
    /// of the second top row at 320 pt), then No scope's Zoom tab (lens buttons, the lens in use, no Fit to eyepiece) and
    /// Focus tab (no scope focus assistant), on the camera phone and on the remote; then back to Scope.
    private func walkNoScope(prefix p: String) {
        let segmentedNo = app.buttons["scopeMode.noScope"].firstMatch
        let compact = app.buttons["scopeMode"].firstMatch
        let modeSwitch = segmentedNo.exists ? segmentedNo : compact
        guard modeSwitch.waitForExistence(timeout: 3), modeSwitch.isHittable else {
            skip("\(p)-STATE-NOSCOPE", "the Scope / No scope switch is not on screen (a camera phone without modes?)")
            return
        }
        closeTransferReminder(p)
        inspect("\(p)-STATE-SCOPE-SWITCH", "top bar with the Scope / No scope switch (\(segmentedNo.exists ? "two parts" : "one button"))")
        if segmentedNo.exists { _ = tapModePart(segmentedNo, prefix: p, "No scope") } else { modeSwitch.tap() }
        pause(2.5)
        closeTransferReminder(p)
        let row = app.segmentRow("panelTabs")
        func tab(_ i: Int) -> Bool {
            let b = row.buttons.element(boundBy: i)
            guard row.exists, b.exists else { return false }
            b.tap(); pause(0.8)
            return true
        }
        if tab(3) {
            let lensLine = app.descendants(matching: .any)["activeLens"].firstMatch
            report("\(p)-STATE-NOSCOPE-ZOOM", "mode", lensLine.waitForExistence(timeout: 4) ? "PASS" : "FAIL",
                   lensLine.exists ? "No scope's Zoom tab shows the lens in use: \(lensLine.label)" : "the switch did not reach No scope (no lens line)")
            let fit = app.buttons["fitToEyepiece"].firstMatch
            report("\(p)-STATE-NOSCOPE-ZOOM", "aids", fit.exists ? "FAIL" : "PASS",
                   fit.exists ? "Fit to eyepiece is shown in No scope" : "Fit to eyepiece hidden in No scope")
            inspect("\(p)-STATE-NOSCOPE-ZOOM", "No scope Zoom tab (lens buttons, lens in use)")
        } else { skip("\(p)-STATE-NOSCOPE-ZOOM", "Zoom tab not on screen") }
        if tab(0) {
            let helper = app.buttons["scopeFocusStart"].firstMatch
            report("\(p)-STATE-NOSCOPE-FOCUS", "aids", helper.exists ? "FAIL" : "PASS",
                   helper.exists ? "the scope focus assistant is shown in No scope" : "scope focus assistant hidden in No scope")
            // Macro (J16) in the assistant's place, and the autofocus range in its More… (J17), at 320 pt in each language.
            let macro = app.buttons["macroButton"].firstMatch
            report("\(p)-STATE-NOSCOPE-FOCUS", "macro", macro.exists && macro.isHittable ? "PASS" : "FAIL",
                   macro.exists ? "the Macro button is on the No scope Focus tab" : "no Macro button on the No scope Focus tab")
            inspect("\(p)-STATE-NOSCOPE-FOCUS", "No scope Focus tab")
            let more = app.buttons["more"].firstMatch
            if more.exists && more.isHittable {
                more.tap()
                if app.buttons["more.done"].waitForExistence(timeout: 3) {
                    pause(0.6)
                    let range = app.descendants(matching: .any)["focusRangePicker"].firstMatch
                    report("\(p)-STATE-NOSCOPE-FOCUS-MORE", "range", range.exists ? "PASS" : "FAIL",
                           range.exists ? "Autofocus range on the No scope Focus More… page" : "no Autofocus range on the No scope Focus More… page")
                    inspect("\(p)-STATE-NOSCOPE-FOCUS-MORE", "No scope Focus More… page (Autofocus range, Macro note)")
                    app.buttons["more.done"].firstMatch.tap(); pause(0.6)
                } else { report("\(p)-STATE-NOSCOPE-FOCUS-MORE", "open", "FAIL", "More… did not open on the No scope Focus tab") }
            } else { skip("\(p)-STATE-NOSCOPE-FOCUS-MORE", "no More… button on the No scope Focus tab") }
        } else { skip("\(p)-STATE-NOSCOPE-FOCUS", "Focus tab not on screen") }
        // Back to Scope: the other part, or the one button again.
        let segmentedScope = app.buttons["scopeMode.scope"].firstMatch
        let back = segmentedScope.exists ? segmentedScope : app.buttons["scopeMode"].firstMatch
        var backReached = true
        if segmentedScope.exists && segmentedScope.isHittable {
            backReached = tapModePart(segmentedScope, prefix: p, "Scope")
            pause(2.5)
        } else if back.exists && back.isHittable { back.tap(); pause(2.5) }
        closeTransferReminder(p)
        let scopeAgain = tab(3) && app.buttons["fitToEyepiece"].firstMatch.waitForExistence(timeout: 4)
        report("\(p)-STATE-NOSCOPE", "back", scopeAgain ? "PASS" : "FAIL",
               scopeAgain ? "back in Scope (Fit to eyepiece shown again)"
                          : "not back in Scope: Fit to eyepiece not shown\(backReached ? "" : " (the Scope part was never selected: the touches did not reach it)")")
        _ = tab(0)
    }

    /// Touches a part of the two-part Scope / No scope switch and waits until it is selected; true when it is. iPad Air
    /// run 2026-12-31 (IOS-REM-STATE-NOSCOPE back FAIL, upright EN and CS): the Scope part's middle (80,29 pt) lay under
    /// the iPad's AssistiveTouch button (its floating circle at the top-left corner, about 10–84 pt): the touch never
    /// reached the app (no "touch trace" line in its log), the next touch (the Zoom tab) only closed the AssistiveTouch
    /// menu, and the screen stayed in No scope. A part not selected after a touch is touched again near its far end
    /// (twice: the first of those may only close a menu the earlier touch opened), each attempt logged.
    private func tapModePart(_ part: XCUIElement, prefix p: String, _ name: String) -> Bool {
        let selected = NSPredicate(format: "isSelected == true")
        let spots: [(String, CGVector)] = [("middle", CGVector(dx: 0.5, dy: 0.5)), ("far end", CGVector(dx: 0.85, dy: 0.5)),
                                           ("far end again", CGVector(dx: 0.85, dy: 0.5))]
        for (i, spot) in spots.enumerated() {
            if i == 0 { part.tap() } else { part.coordinate(withNormalizedOffset: spot.1).tap() }
            if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: part)], timeout: 3) == .completed {
                if i > 0 { print("LAYOUTMATRIX \(p) mode switch: “\(name)” selected after the touch at its \(spot.0) (attempt \(i + 1))") }
                return true
            }
            let f = part.frame
            print("LAYOUTMATRIX \(p) mode switch: “\(name)” not selected 3 s after a touch at its \(spot.0) "
                  + "(part \(Int(f.minX)),\(Int(f.minY)) \(Int(f.width))x\(Int(f.height)) pt): something over it took the touch "
                  + "(AssistiveTouch's button? the app's log line \"accessibility: AssistiveTouch on\" says if it was on)")
        }
        return false
    }

    // MARK: Navigation helpers

    private var transferReminderInspected = false

    /// "Photos are saved on: … – right for …?" (TransferReminder) after a configuration loads with a remote connected: it
    /// lies over the panel's tab bar until OK, so the tab taps after it missed (build 13 device run: "the switch did not
    /// reach No scope", "not back in Scope"). Inspected once per walk (its own entry), then closed with OK.
    private func closeTransferReminder(_ p: String) {
        let reminder = app.descendants(matching: .any)["transferReminder"].firstMatch
        guard reminder.waitForExistence(timeout: 1.5) else { return }
        if !transferReminderInspected {
            transferReminderInspected = true
            inspect("\(p)-STATE-TRANSFER-REMINDER", "Photos are saved on reminder over the panel")
        }
        let ok = reminder.buttons["OK"].exists ? reminder.buttons["OK"].firstMatch : app.buttons["OK"].firstMatch
        if ok.exists { tapClearOfStrip(ok, "transfer reminder OK"); pause(0.8) }
        print("LAYOUTMATRIX transfer reminder closed with OK (\(reminder.exists ? "STILL SHOWN" : "gone"))")
    }

    private func pause(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    private func openMenu() -> Bool {
        let m = app.buttons["menu"].firstMatch
        guard m.exists, m.isHittable else { return false }
        m.tap()
        // Its top row, Grid (About moved into About and diagnostics, build9-fixes).
        return app.menuTopRow.waitForExistence(timeout: 4)
    }

    /// Closes the ⋯ menu (or a submenu) when one is open and waits until it is gone (UserSimulation.swift closeMenu: a
    /// second touch elsewhere when the first did not close it). Was one touch at 2 % down in app.frame (the test strip's
    /// own small window in a UI-test launch, not the screen) and a fixed 0.6 s: on the iPhone 17 Pro and Pro Max
    /// simulators the menu stayed open and every later entry failed or was skipped (2026-12-27). A menu that stays open
    /// is a FAIL line of its own, so the entries after it are not blamed.
    private func dismissMenu() {
        if let why = app.closeMenu() { report("menu", "close", "FAIL", why) }
    }

    @discardableResult
    private func tapButton(_ label: String) -> Bool {
        let b = app.buttons[label].firstMatch
        guard b.waitForExistence(timeout: 2) else { return false }
        b.tap(); pause(0.8); return true
    }

    @discardableResult
    private func tapButton(prefix: String) -> Bool {
        let b = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", prefix)).firstMatch
        guard b.waitForExistence(timeout: 2) else { return false }
        b.tap(); pause(0.8); return true
    }

    /// A Toggle in the ⋯ menu (a switch or a button, depending on the system).
    private func menuToggle(_ label: String) -> Bool {
        guard openMenu() else { return false }
        let s = app.switches[label].firstMatch
        if s.exists { s.tap() } else if app.buttons[label].firstMatch.exists { app.buttons[label].firstMatch.tap() } else {
            dismissMenu(); return false
        }
        pause(0.6); dismissMenu()
        return true
    }

    /// The test strip's frame (UITestSupport.swift: its own window over everything, top left on the iPhone).
    private var stripFrame: CGRect {
        ["diag.mark", "diag.check", "diag.set"].map { app.descendants(matching: .any)[$0].firstMatch }
            .filter { $0.exists }.reduce(CGRect.null) { $0.union($1.frame) }
    }

    /// Types a strip command into diag.set ("strip:away", "strip:home").
    private func stripCommand(_ text: String) {
        let field = app.textFields["diag.set"].firstMatch
        guard field.waitForExistence(timeout: 2) else { print("UISIM LayoutMatrix strip: diag.set not on screen for \(text)"); return }
        field.tap(); field.typeText(text + "\n"); pause(0.6)
    }

    /// Taps `button`, moving the test strip out of the way first when it covers the button: on the iPhone the strip
    /// covers a sheet's Cancel, and the tap on the Send feedback screen's Cancel went to the strip instead (iPhone 12 run
    /// 2026-12-26: the screen stayed open and every later entry was SKIP).
    private func tapClearOfStrip(_ button: XCUIElement, _ name: String) {
        let strip = stripFrame
        if !strip.isNull, button.exists, button.frame.intersects(strip) {
            print("UISIM LayoutMatrix strip: \(name) at \(Int(button.frame.minX)),\(Int(button.frame.minY)) is under the test strip "
                  + "\(Int(strip.minX)),\(Int(strip.minY)) \(Int(strip.width))x\(Int(strip.height)); strip moved away for the tap")
            stripCommand("strip:away")
            button.tap(); pause(0.4)
            stripCommand("strip:home")
        } else {
            button.tap()
        }
        // A system overlay can take the tap too: on the upright iPad Air the AssistiveTouch button floats over the top-left
        // corner, where the Send feedback page's Cancel is; the app saw no touch at all (run B, 2026-12-26). Once more at
        // the button's far end, said in the log; the "closed" check after it still fails if the sheet stays.
        pause(1.5)
        if button.exists && button.isHittable {
            print("UISIM LayoutMatrix tap: \(name) still on screen 1.5 s after the tap (a system overlay over it?); tapped again at its right end")
            button.coordinate(withNormalizedOffset: CGVector(dx: 0.85, dy: 0.5)).tap()
        }
    }

    /// After a sheet is closed: it is gone and the screen's ⋯ button can be tapped again. Otherwise every later entry
    /// would only SKIP ("not on screen"), which reads like a reach gap instead of a stuck sheet.
    /// A point (from the screen's top left) outside `frame`, to close a popover without touching it: above it when
    /// there is room (over the picture), else beside it, else below it.
    static func outside(_ frame: CGRect, screen: CGRect) -> CGVector {
        if frame.minY - screen.minY >= 40 { return CGVector(dx: screen.width / 2, dy: max(20, frame.minY - screen.minY - 20)) }
        if frame.minX - screen.minX >= 16 { return CGVector(dx: (frame.minX - screen.minX) / 2, dy: frame.midY - screen.minY) }
        if screen.maxX - frame.maxX >= 16 { return CGVector(dx: (frame.maxX - screen.minX + screen.width) / 2, dy: frame.midY - screen.minY) }
        return CGVector(dx: screen.width / 2, dy: min(screen.height - 20, frame.maxY - screen.minY + 20))
    }

    private func expectBack(_ entry: String, gone: XCUIElement, _ what: String) {
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: gone.firstMatch)
        let isGone = XCTWaiter.wait(for: [closed], timeout: 4) == .completed
        let menu = app.buttons["menu"].firstMatch
        let back = isGone && menu.exists && menu.isHittable
        report(entry, "closed", back ? "PASS" : "FAIL",
               back ? "\(what) closed, the screen is back" : "\(what) \(isGone ? "closed but the ⋯ button cannot be tapped" : "is still open after closing it")")
    }

    private func closeWithDone() {
        let done = app.navigationBars.buttons[L("Done")].firstMatch
        if done.exists { done.tap() } else { app.swipeDown(velocity: .fast) }
        pause(0.8)
    }

    // MARK: Snapshot and checks

    /// `title` lies wholly inside `row` and is the start of the row's label (its title, the value after it).
    private static func isRowTitle(_ title: Node, inRow row: Node) -> Bool {
        let t = title.label.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty, row.visible.insetBy(dx: -1, dy: -1).contains(title.visible) else { return false }
        return row.label == t || row.label.hasPrefix(t + ",")
    }

    private struct Node {
        let type: XCUIElement.ElementType
        let id: String
        let label: String
        let frame: CGRect
        let parent: Int?
        /// The frame clipped to every scroll view above it (empty: scrolled out of sight).
        let visible: CGRect
        let isScroll: Bool
    }

    private static let checkedTypes: Set<XCUIElement.ElementType> = [.button, .slider, .switch, .toggle, .textField, .secureTextField,
                                                                    .stepper, .menuItem, .link, .staticText, .searchField, .picker]
    private static let scrollTypes: Set<XCUIElement.ElementType> = [.scrollView, .table, .collectionView]
    /// Overlays drawn over the picture (the drift arrow badge "driftArrow", the loupe's position box "Loupe position",
    /// the focus aid…) are single accessibility elements of no control type: XCUITest lists them as `.other` or `.image`.
    /// They were never compared, so the drift arrow badge sat on the loupe's box and its "Loupe 4×" label with every
    /// check PASS (iPhone 12 run 2026-12-26, seen only in the IOS-CAM-STATE-LOUPE screenshot). An overlay here is an
    /// `.other` with an accessibility label (an accessibility element; plain layout containers have none), smaller than
    /// a quarter of the window (backgrounds are not overlays), and not one of `notOverlays`. The badge's own arrow and
    /// text may be listed as its children; parent and child never count as overlapping. Images are not overlays: a
    /// row's or button's icon ("circle.dashed" beside "Peaking", "lightbulb" beside "Idea", "plus" beside "New
    /// framing…") lies inside its text's frame by design (first run 2026-12-26 flagged those 9 times). A scroll view's
    /// own scroll bars ("Vertical scroll bar, 2 pages", in the system's language) are its direct children and are not
    /// overlays either: they lie over the rows' right edge by design (second run 2026-12-26 flagged them on 12 entries).
    /// Elements that are not overlays, by identifier (labels are in the phone's language), each with its reason.
    private static let notOverlays: [String: String] = [
        "picture.visible": "the UI-test marker of the visible picture (UITestSupport.swift): everything is drawn over it",
        "screen.testFrame": "the pinned 320 x 693 pt test frame (ContentView.swift): the screen itself",
        "loupe.picture": "the magnified live picture while the loupe is on (Loupe.swift LoupeTouchSurface): the overlays are drawn over it",
    ]

    private func isOverlay(_ node: Node, parentIsScroll: Bool, window: CGRect) -> Bool {
        guard node.type == .other, !node.label.isEmpty, !parentIsScroll, Self.notOverlays[node.id] == nil else { return false }
        return node.frame.width * node.frame.height < 0.25 * window.width * window.height
    }

    private func flatten(_ s: XCUIElementSnapshot) -> [Node] {
        var out: [Node] = []
        func add(_ e: XCUIElementSnapshot, _ parent: Int?, _ clip: CGRect) {
            let scroll = Self.scrollTypes.contains(e.elementType)
            let vis = e.frame.intersection(clip)
            out.append(Node(type: e.elementType, id: e.identifier, label: e.label, frame: e.frame, parent: parent,
                            visible: vis.isNull ? .zero : vis, isScroll: scroll))
            let me = out.count - 1
            let childClip = scroll ? clip.intersection(e.frame) : clip
            for c in e.children { add(c, me, childClip.isNull ? .zero : childClip) }
        }
        add(s, nil, .infinite)
        return out
    }

    private func isAncestor(_ a: Int, of b: Int, _ n: [Node]) -> Bool {
        var p = n[b].parent
        while let i = p { if i == a { return true }; p = n[i].parent }
        return false
    }

    private func name(_ n: Node) -> String {
        let t = n.id.isEmpty ? "“\(n.label.prefix(40))”" : n.id
        return "\(t) [\(Int(n.frame.minX)),\(Int(n.frame.minY)) \(Int(n.frame.width))x\(Int(n.frame.height))]"
    }

    private func matches(_ n: Node, _ pattern: String) -> Bool {
        if pattern == "*" { return true }
        // An element listed beside its container (texts without an identifier, e.g. the tilt reading's "3° up", the
        // reminder's text and buttons): wholly inside the element with that identifier on this screen.
        if pattern.hasPrefix("inside:") {
            let id = String(pattern.dropFirst("inside:".count))
            return n.id != id && (insideFrames[id].map { $0.insetBy(dx: -1, dy: -1).contains(n.frame) } ?? false)
        }
        if pattern.count > 1, pattern.hasSuffix("*") {
            let p = String(pattern.dropLast())
            return n.id.hasPrefix(p) || n.label.hasPrefix(p)
        }
        return n.id == pattern || n.label == pattern
    }

    /// Screenshot and the four checks for one inventory entry. `anchor` picks an element of a sheet or menu: the checks
    /// then cover only that layer (the screen below it stays in the accessibility tree), bounded by the window.
    /// `wholeLayer`: the layer must show all of itself without scrolling (the "fits" check: no row cut by its scroll
    /// view or beyond the window; the Czech ⋯ menu's "40 %" half below the bottom at 320 pt, build 9 device run).
    private func inspect(_ entry: String, _ what: String, anchor: ((Node) -> Bool)? = nil, wholeLayer: Bool = false) {
        entries += 1
        pause(0.6)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "\(entry)-\(lang)\(env["UISIM_ORIENTATION"].map { "-\($0)" } ?? "")"
        shot.lifetime = .keepAlways
        add(shot)
        guard let snap = try? app.snapshot() else {
            report(entry, "snapshot", "FAIL", "no accessibility snapshot of \(what)"); return
        }
        let n = flatten(snap)
        // The app's windows; the bridge strip's small window (and anything named diag.…) is left out.
        let windows = n.indices.filter { n[$0].type == .window }
        let main = windows.max { n[$0].frame.width * n[$0].frame.height < n[$1].frame.width * n[$1].frame.height }
        let window = main.map { n[$0].frame } ?? snap.frame
        var excluded = Set<Int>()
        for i in n.indices {
            if n[i].id.hasPrefix("diag.") { excluded.insert(i) }
            else if n[i].type == .window, n[i].frame.width * n[i].frame.height < 0.5 * window.width * window.height { excluded.insert(i) }
            else if let p = n[i].parent, excluded.contains(p) { excluded.insert(i) }   // parents come first in the list
        }
        // The layer: the highest ancestor of the anchor that holds none of the screen's own top bar (loupe, menu).
        var scopeRoot: Int? = nil
        if let anchor, let a = n.indices.first(where: { !excluded.contains($0) && anchor(n[$0]) }) {
            var holdsBase = Set<Int>()
            for i in n.indices where n[i].id == "loupe" || n[i].id == "menu" {
                var p: Int? = i
                while let j = p { holdsBase.insert(j); p = n[j].parent }
            }
            var path: [Int] = []; var p: Int? = a
            while let j = p { path.insert(j, at: 0); p = n[j].parent }
            scopeRoot = path.first { !holdsBase.contains($0) }
        } else if anchor != nil {
            report(entry, "layer", "FAIL", "the sheet or menu of \(what) is not in the snapshot")
        }
        let inScope: (Int) -> Bool = { i in
            guard !excluded.contains(i) else { return false }
            guard let r = scopeRoot else { return true }
            return i == r || self.isAncestor(r, of: i, n)
        }
        // Bounds: the pinned test frame for the screen itself, the window for a sheet or menu.
        let pinned = n.first { $0.id == "screen.testFrame" }?.frame
        let bounds = (scopeRoot == nil ? pinned : nil) ?? window
        let overlays = Set(n.indices.filter { i in
            isOverlay(n[i], parentIsScroll: n[i].parent.map { p in n[p].isScroll } ?? false, window: window)
        })
        let shown = n.indices.filter { inScope($0) && (Self.checkedTypes.contains(n[$0].type) || overlays.contains($0))
            && n[$0].visible.width >= 1 && n[$0].visible.height >= 1 && n[$0].visible.intersects(window) }
        let shownOverlays = shown.filter { overlays.contains($0) }

        // overlap
        insideFrames = Dictionary(n.filter { Self.insideContainers.contains($0.id) }.map { ($0.id, $0.frame) },
                                  uniquingKeysWith: { a, _ in a })
        var overlaps: [String] = []
        // The More… card (more.page) slides out over the bottom of the picture (operator 2026-12-29): the picture's
        // overlays and the status strip it covers are drawn under it, not beside it. The panel under it is hidden from
        // accessibility while it is open (ControlPanel.swift), so it never appears here.
        let card = n.indices.first { n[$0].id == "more.page" && inScope($0) }
        let inCard: (Int) -> Bool = { i in card.map { i == $0 || self.isAncestor($0, of: i, n) } ?? false }
        var underCard = 0
        for x in shown.indices { for y in shown.indices where y > x {
            let i = shown[x], j = shown[y]
            let o = n[i].visible.intersection(n[j].visible)
            guard !o.isNull, o.width > 2, o.height > 2 else { continue }
            if isAncestor(i, of: j, n) || isAncestor(j, of: i, n) { continue }
            if inCard(i) != inCard(j) { underCard += 1; continue }
            // A row's own title inside the row's combined element (iOS 26 lists both side by side, not as parent and
            // child: "Every" in "Every, 10 s", "Version" in about.version "Version, 1.1.0"; iPhone 12 run 2026-12-26).
            if Self.isRowTitle(n[i], inRow: n[j]) || Self.isRowTitle(n[j], inRow: n[i]) { continue }
            if allowedOverlaps.contains(where: { (matches(n[i], $0.0) && matches(n[j], $0.1)) || (matches(n[j], $0.0) && matches(n[i], $0.1)) }) { continue }
            overlaps.append("\(name(n[i])) × \(name(n[j]))")
        } }
        report(entry, "overlap", overlaps.isEmpty ? "PASS" : "FAIL",
               overlaps.isEmpty ? "\(shown.count) controls, texts and overlays, none overlap (\(what); overlays: "
                                  + (shownOverlays.isEmpty ? "none" : shownOverlays.map { name(n[$0]) }.joined(separator: ", "))
                                  + (underCard > 0 ? "; \(underCard) pair(s) under the More… card" : "") + ")"
                                : "\(overlaps.count) overlapping: " + overlaps.prefix(12).joined(separator: "; "))

        // bounds
        let limit = bounds.insetBy(dx: -1, dy: -1)
        let outside = shown.filter { !limit.contains(n[$0].visible) }
        report(entry, "bounds", outside.isEmpty ? "PASS" : "FAIL",
               outside.isEmpty ? "all inside \(Int(bounds.width))x\(Int(bounds.height)) pt"
                               : "\(outside.count) outside \(Int(bounds.minX)),\(Int(bounds.minY)) \(Int(bounds.width))x\(Int(bounds.height)): "
                                 + outside.prefix(6).map { name(n[$0]) }.joined(separator: "; "))

        // fits (whole layer on screen, nothing to scroll to)
        if wholeLayer {
            let all = n.indices.filter { inScope($0) && Self.checkedTypes.contains(n[$0].type) && n[$0].frame.height >= 1 && n[$0].frame.width >= 1 }
            let cut = all.filter { n[$0].visible.height < n[$0].frame.height - 1 || !limit.contains(n[$0].frame) }
            report(entry, "fits", cut.isEmpty ? "PASS" : "FAIL",
                   cut.isEmpty ? "all \(all.count) rows wholly on screen, nothing to scroll"
                               : "\(cut.count) of \(all.count) cut or below the fold: " + cut.prefix(6).map { name(n[$0]) }.joined(separator: "; "))
        }

        // scrollbox
        var tiny: [String] = []
        for s in n.indices where inScope(s) && n[s].isScroll && n[s].visible.height >= 1 {
            var top = CGFloat.infinity, bottom = -CGFloat.infinity
            for d in n.indices where d != s && isAncestor(s, of: d, n) && n[d].frame.height > 0 {
                top = min(top, n[d].frame.minY); bottom = max(bottom, n[d].frame.maxY)
            }
            guard bottom > top else { continue }
            let content = max(bottom, n[s].frame.maxY) - min(top, n[s].frame.minY)
            let shownH = n[s].visible.height
            guard shownH < 0.4 * content else { continue }
            // Free height: rows of the bounds that nothing but the live picture covers.
            var spans: [(CGFloat, CGFloat)] = [(n[s].visible.minY, n[s].visible.maxY)]
            for i in shown where !isAncestor(s, of: i, n) && !(n.first { $0.id == "picture.visible" }.map { $0.frame.contains(n[i].visible) } ?? false) {
                spans.append((max(n[i].visible.minY, bounds.minY), min(n[i].visible.maxY, bounds.maxY)))
            }
            spans.sort { $0.0 < $1.0 }
            var covered: CGFloat = 0, end = bounds.minY
            for (a, b) in spans where b > a {
                let from = max(a, end)
                if b > from { covered += b - from; end = b }
            }
            let free = bounds.height - covered
            if free >= 0.4 * bounds.height {
                tiny.append("\(name(n[s])) shows \(Int(shownH)) of \(Int(content)) pt (\(Int(100 * shownH / content)) %) with \(Int(100 * free / bounds.height)) % of the screen free")
            }
        }
        report(entry, "scrollbox", tiny.isEmpty ? "PASS" : "FAIL", tiny.isEmpty ? "no squeezed scroll box" : tiny.joined(separator: "; "))

        // hitsize (HitCheck readback on the screen's diag.state)
        let state = app.descendants(matching: .any)["diag.state"].firstMatch
        if state.exists, let part = state.label.split(separator: ";").first(where: { $0.hasPrefix("hit.small=") }) {
            let v = part.dropFirst("hit.small=".count)
            report(entry, "hitsize", v == "none" ? "PASS" : "WARN", v == "none" ? "no tap area under 44 x 44 pt" : "tap areas under 44 pt: \(v)")
        }
    }

    // MARK: Reporting

    private func report(_ entry: String, _ check: String, _ verdict: String, _ detail: String) {
        counts[verdict, default: 0] += 1
        print("UISIM LayoutMatrix \(entry) \(check) \(verdict) – \(detail)")
        if verdict == "FAIL" { XCTFail("\(entry) \(check): \(detail)") }
    }

    private func skip(_ entry: String, _ why: String) { report(entry, "reach", "SKIP", why) }

    /// "x,y WxH pt", whole points.
    private static func rect(_ r: CGRect) -> String {
        "\(Int(r.minX.rounded())),\(Int(r.minY.rounded())) \(Int(r.width.rounded()))x\(Int(r.height.rounded())) pt"
    }

    private func summary() {
        print("UISIM LayoutMatrix SUMMARY \(role) \(lang) \(env["UISIM_ORIENTATION"] ?? "upright"): \(entries) entries; "
              + "\(counts["PASS"]!) PASS, \(counts["FAIL"]!) FAIL, \(counts["WARN"]!) WARN, \(counts["SKIP"]!) SKIP")
    }
}
