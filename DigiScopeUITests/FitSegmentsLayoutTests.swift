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
// Last Updated: 2026-12-16 by Claude Opus 5.5 (iphonescope worker-3e75cc, 2026-12-16-worker-3e75cc-03): More…'s tap area,
//               at least 44 × 44 pt, in English XXL and the double-length test language (HitCheck readback + real taps)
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
        let done = app.buttons["more.done"].firstMatch
        report("More… opens", done.waitForExistence(timeout: 3), "More… opens its card")
        if done.exists { done.tap() }
    }

    // MARK: More…'s tap area (2026-12-16-worker-3e75cc-03)
    // The compact "…" More… was about 30 pt wide and the text form 28 pt tall: under the 44 × 44 pt minimum. HitCheck's
    // size check must report no control under it ("hit.small=none" in diag.state), and real taps just outside the
    // drawn button, still inside a 44 × 44 pt square around its centre, must open the card.

    /// English at XXL text: the squeezed row, where More… becomes the "…" symbol.
    func testMoreTapAreaEnglishXXL() {
        launchShoot(["-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                     "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXL"])
        checkMoreTapArea(case: "English XXL")
    }

    /// Xcode's double-length test language (every text twice): a long language without the language run's catalog.
    func testMoreTapAreaDoubleLength() {
        launchShoot(["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-NSDoubleLocalizedStrings", "YES"])
        checkMoreTapArea(case: "double length")
    }

    private func launchShoot(_ language: [String]) {
        let keys = ["present": ["panelTab": "Shoot"]]
        let json = String(data: try! JSONSerialization.data(withJSONObject: keys), encoding: .utf8)!
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-diagPutBackKeys", json] + language
        app.launchArguments += isPad ? ["-isRemoteMode", "YES", "-diagFakeRemote", "YES"]
                                     : ["-isRemoteMode", "NO", "-diagScreenFrame", "320x693"]
        app.launch()
    }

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

    private func checkMoreTapArea(case name: String) {
        let more = app.buttons["more"].firstMatch
        report("\(name) More…", more.waitForExistence(timeout: 20), "More… is on screen")
        // The size check runs 0.4 s after layout settles.
        RunLoop.current.run(until: Date().addingTimeInterval(2))
        let small = state()["hit.small"] ?? "(no readback)"
        report("\(name) size check", small == "none", "no control held to 44 × 44 pt is smaller: hit.small=\(small)")
        let f = more.frame
        print("UISIM FitSegments \(name) More… drawn at \(f)")
        // Just outside the drawn button, inside the 44 × 44 pt square around its centre.
        let outside: [(String, CGFloat, CGFloat)] = [
            ("above", f.midX, f.midY - min(21, f.height / 2 + 5)),
            ("below", f.midX, f.midY + min(21, f.height / 2 + 5)),
            ("right", f.midX + min(21, f.width / 2 + 5), f.midY),
        ]
        let origin = app.coordinate(withNormalizedOffset: .zero)
        for (side, x, y) in outside {
            origin.withOffset(CGVector(dx: x, dy: y)).tap()
            let done = app.buttons["more.done"].firstMatch
            let opened = done.waitForExistence(timeout: 2)
            report("\(name) tap \(side)", opened, "a tap \(side) the drawn More… at (\(Int(x)), \(Int(y))) opens the card")
            if opened { done.tap(); _ = done.waitForNonExistence(timeout: 2) }
        }
    }
}
