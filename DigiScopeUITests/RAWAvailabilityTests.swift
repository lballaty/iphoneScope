import XCTest
import UIKit


#if targetEnvironment(simulator)
final class RAWAvailabilityTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    func testStackAndBurstExplainRAWAndKeepBuild4BurstControls() {
        app.launchArguments = ["-diagCapture", "YES", "-diagFakeRemote", "YES",
                               "-isRemoteMode", "YES", "-panelTab", "Shoot"]
        app.launch()
        let modes = app.segmentedControls.containing(.button, identifier: "Stack").firstMatch
        XCTAssertTrue(modes.waitForExistence(timeout: 10))
        modes.buttons["Stack"].tap()
        openMore()
        assertRAWNotice(containing: "RAW is unavailable in Stack mode")

        app.buttons["Done"].tap()
        modes.buttons["Burst"].tap()
        openMore()
        assertRAWNotice(containing: "RAW is unavailable in Burst mode")
        XCTAssertTrue(app.descendants(matching: .any)["burstShotsStepper"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["burstKeepPicker"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["highSpeedBurstToggle"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["preCapturePicker"].firstMatch.exists)
    }

    @MainActor
    func testSupportedSingleStillOffersTheSwitch() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "The local camera fixture runs on iPhone")
        app.launchArguments = ["-diagCapture", "YES", "-diagCaptureMode", "single",
                               "-isRemoteMode", "NO", "-panelTab", "Shoot"]
        app.launch()
        let modes = app.segmentedControls.containing(.button, identifier: "Single").firstMatch
        XCTAssertTrue(modes.waitForExistence(timeout: 10))
        XCTAssertTrue(modes.buttons["Single"].isSelected)
        openMore()
        let raw = app.switches["RAW (DNG) too"].firstMatch
        XCTAssertTrue(raw.waitForExistence(timeout: 5))
        XCTAssertTrue(raw.isEnabled)
        XCTAssertTrue(app.descendants(matching: .any)["fastShutterToggle"].firstMatch.exists)
        XCTAssertTrue(app.descendants(matching: .any)["preCapturePicker"].firstMatch.exists)
    }

    func testSingleExplainsWhenConnectedCameraDoesNotSupportRAW() {
        app.launchArguments = ["-diagCapture", "YES", "-diagFakeRemote", "YES",
                               "-isRemoteMode", "YES", "-panelTab", "Shoot"]
        app.launch()
        let modes = app.segmentedControls.containing(.button, identifier: "Single").firstMatch
        XCTAssertTrue(modes.waitForExistence(timeout: 12))
        modes.buttons["Single"].tap()
        openMore()
        assertRAWNotice(containing: "The connected camera doesn’t support RAW capture")
    }

    private func openMore() {
        let more = app.buttons["more"].firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap()
    }

    private func assertRAWNotice(containing message: String) {
        let raw = app.buttons["RAW (DNG) too"].firstMatch
        XCTAssertTrue(raw.waitForExistence(timeout: 5))
        raw.tap()
        let alert = app.alerts["RAW unavailable"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        let body = alert.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", message)).firstMatch
        XCTAssertTrue(body.exists)
        alert.buttons["OK"].tap()
    }
}
#endif
