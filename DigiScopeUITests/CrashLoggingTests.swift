//
// File: DigiScopeUITests/CrashLoggingTests.swift
// Description: Device regression tests for build 8's iPhone 13 crash (NSException from AVFoundation: white-balance gains
//              outside 1...maxWhiteBalanceGain) and for the logging that must name such a crash:
//              - testWhiteBalanceSelfCheckOnTheRealCamera: the test strip's "wbcheck" command hands the real camera green
//                0.99, red max + 0.2 and blue NaN through CameraModel.safeTemperatureAndTint. Without the limiting
//                AVFoundation raises and the app aborts; with it, diag.state shows test.wbcheck=PASS and the app is alive.
//              - testUncaughtExceptionIsNamedByTheNextLaunch: "raise:<token>" raises an NSException on purpose (UI-test
//                launches only); the app must end, and the next launch's "previous session … ended UNEXPECTEDLY" line
//                (diag.state log.previousEnd) must carry that exception's name and token.
//              Camera phone only (an iPad is always the remote). Run by Tools/DeviceTests/crashlog.sh, which also
//              checks the log lines and expects exactly one new crash report (the deliberate one).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 9)
// Created: 2026-12-25
//

import XCTest
import UIKit

final class CrashLoggingTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private func requirePhone() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone, "An iPad is always the remote: no camera checks")
    }

    func testWhiteBalanceSelfCheckOnTheRealCamera() throws {
        try requirePhone()
        let u = UserSimulation(role: .camera)
        try u.launch()
        u.step("white balance self-check (green 0.99, red max+0.2, blue NaN through the real camera)", settle: 1.5,
               until: { $0["test.wbcheck"] != nil }, maxWait: 10, { _ = u.sendCommand("wbcheck") }) { s in
            [UserSimulation.Check(what: "white balance self-check verdict", expected: "PASS",
                                  actual: s["test.wbcheck"] ?? "none", ok: s["test.wbcheck"] == "PASS")]
        }
        let alive = u.app.state == .runningForeground
        u.report("app alive after the self-check", ok: alive, alive ? "still running in the foreground"
                                                                  : "app state \(u.app.state.rawValue) (it ended: the gains were not limited)")
        u.summary("white balance self-check")
    }

    func testUncaughtExceptionIsNamedByTheNextLaunch() throws {
        try requirePhone()
        let token = "t\(Int(Date().timeIntervalSince1970))"
        let u = UserSimulation(role: .camera)
        try u.launch()
        print("CRASHLOG token \(token)")
        // The app ends on purpose: XCTest reports that crash as an issue, expected here (and only a crash issue).
        let expected = XCTExpectedFailure.Options()
        expected.isStrict = false
        expected.issueMatcher = { $0.compactDescription.contains("crashed") }
        XCTExpectFailure("the app is made to crash on purpose (raise:\(token))", options: expected)
        u.sendCommand("raise:\(token)")
        let ended = u.app.wait(for: .notRunning, timeout: 20)
        u.report("test exception ends the app", ok: ended,
                 ended ? "the app ended after raise:\(token)" : "the app was still running 20 s later (state \(u.app.state.rawValue))")
        // iOS writes its crash report a moment after the process ends; the next launch must not race it.
        sleep(3)
        // The next launch, plain (same test switches): its strip's diag.state carries how the previous session ended.
        // (UserSimulation's launch found no strip within its 3 s right after the crash, iPhone 12 run 2026-12-26 00:23.)
        let next = XCUIApplication()
        next.launchArguments = u.app.launchArguments
        next.launch()
        let stateElement = next.descendants(matching: .any)["diag.state"].firstMatch
        var end = "none"
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline {
            if stateElement.exists, let part = stateElement.label.split(separator: ";").first(where: { $0.hasPrefix("log.previousEnd=") }) {
                end = String(part.dropFirst("log.previousEnd=".count))
                if end != "pending" { break }
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        let named = end.hasPrefix("unexpected, uncaught exception JustScopeUITestException") && end.contains(token)
        u.report("next launch names the exception", ok: named, "log.previousEnd=\(end)")
        u.summary("crash logging")
    }
}
