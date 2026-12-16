//
// File: DigiScopeUITests/PeakingUserTests.swift
// Description: User simulation for focus peaking (build 3): on the device, a person taps Peaking in the Focus tab,
//              then the crosshair button in full screen, and each tap turns peaking on or off (the button's own
//              on/off value), and the choice is kept over a relaunch. Plain XCUITest only (no app-state snapshot),
//              so it runs in worker-loupe's DigiScopeUITests target as is. The device suite's peaking.sh checks
//              the matching log lines ("peaking on/off (camera phone|remote)") and the per-frame cost.
//              Launch arguments: the camera phone role by default; TEST_RUNNER_PEAKING_ROLE=remote for the remote.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
//

import XCTest

final class PeakingUserTests: XCTestCase {
    private var remote: Bool { ProcessInfo.processInfo.environment["PEAKING_ROLE"] == "remote" }

    private func launch(peaking: Bool?) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-isRemoteMode", remote ? "YES" : "NO", "-diagCapture", "YES",
                               "-panelTab", "Focus", "-cameraFullScreen", "NO", "-remoteFullScreen", "NO"]
        if let peaking { app.launchArguments += ["-focusPeaking", peaking ? "YES" : "NO"] }
        app.launch()
        return app
    }

    private func value(_ e: XCUIElement) -> String { (e.value as? String) ?? "?" }

    func testPeakingButtonTurnsPeakingOnAndOff() {
        let app = launch(peaking: false)
        let button = app.buttons["peakingButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 20), "Peaking button in the Focus tab")
        XCTAssertEqual(value(button), "off")
        button.tap()
        XCTAssertEqual(value(button), "on", "one tap turns peaking on")
        button.tap()
        XCTAssertEqual(value(button), "off", "a second tap turns it off")
        button.tap()
        XCTAssertEqual(value(button), "on")
    }

    func testPeakingInFullScreen() {
        let app = launch(peaking: false)
        let full = app.buttons["Full screen"]
        guard full.waitForExistence(timeout: 20) else { return XCTFail("full screen button") }
        full.tap()
        let button = app.buttons["peakingFullScreenButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 5), "Peaking (crosshair) button in full screen")
        XCTAssertEqual(value(button), "off")
        button.tap()
        XCTAssertEqual(value(button), "on")
        button.tap()
        XCTAssertEqual(value(button), "off")
    }

    /// The choice is the phone's own and survives a relaunch (no launch argument the second time).
    func testPeakingKeptOverRelaunch() {
        var app = launch(peaking: false)
        let button = app.buttons["peakingButton"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
        XCTAssertEqual(value(button), "on")
        app.terminate()
        app = launch(peaking: nil)
        let again = app.buttons["peakingButton"]
        XCTAssertTrue(again.waitForExistence(timeout: 20))
        XCTAssertEqual(value(again), "on", "kept after relaunch")
        again.tap()
        XCTAssertEqual(value(again), "off", "left off afterwards")
    }
}
