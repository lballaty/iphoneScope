//
// File: DigiScopeUITests/AboutTests.swift
// Description: Regression test for the operator's report of 2026-12-16 ("there is no about for the app so I can't
//              check to see what version I have"). Opens "About justScope" from the ⋯ menu as the camera phone and as
//              the remote, and checks the sheet shows a version ("1.0"), a whole-number build ("5") and a build date
//              in the stamped form "YYYY-MM-DD HH:MM UTC". Fails if the menu item goes missing, or if a build ships
//              without the "Stamp build date" build phase (the sheet would show "Unknown"). Camera role on iPhones
//              only (an iPad is always the remote).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-16)
// Created: 2026-12-16
//

import XCTest
import UIKit

final class AboutTests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() {
        continueAfterFailure = false
    }

    func testAboutFromTheRemoteMenu() {
        app.launchArguments = ["-diagCapture", "YES", "-diagFakeRemote", "YES", "-isRemoteMode", "YES"]
        app.launch()
        checkAbout()
    }

    func testAboutFromTheCameraPhoneMenu() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "An iPad is always the remote")
        app.launchArguments = ["-diagCapture", "YES", "-isRemoteMode", "NO"]
        app.launch()
        checkAbout()
    }

    private func checkAbout() {
        let menu = app.buttons["menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 12), "the ⋯ menu")
        menu.tap()
        // Behind ⋯ → About and diagnostics since build9-fixes (the menu must fit a 320 pt phone).
        let item = app.menuRow("About justScope", timeout: 5)
        XCTAssertNotNil(item, "About justScope in the ⋯ menu (About and diagnostics)")
        item?.tap()

        // Each row reads as one element, "Version, 1.0" (as VoiceOver says it): title, then value.
        let version = value("about.version", title: "Version")
        let build = value("about.build", title: "Build")
        let date = value("about.date", title: "Built")
        let revision = value("about.revision", title: "Revision")
        print("UISIM about: version \(version), build \(build), built \(date)")
        XCTAssertTrue(matches(version, #"^\d+(\.\d+){1,2}$"#), "version \"\(version)\"")
        XCTAssertTrue(matches(build, #"^\d+$"#), "build \"\(build)\"")
        XCTAssertTrue(matches(date, #"^\d{4}-\d{2}-\d{2} \d{2}:\d{2} UTC$"#),
                      "build date \"\(date)\": the build was not stamped")
        XCTAssertTrue(matches(revision, #"^[0-9a-f]{12,}(-dirty)?$"#), "revision \"\(revision)\"")

        let releaseNotes = app.descendants(matching: .any)["about.releaseNotes"].firstMatch
        if !releaseNotes.isHittable { app.swipeUp() }
        XCTAssertTrue(releaseNotes.waitForExistence(timeout: 5), "Release Notes from About")
        releaseNotes.tap()
        XCTAssertTrue(app.staticTexts["releaseNotes.\(build).0"].waitForExistence(timeout: 5),
                      "notes for the installed version and build")

        app.navigationBars.buttons.firstMatch.tap()
        app.buttons["about.done"].firstMatch.tap()
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "back on the screen after Done")
    }

    /// The row's value: its label without the leading "<title>, ".
    private func value(_ id: String, title: String) -> String {
        let element = app.staticTexts[id].firstMatch
        XCTAssertTrue(element.waitForExistence(timeout: 5), id)
        let text = element.label
        let prefix = "\(title), "
        XCTAssertTrue(text.hasPrefix(prefix), "\(id) reads \"\(text)\", expected it to start with \"\(prefix)\"")
        return String(text.dropFirst(prefix.count))
    }

    private func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: .regularExpression) != nil
    }
}
