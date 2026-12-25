//
// File: DigiScopeUITests/LocationSettingTests.swift
// Description: Simulator UI tests of "Record location and direction" in the Setups sheet (CaptureGeo): off by
//              default, turning it on asks iOS's location question on the camera phone (answered by the test
//              through the system alert), the status line under it, independence from "Record setup in photos",
//              and the switch shown on the remote through the sample camera. Run on a disposable simulator whose
//              location permission is reset first (Tools/DeviceTests/capture-location-simulators.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-13-worker-d03fd7-02)
// Created: 2026-12-13
//

#if targetEnvironment(simulator)
import XCTest

final class LocationSettingTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        app.terminate()
    }

    private func launch(remote: Bool) {
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES",
                               "-isRemoteMode", remote ? "YES" : "NO", "-panelTab", "Colour",
                               "-colourView", "Picture", "-cameraScreenDark", "NO"]
        if remote { app.launchArguments += ["-diagFakeRemote", "YES"] }
        app.launch()
    }

    private func openSetups() {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings:")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 15))
        button.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) not found")
    }

    private func isOn(_ toggle: XCUIElement) -> Bool { (toggle.value as? String) == "1" }

    /// Taps the switch itself (its right end), not the row's label.
    private func flip(_ toggle: XCUIElement) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
    }

    func testCameraPhoneLocationSwitchAsksOnceAndStaysIndependent() {
        launch(remote: false)
        openSetups()
        let location = app.switches["Record location and direction"]
        reveal(location)
        XCTAssertFalse(isOn(location), "off by default")
        let setup = app.switches["Record setup in photos"]
        reveal(setup)
        let setupWasOn = isOn(setup)

        // Turning it on asks iOS's question on this phone; answer it.
        reveal(location)
        flip(location)
        let allow = springboard.buttons["Allow While Using App"]
        XCTAssertTrue(allow.waitForExistence(timeout: 10), "iOS asked for location permission")
        allow.tap()
        XCTAssertTrue(isOn(location))
        let status = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@",
                                                         "Recording location", "Waiting for a position")).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "status line under the switch")

        // Independent of the setup record: turning that off leaves location on, and back.
        reveal(setup)
        flip(setup)
        XCTAssertNotEqual(isOn(setup), setupWasOn)
        reveal(location)
        XCTAssertTrue(isOn(location), "location stays on when the setup record changes")
        reveal(setup)
        flip(setup)
        XCTAssertEqual(isOn(setup), setupWasOn)

        // Kept across a relaunch, without asking again.
        app.terminate()
        launch(remote: false)
        openSetups()
        reveal(location)
        XCTAssertTrue(isOn(location), "saved across a relaunch")
        XCTAssertFalse(springboard.buttons["Allow While Using App"].waitForExistence(timeout: 2), "not asked again")

        // Put back: off.
        flip(location)
        XCTAssertFalse(isOn(location))
    }

    func testRemoteShowsLocationSwitch() {
        launch(remote: true)
        openSetups()
        let location = app.switches["Record location and direction"]
        reveal(location)
        XCTAssertTrue(location.exists, "the remote shows the camera phone's location switch")
        XCTAssertTrue(app.switches["Record setup in photos"].exists)
    }

    /// Remote role (the only role on iPad): the switch is sent to the camera (here the diagnostics sample camera
    /// on this device) and its state and status line come back over the bridge; then it is put back off.
    func testRemoteLocationSwitchRoundTrip() {
        launch(remote: true)
        openSetups()
        let location = app.switches["Record location and direction"]
        reveal(location)
        XCTAssertFalse(isOn(location), "off by default")
        flip(location)
        // The sample camera runs on this device, so iOS may ask here; a real camera phone asks on itself.
        let allow = springboard.buttons["Allow While Using App"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }
        let on = NSPredicate(format: "value == '1'")
        expectation(for: on, evaluatedWith: location)
        waitForExpectations(timeout: 10)
        let status = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@ OR label BEGINSWITH %@",
                                                         "Recording location", "Waiting for a position", "Waiting for location")).firstMatch
        XCTAssertTrue(status.waitForExistence(timeout: 10), "the camera's status line reached the remote")
        XCTAssertTrue(app.switches["Record setup in photos"].exists, "setup switch still there and separate")
        flip(location)
        expectation(for: NSPredicate(format: "value == '0'"), evaluatedWith: location)
        waitForExpectations(timeout: 10)
    }
}
#endif
