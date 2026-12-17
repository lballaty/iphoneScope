//
// File: DigiScopeUITests/ConnectorSelfTests.swift
// Description: Simulator UI test of the local connector's first slice against the real PhotoKit code
//              (DigiScope/Connector/ConnectorHost.swift, -diagConnectorSelfTest YES): with the synthetic photos from
//              MakeTestPhotos in the simulator's library, the app runs review_status, list_recent_photos and
//              get_setup_record through the same ConnectorServer and policy as the Mac app, in both protocol eras,
//              plus an unknown photo id and a refused delete, then open_photo, flag_photo and reject_photo (each set
//              back), apply_edit (saved in Photos) and revert_edit (answered through the real approval queue), and
//              shows "connector self-test: PASS 11/11". Each step is also an always-on log line
//              ("connector self-test: …", kept by review-ui-simulator.sh).
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): the reversible
//               tools and revert_edit
//              Run by Tools/ReviewMeasurements/review-ui-simulator.sh on disposable simulators.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
//

#if targetEnvironment(simulator)
import XCTest

final class ConnectorSelfTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        let ok = (testRun?.failureCount ?? 1) == 0 && (testRun?.unexpectedExceptionCount ?? 1) == 0
        print("REVIEWUI \(name) \(ok ? "PASS" : "FAIL")")
        app.terminate()
    }

    func testReadToolsAgainstPhotoKit() {
        app.launchArguments = ["-diagCapture", "YES", "-diagReviewModule", "YES", "-diagConnectorSelfTest", "YES"]
        if UIDevice.current.userInterfaceIdiom != .pad { app.launchArguments += ["-diagReviewFrame", "320x693"] }
        app.launch()
        for label in ["Allow Full Access", "Allow Access to All Photos", "Allow"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: 3) { b.tap(); break }
        }
        let result = app.staticTexts["connector.selfTest"]
        XCTAssertTrue(result.waitForExistence(timeout: 20), "self-test label shown")
        let done = NSPredicate(format: "label BEGINSWITH 'connector self-test: PASS' OR label BEGINSWITH 'connector self-test: FAIL'")
        let wait = expectation(for: done, evaluatedWith: result)
        XCTAssertEqual(XCTWaiter().wait(for: [wait], timeout: 60), .completed, "self-test finished: \(result.label)")
        print("CONNECTORSELFTEST \(result.label)")
        XCTAssertEqual(result.label, "connector self-test: PASS 11/11")
    }
}
#endif
