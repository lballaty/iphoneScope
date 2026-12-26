//
// File: DigiScopeUITests/LayoutMatrixUITests.swift
// Description: The layout matrix for iPhone and iPad (Design/Layout-Matrix.md, operator 2026-12-25: "I hate to find the
//              same things over and over again"). Walks every screen, card, sheet, menu and notable state the UI tests
//              can reach in one role and language, takes a screenshot of each (XCTAttachment named by the inventory ID,
//              kept in the .xcresult), and checks one accessibility snapshot of the screen:
//                overlap   no two visible controls or texts overlap (ancestor/descendant pairs excepted; frames are
//                          clipped to their scroll views first, so scrolled-away content never counts)
//                bounds    no visible control or text lies outside the window, or outside the pinned 320 x 693 pt test
//                          frame for the camera/remote screen itself (1 pt tolerance)
//                scrollbox no scroll view shows less than 40 % of its content while 40 % or more of the screen height is
//                          free (not covered by anything but the live picture, which may give up room): the iPad More…
//                          page squeezed into a small scrolling box
//                hitsize   HitCheck's tap-area size readback (diag.state "hit.small="): a WARN, not a FAIL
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
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               merge exposures): Review's select bar, Merge exposures and its ⋯ hint (REVIEW-SELECT, REVIEW-MERGE,
//               REVIEW-MERGE-HINT); LAYOUT_ONLY=review walks only Review
//
import XCTest

final class LayoutMatrixUITests: XCTestCase {
    private let app = XCUIApplication()
    private let env = ProcessInfo.processInfo.environment
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private var lang: String { env["LAYOUT_LANG"] == "cs" ? "cs" : "en" }
    private var role = "camera"
    private var counts = ["PASS": 0, "FAIL": 0, "WARN": 0, "SKIP": 0]
    private var entries = 0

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
    ]

    /// Texts the tests look up by what they say, in Czech (DigiScope/Localizable.xcstrings).
    private let czech: [String: String] = [
        "About justScope": "O aplikaci justScope", "Save photos on:": "Ukládat fotky na:", "Exposure warnings": "Upozornění na expozici",
        "Night mode (red)": "Noční režim (červený)", "Done": "Hotovo", "Full screen": "Celá obrazovka",
        "Leave full screen": "Ukončit celou obrazovku", "Repeat": "Opakovat", "Send diagnostics": "Odeslat diagnostiku",
        "Settings:": "Nastavení:", "Settings": "Nastavení", "All settings…": "Všechna nastavení…",
        "Grid": "Mřížka", "Screen and power": "Displej a napájení", "About and diagnostics": "O aplikaci a diagnostika",
        "Field power saver": "Úspora energie v terénu", "View the log": "Zobrazit protokol",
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
        walk(prefix: "IOS-REM")
        summary()
    }

    // MARK: Launch

    private var pinnedSize: String? {
        if let f = env["LAYOUT_FRAME"] { return f == "window" ? nil : f }
        return !isPad && UIScreen.main.bounds.width > 320.5 ? "320x693" : nil
    }

    private func launch(remote: Bool) {
        let keys = ["present": ["panelTab": "Focus", "cameraLoupe": false, "remoteLoupe": false, "cameraFullScreen": false,
                                "remoteFullScreen": false, "exposureWarnings": false] as [String: Any]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-diagPutBackKeys", json,
                               "-isRemoteMode", remote ? "YES" : "NO"]
        app.launchArguments += lang == "cs" ? ["-AppleLanguages", "(cs)", "-AppleLocale", "cs_CZ"]
                                            : ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        if let size = pinnedSize { app.launchArguments += ["-diagScreenFrame", size] }
        if remote && env["UISIM_FAKE_CAMERA"] == "1" { app.launchArguments += ["-diagFakeRemote", "YES"] }
        app.launch()
        let ready = remote ? app.segmentRow("panelTabs").waitForExistence(timeout: 45)
                           : app.buttons["menu"].waitForExistence(timeout: 20)
        report("launch", "screen", ready ? "PASS" : "FAIL",
               "\(role) screen ready (\(lang), \(pinnedSize.map { "pinned \($0) pt" } ?? "full window"), \(isPad ? "iPad" : "iPhone"))")
        pause(2)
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
                more.tap()
                if app.buttons["more.done"].waitForExistence(timeout: 3) {
                    inspect("\(p)-TAB-\(tab)-MORE", "\(tab.capitalized) More… page")
                    app.buttons["more.done"].firstMatch.tap(); pause(0.6)
                } else { report("\(p)-TAB-\(tab)-MORE", "open", "FAIL", "More… did not open its page") }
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
        for (key, group, row) in [("SCREEN", "Screen and power", "Field power saver"),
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
            } else { report("\(p)-SHEET-ABOUT", "open", "FAIL", "About did not open") }
        } else { dismissMenu(); skip("\(p)-SHEET-ABOUT", "About not in the menu") }

        if openMenu(), tapButton(prefix: L("Save photos on:")) {
            if app.navigationBars.firstMatch.waitForExistence(timeout: 4) {
                inspect("\(p)-SHEET-DESTINATION", "Save photos on sheet", anchor: { $0.type == .navigationBar })
                closeWithDone()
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

        walkReview(prefix: p)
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
                    let back = app.navigationBars.buttons["BackButton"].firstMatch
                    let button = back.exists ? back : app.navigationBars.buttons.firstMatch
                    button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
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
        app.buttons["review.close"].firstMatch.tap(); pause(0.8)
    }

    // MARK: Navigation helpers

    private func pause(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    private func openMenu() -> Bool {
        let m = app.buttons["menu"].firstMatch
        guard m.exists, m.isHittable else { return false }
        m.tap()
        // Its top row, Grid (About moved into About and diagnostics, build9-fixes).
        return app.menuTopRow.waitForExistence(timeout: 4)
    }

    private func dismissMenu() {
        // Open when any of its rows shows (the top level or a submenu).
        if app.menuTopRow.exists || app.buttons[L("Send diagnostics")].exists || app.buttons[L("Field power saver")].exists {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap(); pause(0.6)
        }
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
        let shown = n.indices.filter { inScope($0) && Self.checkedTypes.contains(n[$0].type)
            && n[$0].visible.width >= 1 && n[$0].visible.height >= 1 && n[$0].visible.intersects(window) }

        // overlap
        var overlaps: [String] = []
        for x in shown.indices { for y in shown.indices where y > x {
            let i = shown[x], j = shown[y]
            let o = n[i].visible.intersection(n[j].visible)
            guard !o.isNull, o.width > 2, o.height > 2 else { continue }
            if isAncestor(i, of: j, n) || isAncestor(j, of: i, n) { continue }
            // A row's own title inside the row's combined element (iOS 26 lists both side by side, not as parent and
            // child: "Every" in "Every, 10 s", "Version" in about.version "Version, 1.1.0"; iPhone 12 run 2026-12-26).
            if Self.isRowTitle(n[i], inRow: n[j]) || Self.isRowTitle(n[j], inRow: n[i]) { continue }
            if allowedOverlaps.contains(where: { (matches(n[i], $0.0) && matches(n[j], $0.1)) || (matches(n[j], $0.0) && matches(n[i], $0.1)) }) { continue }
            overlaps.append("\(name(n[i])) × \(name(n[j]))")
        } }
        report(entry, "overlap", overlaps.isEmpty ? "PASS" : "FAIL",
               overlaps.isEmpty ? "\(shown.count) controls and texts, none overlap (\(what))"
                                : "\(overlaps.count) overlapping: " + overlaps.prefix(6).joined(separator: "; "))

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

    private func summary() {
        print("UISIM LayoutMatrix SUMMARY \(role) \(lang) \(env["UISIM_ORIENTATION"] ?? "upright"): \(entries) entries; "
              + "\(counts["PASS"]!) PASS, \(counts["FAIL"]!) FAIL, \(counts["WARN"]!) WARN, \(counts["SKIP"]!) SKIP")
    }
}
