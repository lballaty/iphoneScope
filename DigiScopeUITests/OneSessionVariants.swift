//
// File: DigiScopeUITests/OneSessionVariants.swift
// Description: Per-test settings for running many layout and orientation combinations inside ONE XCTest session
//              (Tools/DeviceTests/ONE-SESSION.md). Each start of a UI test session on a passcode-protected iPhone or iPad
//              can make iOS ask for the passcode ("Enter iPad Passcode for XCTest — Enable UI Automation"), so the device
//              scripts now list every combination in one test-without-building run instead of one run per combination.
//              The runner's environment (TEST_RUNNER_…) is the same for the whole session, so a combination is named in
//              the test method instead: the words after the first "_" of the method name, e.g.
//                  testCameraScreens_cs            LAYOUT_LANG=cs
//                  testRemoteScreens_en_sideways   LAYOUT_LANG=en, UISIM_ORIENTATION=sideways
//                  testZoomShootScreen_upright     UISIM_ORIENTATION=upright
//              A word from the method name wins over the same key in the runner's environment. Unknown words are
//              ignored and printed ("UISIM OneSession unknown variant word …"), so a typo is visible in the output.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/onesession)
// Created: 2026-12-29
//
import Foundation

enum OneSessionVariant {
    /// Variant word → (environment key, value).
    static let words: [String: (key: String, value: String)] = [
        "en": ("LAYOUT_LANG", "en"),
        "cs": ("LAYOUT_LANG", "cs"),
        "sideways": ("UISIM_ORIENTATION", "sideways"),
        "upright": ("UISIM_ORIENTATION", "upright"),
    ]

    /// The method name from an XCTestCase name: "-[DigiScopeUITests.LayoutMatrixUITests testCameraScreens_cs]" → "testCameraScreens_cs".
    static func methodName(_ testName: String) -> String {
        var s = testName
        if s.hasPrefix("-[") { s.removeFirst(2) }
        if s.hasSuffix("]") { s.removeLast() }
        return s.split(separator: " ").last.map(String.init) ?? s
    }

    /// The settings a test's method name asks for (empty for a plain method such as "testCameraScreens").
    static func overrides(forTestName testName: String) -> [String: String] {
        let parts = methodName(testName).split(separator: "_").map(String.init)
        guard parts.count > 1 else { return [:] }
        var out: [String: String] = [:]
        for word in parts.dropFirst() {
            if let w = words[word] { out[w.key] = w.value } else { print("UISIM OneSession unknown variant word \"\(word)\" in \(testName)") }
        }
        return out
    }

    /// The runner's environment with the method name's settings on top.
    static func environment(forTestName testName: String,
                            base: [String: String] = ProcessInfo.processInfo.environment) -> [String: String] {
        base.merging(overrides(forTestName: testName)) { _, variant in variant }
    }
}
