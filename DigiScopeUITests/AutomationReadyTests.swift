//
// File: DigiScopeUITests/AutomationReadyTests.swift
// Description: The device runs' automation warm-up (Tools/DeviceTests/uisession.sh automation_warmup,
//              Tools/DeviceTests/ONE-SESSION.md). It does nothing with justScope: reaching the test body means iOS has
//              turned UI automation on for this runner, which is when a passcode-protected device may first ask
//              "Enter iPad Passcode for XCTest — Enable UI Automation". The scripts run it first on each device, wait
//              (up to 15 min, with a notification) while iOS waits for the passcode, and start the real suites only
//              once it passed, so they reuse that permission instead of each timing out after about 60 s.
//              Prints "UISIM AutomationReady PASS – …" with the device's model, system and orientation.
//              Also lists the variant method names of OneSessionVariants.swift it can parse (a self-check of the
//              one-session naming), as "UISIM AutomationReady variants PASS|FAIL – …".
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession)
// Created: 2026-12-29
//
import XCTest

final class AutomationReadyTests: XCTestCase {
    func testAutomationReady() throws {
        // Reading the orientation goes through the automation service, so it fails if automation is not really on.
        let orientation = XCUIDevice.shared.orientation
        let d = UIDevice.current
        print("UISIM AutomationReady PASS – automation mode on: \(d.model), \(d.systemName) \(d.systemVersion), orientation \(orientation.rawValue)")

        let probe = OneSessionVariant.overrides(forTestName: "-[DigiScopeUITests.LayoutMatrixUITests testRemoteScreens_cs_sideways]")
        let ok = probe == ["LAYOUT_LANG": "cs", "UISIM_ORIENTATION": "sideways"]
            && OneSessionVariant.overrides(forTestName: "-[DigiScopeUITests.LayoutMatrixUITests testCameraScreens]").isEmpty
        print("UISIM AutomationReady variants \(ok ? "PASS" : "FAIL") – testRemoteScreens_cs_sideways → \(probe.sorted { $0.key < $1.key })")
        XCTAssertTrue(ok, "one-session variant names are not parsed as expected")
    }
}
