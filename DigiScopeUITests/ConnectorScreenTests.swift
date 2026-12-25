//
// File: DigiScopeUITests/ConnectorScreenTests.swift
// Description: Simulator UI tests of the assistants screen and the approval card (DigiScope/Connector), at the 320 ×
//              693 pt Display Zoom size on iPhone and on iPad:
//              - the screen (-diagConnectorScreen YES): its state ("Not listening" off a Mac), the setup text for each
//                assistant with Copy, Stop (refuses at once, survives a relaunch) and Resume;
//              - the approval card (-diagConnectorApprovalDemo YES: two revert_edit requests through the real server
//                and queue): it names the assistant and the photo, shows "1 more waiting", fits inside the frame;
//                Allow then Don't allow gives "asked:allowed, asked:refused"; no answer within the limit
//                (-diagConnectorApprovalSeconds 10) then "Stop all assistants" gives "asked:timeout, asked:stopped".
//              Screenshots of the screen and the card go to $CONNECTOR_SHOTS (set by review-ui-simulator.sh as
//              TEST_RUNNER_CONNECTOR_SHOTS) and into the result bundle. Lines "REVIEWUI <test> PASS|FAIL" are printed.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06)
// Created: 2026-12-15
//

#if targetEnvironment(simulator)
import XCTest

final class ConnectorScreenTests: XCTestCase {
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

    private func launch(_ extra: [String]) {
        app.terminate()
        app.launchArguments = ["-diagCapture", "YES", "-diagReviewModule", "YES"] + extra
        if !isPad { app.launchArguments += ["-diagReviewFrame", "320x693"] }
        app.launch()
        for label in ["Allow Full Access", "Allow Access to All Photos", "Allow"] {
            let b = springboard.buttons[label]
            if b.waitForExistence(timeout: 3) { b.tap(); break }
        }
    }

    private func shot(_ name: String) {
        let screenshot = XCUIScreen.main.screenshot()
        let attachment = XCTAttachment(screenshot: screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["CONNECTOR_SHOTS"] {
            let device = isPad ? "iPad" : "iPhone-320x693"
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(device)-\(name).png")
            try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
            do { try screenshot.pngRepresentation.write(to: url); print("CONNECTORSHOT \(url.path)") }
            catch { print("CONNECTORSHOT not written: \(error)") }
        }
    }

    /// The element lies inside the pinned phone frame (iPhone) or the window (iPad).
    private func assertFits(_ element: XCUIElement, _ what: String) {
        let frame = app.otherElements["review.testFrame"].firstMatch
        let bounds = (!isPad && frame.exists) ? frame.frame : app.windows.firstMatch.frame
        XCTAssertTrue(bounds.insetBy(dx: -1, dy: -1).contains(element.frame), "\(what) fits: \(element.frame) in \(bounds)")
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// Drags the list a little at a time until the element is wholly inside the frame (a swipe overshoots).
    private func scrollIntoFrame(_ element: XCUIElement, in scroller: XCUIElement) {
        let frame = app.otherElements["review.testFrame"].firstMatch
        for _ in 0..<6 {
            let bounds = (!isPad && frame.exists) ? frame.frame : app.windows.firstMatch.frame
            guard element.exists, !bounds.contains(element.frame) else { return }
            let up = element.frame.maxY > bounds.maxY
            let start = scroller.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.7 : 0.4))
            start.press(forDuration: 0.05, thenDragTo: scroller.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.45 : 0.65)))
        }
    }

    func testScreenSetupTextAndStopSurvivesRelaunch() {
        // Start from "not stopped" for this launch only (the argument is not saved).
        launch(["-diagConnectorScreen", "YES", "-connectorStopped", "NO"])
        let screen = element("connector.screen")
        XCTAssertTrue(screen.waitForExistence(timeout: 20), "assistants screen shown")
        let state = element("connector.state")
        XCTAssertTrue(state.waitForExistence(timeout: 5))
        XCTAssertTrue(state.label.contains("Not listening"), "state off a Mac: \(state.label)")
        assertFits(state, "state")
        shot("connector-screen")

        let claude = element("connector.setup.claudeDesktop")
        XCTAssertTrue(claude.waitForExistence(timeout: 5), "Claude Desktop setup")
        claude.tap()
        // The expanded text lies below the fold at 320 × 693 pt: scroll to it (List rows exist only on screen).
        let snippet = element("connector.snippet.claudeDesktop")
        for _ in 0..<4 where !snippet.waitForExistence(timeout: 2) { screen.swipeUp() }
        XCTAssertTrue(snippet.waitForExistence(timeout: 5), "setup text shown")
        XCTAssertTrue(snippet.label.contains("mcpServers") && snippet.label.contains("justscope-mcp"), "setup text: \(snippet.label)")
        scrollIntoFrame(snippet, in: screen)
        assertFits(snippet, "setup text")
        let copy = element("connector.copy.claudeDesktop")
        copy.tap()
        XCTAssertTrue(copy.waitForExistence(timeout: 2) && copy.label.contains("Copied"), "copied: \(copy.label)")
        shot("connector-setup-claude")
        for id in ["chatgpt", "antigravity", "geminiCLI", "claudeCode"] {
            let row = element("connector.setup.\(id)")
            if !row.exists { screen.swipeUp() }
            XCTAssertTrue(row.waitForExistence(timeout: 3), "setup for \(id)")
        }

        let stop = element("connector.stop")
        for _ in 0..<4 where !(stop.exists && stop.isHittable) { screen.swipeDown() }
        XCTAssertTrue(stop.waitForExistence(timeout: 5))
        stop.tap()
        XCTAssertTrue(element("connector.stoppedNote").waitForExistence(timeout: 5), "stopped note")
        XCTAssertTrue(element("connector.resume").exists, "Resume offered")
        shot("connector-stopped")

        // A relaunch keeps Stop.
        launch(["-diagConnectorScreen", "YES"])
        XCTAssertTrue(element("connector.screen").waitForExistence(timeout: 20), "assistants screen after relaunch")
        let resume = element("connector.resume")
        XCTAssertTrue(resume.waitForExistence(timeout: 5), "still stopped after a relaunch")
        resume.tap()
        XCTAssertTrue(element("connector.stop").waitForExistence(timeout: 5), "resumed: Stop offered again")
    }

    func testApprovalAllowThenDontAllow() {
        launch(["-diagConnectorApprovalDemo", "YES", "-connectorStopped", "NO"])
        let card = element("connector.approval")
        XCTAssertTrue(card.waitForExistence(timeout: 30), "approval card shown")
        let question = element("connector.approval.question")
        XCTAssertTrue(question.label.contains("Claude") && question.label.contains("revert"), "names the assistant and the action: \(question.label)")
        XCTAssertTrue(element("connector.approval.photo").label.contains("pixels"), "names the photo")
        XCTAssertTrue(element("connector.approval.waiting").waitForExistence(timeout: 5), "the second request waits")
        for id in ["connector.approval.question", "connector.allow", "connector.deny", "connector.approval.stop"] { assertFits(element(id), id) }
        shot("connector-approval")
        element("connector.allow").tap()
        XCTAssertTrue(element("connector.approval.question").waitForExistence(timeout: 5), "the second request shown")
        XCTAssertFalse(element("connector.approval.waiting").exists, "nothing else waiting")
        element("connector.deny").tap()
        XCTAssertTrue(element("connector.approval").waitForNonExistence(timeout: 5), "card gone")
        let result = element("connector.demoResult")
        let done = expectation(for: NSPredicate(format: "label == 'demo: asked:allowed, asked:refused'"), evaluatedWith: result)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 15), .completed, "answers: \(result.label)")
    }

    func testApprovalTimeoutThenStop() {
        // 10 s per request: reading this screen through XCUITest takes seconds, and the test must catch the second
        // request inside its own limit (6 s was too short on 2026-12-15: the app log showed both timing out correctly).
        launch(["-diagConnectorApprovalDemo", "YES", "-diagConnectorApprovalSeconds", "10", "-connectorStopped", "NO", "-diagConnectorScreen", "YES"])
        XCTAssertTrue(element("connector.approval").waitForExistence(timeout: 30), "approval card shown")
        // No answer: after 10 s the first counts as Don't allow and the second is shown alone (with its own 10 s).
        let alone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element("connector.approval.waiting"))
        XCTAssertEqual(XCTWaiter().wait(for: [alone], timeout: 20), .completed, "first request timed out")
        XCTAssertTrue(element("connector.approval.stop").waitForExistence(timeout: 3), "the second request shown")
        element("connector.approval.stop").tap()
        XCTAssertTrue(element("connector.approval").waitForNonExistence(timeout: 5), "card gone after Stop")
        let result = element("connector.demoResult")
        let done = expectation(for: NSPredicate(format: "label == 'demo: asked:timeout, asked:stopped'"), evaluatedWith: result)
        XCTAssertEqual(XCTWaiter().wait(for: [done], timeout: 15), .completed, "answers: \(result.label)")
        // Stop is kept; resume so the next test starts clean.
        let resume = element("connector.resume")
        XCTAssertTrue(resume.waitForExistence(timeout: 5), "Stop shown on the screen")
        resume.tap()
        XCTAssertTrue(element("connector.stop").waitForExistence(timeout: 5), "resumed")
    }
}
#endif
