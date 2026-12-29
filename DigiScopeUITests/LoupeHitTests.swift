//
// File: DigiScopeUITests/LoupeHitTests.swift
// Description: Regression test for the field report of 2026-12-15 (iPhone 13): with the loupe on, the camera preview,
//              enlarged 4× by the loupe, lay invisibly over the top bar and the panel and took their taps ("stuck":
//              not even the loupe button reacted). Real taps (XCUIElement.tap goes through the app's hit testing,
//              unlike ControlProbe, which calls the handlers directly and so never saw this). For the loupe at the
//              centre and in each corner: the loupe button turns it off, and the menu, full screen, Setups, every
//              panel tab and the shutter react. Camera role. Runs on the simulator (iPhone 13, 390 pt; iPhone SE,
//              the shortest screen) and, in the device ui suite (Tools/DeviceTests/ui-tests.sh, camera phone), on the
//              iPhone 12 at 320 x 693 pt (Display Zoom, which no simulator offers). Settings are set with
//              -diagPutBackKeys, never as "-cameraLoupe YES": a launch argument outranks the app's own writes.
//              Without the fix it fails on the loupe button, menu, Setups and full screen (checked 2026-12-15).
//              Each control must also be hittable (not covered for VoiceOver): without the preview's accessibilityHidden
//              the iPhone SE run reported the top bar covered, and a Setups tap landed on the loupe button.
//              Prints "UISIM LoupeHit <step> PASS|FAIL – …" lines for the device suite's summary.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-11)
// Created: 2026-12-15
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): ⋯ menu proved open by its first item and always closed (in main-window coordinates),
//               Settings sheet reached through the quick choice's "All settings…", English launch;
//               2026-12-27 (lead-f11abb worker): shutter check sets mode Single first and is guarded by requireMode
//
import XCTest

final class LoupeHitTests: XCTestCase {
    private let app = XCUIApplication()
    /// Loupe areas: centre and the four corners of the picture (x, y as fractions).
    private let areas = [("centre", "0.5000,0.5000"), ("top left", "0.1000,0.1000"), ("top right", "0.9000,0.1000"),
                         ("bottom left", "0.1000,0.9000"), ("bottom right", "0.9000,0.9000")]

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        // Leave no loupe, area, full screen, tab or timer behind for the next test (the simulator gates run in one
        // simulator; the device suite puts back the found state itself).
        let keys = ["absent": ["cameraLoupe", "cameraLoupeArea", "cameraFullScreen", "panelTab", "timerSeconds"]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-isRemoteMode", "NO", "-diagPutBackKeys", json]
        app.launch()
        app.terminate()
    }

    private func launch(area: String, timer: Int = 0) {
        // The screen's choices are saved settings (@AppStorage). Passed as "-cameraLoupe YES" they would sit in the
        // launch-argument domain, which outranks the app's own writes, so a tap on the loupe button could never turn
        // it off (first run of this test, 2026-12-15). -diagPutBackKeys writes them once, as the app's own settings.
        let keys = ["present": ["cameraLoupe": true, "cameraLoupeArea": area, "cameraFullScreen": false,
                                "panelTab": "Focus", "timerSeconds": timer] as [String: Any]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        // English labels whatever the phone's language: the test finds controls by name.
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-isRemoteMode", "NO", "-diagPutBackKeys", json]
        app.launch()
        modeSet = nil
        XCTAssertTrue(app.buttons["Shutter"].waitForExistence(timeout: 20), "camera screen")
    }

    private func state() -> [String: String] {
        let e = app.descendants(matching: .any)["diag.state"].firstMatch
        guard e.exists else { return [:] }
        var out: [String: String] = [:]
        for part in e.label.split(separator: ";") {
            let kv = part.split(separator: "=", maxSplits: 1)
            if kv.count == 2 { out[String(kv[0])] = String(kv[1]) }
        }
        return out
    }

    private func waitState(_ key: String, _ value: String, timeout: TimeInterval = 4) -> Bool {
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            if state()[key] == value { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.2))
        }
        return false
    }

    private func report(_ step: String, _ ok: Bool, _ detail: String) {
        print("UISIM LoupeHit \(step.replacingOccurrences(of: " ", with: "_")) \(ok ? "PASS" : "FAIL") – \(detail)")
        if !ok { print("UISIM LoupeHit screen after the failure:\n\(app.debugDescription)") }
        XCTAssertTrue(ok, "\(step): \(detail)")
    }

    /// Mode set by `setMode` since the last launch; nil after every launch. A check that depends on the shooting mode
    /// reads it through `requireMode`, so it can never again run on whatever mode the previous test left behind
    /// (2026-12-27: RandomSession left Lucky Moon, which starts no countdown, and all 4 shutter checks failed).
    private var modeSet: String?

    /// Sets the shooting mode by tapping its segment on the Shoot tab (as the user would; the mode is camera state,
    /// not a launch setting), logs what was found and done, and checks the screen now shows it.
    private func setMode(_ mode: String, _ step: String) {
        let before = state()["shown.mode"] ?? "?"
        let row = app.segmentRow("panelTabs")
        if row.buttons["Shoot"].waitForExistence(timeout: 3) { row.buttons["Shoot"].tap() }
        let modes = app.allSegmentRows.first { $0.buttons["Burst"].exists }
        if before != mode, let b = modes?.buttons[mode], b.exists { b.tap() }
        let ok = waitState("shown.mode", mode)
        print("UISIM LoupeHit mode \(step.replacingOccurrences(of: " ", with: "_")): found \(before), set \(mode)\(modes == nil ? " (mode row not on screen)" : "")")
        report("\(step) mode \(mode)", ok, "shooting mode \(mode) (was \(before), now \(state()["shown.mode"] ?? "?"))")
        modeSet = ok ? mode : nil
    }

    /// Guard for checks that only hold in one mode: FAILs, with the mode found, when the test did not set it.
    private func requireMode(_ mode: String, _ step: String) -> Bool {
        let ok = modeSet == mode
        if !ok { report("\(step) mode guard", false, "check needs mode \(mode) set by the test; set \(modeSet ?? "none"), screen shows \(state()["shown.mode"] ?? "?")") }
        return ok
    }

    /// Taps a control after logging where it is, so a tap that lands elsewhere can be traced to the layout.
    private func tapLogged(_ e: XCUIElement, _ step: String) {
        print("UISIM LoupeHit tap \(step.replacingOccurrences(of: " ", with: "_")): \(e.label) at \(e.frame) (hittable \(e.isHittable))")
        // Not hittable = covered for accessibility (VoiceOver), and XCUITest then taps another point of the control:
        // the enlarged preview's accessibility frame did that, so a Setups tap hit the loupe button (2026-12-15).
        report("\(step) reachable", e.isHittable, "\(e.label) reachable for VoiceOver and touch (nothing covers it)")
        e.tap()
    }

    func testControlsReactWithLoupeOnEverywhere() {
        for (name, area) in areas {
            // The loupe button itself: it must turn the loupe off (the field report could not).
            launch(area: area)
            report("\(name) loupe on", state()["screen.loupe"] == "true", "loupe on at start (\(state()["screen.loupe"] ?? "?"))")
            tapLogged(app.buttons["loupe"].firstMatch, "\(name) loupe button")
            report("\(name) loupe button", waitState("screen.loupe", "false"), "loupe button turns the loupe off")

            // The others, with the loupe on again.
            launch(area: area)
            tapLogged(app.buttons["menu"].firstMatch, "\(name) menu")
            // The menu's first item proves it opened: the menu grew (field power saver rows, commit 3d966a3) and
            // "Send diagnostics" fell below the fold (build 7 device run 2026-12-25).
            // Its top row is Grid since build9-fixes (About moved into About and diagnostics).
            let menuItem = app.menuTopRow
            report("\(name) menu", menuItem.waitForExistence(timeout: 4), "menu opens (top row Grid)")
            // Always closed, at the top of the main window: an open menu made the next tap (on the Expo tab) choose
            // 15 % in the field power saver rows, and app.coordinate is the test-step strip's window, so the old close
            // tap pressed the strip (build 7 device run 2026-12-25).
            app.closeMenuTap()
            let closed = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: menuItem)],
                                        timeout: 3) == .completed
            report("\(name) menu closed", closed, "menu closes on a touch outside it")

            for tab in ["Expo", "Colour", "Zoom", "Shoot", "Focus"] {
                // Build 7: the panel tabs are a FitSegments row ("panelTabs"), its segments buttons named by label.
                let b = app.segmentRow("panelTabs").buttons[tab].firstMatch
                tapLogged(b, "\(name) tab \(tab)")
                let selected = NSPredicate(format: "isSelected == true")
                let ok = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: b)], timeout: 3) == .completed
                report("\(name) tab \(tab)", ok, "tab \(tab) selected")
            }

            let setups = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings:")).firstMatch
            if setups.exists {
                tapLogged(setups, "\(name) setups")
                // With saved settings the button opens the quick choice; the sheet is its "All settings…".
                let why = app.settingsSheetAfterTap()
                report("\(name) setups", why == nil, "Settings sheet opens\(why.map { ": \($0)" } ?? "")")
                let done = app.navigationBars["Settings"].buttons["Done"].exists ? app.navigationBars["Settings"].buttons["Done"] : app.buttons["Done"].firstMatch
                if why == nil, done.exists { done.tap() }
                if app.buttons["All settings…"].exists { app.closeMenuTap() }
                // The sheet must be gone before the next control is judged: still sliding down, it covered Full screen
                // ("hittable false" 0.7 s after Done, build 10 run 14h, iPhone 12).
                _ = app.navigationBars["Settings"].waitForNonExistence(timeout: 3)
                Thread.sleep(forTimeInterval: 0.5)
            }

            tapLogged(app.buttons["Full screen"].firstMatch, "\(name) full screen")
            report("\(name) full screen", waitState("screen.fullScreen", "true"), "full screen on")
            // Only when it is there: a missing button aborted the whole test (build 7 device run 2026-12-25).
            let leave = app.buttons["Leave full screen"].firstMatch
            if leave.waitForExistence(timeout: 2) { leave.tap() }
            _ = waitState("screen.fullScreen", "false")

            // Shutter: with a 5 s timer a press starts the countdown (a real reaction, no photo needed). Read from the
            // screen's own state (shown.countdown), not the button's text: the countdown is drawn over the photo.
            // Single first: Lucky, Video and the others start no countdown (2026-12-27).
            launch(area: area, timer: 5)
            setMode("Single", "\(name) shutter")
            guard requireMode("Single", "\(name) shutter") else { continue }
            tapLogged(app.buttons["Shutter"].firstMatch, "\(name) shutter")
            let end = Date().addingTimeInterval(3)
            var counting = false
            while Date() < end, !counting {
                if let c = state()["shown.countdown"], c != "none" { counting = true }
                RunLoop.current.run(until: Date().addingTimeInterval(0.2))
            }
            report("\(name) shutter", counting, "shutter press starts the countdown (shown.countdown \(state()["shown.countdown"] ?? "?"))")
        }
    }
}
