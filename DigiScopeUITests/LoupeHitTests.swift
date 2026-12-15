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
//              Prints "UISIM LoupeHit <step> PASS|FAIL – …" lines for the device suite's summary.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-11)
// Created: 2026-12-15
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

    override func tearDown() { app.terminate() }

    private func launch(area: String, timer: Int = 0) {
        // The screen's choices are saved settings (@AppStorage). Passed as "-cameraLoupe YES" they would sit in the
        // launch-argument domain, which outranks the app's own writes, so a tap on the loupe button could never turn
        // it off (first run of this test, 2026-12-15). -diagPutBackKeys writes them once, as the app's own settings.
        let keys = ["present": ["cameraLoupe": true, "cameraLoupeArea": area, "cameraFullScreen": false,
                                "panelTab": "Focus", "timerSeconds": timer] as [String: Any]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-AppleLocale", "en_US", "-isRemoteMode", "NO",
                               "-diagPutBackKeys", json]
        app.launch()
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
        XCTAssertTrue(ok, "\(step): \(detail)")
    }

    func testControlsReactWithLoupeOnEverywhere() {
        for (name, area) in areas {
            // The loupe button itself: it must turn the loupe off (the field report could not).
            launch(area: area)
            report("\(name) loupe on", state()["screen.loupe"] == "true", "loupe on at start (\(state()["screen.loupe"] ?? "?"))")
            app.buttons["loupe"].firstMatch.tap()
            report("\(name) loupe button", waitState("screen.loupe", "false"), "loupe button turns the loupe off")

            // The others, with the loupe on again.
            launch(area: area)
            app.buttons["menu"].firstMatch.tap()
            let menuItem = app.buttons["Send diagnostics"].firstMatch
            report("\(name) menu", menuItem.waitForExistence(timeout: 4), "menu opens")
            if menuItem.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.02)).tap() }

            for tab in ["Expo", "Colour", "Zoom", "Shoot", "Focus"] {
                // Build 7: the panel tabs are a FitSegments row ("panelTabs"), its segments buttons named by label.
                let b = app.segmentRow("panelTabs").buttons[tab].firstMatch
                b.tap()
                let selected = NSPredicate(format: "isSelected == true")
                let ok = XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: selected, object: b)], timeout: 3) == .completed
                report("\(name) tab \(tab)", ok, "tab \(tab) selected")
            }

            let setups = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Setups")).firstMatch
            if setups.exists {
                setups.tap()
                let open = app.navigationBars["Setups"].waitForExistence(timeout: 4)
                report("\(name) setups", open, "Setups sheet opens")
                if open { app.buttons["Done"].firstMatch.tap() }
            }

            app.buttons["Full screen"].firstMatch.tap()
            report("\(name) full screen", waitState("screen.fullScreen", "true"), "full screen on")
            app.buttons["Leave full screen"].firstMatch.tap()
            _ = waitState("screen.fullScreen", "false")

            // Shutter: with a 5 s timer a press starts the countdown (a real reaction, no photo needed). Read from the
            // screen's own state (shown.countdown), not the button's text: the countdown is drawn over the photo.
            launch(area: area, timer: 5)
            app.buttons["Shutter"].firstMatch.tap()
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
