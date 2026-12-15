//
// File: DigiScopeUITests/ReviewWiringTests.swift
// Description: Simulator UI tests of how the review module is reached (Build 6 step 2): the photo icon next to the
//              shutter per "Save photos on" (-diagTransferSetting camera|remote|both, never saved) on the camera
//              phone and on the remote (in-app sample remote), the remote's quick sharpness check inside the
//              module, "arriving" photos on the remote, and "a photo just taken must already be there" with a
//              seeded save through the app's own save path (-diagJustTakenSeed) and its warning when the item is
//              missing (-diagJustTakenFakeMissing). Run by Tools/ReviewMeasurements/review-ui-simulator.sh on
//              disposable simulators. Lines "REVIEWUI <test> PASS|FAIL" are printed.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-02)
// Created: 2026-12-15
//

#if targetEnvironment(simulator)
import XCTest

final class ReviewWiringTests: XCTestCase {
    private let app = XCUIApplication()
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        let ok = (testRun?.failureCount ?? 1) == 0 && (testRun?.unexpectedExceptionCount ?? 1) == 0
        print("REVIEWUI \(name) \(ok ? "PASS" : "FAIL")")
        app.terminate()
    }

    private func launch(remote: Bool, setting: String, _ extra: [String] = []) {
        app.terminate()
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-isRemoteMode", remote ? "YES" : "NO",
                               "-panelTab", "Colour", "-colourView", "Picture", "-cameraScreenDark", "NO",
                               "-cameraFullScreen", "NO", "-diagTransferSetting", setting] + extra
        if remote { app.launchArguments += ["-diagFakeRemote", "YES"] }
        app.launch()
        XCTAssertTrue(app.buttons["Shutter"].firstMatch.waitForExistence(timeout: 20), "shutter shown")
    }

    private var icon: XCUIElement { app.buttons["shutter.review"].firstMatch }

    private func allowPhotos() {
        for label in ["Allow Full Access", "Allow Access to All Photos", "Allow"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: 3) { b.tap(); return }
        }
    }

    private func openModuleFromIcon() {
        XCTAssertTrue(icon.waitForExistence(timeout: 10), "photo icon next to the shutter")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(icon.frame), "icon on screen: \(icon.frame)")
        icon.tap()
        allowPhotos()
        XCTAssertTrue(app.buttons["review.close"].waitForExistence(timeout: 15), "module open, with Done")
        app.buttons["Recent"].firstMatch.tap()
    }

    private var cellCount: Int { app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'review.cell.'")).count }

    /// Camera phone (iPhone only; an iPad is always a remote).
    func testCameraPhoneIconFollowsSaveSettingAndJustTakenPhotoArrives() throws {
        try XCTSkipIf(isPad, "an iPad is always the remote")
        // Saving on the remote only: no review on the camera phone, no icon.
        launch(remote: false, setting: "remote")
        XCTAssertFalse(icon.waitForExistence(timeout: 3), "no icon when photos are saved on the remote only")
        // Saving here: the icon opens the module.
        launch(remote: false, setting: "camera")
        openModuleFromIcon()
        Thread.sleep(forTimeInterval: 2)
        let before = cellCount
        app.buttons["review.close"].tap()
        XCTAssertTrue(app.buttons["Shutter"].firstMatch.waitForExistence(timeout: 10), "back to the camera")
        // A seeded save through the app's own save path: it must be in the library, and no warning shows.
        launch(remote: false, setting: "both", ["-diagJustTakenSeed", "YES"])
        // The warning is the transfer line, a button: match any element's label (a staticTexts query never saw it,
        // so the "no warning" check below could not fail; found 2026-12-15).
        // Since Build 5 95e4534 the warning is the strip line below the photo ("Last photo not in Photos").
        let warning = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'not in Photos'")).firstMatch
        XCTAssertFalse(warning.waitForExistence(timeout: 8), "no missing-photo warning after a normal save")
        openModuleFromIcon()
        let deadline = Date().addingTimeInterval(10)
        while cellCount < before + 1 && Date() < deadline { Thread.sleep(forTimeInterval: 0.5) }
        XCTAssertEqual(cellCount, before + 1, "the photo just taken is in Recent")
        app.buttons["review.close"].tap()
        // The same save, but the check looks for an item that is not there: the warning must show.
        launch(remote: false, setting: "camera", ["-diagJustTakenSeed", "YES", "-diagJustTakenFakeMissing", "YES"])
        XCTAssertTrue(warning.waitForExistence(timeout: 25), "missing-photo warning shown")
    }

    /// Remote (iPhone remote, or iPad): the icon per setting, the quick check kept, photos arriving.
    func testRemoteIconFollowsSaveSettingWithArrivingPhotos() {
        // Saving on the camera phone only: no review here; no icon unless a last photo exists (quick check).
        launch(remote: true, setting: "camera")
        XCTAssertFalse(icon.waitForExistence(timeout: 3), "no review icon when photos are saved on the camera phone")
        // Saving on the remote: the icon opens the module, and photos in transfer show as arriving.
        launch(remote: true, setting: "remote", ["-diagReviewArriving", "2"])
        openModuleFromIcon()
        XCTAssertTrue(app.descendants(matching: .any)["review.arriving.0"].waitForExistence(timeout: 10), "first arriving photo")
        XCTAssertTrue(app.descendants(matching: .any)["review.arriving.1"].exists, "second arriving photo")
        app.buttons["review.close"].tap()
        XCTAssertTrue(app.buttons["Shutter"].firstMatch.waitForExistence(timeout: 10), "back to the remote")
    }
}
#endif
