//
// File: DigiScopeUITests/FitSegmentsLayoutTests.swift
// Description: Regression test for Build 7 step 3 (2026-12-16): in the long test language the Shoot tab's mode row
//              (Single, Burst, Stack, Video, Lucky) got 26–31 pt per segment at 320 pt beside the wide More… button,
//              so each one-word label broke mid-word ("Šîñglé·" / "ŵ") and the self-check logged 136 FAILED lines.
//              The same squeeze happens in English at a larger text size, which a UI test can set: at XXL every
//              mode label must fit whole at the 75 % floor (the row's "modePicker.fit" readback says "fit=yes"), and
//              More… must still be on screen and take its tap. Camera role on the iPhone at 320 x 693 pt
//              (-diagScreenFrame, like the language runs); remote role on the iPad.
//              Prints "UISIM FitSegments <step> PASS|FAIL – …" lines like the other suites.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-3e75cc, 2026-12-16-worker-3e75cc-02)
// Created: 2026-12-16
//
import XCTest

final class FitSegmentsLayoutTests: XCTestCase {
    private let app = XCUIApplication()
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        // Leave no tab or More… card behind for the next test.
        let keys = ["absent": ["panelTab"]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-diagPutBackKeys", json]
        app.launch()
        app.terminate()
    }

    private func report(_ step: String, _ ok: Bool, _ detail: String) {
        print("UISIM FitSegments \(step) \(ok ? "PASS" : "FAIL") – \(detail)")
        XCTAssertTrue(ok, "\(step): \(detail)")
    }

    /// The mode row at a larger text size: every label whole, More… reachable.
    func testModeRowFitsAtLargerText() {
        let keys = ["present": ["panelTab": "Shoot"]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL",
                               "-diagPutBackKeys", json]
        app.launchArguments += isPad ? ["-isRemoteMode", "YES", "-diagFakeRemote", "YES"]
                                     : ["-isRemoteMode", "NO", "-diagScreenFrame", "320x693"]
        app.launch()

        let row = app.descendants(matching: .any)["modePicker"].firstMatch
        report("mode row", row.waitForExistence(timeout: 20), "the Shoot tab's mode row is on screen")
        let fit = app.descendants(matching: .any)["modePicker.fit"].firstMatch
        report("readback", fit.waitForExistence(timeout: 5), "the row's fit readback exists (UI-test launch)")
        // Let layout settle: the readback follows each label's measured width.
        RunLoop.current.run(until: Date().addingTimeInterval(1.5))
        report("labels fit", fit.label == "fit=yes", "mode labels at the 75 % floor, words whole: \(fit.label)")

        let more = app.buttons["more"].firstMatch
        report("More… present", more.exists && more.isHittable, "More… is on screen beside the mode row")
        more.tap()
        let done = app.buttons["Done"].firstMatch
        report("More… opens", done.waitForExistence(timeout: 3), "More… opens its card")
        if done.exists { done.tap() }
    }
}
