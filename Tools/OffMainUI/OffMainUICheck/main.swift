//
// File: Tools/OffMainUI/OffMainUICheck/main.swift
// Description: Mac check that on-screen state is set on the main thread only (DigiScope/OffMainUI.swift,
//              Design/Off-Main-UI.md). Build 12 crashed on the operator's iPhone 13 (2026-12-31 16:06:32 UTC, SIGBUS,
//              stack guard on a secondary thread): CameraModel.heavyRun (async, not on the main actor) called
//              show("Phone hot – waiting…") during the Stack cool-down; `message` was set on a Swift concurrency
//              thread and SwiftUI rebuilt the control panel there until its small stack overflowed.
//              Checks, with the real OffMainUI.swift: the hop line's exact text; onMain runs on the main thread at once
//              and hops from any other thread, logging each call site once; the self-check names a published value
//              written off the main thread (also when something subscribed to it), stays silent on the main thread,
//              reports once per name and says PROBE OK for the probe. Source scan of DigiScope/: show(shown:) hops to
//              the main thread before anything else; `message` is assigned nowhere else; no async CameraModel function
//              off the main actor writes a published value, or calls show() unless show() hops; heavyRun is on the main
//              actor; the self-check is started by CameraModel.start(). The scan first checks itself on the build 12
//              code (must FAIL) and on the fixed code (must PASS).
//              Usage: OffMainUICheck <DigiScope folder> [--hop-only]   (run by Tools/run-mac-checks.sh; --hop-only:
//              the build 12 patch, without the heavyRun and self-check items)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//         worktree-agent-afcdf55e167454309, build 13 hot-phone crash)
// Created: 2026-12-31
//

import Combine
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

/// Runs the main run loop until `done` or `timeout` seconds.
func spin(until done: () -> Bool, timeout: Double = 3) {
    let end = Date().addingTimeInterval(timeout)
    while !done() && Date() < end { RunLoop.main.run(until: Date().addingTimeInterval(0.01)) }
}

/// Runs `body` on another thread and waits for it (not DispatchQueue.global().sync: called from the main thread, that
/// runs the block on the main thread itself).
func offMain(_ body: @escaping () -> Void) {
    let done = DispatchSemaphore(value: 0)
    Thread { body(); done.signal() }.start()
    done.wait()
}

// MARK: - Hop line and onMain

check("hop line text",
      OffMainUI.hopLine(what: "message", file: "DigiScope/CameraModel.swift", line: 2454)
          == "[OFF_MAIN_UI] message from CameraModel.swift:2454 set off the main thread; moved to main",
      OffMainUI.hopLine(what: "message", file: "DigiScope/CameraModel.swift", line: 2454))

var logged: [String] = []
var ranOnMain = false
let inlineHop = OffMainUI.onMain("message", file: "X/A.swift", line: 1, log: { logged.append($0) }) { ranOnMain = Thread.isMainThread }
check("onMain on the main thread runs at once, no hop, no log", !inlineHop && ranOnMain && logged.isEmpty,
      "hopped \(inlineHop), ran on main \(ranOnMain), logged \(logged)")

let logLock = NSLock()
var bgLogged: [String] = []
var bodyThreads: [Bool] = []
var hops: [Bool] = []
let group = DispatchGroup()
for i in 0..<3 {
    group.enter()
    DispatchQueue.global().async {
        // Two calls from one site (B.swift:10), one from another (B.swift:20).
        let hopped = OffMainUI.onMain("message", file: "X/B.swift", line: i < 2 ? 10 : 20,
                                      log: { l in logLock.lock(); bgLogged.append(l); logLock.unlock() }) {
            bodyThreads.append(Thread.isMainThread)
        }
        logLock.lock(); hops.append(hopped); logLock.unlock()
        group.leave()
    }
    group.wait()
}
spin(until: { bodyThreads.count == 3 })
check("onMain off the main thread hops; each body runs on the main thread",
      hops == [true, true, true] && bodyThreads == [true, true, true], "hops \(hops), bodies on main \(bodyThreads)")
check("hop logged once per call site", bgLogged == [
    "[OFF_MAIN_UI] message from B.swift:10 set off the main thread; moved to main",
    "[OFF_MAIN_UI] message from B.swift:20 set off the main thread; moved to main",
], "\(bgLogged)")

// MARK: - Self-check

final class Watched: ObservableObject {
    @Published var message: String?
    @Published var count = 0
    @Published var subscribed = 1.0
}
let watched = Watched()
var reports: [String] = []
let selfCheck = OffMainSelfCheck(watching: watched, name: "Watched") { reports.append($0) }
var keep: Set<AnyCancellable> = []
watched.$subscribed.sink { _ in }.store(in: &keep)   // storage becomes a publisher: the value is still found

watched.message = "on main"
spin(until: { false }, timeout: 0.2)
check("self-check silent for a write on the main thread", reports.isEmpty, "\(reports)")

offMain { watched.message = "off main" }
spin(until: { !reports.isEmpty })
check("self-check names a value written off the main thread",
      reports.count == 1 && reports[0].hasPrefix("[OFF_MAIN_UI] SELF-CHECK FAIL: Watched.message written off the main thread"),
      "\(reports)")
offMain { watched.message = "off main again" }
spin(until: { false }, timeout: 0.3)
check("self-check reports each name once", reports.count == 1, "\(reports)")
offMain { watched.subscribed = 2 }
spin(until: { reports.count == 2 })
check("self-check names a subscribed value", reports.count == 2 && reports[1].contains("Watched.subscribed written off"),
      "\(reports)")

let probe = OffMainProbeModel()
var probeReports: [String] = []
let probeCheck = OffMainSelfCheck(watching: probe, name: "OffMainProbe", probe: true) { probeReports.append($0) }
offMain { probe.value += 1 }
spin(until: { !probeReports.isEmpty })
check("probe says PROBE OK", probeReports.first?.hasPrefix("[OFF_MAIN_UI] SELF-CHECK PROBE OK: caught OffMainProbe.value") == true,
      "\(probeReports)")
withExtendedLifetime((selfCheck, probeCheck)) {}

check("self-check wanted: test launches in every build", OffMainUI.selfCheckWanted(testLaunch: true))

// MARK: - Source scan

/// A function in Swift source: its name, attributes line(s) just above, signature and body text.
struct Function {
    let name: String
    let line: Int
    let header: String   // attributes above + signature
    let body: String
    let indent: Int      // spaces before `func` (4: a member of a type or extension)
}

/// Swift source with comments and string contents blanked (so braces and names inside them don't count).
func stripped(_ s: String) -> String {
    var out = ""
    var i = s.startIndex
    var inString = false
    var lineComment = false
    var blockDepth = 0
    while i < s.endIndex {
        let c = s[i]
        let next = s.index(after: i) < s.endIndex ? s[s.index(after: i)] : "\0"
        if lineComment {
            if c == "\n" { lineComment = false; out.append(c) } else { out.append(" ") }
        } else if blockDepth > 0 {
            if c == "*" && next == "/" { blockDepth -= 1; out.append("  "); i = s.index(after: i) }
            else { out.append(c == "\n" ? "\n" : " ") }
        } else if inString {
            if c == "\\" { out.append("  "); i = s.index(after: i) }
            else if c == "\"" { inString = false; out.append(c) }
            else { out.append(c == "\n" ? "\n" : " ") }
        } else if c == "/" && next == "/" { lineComment = true; out.append(" ") }
        else if c == "/" && next == "*" { blockDepth += 1; out.append("  "); i = s.index(after: i) }
        else if c == "\"" { inString = true; out.append(c) }
        else { out.append(c) }
        if i < s.endIndex { i = s.index(after: i) }
    }
    return out
}

func functions(in source: String) -> [Function] {
    let clean = stripped(source)
    let lines = clean.components(separatedBy: "\n")
    let funcRe = try! NSRegularExpression(pattern: #"^\s*(?:@[\w()]+\s+)*(?:(?:private|fileprivate|internal|public|nonisolated|static|override|final|@MainActor|@discardableResult)\s+)*func\s+(\w+)"#)
    var result: [Function] = []
    for (n, l) in lines.enumerated() {
        guard let m = funcRe.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)),
              let r = Range(m.range(at: 1), in: l) else { continue }
        var above: [String] = []
        var k = n - 1
        while k >= 0, lines[k].trimmingCharacters(in: .whitespaces).hasPrefix("@") || lines[k].trimmingCharacters(in: .whitespaces).isEmpty {
            above.insert(lines[k], at: 0); k -= 1
            if above.count > 4 { break }
        }
        // Body: from the first "{" after the signature to its matching "}".
        var depth = 0, started = false
        var sig = "", body = ""
        var j = n
        outer: while j < lines.count {
            for ch in lines[j] {
                if !started { if ch == "{" { started = true; depth = 1 } else { sig.append(ch) }; continue }
                if ch == "{" { depth += 1 } else if ch == "}" { depth -= 1; if depth == 0 { break outer } }
                body.append(ch)
            }
            if started { body.append("\n") } else { sig.append(" ") }
            j += 1
        }
        result.append(Function(name: String(l[r]), line: n + 1, header: above.joined(separator: " ") + " " + sig, body: body,
                               indent: l.prefix(while: { $0 == " " }).count))
    }
    return result
}

/// The fixed form: show(shown:) begins with a main-thread guard that hops through OffMainUI.onMain.
func showHops(_ fns: [Function]) -> Bool {
    guard let show = fns.first(where: { $0.name == "show" && $0.header.contains("shown") }) else { return false }
    let body = show.body.trimmingCharacters(in: .whitespacesAndNewlines)
    guard body.hasPrefix("guard Thread.isMainThread else") else { return false }
    let guardEnd = body.range(of: "return")?.lowerBound ?? body.startIndex
    let guardText = body[..<guardEnd]
    return guardText.contains("OffMainUI.onMain(") || guardText.contains("DispatchQueue.main.async")
}

struct ScanResult { var problems: [String] }

/// Scans CameraModel sources: `files` maps a file name to its text.
func scan(_ files: [String: String]) -> ScanResult {
    var problems: [String] = []
    var published = Set<String>()
    let pubRe = try! NSRegularExpression(pattern: #"@Published(?:\s+private\(set\)|\s+private)?\s+var\s+(\w+)"#)
    for (_, text) in files {
        for m in pubRe.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            if let r = Range(m.range(at: 1), in: text) { published.insert(String(text[r])) }
        }
    }
    var all: [(file: String, fn: Function)] = []
    for (file, text) in files.sorted(by: { $0.key < $1.key }) { all += functions(in: text).map { (file, $0) } }
    let fns = all.map(\.fn)
    let hops = showHops(fns)
    if !hops { problems.append("show(shown:) sets `message` without first hopping to the main thread (guard Thread.isMainThread … OffMainUI.onMain)") }
    // `message` is assigned only inside show(shown:).
    let assignRe = try! NSRegularExpression(pattern: #"(?<![\w.])(?:self\.)?message\s*=(?!=)"#)
    for (file, text) in files {
        let clean = stripped(text)
        for (n, l) in clean.components(separatedBy: "\n").enumerated()
        where assignRe.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)) != nil && !l.contains("let message") && !l.contains("var message") {
            let inside = all.contains { $0.file == file && $0.fn.name == "show" && $0.fn.header.contains("shown")
                && n + 1 > $0.fn.line && n + 1 <= $0.fn.line + $0.fn.body.components(separatedBy: "\n").count }
            if !inside { problems.append("\(file):\(n + 1): `message` assigned outside show(shown:)") }
        }
    }
    // Async functions off the main actor.
    let asyncRe = try! NSRegularExpression(pattern: #"\)\s*async\b"#)
    let showCallRe = try! NSRegularExpression(pattern: #"(?<![\w.])(?:self\.)?show\("#)
    for (file, fn) in all {
        let isAsync = asyncRe.firstMatch(in: fn.header, range: NSRange(fn.header.startIndex..., in: fn.header)) != nil
        // A function nested in another (indented deeper than a member) takes that function's actor; members only.
        guard isAsync, !fn.header.contains("@MainActor"), fn.indent <= 4 else { continue }
        // Closures inside that hop back to the main actor are fine; only direct statements count.
        let direct = fn.body.components(separatedBy: "\n").filter { !$0.contains("@MainActor") && !$0.contains("DispatchQueue.main") }
            .joined(separator: "\n")
        if showCallRe.firstMatch(in: direct, range: NSRange(direct.startIndex..., in: direct)) != nil && !hops {
            problems.append("\(file):\(fn.line): \(fn.name) (async, not on the main actor) calls show(), and show() does not hop to the main thread")
        }
        for p in published {
            let re = try! NSRegularExpression(pattern: #"(?<![\w.])(?:self\.)?\#(p)\s*(?:[+\-]?=)(?!=)"#)
            for l in direct.components(separatedBy: "\n")
            where re.firstMatch(in: l, range: NSRange(l.startIndex..., in: l)) != nil && !l.contains("let \(p)") && !l.contains("var \(p)") {
                problems.append("\(file):\(fn.line): \(fn.name) (async, not on the main actor) writes the published \(p)")
            }
        }
    }
    return ScanResult(problems: problems)
}

// Self-test of the scan on the build 12 code (release/build12 CameraModel.swift, trimmed) and on the fixed code.
let oldCode = """
final class CameraModel: NSObject, ObservableObject {
    @Published var message: String?
    @Published var isCapturing = false
    func heavyRun<T>(_ name: String, _ body: () async throws -> T) async throws -> T {
        let wait = 3.0
        if wait > 0 {
            show("Phone hot – waiting a moment before the next run to let it cool")
            heavyRunCoolingDown = true
        }
        return try await body()
    }
    func show(_ text: LocalizedStringResource, file: String = #fileID, line: Int = #line) {
        show(shown: text.shown, english: text.english, file: file, line: line)
    }
    private func show(shown text: String, english: String, file: String, line: Int) {
        CaptureDiagnostics.mark("message shown: \\(english)", file: file, line: line)
        message = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            if message == text { message = nil }
        }
    }
}
"""
let oldResult = scan(["CameraModel.swift": oldCode])
check("scan FAILS the build 12 code (show without a hop, reachable from heavyRun)",
      oldResult.problems.contains { $0.contains("show(shown:) sets `message` without") }
          && oldResult.problems.contains { $0.contains("heavyRun (async, not on the main actor) calls show()") },
      "\(oldResult.problems)")
let offMainWrite = scan(["CameraModel.swift": oldCode.replacingOccurrences(of: "heavyRunCoolingDown = true", with: "isCapturing = true")])
check("scan FAILS a published write in an async function off the main actor",
      offMainWrite.problems.contains { $0.contains("heavyRun (async, not on the main actor) writes the published isCapturing") },
      "\(offMainWrite.problems)")
let strayMessage = scan(["CameraModel.swift": oldCode, "Other.swift": "extension CameraModel {\n    func f() {\n        sessionQueue.async { self.message = \"x\" }\n    }\n}\n"])
check("scan FAILS `message` assigned outside show(shown:)",
      strayMessage.problems.contains { $0.hasPrefix("Other.swift:3: `message` assigned outside") }, "\(strayMessage.problems)")
let fixedCode = oldCode.replacingOccurrences(of: """
    private func show(shown text: String, english: String, file: String, line: Int) {
        CaptureDiagnostics
""", with: """
    private func show(shown text: String, english: String, file: String, line: Int) {
        guard Thread.isMainThread else {
            OffMainUI.onMain("message", file: file, line: line, log: { _ in }) { self.show(shown: text, english: english, file: file, line: line) }
            return
        }
        CaptureDiagnostics
""")
let fixedResult = scan(["CameraModel.swift": fixedCode])
check("scan PASSES the fixed code", fixedResult.problems.isEmpty, "\(fixedResult.problems)")

// The app's sources.
let args = CommandLine.arguments
if args.count > 1 {
    let dir = URL(fileURLWithPath: args[1])
    var files: [String: String] = [:]
    let names = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
    for name in names where name.hasSuffix(".swift") {
        guard let text = try? String(contentsOf: dir.appendingPathComponent(name), encoding: .utf8),
              text.contains("extension CameraModel") || text.contains("final class CameraModel") else { continue }
        files[name] = text
    }
    check("app: CameraModel sources found", files["CameraModel.swift"] != nil, "no CameraModel.swift in \(dir.path)")
    let result = scan(files)
    check("app: on-screen messages and published values set on the main thread only", result.problems.isEmpty,
          result.problems.joined(separator: "\n    "))
    let model = files["CameraModel.swift"] ?? ""
    let modelFns = functions(in: model)
    // --hop-only: the build 12 patch (only the message hop; heavyRun and the self-check as they were).
    if !args.contains("--hop-only") {
        let heavy = modelFns.first { $0.name == "heavyRun" }
        check("app: heavyRun is on the main actor", heavy?.header.contains("@MainActor") == true,
              heavy.map { "heavyRun at CameraModel.swift:\($0.line) has no @MainActor" } ?? "heavyRun not found")
        let start = modelFns.first { $0.name == "start" && $0.body.contains("refreshFrameSettings") }
        check("app: CameraModel.start() starts the off-main self-check",
              start?.body.contains("startOffMainSelfCheck()") == true && model.contains("OffMainSelfCheck(watching: self"),
              "start() does not call startOffMainSelfCheck(), or the self-check does not watch the model")
        // The self-check holds its object weakly: the device probe's model must outlive the main-queue diff (device run
        // 2026-12-31 20:5x: no PROBE OK line, the model was already released).
        check("app: the probe keeps its model alive until the self-check has named the write",
              model.contains("withExtendedLifetime((probe, probeCheck))"), "the -diagOffMainProbe model is released too early")
    }
} else {
    check("usage: OffMainUICheck <DigiScope folder>", false, "no folder given")
}

print(failures == 0 ? "OffMainUICheck: all passed" : "OffMainUICheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
