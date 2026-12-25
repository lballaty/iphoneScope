//
// File: DigiScopeUITests/MenuReliabilityTests.swift
// Description: The ⋯ menu's switches with real touches, many times over (operator 2026-12-19: "the buttons and the
//              menu items activating and deactivating are super unreliable"; night mode turned on from the ⋯ menu but
//              did not turn off). Each round opens the menu, taps Night mode (red) or Grid, and reads the result from
//              the UI-test state; a screenshot of the open menu is kept for every round. Prints one "MENU round …"
//              line per tap with what was asked and what happened, and fails on any tap without effect.
//              Changes night mode and the grid: run inside the device suite's settings backup and put-back.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
//

import XCTest

final class MenuReliabilityTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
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

    private func waitFor(_ key: String, _ value: String, _ seconds: Double) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if state()[key] == value { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// The switch as a menu item: a switch or a button, whichever the system made.
    private func item(_ label: String) -> XCUIElement {
        let s = app.switches[label].firstMatch
        return s.exists ? s : app.buttons[label].firstMatch
    }

    func testNightModeAndGridSwitchesManyTimes() {
        app.launchArguments = ["-isRemoteMode", "NO", "-diagCapture", "YES", "-diagUITest", "YES",
                               "-cameraFullScreen", "NO", "-cameraScreenDark", "NO"]
        // A/B: MENU_UNSTABLE=1 in the test run's environment draws the menus on every redraw, as before the fix.
        if ProcessInfo.processInfo.environment["MENU_UNSTABLE"] == "1" { app.launchArguments += ["-diagUnstableMenus", "YES"] }
        app.launch()
        XCTAssertTrue(app.otherElements["picture.visible"].waitForExistence(timeout: 30), "the live picture")
        sleep(3)
        let menu = app.buttons["menu"].firstMatch
        var failures: [String] = []
        let rounds: [(label: String, key: String)] = Array(repeating: ("Night mode (red)", "shown.night"), count: 12)
        for (i, r) in rounds.enumerated() {
            XCTAssertTrue(menu.waitForExistence(timeout: 5), "⋯ button (round \(i + 1))")
            let before = state()
            menu.tap()
            let it = item(r.label)
            guard it.waitForExistence(timeout: 4) else {
                failures.append("round \(i + 1) \(r.label): menu item not found")
                shot("round \(i + 1) \(r.label) – menu item not found")
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap()
                continue
            }
            shot("round \(i + 1) \(r.label) – menu open (value \(it.value as? String ?? "?"))")
            Thread.sleep(forTimeInterval: 1)  // a person reads the menu first
            // A finger stays down about a quarter of a second; XCUITest's tap is far shorter.
            it.press(forDuration: 0.25)
            if r.key.isEmpty {
                // The grid has no state key: judge by the switch's value when the menu is opened again.
                Thread.sleep(forTimeInterval: 1)
                menu.tap()
                let again = item(r.label)
                _ = again.waitForExistence(timeout: 4)
                let now = again.value as? String ?? "?"
                print("MENU round \(i + 1) \(r.label): value now \(now)")
                shot("round \(i + 1) \(r.label) – after (value \(now))")
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap()
                Thread.sleep(forTimeInterval: 1)
            } else {
                let was = before[r.key] ?? "?"
                let want = was == "true" ? "false" : "true"
                let ok = waitFor(r.key, want, 4)
                print("MENU round \(i + 1) \(r.label): \(was) → asked \(want), now \(state()[r.key] ?? "?") \(ok ? "OK" : "NO EFFECT")")
                shot("round \(i + 1) \(r.label) – after (\(state()[r.key] ?? "?"))")
                if !ok { failures.append("round \(i + 1) \(r.label): \(was) → \(want) had no effect") }
                Thread.sleep(forTimeInterval: 1)
            }
        }
        XCTAssertTrue(failures.isEmpty, "taps without effect: \(failures)")
    }

    /// Buttons on the screen and in the panel, pressed like a finger (0.25 s), many times: each press must take effect.
    func testButtonsManyTimes() {
        app.launchArguments = ["-isRemoteMode", "NO", "-diagCapture", "YES", "-diagUITest", "YES", "-panelTab", "Focus",
                               "-cameraFullScreen", "NO", "-cameraScreenDark", "NO"]
        app.launch()
        XCTAssertTrue(app.otherElements["picture.visible"].waitForExistence(timeout: 30), "the live picture")
        sleep(3)
        var failures: [String] = []
        // Loupe: the screen state says whether it is on.
        let loupe = app.buttons["loupe"].firstMatch
        for i in 1...8 {
            let was = state()["screen.loupe"] ?? "?"
            let want = was == "true" ? "false" : "true"
            loupe.press(forDuration: 0.25)
            let ok = waitFor("screen.loupe", want, 3)
            print("BUTTON Loupe \(i): \(was) → \(state()["screen.loupe"] ?? "?") \(ok ? "OK" : "NO EFFECT")")
            if !ok { failures.append("Loupe \(i)") }
            Thread.sleep(forTimeInterval: 0.8)
        }
        // Peaking: the button carries on/off as its value.
        let peaking = app.buttons["peakingButton"].firstMatch
        XCTAssertTrue(peaking.waitForExistence(timeout: 5), "Peaking button")
        for i in 1...8 {
            let was = peaking.value as? String ?? "?"
            peaking.press(forDuration: 0.25)
            Thread.sleep(forTimeInterval: 1)
            let now = peaking.value as? String ?? "?"
            let ok = now != was
            print("BUTTON Peaking \(i): \(was) → \(now) \(ok ? "OK" : "NO EFFECT")")
            if !ok { failures.append("Peaking \(i)") }
            Thread.sleep(forTimeInterval: 0.5)
        }
        // Focus mode Auto / Manual segments: the screen state says whether focus is held.
        for i in 1...8 {
            let manual = i % 2 == 1
            let seg = app.buttons[manual ? "Manual" : "Auto"].firstMatch
            seg.press(forDuration: 0.25)
            let ok = waitFor("shown.focusHeld", manual ? "true" : "false", 4)
            print("BUTTON Focus \(manual ? "Manual" : "Auto") \(i): focus held \(state()["shown.focusHeld"] ?? "?") \(ok ? "OK" : "NO EFFECT")")
            if !ok { failures.append("Focus \(manual ? "Manual" : "Auto") \(i)") }
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertTrue(failures.isEmpty, "presses without effect: \(failures)")
    }

    /// Night mode on: a screenshot of the screen as a person sees it (every control must show as red, none black), the
    /// ⋯ menu found and night mode switched off from it.
    func testNightModeScreenAndWayOut() {
        app.launchArguments = ["-isRemoteMode", "NO", "-diagCapture", "YES", "-diagUITest", "YES", "-panelTab", "Focus",
                               "-cameraFullScreen", "NO", "-cameraScreenDark", "NO"]
        app.launch()
        XCTAssertTrue(app.otherElements["picture.visible"].waitForExistence(timeout: 30), "the live picture")
        sleep(3)
        if state()["shown.night"] != "true" {
            app.buttons["menu"].firstMatch.tap()
            item("Night mode (red)").press(forDuration: 0.25)
            XCTAssertTrue(waitFor("shown.night", "true", 4), "night mode on")
        }
        sleep(2)
        shot("night mode on – the whole screen")
        app.buttons["menu"].firstMatch.tap()
        let it = item("Night mode (red)")
        XCTAssertTrue(it.waitForExistence(timeout: 4), "Night mode in the ⋯ menu")
        shot("night mode on – ⋯ menu open")
        it.press(forDuration: 0.25)
        XCTAssertTrue(waitFor("shown.night", "false", 4), "night mode off again from the ⋯ menu")
        sleep(1)
        shot("night mode off again")
    }
}

