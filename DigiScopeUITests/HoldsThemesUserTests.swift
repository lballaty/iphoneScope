//
// File: DigiScopeUITests/HoldsThemesUserTests.swift
// Description: Device tests of the press-and-hold shortcuts, part 2 (Design/Press-And-Hold.md), on the camera phone:
//              a hold on the live picture sets the AE/AF lock (shown.aeafLock, the yellow label) and a tap ends it; a hold
//              on ⋯ turns Night on and off without opening the menu; a hold on the last-photo slot opens its menu
//              (closed with Cancel: these tests never delete a photo); ⋯ → Appearance chooses Daylight and Standard, and
//              the editor refuses an unreadable Action colour. Holds are 0.8 s presses, as a finger. Run by
//              Tools/DeviceTests/holds-themes.sh; reads the UI-test strip (UITestSupport.swift).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, iphone-holds-themes)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9):
//               first device run: the last-photo menu and the theme refusal are looked for as any element, the menu up to 15 s
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build9-fixes):
//               both menus are system menus now (HoldMenuButton.swift): the last-photo menu is found by Delete… and closed
//               by tapping outside (no Cancel row); after the holds, a tap must still open ⋯'s menu and the slot's Review
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): the picture hold starts from automatic exposure (Expo → Auto when an earlier test left
//               it manual): in Scope the focus is held at infinity, so with manual exposure too the hold had nothing to
//               lock ("hold.livePicture: none … manual focus yes, manual exposure yes", build 13 device run)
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

    /// Expo → Auto when the exposure is manual (left so by an earlier test, e.g. the shutter sweep's 1/15 s ISO 5808).
    private func exposureAuto() {
        guard state()["shown.manual"] == "true" else { return }
        let tabs = app.segmentRow("panelTabs")
        guard tabs.waitForExistence(timeout: 5) else { return print("HOLD exposure manual; the tab bar is not on screen") }
        tabs.buttons["Expo"].firstMatch.tap()
        let modes = app.segmentRow("exposureModePicker")
        if modes.waitForExistence(timeout: 3) { modes.buttons["Auto"].firstMatch.tap() }
        let auto = waitFor("shown.manual", { $0 == "false" }, 4)
        print("HOLD exposure was manual; Expo → Auto: \(auto ? "auto now" : "STILL MANUAL")")
        tabs.buttons["Focus"].firstMatch.tap()
        sleep(1)
    }

    func testHoldOnPictureLocksAndTapEndsIt() throws {
        try launchCamera()
        exposureAuto()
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
            let opened = app.menuTopRow.waitForExistence(timeout: 1)
            shot("⋯ hold \(round): night \(was) → \(state()["shown.night"] ?? "?"), menu \(opened ? "OPEN" : "closed")")
            print("HOLD ⋯ round \(round): night \(was) → \(state()["shown.night"] ?? "?"), menu \(opened ? "opened" : "not opened")")
            XCTAssertTrue(ok, "round \(round): the ⋯ hold turns Night \(want == "true" ? "on" : "off")")
            XCTAssertFalse(opened, "round \(round): the ⋯ hold also opened the menu")
            if opened { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap() }
            sleep(1)
        }
        // And a tap still opens the menu (the hold must not have taken the tap's place; HoldMenuButton.swift).
        menu.tap()
        let tapOpened = app.menuTopRow.waitForExistence(timeout: 4)
        shot("⋯ tap: menu \(tapOpened ? "OPEN" : "closed")")
        XCTAssertTrue(tapOpened, "a tap on ⋯ opens the menu")
        if tapOpened {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
            XCTAssertTrue(app.menuTopRow.waitForNonExistence(timeout: 4), "the menu closes")
        }
    }

    func testHoldOnLastPhotoOpensItsMenu() throws {
        try launchCamera()
        let slot = app.buttons["shutter.review"].firstMatch
        try XCTSkipUnless(slot.waitForExistence(timeout: 5), "Review is not on this phone (Save photos on: remote only)")
        slot.press(forDuration: 0.8)
        // A system menu on the slot (HoldMenuButton.swift; build 9's confirmationDialog never appeared). It shows a
        // spinner row while the app finds the newest justScope photo (2 s with 48 photos), then Delete… and the rest.
        let delete = app.buttons["Delete…"].firstMatch
        let none = app.buttons["No justScope photo to act on"].firstMatch
        let deadline = Date().addingTimeInterval(15)
        var shown = false
        while Date() < deadline, !shown { shown = delete.exists || none.exists; if !shown { Thread.sleep(forTimeInterval: 0.3) } }
        shot("last-photo hold menu")
        XCTAssertTrue(shown, "the last-photo hold opens its menu")
        XCTAssertTrue(delete.exists || none.exists, "Delete… offered (or: no justScope photo)")
        XCTAssertTrue(app.buttons["Share"].firstMatch.exists || none.exists, "Share offered")
        XCTAssertFalse(app.buttons["review.close"].exists, "the hold did not also open Review")
        // Never delete in this test: close the menu by tapping outside it.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
        XCTAssertTrue(delete.waitForNonExistence(timeout: 4), "the menu closes")
        // A tap on the slot still opens Review (the hold did not take the tap's place).
        slot.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        XCTAssertTrue(app.buttons["review.close"].waitForExistence(timeout: 15), "a tap on the slot opens Review")
        if app.buttons["review.close"].exists { app.buttons["review.close"].firstMatch.tap() }
    }

    /// The remote's last-photo hold (Tools/DeviceTests/holds-remote.sh, the camera phone running): a photo is taken from
    /// the remote, the slot shows its thumbnail, a 0.8 s hold opens the menu and must not open the photo, the menu is
    /// closed by tapping outside (never deletes), and a tap on the slot still opens the photo. TEST_RUNNER_HOLD_SIDE says
    /// where the menu must act: "camera" (Save photos on Camera phone or Both: "Last photo on the camera phone", rows
    /// Delete… / Flag or unflag / Reject or keep / Share) or "here" (Save photos on Remote: the camera keeps no copy, so
    /// the rows are this device's own, under the photo's name, never the camera phone's title; Mac remote device run
    /// 2026-12-26: Flag went to an older photo on the camera phone).
    func testRemoteHoldOnLastPhotoOpensItsMenu() throws {
        let side = ProcessInfo.processInfo.environment["HOLD_SIDE"] ?? "camera"
        let u = UserSimulation(role: .remote)
        try u.launch(extra: ["-holdHintsShown.v1", "reviewSelect,reviewDetails,livePicture,lastPhoto,tab,slider,zoomOne,settings,quickPin,more"])
        let slot = u.app.buttons["Last photo"].firstMatch
        u.app.buttons["Shutter"].firstMatch.tap()
        let thumb = slot.waitForExistence(timeout: 20)
        u.report("remote: photo taken, the slot shows its thumbnail", ok: thumb, thumb ? "Last photo shown" : "no Last photo button 20 s after the shutter")
        guard thumb else { u.summary("remote last-photo hold"); return }
        sleep(2)   // with Save photos on Remote the photo is saved here a moment after the thumbnail arrives
        slot.press(forDuration: 0.8)
        // Reading the library may ask once (Allow Full Access) before the rows come.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow Full Access"]
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        let delete = u.app.buttons["Delete…"].firstMatch
        let none = u.app.buttons["No justScope photo to act on"].firstMatch
        var shown = false
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline, !shown { shown = delete.exists || none.exists; if !shown { Thread.sleep(forTimeInterval: 0.3) } }
        shot("remote last-photo hold menu (\(side))")
        u.report("remote: the hold opens the last-photo menu", ok: shown && delete.exists, delete.exists ? "Delete… offered" : (none.exists ? "no justScope photo to act on" : "no menu in 15 s"))
        let cameraTitle = u.app.descendants(matching: .any)["Last photo on the camera phone"].firstMatch.exists
        let share = u.app.buttons["Share"].firstMatch.exists
        if side == "here" {
            let flag = u.app.buttons["Flag"].firstMatch.exists || u.app.buttons["Remove flag"].firstMatch.exists
            u.report("remote, Save photos on Remote: the menu acts on this device's copy", ok: !cameraTitle && flag && share,
                     "camera phone's title \(cameraTitle ? "SHOWN (acts on the camera's older photo)" : "not shown"), Flag \(flag ? "offered" : "missing"), Share \(share ? "offered" : "missing")")
        } else {
            let flag = u.app.buttons["Flag or unflag"].firstMatch.exists
            u.report("remote, the camera keeps its photos: the menu acts on the camera phone's photo", ok: cameraTitle && flag && share,
                     "title \(cameraTitle ? "Last photo on the camera phone" : "MISSING"), Flag or unflag \(flag ? "offered" : "missing"), Share \(share ? "offered" : "missing")")
        }
        u.report("remote: the hold did not also open the photo", ok: !u.app.buttons["review.close"].exists && !u.app.buttons["Done"].firstMatch.exists, "")
        // Never delete in this test: close the menu by tapping outside it.
        u.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap()
        u.report("remote: the menu closes", ok: delete.waitForNonExistence(timeout: 4), "")
        sleep(1)
        slot.tap()
        if allow.waitForExistence(timeout: 2) { allow.tap() }
        let opened = u.app.buttons["review.close"].waitForExistence(timeout: 10) || u.app.buttons["Done"].firstMatch.waitForExistence(timeout: 2)
        shot("remote slot tap after the hold")
        u.report("remote: a tap on the slot still opens the photo", ok: opened, opened ? "opened" : "nothing opened in 12 s")
        if u.app.buttons["review.close"].exists { u.app.buttons["review.close"].firstMatch.tap() }
        else if u.app.buttons["Done"].firstMatch.exists { u.app.buttons["Done"].firstMatch.tap() }
        u.summary("remote last-photo hold")
        XCTAssertTrue(u.failed.isEmpty, "remote last-photo hold: \(u.failed.joined(separator: ", "))")
    }

    /// ⋯ → Appearance: Daylight is used at once (the camera phone's state says so), the editor refuses an unreadable
    /// Action colour and names the pair, and Standard is chosen again at the end (Design/Themes.md).
    func testAppearanceChoosesAThemeAndRefusesAnUnreadableOne() throws {
        try launchCamera()
        func openAppearance() {
            app.buttons["menu"].firstMatch.tap()
            let item = app.buttons["menu.appearance"].firstMatch
            XCTAssertTrue(item.waitForExistence(timeout: 5), "Appearance… in the ⋯ menu")
            item.tap()
        }
        openAppearance()
        let daylight = app.buttons["appearance.theme.daylight"].firstMatch
        XCTAssertTrue(daylight.waitForExistence(timeout: 5), "Daylight in the list")
        daylight.tap()
        XCTAssertTrue(waitFor("shown.theme", { $0 == "daylight" }, 4), "Daylight in use (shown.theme \(state()["shown.theme"] ?? "?"))")
        shot("Daylight chosen")
        app.buttons["appearance.theme.standard"].firstMatch.tap()
        XCTAssertTrue(waitFor("shown.theme", { $0 == "standard" }, 4), "Standard again")
        let new = app.buttons["appearance.new"].firstMatch
        if new.isEnabled {
            new.tap()
            // Action #0040C0 on the Standard panel #1C1C1E is about 2:1.
            let swatch = app.buttons["#0040C0"].firstMatch
            for _ in 0..<4 where !swatch.isHittable { app.swipeUp() }
            XCTAssertTrue(swatch.waitForExistence(timeout: 5), "the dark blue Action swatch")
            swatch.tap()
            app.buttons["theme.save"].firstMatch.tap()
            // Any element type: iOS reports this label as Other to the test (iPhone 12 run 2026-12-26 00:26: the app logged
            // "theme.refused: custom 1: Action on panel 2.0:1 — needs 4.5", the StaticText query found nothing).
            let refused = app.descendants(matching: .any)["theme.refused"].firstMatch
            XCTAssertTrue(refused.waitForExistence(timeout: 3), "Save refused")
            XCTAssertTrue(refused.label.contains("4.5"), "the refusal names the pair and 4.5: \(refused.label)")
            shot("unreadable theme refused")
            app.buttons["Cancel"].firstMatch.tap()
        }
        app.buttons["appearance.done"].firstMatch.tap()
    }
}
