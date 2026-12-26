//
// File: DigiScopeUITests/MergeExposuresDeviceTests.swift
// Description: Merge exposures (experimental) on a real iPhone: testBracketThenMerge takes a bracket of three photos on
//              the camera screen at -2, 0 and +2 EV (the Expo tab's EV slider set through the test strip, each photo
//              counted by local.capturesEnded), puts EV back to 0, opens Review (Recent, newest first), ticks the three
//              new photos by long-press and taps, taps Merge in the select bar, waits for the reference and merged
//              pictures (or a refusal, which is reported with its reason and fails the test), screenshots the screen,
//              saves the merge at full resolution and waits for "Saved as a new photo". The photos are test photos
//              (-diagCapture YES: TEST_ names, the justScope Tests album, recorded for deletion); nothing is deleted.
//              The device script (Tools/DeviceTests/mergeexposures.sh) then reads the app log for the merge's own lines,
//              including "merge: save check ok".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, merge exposures)
// Created: 2026-12-26
//

#if !targetEnvironment(simulator)
import XCTest
import UIKit

final class MergeExposuresDeviceTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        let ok = (testRun?.failureCount ?? 1) == 0 && (testRun?.unexpectedExceptionCount ?? 1) == 0
        print("MERGEEXPOSURES \(name) \(ok ? "PASS" : "FAIL")")
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    func testBracketThenMerge() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "An iPad is always the remote")
        let u = UserSimulation(role: .camera)
        // EV is put back to 0 by the app if the test stops half way (its saved setting), as well as by the test itself.
        try u.launch(extra: ["-diagPutBackKeys", #"{"present":{"cameraScreenDark":false}}"#])
        XCTAssertTrue(u.showTab("Expo"), "the Expo tab with the EV slider")
        // EV slider: -3 ... +3 over its travel.
        for ev in [-2.0, 0.0, 2.0] {
            u.setSlider("EV", to: (ev + 3) / 6)
            u.pause(1.5)   // auto exposure settles at the new bias
            let ended = Int(u.state()["local.capturesEnded"] ?? "") ?? -1
            u.tap("Shutter")
            let deadline = Date().addingTimeInterval(15)
            while Date() < deadline, (Int(u.state()["local.capturesEnded"] ?? "") ?? -1) <= ended { u.pause(0.3) }
            let now = Int(u.state()["local.capturesEnded"] ?? "") ?? -1
            print("MERGEEXPOSURES photo at \(ev) EV: captures ended \(ended) -> \(now), bias read back \(u.state()["dev.bias"] ?? "?")")
            XCTAssertGreaterThan(now, ended, "photo at \(ev) EV taken")
        }
        u.setSlider("EV", to: 0.5)
        u.pause(2)
        u.app.terminate()

        // Review on its own (-diagReviewModule YES), Recent: the three new photos are the first three cells.
        let app = XCUIApplication()
        app.launchArguments = ["-diagCapture", "YES", "-diagReviewModule", "YES", "-isRemoteMode", "NO",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 4) { allow.tap() }
        let row = app.segmentRow("review.source")
        XCTAssertTrue(row.waitForExistence(timeout: 15), "Review's source row")
        row.buttons["Recent"].firstMatch.tap()
        let cell0 = app.buttons["review.cell.0"]
        XCTAssertTrue(cell0.waitForExistence(timeout: 20), "the new photos in Recent")
        Thread.sleep(forTimeInterval: 1.5)
        cell0.press(forDuration: 0.8)
        app.buttons["review.cell.1"].tap()
        app.buttons["review.cell.2"].tap()
        XCTAssertEqual(app.staticTexts["review.select.count"].label, "3 selected", "the three newest ticked")
        let merge = app.buttons["review.select.merge"].firstMatch
        XCTAssertTrue(merge.isEnabled, "Merge is offered for 3 photos")
        shot(app, "merge-select-bar")
        merge.tap()

        let save = app.buttons["merge.save"].firstMatch
        let refused = app.staticTexts["merge.refused"].firstMatch
        let failed = app.staticTexts["merge.failed"].firstMatch
        let start = Date()
        while Date().timeIntervalSince(start) < 90, !save.exists, !refused.exists, !failed.exists { Thread.sleep(forTimeInterval: 0.5) }
        print(String(format: "MERGEEXPOSURES preview after %.1f s: %@", Date().timeIntervalSince(start),
                     save.exists ? "ready" : refused.exists ? "refused: \(refused.label)" : failed.exists ? "failed: \(failed.label)" : "nothing"))
        shot(app, "merge-preview")
        XCTAssertTrue(save.exists, "the merge preview is ready (not refused or failed)")
        let summary = app.staticTexts["merge.summary"].firstMatch
        print("MERGEEXPOSURES summary: \(summary.exists ? summary.label : "none")")
        save.tap()
        let saved = app.staticTexts["merge.saved"].firstMatch
        let savedAt = Date()
        XCTAssertTrue(saved.waitForExistence(timeout: 120), "saved at full resolution")
        print(String(format: "MERGEEXPOSURES saved after %.1f s", Date().timeIntervalSince(savedAt)))
        Thread.sleep(forTimeInterval: 2)   // the after-save check reads the new photo back
        shot(app, "merge-saved")
        app.terminate()
    }
}
#endif
