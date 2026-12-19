#if targetEnvironment(simulator)
import XCTest
import UIKit

final class SimulatorCompatibilityTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
    }

    func testCameraLayoutAndSetupRoundTrip() throws {
        // An iPad is a remote only (operator rule): the camera-phone layout is not checked there. Was run on the M4 iPad
        // Air and failed, so runs had to leave it out by hand (-skip-testing); now it skips itself with the reason.
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "Camera role: an iPad is a remote only")
        launch(remote: false)
        XCTAssertTrue(app.buttons["Shutter"].waitForExistence(timeout: 15))
        app.buttons["Off"].firstMatch.tap()
        waitForHaze("Off")
        app.buttons["Low"].firstMatch.tap()
        waitForHaze("Low")
        assertEnhancedRoundTrip()
        openSetups()
        let saveNew = app.buttons["Save current settings as new…"]
        // One swipe was not enough on the iPhone SE (667 pt) with several saved setups listed (2026-12-15 gates):
        // scroll as the saved rows are, until the button is fully in view.
        revealSetupRow(saveNew)
        XCTAssertTrue(saveNew.waitForExistence(timeout: 5))
        saveNew.tap()
        let name = "Z UI compatibility \(UUID().uuidString.prefix(6))"
        let alert = app.alerts.firstMatch
        let field = alert.textFields["Name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(name)
        alert.buttons["Save"].tap()
        let row = app.buttons.containing(.staticText, identifier: name).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        app.buttons["Done"].firstMatch.tap()
        app.buttons["High"].firstMatch.tap()
        waitForHaze("High")
        openSetups()
        revealSetupRow(row)
        row.tap()
        app.buttons["Done"].firstMatch.tap()
        waitForHaze("Low")
        assertPortraitOnlyWithControlsAfterRotation()
        app.terminate()
        launch(remote: false)
        waitForHaze("Low")
        openSetups()
        revealSetupRow(row)
    }

    func testSampleRemoteLayoutAndRotation() {
        launch(remote: true)
        let picture = app.descendants(matching: .any)["picture.visible"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 15))
        XCTAssertTrue(app.buttons["Shutter"].firstMatch.exists)
        XCTAssertGreaterThan(picture.frame.width, 120)
        XCTAssertGreaterThan(picture.frame.height, 120)
        // The sample JPEG is slightly wider than 3:4, as some live frames are.
        XCTAssertEqual(picture.frame.width, picture.frame.height * 0.75, accuracy: 1)
        // The sample camera uses the simulator's saved picture settings.
        app.buttons["Off"].firstMatch.tap()
        waitForHaze("Off")
        app.buttons["High"].firstMatch.tap()
        waitForHaze("High")
        assertEnhancedRoundTrip()
        assertPortraitOnlyWithControlsAfterRotation()
        XCTAssertTrue(picture.exists)
        XCTAssertGreaterThan(picture.frame.height, 120)
    }

    func testSampleRemoteBridgeReadback() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        let driver = UserSimulation(role: .remote)
        defer { driver.app.terminate() }
        try driver.launch(extra: ["-diagFakeRemote", "YES"])
        XCTAssertEqual(driver.state()["current"], "UR1")
        XCTAssertEqual(driver.state()["step"], "UR1")
        let picture = driver.app.descendants(matching: .any)["picture.visible"].firstMatch
        XCTAssertTrue(picture.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(picture.frame.height, 120)
        XCTAssertEqual(picture.frame.width, picture.frame.height * 0.75, accuracy: 1)
        driver.showTab("Focus")
        let slider = driver.app.sliders["slider.Focus"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.4)
        driver.app.buttons["∞"].tap()
        let focus = driver.app.staticTexts["value.Focus"]
        let followed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", "1.000"), object: focus)
        XCTAssertEqual(XCTWaiter.wait(for: [followed], timeout: 5), .completed)
    }

    private func launch(remote: Bool) {
        // Numbers on screen follow the phone's region since Build 7; the tests read them as en_US ("1.000").
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-AppleLocale", "en_US",
                               "-isRemoteMode", remote ? "YES" : "NO", "-panelTab", "Colour",
                               "-colourView", "Picture", "-cameraScreenDark", "NO"]
        if remote { app.launchArguments += ["-diagFakeRemote", "YES"] }
        app.launch()
    }

    private func openSetups() {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings:")).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 5))
        button.tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    private func revealSetupRow(_ row: XCUIElement) {
        let list = app.collectionViews.firstMatch
        XCTAssertTrue(list.waitForExistence(timeout: 5))
        for _ in 0..<8 {
            // XCTest can call a partly visible row hittable while its tap point is below the sheet. The list runs
            // under the sheet's title bar, so the visible part starts below it (iPhone SE, 2026-12-15: the "Save
            // current settings as new…" button sat at y 35.5, under the bar, and swiping up only moved it further).
            var viewport = list.frame.insetBy(dx: 0, dy: 8)
            let bar = app.navigationBars["Settings"]
            if bar.exists, bar.frame.maxY > viewport.minY { viewport.origin.y = bar.frame.maxY + 4; viewport.size.height = list.frame.maxY - 8 - viewport.minY }
            if row.exists {
                if row.isHittable, row.frame.minY >= viewport.minY, row.frame.maxY <= viewport.maxY { return }
                // Above the visible part: scroll the list down (drag towards the bottom); otherwise up.
                if row.frame.minY < viewport.minY {
                    // A slow drag from the list's middle: swipeDown left the list where it was on the SE.
                    let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
                    from.press(forDuration: 0.05, thenDragTo: list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75)))
                } else {
                    list.swipeUp()
                }
            } else {
                list.swipeUp()
            }
        }
        print("UISIM revealSetupRow gave up on \(row.label) at \(row.frame), list \(list.frame):\n\(app.debugDescription)")
        XCTFail("The saved setup row could not be scrolled fully into view")
    }

    private func assertEnhancedRoundTrip() {
        let toggle = app.buttons["enhancedButton"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        let original = toggle.label
        for label in [original == "Enhanced view on" ? "Enhanced view off" : "Enhanced view on", original] {
            toggle.tap()
            let changed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label == %@", label), object: toggle)
            XCTAssertEqual(XCTWaiter.wait(for: [changed], timeout: 5), .completed)
        }
    }

    private func waitForHaze(_ level: String) {
        let readback = app.descendants(matching: .any)["diag.state"].firstMatch
        let token = "shown.haze=\(level);"
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", token), object: readback)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 8), .completed, "Expected \(token); saw \(readback.label)")
    }

    /// Rotates to landscape and checks the declared orientations: iPhone stays portrait (Build 3 declares
    /// portrait-only iPhone UI); iPad (remote only) supports landscape and turns, with the same shutter and
    /// picture visible inside the window (iPad branch added 2026-12-13, lead note 14:51).
    private func assertPortraitOnlyWithControlsAfterRotation() {
        XCUIDevice.shared.orientation = .landscapeLeft
        let shutter = app.buttons["Shutter"].firstMatch
        XCTAssertTrue(shutter.waitForExistence(timeout: 5))
        let window = app.windows.firstMatch.frame
        if UIDevice.current.userInterfaceIdiom == .pad {
            let turned = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                let f = self.app.windows.firstMatch.frame
                return f.width > f.height
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [turned], timeout: 5), .completed, "iPad declares landscape: the window turns")
            let landscape = app.windows.firstMatch.frame
            XCTAssertTrue(shutter.isHittable && landscape.contains(shutter.frame), "shutter visible in landscape")
            let picture = app.descendants(matching: .any)["picture.visible"].firstMatch
            if picture.exists {
                XCTAssertTrue(landscape.intersects(picture.frame), "picture visible in landscape")
                XCTAssertGreaterThan(picture.frame.height, 120)
            }
        } else {
            XCTAssertGreaterThan(window.height, window.width, "Build 3 declares portrait-only iPhone UI")
            XCTAssertTrue(window.intersects(shutter.frame))
        }
        XCUIDevice.shared.orientation = .portrait
    }
}
#endif
