//
// File: DigiScopeUITests/FieldPowerSaverTests.swift
// Description: Direct camera controls and automatic power saving at the battery threshold.
//

import XCTest
import UIKit

final class FieldPowerSaverTests: XCTestCase {
    private let app = XCUIApplication()
    private var indicator: XCUIElement {
        app.descendants(matching: .any)["fieldPowerSaver.active"].firstMatch
    }

    override func setUp() {
        continueAfterFailure = false
    }

    func testDirectCameraToggleKeepsTheCameraControlsAvailable() throws {
        try launch(battery: 45, threshold: 0)
        XCTAssertFalse(indicator.exists)
        togglePowerSaver()
        XCTAssertTrue(indicator.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["menu"].firstMatch.isHittable)
        togglePowerSaver()
        XCTAssertTrue(indicator.waitForNonExistence(timeout: 5))
    }

    func testPowerSaverActivatesAtTheThresholdAndAllowsManualOverride() throws {
        try launch(battery: 20, threshold: 20)
        XCTAssertTrue(indicator.waitForExistence(timeout: 5))
        togglePowerSaver()
        XCTAssertTrue(indicator.waitForNonExistence(timeout: 5))
    }

    func testPowerSaverStaysOffAboveTheThreshold() throws {
        try launch(battery: 21, threshold: 20)
        XCTAssertFalse(indicator.exists)
    }

    private func launch(battery: Int, threshold: Int) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "An iPad is always the remote")
        app.launchArguments = ["-diagCapture", "YES", "-diagFakeBattery", String(battery), "-isRemoteMode", "NO",
                               "-fieldPowerThreshold", String(threshold), "-cameraScreenDark", "NO"]
        app.launch()
        XCTAssertTrue(app.buttons["menu"].firstMatch.waitForExistence(timeout: 12))
    }

    private func togglePowerSaver() {
        app.buttons["menu"].firstMatch.tap()
        // Behind ⋯ → Screen and power since build9-fixes.
        let control = app.menuRow("Field power saver", timeout: 5)
        XCTAssertNotNil(control, "Field power saver in ⋯ → Screen and power")
        control?.tap()
    }
}
