//
// File: DigiScopeUITests/QuickSettingsUserTests.swift
// Description: The Settings button's quick choice with real touches (operator 2026-12-19: "the all settings choice
//              doesn't work did you test the entire menu and the entire UI?"). Every item of the menu is used: a
//              configuration from the list loads (the button's state says so), "All settings…" opens the Settings
//              screen, a pin set there puts that configuration first in the menu, and unpinning puts the order back.
//              Uses the sample lists (-diagSetupsTest sample), which replace the saved lists: run only inside the
//              device suite's settings backup and put-back (Tools/DeviceTests/setups.sh, part "ui").
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
//

import XCTest

final class QuickSettingsUserTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    /// The hidden UI-test state ("key=value;…").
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

    private var settingsButton: XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings:")).firstMatch
    }

    /// Opens the quick choice and returns its configuration items in order (the menu stays open).
    private func openMenu(_ why: String) -> [String] {
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 20), "Settings button (\(why))")
        settingsButton.tap()
        let all = app.buttons["All settings…"]
        XCTAssertTrue(all.waitForExistence(timeout: 4), "the menu opens with “All settings…” (\(why))")
        let names = ["Birds, bright day", "Moon 1/500 ISO 50 manual focus at infinity", "Dusk"]
        let shown = names.compactMap { n -> (String, CGFloat)? in
            let b = app.buttons[n].firstMatch
            return b.exists ? (n, b.frame.minY) : nil
        }
        return shown.sorted { $0.1 < $1.1 }.map(\.0)
    }

    private func waitForState(_ key: String, _ value: String, _ seconds: Double = 6) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if state()[key] == value { return true }
            Thread.sleep(forTimeInterval: 0.3)
        }
        return false
    }

    func testEveryItemOfTheQuickChoiceOnTheCameraPhone() {
        app.launchArguments = ["-isRemoteMode", "NO", "-diagCapture", "YES", "-diagUITest", "YES",
                               "-diagSetupsTest", "sample", "-cameraFullScreen", "NO", "-cameraScreenDark", "NO"]
        app.launch()
        XCTAssertTrue(app.otherElements["picture.visible"].waitForExistence(timeout: 30), "the live picture")
        sleep(3)

        // 1. A configuration from the menu loads.
        var items = openMenu("first look")
        XCTAssertEqual(items.count, 3, "all three sample configurations listed: \(items)")
        app.buttons["Dusk"].firstMatch.tap()
        XCTAssertTrue(waitForState("shown.config", "Dusk"), "choosing Dusk loads it (config \(state()["shown.config"] ?? "?"))")
        XCTAssertFalse(app.buttons["All settings…"].exists, "the menu closed after the choice")

        // 2. "All settings…" opens the Settings screen.
        _ = openMenu("All settings")
        app.buttons["All settings…"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "“All settings…” opens the Settings screen")

        // 3. A pin set there leads the menu.
        let pin = app.buttons["pin.Moon 1/500 ISO 50 manual focus at infinity"]
        // The configurations are below the framings: scroll until the row is on screen (rows off screen don't exist).
        for _ in 0..<6 where !(pin.exists && pin.isHittable) { app.swipeUp() }
        XCTAssertTrue(pin.waitForExistence(timeout: 5), "pin beside the configuration")
        pin.tap()
        sleep(1)
        app.navigationBars["Settings"].buttons["Done"].tap()
        sleep(1)
        items = openMenu("after pinning")
        XCTAssertEqual(items.first, "Moon 1/500 ISO 50 manual focus at infinity", "the pinned one comes first: \(items)")
        XCTAssertEqual(items.dropFirst().first, "Dusk", "then the most recently loaded: \(items)")

        // 4. Unpin again (from the Settings screen, through the menu's All settings…).
        app.buttons["All settings…"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "Settings screen again")
        for _ in 0..<6 where !(pin.exists && pin.isHittable) { app.swipeUp() }
        pin.tap()
        sleep(1)
        app.navigationBars["Settings"].buttons["Done"].tap()
        sleep(1)
        items = openMenu("after unpinning")
        XCTAssertEqual(items.first, "Dusk", "unpinned: the most recently loaded first again: \(items)")
        // Close the menu without choosing (a tap outside it).
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
    }

    /// The person's own saved lists as they are (no sample): every item of the Settings menu in turn, then the ⋯ menu.
    /// Loading changes the camera's settings: run only inside the device suite's backup and put-back.
    func testEveryItemOnTheOwnListsAndTheMoreMenu() {
        app.launchArguments = ["-isRemoteMode", "NO", "-diagCapture", "YES", "-diagUITest", "YES",
                               "-cameraFullScreen", "NO", "-cameraScreenDark", "NO"]
        app.launch()
        XCTAssertTrue(app.otherElements["picture.visible"].waitForExistence(timeout: 30), "the live picture")
        sleep(3)
        XCTAssertTrue(settingsButton.waitForExistence(timeout: 10), "Settings button")
        settingsButton.tap()
        let all = app.buttons["All settings…"]
        XCTAssertTrue(all.waitForExistence(timeout: 4), "the menu opens with All settings…")
        // Every configuration item, by name, as the app says the menu lists them.
        let names = (state()["shown.quick"] ?? "").split(separator: "|").map(String.init)
        print("QUICK menu items: \(names)")
        XCTAssertFalse(names.isEmpty, "the app lists the quick choice")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.97)).tap()
        sleep(1)
        for name in names {
            settingsButton.tap()
            let item = app.buttons[name].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 4), "menu item \(name)")
            // As a person does: look at the menu for a moment before choosing (operator 2026-12-19: no choice worked
            // by hand, while immediate taps did).
            Thread.sleep(forTimeInterval: 3)
            item.press(forDuration: 0.25)  // a finger's length, not XCUITest's 0.06 s tap
            XCTAssertTrue(waitForState("shown.config", name, 8), "choosing \(name) loads it (config \(state()["shown.config"] ?? "?"))")
            sleep(2)
        }
        settingsButton.tap()
        XCTAssertTrue(all.waitForExistence(timeout: 4), "menu again")
        Thread.sleep(forTimeInterval: 3)
        all.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5), "All settings… opens the Settings screen")
        app.navigationBars["Settings"].buttons["Done"].tap()
        sleep(1)
        // The ⋯ menu: Grid on and off.
        let menu = app.buttons["menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 4), "⋯ menu")
        menu.tap()
        let grid = app.switches["Grid"].exists ? app.switches["Grid"] : app.buttons["Grid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 4), "Grid in the ⋯ menu")
        grid.tap()
        sleep(1)
        menu.tap()
        XCTAssertTrue(grid.waitForExistence(timeout: 4), "Grid again")
        grid.tap()
        sleep(1)
    }
}
