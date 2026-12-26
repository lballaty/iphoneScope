//
// File: DigiScopeUITests/MountingUITests.swift
// Description: Mounting mode by hand on the camera phone (Design/Mounting-Mode.md; operator 2026-12-26 14:45: "making the
//              screen insensitive for when the mounting is happening"). Taps the Mounting button, then touches the screen
//              as a hand fitting the phone to the scope would: 40 taps at random places, 12 swipes, 2 pinches, 2 holds
//              (never on Done or the UI-test strip). Mounting mode must stay on throughout. A short tap on Done must NOT
//              leave it; holding Done 2 s must. That no setting changed and nothing was taken is judged from the phone's
//              log by Tools/DeviceTests/check-mounting-logs.py --phase touch (no capture start, no command but
//              setMounting between on and off, a "touches ignored" line, "Done released after" for the short tap, and
//              off asked by "camera phone (Done held 1.5 s)").
//              Prints "UISIM Mounting <step> PASS|FAIL – <detail>". Camera phone only (an iPad is a remote).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, mountingmode)
// Created: 2026-12-26
//
import XCTest

final class MountingUITests: XCTestCase {
    private let app = XCUIApplication()

    override func setUp() { continueAfterFailure = true }

    private func report(_ step: String, _ ok: Bool, _ detail: String) {
        print("UISIM Mounting \(step) \(ok ? "PASS" : "FAIL") – \(detail)")
        XCTAssertTrue(ok, "\(step): \(detail)")
    }

    private func pause(_ s: Double) { RunLoop.current.run(until: Date().addingTimeInterval(s)) }

    func testMountingScreenIgnoresTouches() throws {
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom == .pad, "An iPad is the remote only")
        app.launchArguments = ["-diagCapture", "YES", "-diagUITest", "YES", "-isRemoteMode", "NO"]
        app.launch()
        let mount = app.buttons["mounting.on"].firstMatch
        guard mount.waitForExistence(timeout: 25) else { return report("launch", false, "no Mounting button (mounting.on)") }
        mount.tap()
        let banner = app.descendants(matching: .any)["mounting.banner"].firstMatch
        report("on", banner.waitForExistence(timeout: 6), "banner \(banner.exists ? "shown" : "missing")")
        pause(2.5)

        let window = app.windows.firstMatch.frame
        let done = app.buttons["mounting.done"].firstMatch
        let doneFrame = done.frame.insetBy(dx: -20, dy: -20)
        let strip = ["diag.mark", "diag.check", "diag.set"].map { app.descendants(matching: .any)[$0].firstMatch }
            .filter { $0.exists }.reduce(CGRect.null) { $0.union($1.frame.insetBy(dx: -10, dy: -10)) }
        var rng = SystemRandomNumberGenerator()
        func randomPoint() -> CGPoint {
            for _ in 0..<50 {
                let p = CGPoint(x: .random(in: window.minX + 4...window.maxX - 4, using: &rng),
                                y: .random(in: window.minY + 4...window.maxY - 4, using: &rng))
                if !doneFrame.contains(p) && !strip.contains(p) { return p }
            }
            return CGPoint(x: window.midX, y: window.minY + window.height * 0.4)
        }
        func coordinate(_ p: CGPoint) -> XCUICoordinate {
            app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
        }
        for _ in 0..<40 { coordinate(randomPoint()).tap() }
        for _ in 0..<12 { coordinate(randomPoint()).press(forDuration: 0.05, thenDragTo: coordinate(randomPoint())) }
        for _ in 0..<2 { coordinate(randomPoint()).press(forDuration: 1.2) }
        app.pinch(withScale: 2.0, velocity: 1.5)
        app.pinch(withScale: 0.5, velocity: -1.5)
        pause(1)
        report("touches ignored", banner.exists && done.exists, "after 40 taps, 12 swipes, 2 holds, 2 pinches: mounting \(banner.exists ? "still on" : "LEFT")")

        done.tap()
        pause(1.5)
        report("short tap on Done", banner.exists, banner.exists ? "still mounting (a tap is not enough)" : "LEFT mounting mode on a short tap")

        done.press(forDuration: 2.0)
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: banner)
        let left = XCTWaiter.wait(for: [gone], timeout: 4) == .completed
        report("hold Done", left && app.buttons["mounting.on"].waitForExistence(timeout: 4),
               left ? "left mounting mode; the camera screen is back" : "still mounting after holding Done 2 s")
        pause(5)  // the restore self-check is logged 3 s after off
    }
}
