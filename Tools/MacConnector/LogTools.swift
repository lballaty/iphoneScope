// File: Tools/MacConnector/LogTools.swift
// Description: The connector's log tools (stage B): log_summary, log_errors, log_since, log_search and health_check.
//              They read the camera phone's always-on log exactly as "Send diagnostics" / "View the log" give it
//              (the same package, asked for over the link; the camera phone logs "log read by Mac connector
//              <tool>"), and nothing more. The phone has already replaced typed text with "‹text N›" and logs no
//              device or install ID; as a second guard every line passes again through the app's own redaction
//              (DigiScope/DiagnosticsText.swift, compiled unchanged). Output is capped (500 lines at most). The
//              package is unpacked with macOS's ditto into a temporary folder, read, and removed.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): reads app-log.2.jsonl too (oldest first); kept problem logs never taken for the live log
import Foundation

/// One always-on log line (DigiScope/DiagnosticsLog.swift: t, lvl, ev, src, cap, sess, seq; app/dev/ios/role are
/// left out of the tools' output).
struct LogLine {
    var time: Date?
    var t: String
    var level: String
    var event: String
    var capture: String?
    var source: String
    var session: String
    var seq: Int

    var isProblem: Bool {
        level == "error" || level == "warning" || event.contains("self-check") || event.contains("FAILED")
            || event.contains("UNEXPECTEDLY")
    }

    /// "08:01:02.345 ERROR [capture c12] photo save FAILED: …" (UTC time of day; the date is in log_summary).
    var text: String {
        let clock = t.split(separator: "T").last.map { String($0.replacingOccurrences(of: "Z", with: "")) } ?? t
        let lvl = level == "info" ? "info" : level.uppercased()
        return "\(clock) \(lvl)\(capture.map { " [capture \($0)]" } ?? "") \(event)"
    }
}

struct LogPackage {
    var summary: String
    var lines: [LogLine]
    var arrived: Date

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    static func parseTime(_ s: String) -> Date? {
        iso.date(from: s) ?? ISO8601DateFormatter().date(from: s)
    }

    /// Unpacks the zip (ditto, part of macOS) and reads summary.txt and the log files, oldest first.
    static func read(zip: URL) throws -> LogPackage {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("justscope-log-\(UUID().uuidString.prefix(8))")
        defer { try? FileManager.default.removeItem(at: dir); try? FileManager.default.removeItem(at: zip) }
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", zip.path, dir.path]
        try ditto.run()
        ditto.waitUntilExit()
        guard ditto.terminationStatus == 0 else { throw AssistantError("The camera phone's log package could not be unpacked.") }
        var files: [String: URL] = [:]
        if let walker = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) {
            // Kept problem logs (kept/<snapshot>/app-log.jsonl …) share the live log's names: never taken for it.
            for case let url as URL in walker where !url.path.contains("/kept/") { files[url.lastPathComponent] = url }
        }
        let summary = files["summary.txt"].flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "(no summary in the package)"
        var lines: [LogLine] = []
        // Oldest first: the always-on log keeps three parts (feat/loglonger).
        for name in ["app-log.2.jsonl", "app-log.1.jsonl", "app-log.jsonl"] {
            guard let url = files[name], let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for raw in text.split(separator: "\n") {
                guard let json = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] else { continue }
                let t = json["t"] as? String ?? ""
                lines.append(LogLine(time: parseTime(t), t: t, level: json["lvl"] as? String ?? "info",
                                     event: DiagnosticsText.redactUserText(json["ev"] as? String ?? ""),
                                     capture: json["cap"] as? String, source: json["src"] as? String ?? "",
                                     session: json["sess"] as? String ?? "", seq: json["seq"] as? Int ?? 0))
            }
        }
        return LogPackage(summary: DiagnosticsText.redactUserText(summary), lines: lines, arrived: Date())
    }
}

@MainActor
enum LogTools {
    static let maxLines = 500
    /// A package is reused for this long, so a few tool calls in a row ask the phone once.
    static let reuseFor = 20.0
    private static var cached: LogPackage?

    /// How the package is obtained (the connector's link; the loopback test may replace it).
    static var fetch: (String) async throws -> URL = { reason in try await ConnectorTarget.shared.requestLogPackage(reason: reason) }

    /// Forgets the reused package (the loopback test, to fetch a second one).
    static func forgetPackage() { cached = nil }

    static func package(for tool: String, range: String) async throws -> LogPackage {
        if let cached, Date().timeIntervalSince(cached.arrived) < reuseFor { return cached }
        let zip = try await fetch("Mac connector \(tool)\(range.isEmpty ? "" : " \(range)")")
        let p = try LogPackage.read(zip: zip)
        cached = p
        CaptureDiagnostics.mark("connector: log read for \(tool): \(p.lines.count) lines")
        return p
    }

    /// "since" (ISO 8601 time) or "minutes" (the last N minutes); nil = the whole log.
    static func since(_ args: [String: Any]) throws -> (date: Date?, label: String) {
        if let s = args["since"] as? String {
            guard let d = LogPackage.parseTime(s) else { throw AssistantError("“since” must be a time like 2026-12-12T08:00:00Z.") }
            return (d, "since \(s)")
        }
        if let m = (args["minutes"] as? Double) ?? (args["minutes"] as? Int).map(Double.init) {
            guard m > 0 else { throw AssistantError("“minutes” must be more than 0.") }
            return (Date().addingTimeInterval(-m * 60), "last \(Int(m)) min")
        }
        return (nil, "")
    }

    static func limit(_ args: [String: Any], default value: Int) -> Int {
        let asked = (args["limit"] as? Int) ?? (args["limit"] as? Double).map(Int.init) ?? value
        return max(1, min(maxLines, asked))
    }

    static func listing(_ lines: [LogLine], cap: Int, what: String) -> String {
        if lines.isEmpty { return "No \(what)." }
        let shown = lines.suffix(cap)
        let head = lines.count > cap ? "\(lines.count) \(what); the newest \(cap) shown:" : "\(lines.count) \(what):"
        return ([head] + shown.map(\.text)).joined(separator: "\n")
    }

    // MARK: Tools

    static func summary(_ args: [String: Any]) async throws -> String {
        let p = try await package(for: "log_summary", range: "")
        let errors = p.lines.filter { $0.level == "error" }.count, warnings = p.lines.filter { $0.level == "warning" }.count
        let checks = p.lines.filter { $0.event.contains("self-check") }
        let first = p.lines.first?.t ?? "-", last = p.lines.last?.t ?? "-"
        var out = p.summary.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.count > 6000 { out = String(out.prefix(6000)) + "\n… (summary cut at 6000 characters)" }
        out += "\n\nLog: \(p.lines.count) lines from \(first) to \(last); \(errors) errors, \(warnings) warnings, "
            + "\(checks.count) self-check lines\(checks.contains { $0.event.contains("FAILED") || $0.level == "error" } ? " (some FAILED)" : "")."
        return out
    }

    static func errors(_ args: [String: Any]) async throws -> String {
        let range = try since(args)
        let p = try await package(for: "log_errors", range: range.label)
        let context = max(0, min(5, (args["context"] as? Int) ?? 2))
        let lines = p.lines
        var picked = IndexSet()
        var problems = 0
        for (i, line) in lines.enumerated() where line.isProblem && (range.date == nil || (line.time ?? .distantPast) >= range.date!) {
            problems += 1
            picked.insert(integersIn: max(0, i - context)...min(lines.count - 1, i + context))
        }
        if problems == 0 { return "No errors, warnings or self-check failures\(range.label.isEmpty ? "" : " (\(range.label))")." }
        var out = ["\(problems) error, warning or self-check lines\(range.label.isEmpty ? "" : " (\(range.label))"), with \(context) lines of context (» marks them):"]
        var previous: Int?
        for i in picked {
            if out.count > maxLines { out.append("… (cut at \(maxLines) lines; ask with a later “since”)"); break }
            if let previous, i > previous + 1 { out.append("  …") }
            out.append("\(lines[i].isProblem ? "»" : " ") \(lines[i].text)")
            previous = i
        }
        return out.joined(separator: "\n")
    }

    static func sinceTool(_ args: [String: Any]) async throws -> String {
        let range = try since(args)
        guard range.date != nil else { throw AssistantError("Give “since” (a time) or “minutes”.") }
        let p = try await package(for: "log_since", range: range.label)
        let lines = p.lines.filter { ($0.time ?? .distantPast) >= range.date! }
        return listing(lines, cap: limit(args, default: 200), what: "lines \(range.label)")
    }

    static func search(_ args: [String: Any]) async throws -> String {
        let query = (args["query"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        let capture = (args["capture"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        guard !query.isEmpty || !capture.isEmpty else { throw AssistantError("Give “query” (text in the event) or “capture” (a capture ID).") }
        let range = try since(args)
        let p = try await package(for: "log_search", range: range.label)
        let lines = p.lines.filter { line in
            (range.date == nil || (line.time ?? .distantPast) >= range.date!)
                && (query.isEmpty || line.event.range(of: query, options: [.caseInsensitive, .diacriticInsensitive]) != nil)
                && (capture.isEmpty || line.capture == capture)
        }
        let what = [query.isEmpty ? nil : "matching “\(query)”", capture.isEmpty ? nil : "of capture \(capture)", range.label.isEmpty ? nil : range.label]
            .compactMap { $0 }.joined(separator: ", ")
        return listing(lines, cap: limit(args, default: 200), what: "lines \(what)")
    }

    /// Counts the lines in `lines` whose event contains any of `needles`.
    static func count(_ lines: [LogLine], _ needles: [String]) -> Int {
        lines.filter { l in needles.contains { l.event.contains($0) } }.count
    }

    static func health(_ args: [String: Any]) async throws -> String {
        let minutes = max(1, min(24 * 60, (args["minutes"] as? Int) ?? (args["minutes"] as? Double).map(Int.init) ?? 30))
        let s = try await ConnectorTarget.shared.ready()
        let p = try await package(for: "health_check", range: "last \(minutes) min")
        let from = Date().addingTimeInterval(-Double(minutes) * 60)
        let w = p.lines.filter { ($0.time ?? .distantPast) >= from }
        var issues: [String] = []
        var fine: [String] = []

        // Now, from the camera's state.
        for warning in s.warnings { issues.append("Now: \(warning.text) (\(warning.level.rawValue))") }
        if let b = s.batteryPercent { (b < 30 ? { issues.append("Now: battery \(b)%") } : { fine.append("battery \(b)%") })() }
        if s.warnings.contains(where: { $0.id == "thermal" }) == false { fine.append("temperature normal") }
        if s.warnings.contains(where: { $0.id == "storage" }) == false { fine.append("storage OK") }
        if (s.pendingSaves ?? 0) > 0 { fine.append("\(s.pendingSaves!) photos being saved") }

        // The last N minutes of the log.
        let checks = w.filter { $0.event.contains("self-check") && ($0.level == "error" || $0.event.contains("FAILED")) }
        if !checks.isEmpty { issues.append("\(checks.count) self-check failures, e.g. “\(checks.last!.event.prefix(140))”") }
        let lost = count(w, ["photo save FAILED", "not saved", "stack failed", "burst frame failed", "timelapse failed",
                             "recording writer failed", "video save FAILED"])
        if lost > 0 { issues.append("\(lost) photos or videos not saved (save FAILED lines)") }
        let queued = count(w, ["save queued"]), saved = count(w, ["save done"])
        if queued > 0 { (queued > saved + (s.pendingSaves ?? 0) ? { issues.append("\(queued) saves queued but \(saved) done") } : { fine.append("\(saved) of \(queued) saves done") })() }
        let ignored = w.filter { $0.event.hasPrefix("shutter ignored") }
        if !ignored.isEmpty {
            let reasons = Dictionary(grouping: ignored, by: { String($0.event.dropFirst("shutter ignored: ".count).prefix(40)) })
                .map { "\($0.value.count)× \($0.key)" }.sorted().joined(separator: ", ")
            issues.append("\(ignored.count) shutter presses ignored (\(reasons))")
        }
        let drops = count(w, ["link: lost", "link dropped", "disconnected", "link (nw): failed", "send FAILED"])
        if drops > 0 { issues.append("\(drops) link drops or failures") } else { fine.append("link steady") }
        let unexpected = w.filter { $0.event.contains("ended UNEXPECTEDLY") }
        if !unexpected.isEmpty { issues.append("the app ended unexpectedly before (crash, freeze or forced end): \(unexpected.count)×") }
        let memory = count(w, ["memory warning"])
        if memory > 0 { issues.append("\(memory) memory warnings") }
        let hot = w.filter { $0.event.contains("thermal state serious") || $0.event.contains("thermal state critical") }
        if !hot.isEmpty { issues.append("the phone was hot (\(hot.last!.event.prefix(60)))") }
        let rate = count(w, ["lines dropped in one second"])
        if rate > 0 { issues.append("log lines dropped \(rate)× (something logged more than 60 lines a second)") }
        let errors = w.filter { $0.level == "error" }.count
        if errors > 0 && issues.isEmpty { issues.append("\(errors) error lines (see log_errors)") }

        let header = "Health of the camera phone, now and over the last \(minutes) min (\(w.count) log lines):"
        if issues.isEmpty {
            return "\(header) all working. " + fine.joined(separator: ", ") + "."
        }
        return ([header] + issues.map { "- \($0)" } + ["Fine: " + (fine.isEmpty ? "nothing else to note" : fine.joined(separator: ", ")) + ".",
                                                      "Details: log_errors with \"minutes\": \(minutes)."]).joined(separator: "\n")
    }

    static let formatGuide = """
         Lines read "HH:MM:SS.mmm LEVEL [capture ID] event" (UTC). Levels: info, WARNING, ERROR. A capture ID follows one \
        photo from "shutter pressed" through "save queued" to "photos saved"/"save done". Typed names show as ‹text N›. \
        Self-checks are error lines "log self-check: …" (save line without a capture ID; setups line with straight-quoted \
        text), "link self-check FAILED …" and "layout self-check FAILED …". "previous session … ended UNEXPECTEDLY" \
        means a crash, freeze or forced end. The log is what Send diagnostics sends, read from the camera phone.
        """

    static let all: [ConnectorTool] = [
        ConnectorTool(
            name: "log_summary", title: "Log Summary",
            description: "The camera phone's diagnostics summary (app version, phone model, session, settings, warnings, self-check results) and counts of the log's lines, errors and warnings." + formatGuide,
            properties: [:], required: [], readOnly: true, run: { try await summary($0) }),
        ConnectorTool(
            name: "log_errors", title: "Log Errors",
            description: "Error, warning and self-check lines from the camera phone's log, each with a few lines around it." + formatGuide,
            properties: ["since": ["type": "string", "description": "Only lines from this time (ISO 8601, UTC), e.g. 2026-12-12T08:00:00Z."],
                         "minutes": ["type": "number", "minimum": 1, "description": "Only the last N minutes (instead of since)."],
                         "context": ["type": "integer", "minimum": 0, "maximum": 5, "default": 2, "description": "Lines shown around each one."]],
            required: [], readOnly: true, run: { try await errors($0) }),
        ConnectorTool(
            name: "log_since", title: "Log Since",
            description: "The camera phone's log lines since a time (or the last N minutes), newest kept when over the limit (at most 500)." + formatGuide,
            properties: ["since": ["type": "string", "description": "ISO 8601 time, UTC."],
                         "minutes": ["type": "number", "minimum": 1, "description": "The last N minutes (instead of since)."],
                         "limit": ["type": "integer", "minimum": 1, "maximum": 500, "default": 200, "description": "Most lines returned."]],
            required: [], readOnly: true, run: { try await sinceTool($0) }),
        ConnectorTool(
            name: "log_search", title: "Log Search",
            description: "Camera phone log lines whose event contains a text (e.g. \"save\", \"link:\", \"shutter\"), or all lines of one capture ID (follow one photo from the shutter to Photos), at most 500." + formatGuide,
            properties: ["query": ["type": "string", "description": "Text in the event (case and accents ignored)."],
                         "capture": ["type": "string", "description": "A capture ID from another line."],
                         "since": ["type": "string", "description": "ISO 8601 time, UTC."],
                         "minutes": ["type": "number", "minimum": 1, "description": "The last N minutes."],
                         "limit": ["type": "integer", "minimum": 1, "maximum": 500, "default": 200, "description": "Most lines returned."]],
            required: [], readOnly: true, run: { try await search($0) }),
        ConnectorTool(
            name: "health_check", title: "Health Check",
            description: "One check of whether all is working on the camera phone: temperature, battery, storage and warnings now; then, over the last N minutes of its log, self-check failures, photos not saved, saves still pending, ignored shutter presses, link drops, unexpected ends, memory warnings, heat and log overflow. Answers \"all working\" or lists what isn't." + formatGuide,
            properties: ["minutes": ["type": "number", "minimum": 1, "maximum": 1440, "default": 30, "description": "How far back to look in the log."]],
            required: [], readOnly: true, run: { try await health($0) }),
    ]
}
