//
// File: Tools/Feedback/FeedbackMailCheck/main.swift
// Description: Checks "Send feedback"'s message on a Mac (DigiScope/FeedbackMail.swift): the three subjects ("justScope
//              idea" / "justScope problem" / "justScope feedback"), the body (the note first, trimmed, or "(no note)";
//              then the kind and the App and Device lines in the diagnostics summary's form), the share text with the
//              address on top, and that the log text holds the note's length but never its words. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/FeedbackMailCheck Tools/Feedback/FeedbackMailCheck/main.swift \
//                     DigiScope/FeedbackMail.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, send-feedback)
// Created: 2026-12-26
//

import Foundation

var failures = 0
func check(_ label: String, _ got: String, _ want: String) {
    if got == want { print("PASS \(label)") } else { print("FAIL \(label):\n  got  \(got.debugDescription)\n  want \(want.debugDescription)"); failures += 1 }
}
func check(_ label: String, _ ok: Bool, _ detail: String) {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail)"); failures += 1 }
}

// Subjects, as agreed (praise is sent as "feedback").
check("subject idea", FeedbackMail.subject(.idea), "justScope idea")
check("subject problem", FeedbackMail.subject(.problem), "justScope problem")
check("subject praise", FeedbackMail.subject(.praise), "justScope feedback")
check("three kinds, in order", FeedbackKind.allCases.map(\.rawValue).joined(separator: ","), "idea,problem,praise")

let app = "1.0 (10), built 2026-12-26 10:00 UTC, revision abc1234"
// Body: note first, then the kind, the App and the Device lines.
check("body with note",
      FeedbackMail.body(kind: .idea, note: "  Please add a dew heater timer.\n\n", appVersion: app, deviceModel: "iPhone13,2", systemVersion: "26.2"),
      "Please add a dew heater timer.\n\n---\njustScope feedback: Idea\nApp: \(app)\nDevice: iPhone13,2, iOS 26.2")
check("body without note",
      FeedbackMail.body(kind: .problem, note: " \n ", appVersion: app, deviceModel: "iPad13,1", systemVersion: "26.1"),
      "(no note)\n\n---\njustScope feedback: Problem\nApp: \(app)\nDevice: iPad13,1, iOS 26.1")
let praise = FeedbackMail.body(kind: .praise, note: "Řádek jedna\nřádek dvě", appVersion: app, deviceModel: "Mac14,2", systemVersion: "26.2")
check("body keeps a multi-line Czech note", praise.hasPrefix("Řádek jedna\nřádek dvě\n\n---\n"), praise)
check("body names praise", praise.contains("justScope feedback: Praise\n"), praise)
check("body: version line once", praise.components(separatedBy: "App: ").count == 2, praise)

// Share text: the address on top, then the same body.
let share = FeedbackMail.shareText(kind: .idea, note: "x", appVersion: app, deviceModel: "iPhone14,5", systemVersion: "26.2",
                                   address: "justscope@searchingfool.com")
check("share text", share, "To: justscope@searchingfool.com\n\n"
      + FeedbackMail.body(kind: .idea, note: "x", appVersion: app, deviceModel: "iPhone14,5", systemVersion: "26.2"))

// Log text: the kind and the length only.
let secret = "my secret observing site at 49.1N"
let logged = FeedbackMail.logText(kind: .problem, note: "  \(secret)  ")
check("log text", logged, "kind problem, note of \(secret.count) characters")
check("log text holds no note words", !logged.contains("secret") && !logged.contains("49.1"), logged)
check("log text, empty note", FeedbackMail.logText(kind: .praise, note: ""), "kind praise, note of 0 characters")

print(failures == 0 ? "FeedbackMailCheck: all passed" : "FeedbackMailCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
