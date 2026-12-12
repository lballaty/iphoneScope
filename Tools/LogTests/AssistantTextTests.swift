//
// File: Tools/LogTests/AssistantTextTests.swift
// Description: Mac test of the Siri/Shortcuts text rules (DigiScope/AssistantText.swift, compiled with
//              DigiScope/DiagnosticsText.swift by run.sh): a configuration or framing name the user typed
//              never reaches the always-on log through an assistant request's lines (asked, done, not done,
//              the saved-names list, the status answer's selection), while Siri's answer keeps the name;
//              and spoken names match saved ones (case, accents, spacing, unique beginning, no guessing
//              between two). Regression: before 2026-12-12 these lines named setups bare
//              ("load configuration (Moon)"), so typed names reached the always-on log.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
//

import Foundation

@main
struct AssistantTextTests {
    static var failures = 0

    static func check(_ name: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
        print("\(ok ? "PASS" : "FAIL") \(name)\(ok ? "" : ": " + detail())")
        if !ok { failures += 1 }
    }

    static func main() {
        let secret = "Zebra Finch Hide 7"
        let other = "Moon"

        // Every line an assistant request writes, built by the same functions the app uses.
        let request = AssistantText.request("load configuration", AssistantText.name(secret))
        let answer = "Configuration \(AssistantText.name(secret)) loaded: zoom 2.50, focus auto."
        let refusal = "No configuration called \(AssistantText.name(secret)). Saved: \(AssistantText.names([other, secret]))."
        let status = "Mode Single, zoom 1.0×, configuration \(AssistantText.name(secret)), framing \(AssistantText.name(other))"
        let lines = [
            AssistantText.askedLine(request, phone: "remote"),
            AssistantText.doneLine(request, answer: answer),
            AssistantText.notDoneLine(request, reason: refusal),
            AssistantText.doneLine("status", answer: status),
            "assistant: \(request) follow-up after 12.3 s: \(answer) (notification sent quietly)",
        ]
        for (i, line) in lines.enumerated() {
            let logged = DiagnosticsText.redactUserText(line)
            check("line \(i + 1): typed names hidden in the always-on log",
                  !logged.contains(secret) && !logged.contains("“\(other)”") && logged.contains("‹text "), logged)
            check("line \(i + 1): test-mode form keeps the line", DiagnosticsText.plainUserText(line) == line)
        }
        check("Siri's answer keeps the name", answer.contains(secret))
        check("asked line names source and phone",
              lines[0].hasPrefix("assistant: load configuration (") && lines[0].hasSuffix("asked by Siri/Shortcuts on the remote"), lines[0])
        check("empty saved list says none", AssistantText.names([]) == "none")

        // Spoken names.
        let saved = ["Moon", "Moon wide", "Birds – Hide 2", "Café"]
        check("exact", SetupNames.match("Moon", in: saved) == "Moon")
        check("case and spacing", SetupNames.match("birds hide 2", in: saved) == "Birds – Hide 2")
        check("accents", SetupNames.match("cafe", in: saved) == "Café")
        check("unique beginning", SetupNames.match("Moon w", in: saved) == "Moon wide")
        check("two candidates: no guess", SetupNames.match("Mo", in: saved) == nil)
        check("unknown: none", SetupNames.match("Venus", in: saved) == nil)
        check("only punctuation: none", SetupNames.match("–", in: saved) == nil)

        print(failures == 0 ? "assistant text rules: all PASS" : "assistant text rules: \(failures) FAIL")
        exit(failures == 0 ? 0 : 1)
    }
}
