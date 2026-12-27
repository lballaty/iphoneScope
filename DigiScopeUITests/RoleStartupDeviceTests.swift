//
// File: DigiScopeUITests/RoleStartupDeviceTests.swift
// Description: Device UI tests (iPhone only) for the role switch and the "When justScope starts" setting (StartupRole.swift,
//              operator 2026-12-27: "super poor ui design and needs to be fixed in the release we are giving to testers").
//                - testRoleSwitchBothWays: camera → ⋯ top level "Use this phone as remote" → the remote's waiting screen,
//                  then its "Use this phone as camera instead" → the camera screen again.
//                - testStartupProcedures: Ask each time shows the start screen and both choices open their role; Use my
//                  default opens the chosen default (Remote, then Camera); Use the last one reopens the role last used.
//                  Launched without -isRemoteMode, so the setting decides; the procedure itself comes from the launch.
//                - testChooseDefaultInSettings: Settings → This iPhone → When justScope starts → Use my default, Default
//                  role → Remote, as a person sets it; the next plain launch opens as remote; then Camera again.
//              Run by Tools/DeviceTests/rolestartup.sh inside a run's settings backup and restore (the keys these tests
//              write are removed at the put-back).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 10 final pass)
// Created: 2026-12-27
//

#if !targetEnvironment(simulator)
import XCTest
import UIKit

final class RoleStartupDeviceTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        let ok = (testRun?.failureCount ?? 1) == 0 && (testRun?.unexpectedExceptionCount ?? 1) == 0
        print("ROLESTARTUP \(name) \(ok ? "PASS" : "FAIL")")
        app.terminate()
    }

    private static let base = ["-diagCapture", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    /// Launches without -isRemoteMode, so the start-up procedure decides; `extra` sets it for this launch only.
    private func launch(_ extra: [String]) throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "An iPad is always the remote")
        app.terminate()
        app.launchArguments = Self.base + extra
        app.launch()
    }

    /// The camera screen: its ⋯ menu offers "Use this phone as remote" on the top level.
    private func isCamera(_ timeout: TimeInterval = 15) -> Bool {
        guard app.buttons["Shutter"].firstMatch.waitForExistence(timeout: timeout) else { return false }
        app.buttons["menu"].firstMatch.tap()
        let row = app.buttons["menu.switchRole"].firstMatch
        let ok = row.waitForExistence(timeout: 5) && row.label == "Use this phone as remote"
        app.closeMenuTap()
        return ok
    }

    /// The remote's waiting screen (no camera phone in reach: this iPhone is the only camera in the test).
    private func isRemoteWaiting(_ timeout: TimeInterval = 15) -> Bool {
        app.buttons["remote.switchToCamera"].firstMatch.waitForExistence(timeout: timeout)
    }

    private func startScreen(_ timeout: TimeInterval = 10) -> Bool {
        app.buttons["startup.camera"].firstMatch.waitForExistence(timeout: timeout)
            && app.buttons["startup.remote"].firstMatch.exists
    }

    func testRoleSwitchBothWays() throws {
        try launch(["-startupProcedure", "useDefault", "-startupDefaultRemote", "NO"])
        XCTAssertTrue(isCamera(), "opens as the camera (Use my default, Camera)")
        app.buttons["menu"].firstMatch.tap()
        let toRemote = app.buttons["menu.switchRole"].firstMatch
        XCTAssertTrue(toRemote.waitForExistence(timeout: 5), "⋯ top level has the role switch")
        XCTAssertEqual(toRemote.label, "Use this phone as remote")
        toRemote.tap()
        XCTAssertTrue(isRemoteWaiting(), "the remote's waiting screen after Use this phone as remote")
        app.buttons["remote.switchToCamera"].firstMatch.tap()
        XCTAssertTrue(isCamera(), "the camera screen again after Use this phone as camera instead")
    }

    func testStartupProcedures() throws {
        // Ask each time: the start screen, and each choice opens its role.
        try launch(["-startupProcedure", "ask"])
        XCTAssertTrue(startScreen(), "Ask each time shows the start screen")
        app.buttons["startup.remote"].firstMatch.tap()
        XCTAssertTrue(isRemoteWaiting(), "Remote on the start screen opens the remote")
        try launch(["-startupProcedure", "ask"])
        XCTAssertTrue(startScreen(), "Ask each time asks again on the next start")
        app.buttons["startup.camera"].firstMatch.tap()
        XCTAssertTrue(isCamera(), "Camera on the start screen opens the camera")
        // Use my default: Remote, then Camera.
        try launch(["-startupProcedure", "useDefault", "-startupDefaultRemote", "YES"])
        XCTAssertFalse(startScreen(3), "Use my default never asks")
        XCTAssertTrue(isRemoteWaiting(), "Use my default, Remote opens the remote")
        try launch(["-startupProcedure", "useDefault", "-startupDefaultRemote", "NO"])
        XCTAssertTrue(isCamera(), "Use my default, Camera opens the camera")
        // Use the last one: the role switched to last time.
        app.buttons["menu"].firstMatch.tap()
        app.buttons["menu.switchRole"].firstMatch.tap()
        XCTAssertTrue(isRemoteWaiting(), "switched to remote")
        try launch(["-startupProcedure", "useLast"])
        XCTAssertTrue(isRemoteWaiting(), "Use the last one reopens the remote")
        app.buttons["remote.switchToCamera"].firstMatch.tap()
        XCTAssertTrue(isCamera(), "switched back to camera")
        try launch(["-startupProcedure", "useLast"])
        XCTAssertTrue(isCamera(), "Use the last one reopens the camera")
    }

    func testChooseDefaultInSettings() throws {
        try launch(["-startupProcedure", "useDefault", "-startupDefaultRemote", "NO"])
        XCTAssertTrue(isCamera(), "starts as the camera")
        app.terminate()
        // Plain launches from here on: the stored setting decides.
        try launch([])
        XCTAssertTrue(app.buttons["Shutter"].firstMatch.waitForExistence(timeout: 15), "camera screen")
        XCTAssertNil(app.openSettingsSheet(), "Settings sheet opens")
        choose("Use my default", in: "settings.startupProcedure")
        choose("Remote", in: "settings.startupDefaultRole")
        app.navigationBars["Settings"].buttons["Done"].firstMatch.tap()
        try launch([])
        XCTAssertTrue(isRemoteWaiting(), "after Default role → Remote, the next start opens the remote")
        app.buttons["remote.switchToCamera"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Shutter"].firstMatch.waitForExistence(timeout: 15), "camera again")
        XCTAssertNil(app.openSettingsSheet(), "Settings sheet opens again")
        choose("Camera", in: "settings.startupDefaultRole")
        app.navigationBars["Settings"].buttons["Done"].firstMatch.tap()
        try launch([])
        XCTAssertTrue(isCamera(), "after Default role → Camera, the next start opens the camera")
    }

    /// Opens the picker `id` in the Settings sheet (scrolling to it) and chooses `option`.
    private func choose(_ option: String, in id: String) {
        let picker = app.descendants(matching: .any).matching(identifier: id).firstMatch
        for _ in 0..<6 where !(picker.exists && picker.isHittable) { app.swipeUp() }
        XCTAssertTrue(picker.waitForExistence(timeout: 5), "\(id) in the Settings sheet")
        picker.tap()
        let row = app.buttons[option].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "“\(option)” offered by \(id)")
        row.tap()
        sleep(1)
    }
}
#endif
