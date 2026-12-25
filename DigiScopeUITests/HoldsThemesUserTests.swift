//
// File: DigiScopeUITests/HoldsThemesUserTests.swift
// Description: Device tests of the press-and-hold shortcuts, part 2 (Design/Press-And-Hold.md), on the camera phone:
//              a hold on the live picture sets the AE/AF lock (shown.aeafLock, the yellow label) and a tap ends it; a hold
//              on ⋯ turns Night on and off without opening the menu; a hold on the last-photo slot opens its menu
//              (closed with Cancel: these tests never delete a photo). Holds are 0.8 s presses, as a finger. Run by
//              Tools/DeviceTests/holds-themes.sh; reads the UI-test strip (UITestSupport.swift).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
// Created: 2026-12-25
//

import XCTest
import UIKit

final class HoldsThemesUserTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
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

    private func waitFor(_ key: String, _ test: (String?) -> Bool, _ seconds: Double) -> Bool {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if test(state()[key]) { return true }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return false
    }

    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    private func launchCamera() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "An iPad is always the remote")
        app.launchArguments = ["-isRemoteMode", "NO", "-diagCapture", "YES", "-diagUITest", "YES",
                               "-cameraFullScreen", "NO", "-cameraScreenDark", "NO", "-cameraLoupe", "NO"]
        app.launch()
        XCTAssertTrue(app.otherElements["picture.visible"].waitForExistence(timeout: 30), "the live picture")
        sleep(3)
    }

    func testHoldOnPictureLocksAndTapEndsIt() throws {
        try launchCamera()
        let picture = app.otherElements["picture.visible"].firstMatch
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 0.8)
        let locked = waitFor("shown.aeafLock", { $0 != nil && $0 != "none" }, 4)
        shot("after hold on the picture (\(state()["shown.aeafLock"] ?? "?"))")
        XCTAssertTrue(locked, "a hold on the picture sets the AE/AF lock (shown.aeafLock \(state()["shown.aeafLock"] ?? "?"))")
        if state()["shown.aeafLock"] != "none" {
            XCTAssertTrue(app.descendants(matching: .any)["hold.aeafLock"].firstMatch.waitForExistence(timeout: 3), "the yellow lock label")
        }
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.4)).press(forDuration: 0.1)
        XCTAssertTrue(waitFor("shown.aeafLock", { $0 == "none" }, 4), "a tap ends the lock")
    }

    func testHoldOnMoreTogglesNightWithoutOpeningTheMenu() throws {
        try launchCamera()
        let menu = app.buttons["menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10), "the ⋯ button")
        for round in 1...2 {
            let was = state()["shown.night"] ?? "?"
            menu.press(forDuration: 0.8)
            let want = was == "true" ? "false" : "true"
            let ok = waitFor("shown.night", { $0 == want }, 4)
            // The menu must not also open (Design/Press-And-Hold.md, lead 2026-12-25).
            let opened = app.buttons["About justScope"].firstMatch.waitForExistence(timeout: 1)
            shot("⋯ hold \(round): night \(was) → \(state()["shown.night"] ?? "?"), menu \(opened ? "OPEN" : "closed")")
            print("HOLD ⋯ round \(round): night \(was) → \(state()["shown.night"] ?? "?"), menu \(opened ? "opened" : "not opened")")
            XCTAssertTrue(ok, "round \(round): the ⋯ hold turns Night \(want == "true" ? "on" : "off")")
            XCTAssertFalse(opened, "round \(round): the ⋯ hold also opened the menu")
            if opened { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap() }
            sleep(1)
        }
    }

    func testHoldOnLastPhotoOpensItsMenu() throws {
        try launchCamera()
        let slot = app.buttons["shutter.review"].firstMatch
        try XCTSkipUnless(slot.waitForExistence(timeout: 5), "Review is not on this phone (Save photos on: remote only)")
        slot.press(forDuration: 0.8)
        // The menu (or iOS's Photos access question on first use, which the person answers).
        let cancel = app.buttons["Cancel"].firstMatch
        let shown = cancel.waitForExistence(timeout: 8)
        shot("last-photo hold menu")
        XCTAssertTrue(shown || app.staticTexts["No justScope photo to act on"].exists, "the last-photo hold opens its menu")
        XCTAssertTrue(app.buttons["Delete…"].firstMatch.exists || !shown, "Delete… offered")
        if shown { cancel.tap() }  // never delete in this test
    }
}
