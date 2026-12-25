//
// File: DigiScopeUITests/FramingEditTests.swift
// Description: The remote's Settings sheet: editing, cancelling, adding and deleting a saved framing, against the
//              in-app sample camera (simulator) or the connected camera phone (device suite, ui-tests.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>
// Created: 2026-12-12
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               build7-devicefix): English launch (the iPad runs Czech), Settings sheet through the quick choice
//
import XCTest

final class FramingEditTests: XCTestCase {
    private let app = XCUIApplication()
    #if targetEnvironment(simulator)
    private let selected = "ATX 95 + 25-60x, iPhone adapter with a long name"
    #else
    private var fixtureName: String?
    #endif

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    override func tearDown() {
        #if !targetEnvironment(simulator)
        if let fixtureName {
            let cancel = app.navigationBars.firstMatch.buttons["Cancel"]
            if cancel.exists, cancel.isHittable { cancel.tap() }
            _ = deleteFixture(named: fixtureName)
        }
        #endif
        XCUIDevice.shared.orientation = .portrait
        app.terminate()
    }

    #if targetEnvironment(simulator)
    func testRemoteSavedFramingEditAndCancel() {
        launchSampleRemote()
        let field = openEditor(for: selected)
        XCTAssertEqual(field.value as? String, "Swarovski ATX 95")
        field.tap()
        field.typeText(" fixture")
        let changed = (field.value as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        XCTAssertTrue(changed.contains("fixture"))
        let editor = app.navigationBars["Edit framing"]
        editor.buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        let reopened = openEditor(for: selected)
        XCTAssertEqual(reopened.value as? String, changed,
                       "The remote must receive the changed framing from the sample camera")
        reopened.tap()
        reopened.typeText(" cancelled")
        app.navigationBars["Edit framing"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
        XCTAssertEqual(openEditor(for: selected).value as? String, changed)
    }

    func testRemoteUnselectedFramingAndNewFramingOpen() {
        XCUIDevice.shared.orientation = .portrait
        launchSampleRemote()
        XCTAssertEqual(openEditor(for: "Moon").value as? String, "Refractor 80")
        app.navigationBars["Edit framing"].buttons["Cancel"].tap()
        let new = app.buttons["New framing…"].firstMatch
        XCTAssertTrue(reveal(new))
        new.tap()
        XCTAssertTrue(app.navigationBars["New framing"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.navigationBars["New framing"].buttons["Save"].isEnabled)
        app.navigationBars["New framing"].buttons["Cancel"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    func testRemoteFramingDeletionConfirmation() {
        launchSampleRemote()
        XCTAssertTrue(deleteFixture(named: "Moon"))
    }

    private func launchSampleRemote() {
        app.launchArguments = ["-diagCapture", "YES", "-diagFakeRemote", "YES",
                               "-isRemoteMode", "YES", "-diagSetupsTest", "sample"] + Self.english
        launchAndOpenSetups()
    }
    #else
    func testConnectedRemoteFramingEdit() {
        let name = "UI framing \(UUID().uuidString)"
        // Stay within the app's name limit before any test data is sent to the camera.
        let fixture = String(name.prefix(40))
        app.launchArguments = ["-diagCapture", "YES", "-isRemoteMode", "YES"] + Self.english
        launchAndOpenSetups()
        let new = app.buttons["New framing…"].firstMatch
        XCTAssertTrue(reveal(new))
        new.tap()
        XCTAssertTrue(app.navigationBars["New framing"].waitForExistence(timeout: 5))
        let nameField = app.textFields["Name"]
        nameField.tap()
        nameField.typeText(fixture)
        fixtureName = fixture
        app.navigationBars["New framing"].buttons["Save"].tap()

        let detail = openEditor(for: fixture)
        detail.tap()
        detail.typeText("Remote framing regression")
        app.navigationBars["Edit framing"].buttons["Save"].tap()
        let saved = openEditor(for: fixture)
        XCTAssertEqual(saved.value as? String, "Remote framing regression",
                       "The connected camera must return the saved framing value")
        saved.tap()
        saved.typeText(" cancelled")
        app.navigationBars["Edit framing"].buttons["Cancel"].tap()
        XCTAssertEqual(openEditor(for: fixture).value as? String, "Remote framing regression")
        app.navigationBars["Edit framing"].buttons["Cancel"].tap()
        fixtureName = nil
        // The device runner restores the original library if this cleanup attempt times out.
        XCTAssertTrue(deleteFixture(named: fixture))
        print("FRAMING_EDITOR_SAVED_READBACK")
    }
    #endif

    private func deleteFixture(named name: String) -> Bool {
        guard app.navigationBars["Settings"].exists else { return false }
        let edit = app.buttons["Edit framing \(name)"].firstMatch
        let delete = app.buttons["Delete framing \(name)"].firstMatch
        guard reveal(delete) else { return false }
        delete.tap()
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "After tapping Delete for the framing fixture"
        add(screenshot)
        let confirmation = app.alerts.containing(.staticText, identifier: "Delete framing “\(name)”?").firstMatch
        guard confirmation.waitForExistence(timeout: 4) else { return false }
        confirmation.buttons["Delete"].tap()
        let removed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: edit)
        return XCTWaiter.wait(for: [removed], timeout: 8) == .completed
    }

    /// English labels and numbers whatever the device's language: the test finds "Settings:", "Edit framing …" by name
    /// (build 7 device run 2026-12-25: the iPad ran in Czech and the Settings button was never found).
    private static let english = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    private func launchAndOpenSetups() {
        app.launch()
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Settings:")).firstMatch
        let connected = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == true AND enabled == true"), object: button)
        XCTAssertEqual(XCTWaiter.wait(for: [connected], timeout: 30), .completed, "Setups requires a connected camera")
        button.tap()
        // With saved settings the button opens the quick choice; the sheet is its "All settings…" (SetupsView.swift).
        let why = app.settingsSheetAfterTap(timeout: 5)
        XCTAssertNil(why, why ?? "")
    }

    private func reveal(_ element: XCUIElement) -> Bool {
        let list = app.collectionViews.firstMatch
        guard list.exists else { return false }
        let lower = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
        let middle = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.43))
        for _ in 0..<8 {
            if element.isHittable { return true }
            lower.press(forDuration: 0.1, thenDragTo: middle, withVelocity: .slow, thenHoldForDuration: 0.1)
        }
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Setups scrolled to find \(element.identifier)"
        add(screenshot)
        return element.isHittable
    }

    private func openEditor(for name: String) -> XCUIElement {
        let edit = app.buttons["Edit framing \(name)"].firstMatch
        XCTAssertTrue(reveal(edit), "The saved framing must expose its own Edit button")
        edit.tap()
        XCTAssertTrue(app.navigationBars["Edit framing"].waitForExistence(timeout: 5),
                      "Tapping Edit on the framing row must open the editor")
        let field = app.textFields.element(boundBy: 1) // Name, then the first customizable framing field.
        XCTAssertTrue(field.waitForExistence(timeout: 4))
        return field
    }
}
