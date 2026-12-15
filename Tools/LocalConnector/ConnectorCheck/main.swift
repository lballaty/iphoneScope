//
// File: Tools/LocalConnector/ConnectorCheck/main.swift
// Description: Mac proof of the local connector's first slice (Design/Mac-Local-Connector.md), with pass/fail gates:
//              - policy: unknown tool, refused class (delete, share, send), Stop, every bad-argument form, defaults;
//              - server, both eras (initialize handshake 2025-11-25; per-request _meta 2026-07-28, server/discover,
//                unsupported version -32022, no version): the three read tools on a fake photo source, and every
//                refusal path (unknown tool, refused class, malformed JSON, non-object, no method, bad arguments,
//                unknown method, no tool name), each a structured error plus exactly one always-on log line;
//              - the log line's form, and no full photo id or typed text in it;
//              - through the real helper (justscope-mcp) and the app-group socket host, driven by a scripted client
//                in both eras: every answer byte-identical to the server called directly, and one policy pinned:
//                the decision in each answer equals ConnectorPolicy.decide called directly (stands in for the relay);
//              - app not running: the helper still connects, refuses the same way, and fails a tool call fast with
//                app_not_running and a log line (time measured); the app opening and quitting mid-session;
//              - socket path too long: a structured error.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root): Tools/LocalConnector/test.sh
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
//

import Foundation

setvbuf(stdout, nil, _IONBF, 0)
signal(SIGPIPE, SIG_IGN)
var failures = 0
func gate(_ ok: Bool, _ text: String) {
    print("\(ok ? "PASS" : "FAIL") \(text)")
    if !ok { failures += 1 }
}
guard CommandLine.arguments.count >= 2 else { print("usage: connector-check <path to justscope-mcp>"); exit(2) }
let helperPath = CommandLine.arguments[1]

// MARK: Fake photo source

let longID = "8F3C2A71-5D0E-4B7C-9A11-2C3D4E5F6071/L0/001"
let secondID = "1A2B3C4D-0000-4B7C-9A11-2C3D4E5F6071/L0/001"
final class FakeSource: ConnectorPhotoSource {
    var access = "allowed"
    let photos = [
        ConnectorPhotoSummary(id: longID, taken: Date(timeIntervalSince1970: 1_797_000_000), width: 4032, height: 3024,
                              favourite: true, rejected: false, edited: true),
        ConnectorPhotoSummary(id: secondID, taken: Date(timeIntervalSince1970: 1_796_990_000), width: 3024, height: 4032,
                              favourite: false, rejected: true, edited: false),
    ]
    func status() async -> ConnectorLibraryStatus {
        access == "allowed" ? ConnectorLibraryStatus(access: access, counts: ["recent": 2, "album": 1, "all": 120], arriving: 1)
                            : ConnectorLibraryStatus(access: access)
    }
    func photos(source: String, limit: Int) async throws -> (list: [ConnectorPhotoSummary], total: Int) {
        guard access == "allowed" else { throw ConnectorToolFailure.noPhotosAccess }
        return (Array(photos.prefix(limit)), source == "all" ? 120 : 2)
    }
    func setupRecord(photo id: String) async throws -> ConnectorSetupRecord {
        guard access == "allowed" else { throw ConnectorToolFailure.noPhotosAccess }
        guard let p = photos.first(where: { $0.id == id }) else { throw ConnectorToolFailure.photoNotFound }
        return ConnectorSetupRecord(photo: p, caption: "Moon, 20x",
                                    fields: ["scope": "Spotting scope 80", "magnification": "20", "gpsLatitude": "51.5"],
                                    framing: ["Scope", "Eyepiece"], hasPlace: true)
    }
}

var logLines: [String] = []
let logLock = NSLock()
func logged(_ s: String) { logLock.lock(); logLines.append(s); logLock.unlock() }
func logCount() -> Int { logLock.lock(); defer { logLock.unlock() }; return logLines.count }
func lastLog() -> String { logLock.lock(); defer { logLock.unlock() }; return logLines.last ?? "" }

let source = FakeSource()
var stoppedSwitch = false
let server = ConnectorServer(runner: ConnectorReviewRunner(source: source, appVersion: "1.0 (6)"), appVersion: "1.0 (6)",
                             stopped: { stoppedSwitch }, log: logged)

func json(_ line: String?) -> [String: Any] {
    guard let line, let d = line.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
    return o
}
func blocking<T>(_ body: @escaping () async -> T) -> T {
    let done = DispatchSemaphore(value: 0)
    var value: T?
    Task { value = await body(); done.signal() }
    done.wait()
    return value!
}
let modernMeta: [String: Any] = [ConnectorServer.versionKey: "2026-07-28", ConnectorServer.clientInfoKey: ["name": "claude-ai", "version": "1"]]
func request(_ id: Int, _ method: String, _ params: [String: Any] = [:], modern: Bool) -> String {
    var p = params
    if modern { p["_meta"] = modernMeta }
    return ConnectorServer.encode(["jsonrpc": "2.0", "id": id, "method": method, "params": p])
}
func callLine(_ id: Int, _ tool: String, _ args: Any?, modern: Bool) -> String {
    var params: [String: Any] = ["name": tool]
    if let args { params["arguments"] = args }
    return request(id, "tools/call", params, modern: modern)
}
let initializeLine = request(1, "initialize", ["protocolVersion": "2025-11-25", "clientInfo": ["name": "claude-ai", "version": "1"], "capabilities": [:]], modern: false)

// MARK: 1. Policy

print("== Policy (the only classifier)")
func code(_ d: ConnectorDecision) -> String { if case .refuse(let c, _) = d { return c }; return d.logText }
gate(code(ConnectorPolicy.decide(tool: "format_disk", arguments: nil, stopped: false)) == "unknown_tool", "unknown tool refused: unknown_tool")
for t in ["delete_photo", "share_photo", "send_photo"] {
    gate(code(ConnectorPolicy.decide(tool: t, arguments: ["photo": longID], stopped: false)) == "not_for_assistants", "\(t) refused: not_for_assistants")
}
gate(code(ConnectorPolicy.decide(tool: "review_status", arguments: nil, stopped: true)) == "stopped", "Stop on: a read tool is refused (stopped)")
gate(code(ConnectorPolicy.decide(tool: "delete_photo", arguments: nil, stopped: true)) == "not_for_assistants", "Stop on: delete still says not_for_assistants")
let badArgs: [(String, Any?)] = [
    ("extra argument", ["source": "all", "colour": "red"]), ("source not a choice", ["source": "camera roll"]),
    ("limit 0", ["limit": 0]), ("limit 51", ["limit": 51]), ("limit as text", ["limit": "5"]), ("limit true", ["limit": true]),
    ("limit 2.5", ["limit": 2.5]), ("arguments an array", [1, 2]),
]
for (what, args) in badArgs {
    gate(code(ConnectorPolicy.decide(tool: "list_recent_photos", arguments: args, stopped: false)) == "bad_arguments", "list_recent_photos \(what): bad_arguments")
}
gate(code(ConnectorPolicy.decide(tool: "get_setup_record", arguments: [:], stopped: false)) == "bad_arguments", "get_setup_record without photo: bad_arguments")
gate(code(ConnectorPolicy.decide(tool: "get_setup_record", arguments: ["photo": ""], stopped: false)) == "bad_arguments", "get_setup_record empty photo: bad_arguments")
if case .run(let a) = ConnectorPolicy.decide(tool: "list_recent_photos", arguments: nil, stopped: false) {
    gate(a.strings["source"] == "recent" && a.integers["limit"] == 20, "defaults filled: source recent, limit 20")
} else { gate(false, "defaults filled") }
gate(ConnectorCatalog.listed.map(\.name) == ["review_status", "list_recent_photos", "get_setup_record"], "listed: the 3 read tools only")
gate(ConnectorCatalog.listed.allSatisfy { ($0.annotations["readOnlyHint"] as? Bool) == true && ($0.annotations["destructiveHint"] as? Bool) == false
                                          && ($0.inputSchema["type"] as? String) == "object" },
     "listed tools: readOnlyHint true, destructiveHint false, object schemas")
gate(JSONSerialization.isValidJSONObject(["tools": ConnectorCatalog.listJSON]), "tool list is valid JSON")

// MARK: 2. Server, both eras

print("\n== Server, both eras")
let legacy = ConnectorSession()
let ini = json(blocking { await server.handle(line: initializeLine, session: legacy) })
gate((ini["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-11-25" && legacy.client == "Claude", "initialize 2025-11-25 negotiated, client Claude")
let iniOld = json(blocking { await server.handle(line: request(1, "initialize", ["protocolVersion": "2099-01-01"], modern: false), session: ConnectorSession()) })
gate((iniOld["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-11-25", "initialize with an unknown version: answered 2025-11-25")
gate(blocking { await server.handle(line: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, session: legacy) } == nil, "notification: no answer")

let modern = ConnectorSession()
let disc = json(blocking { await server.handle(line: request(2, "server/discover", modern: true), session: modern) })
let discR = disc["result"] as? [String: Any] ?? [:]
gate(discR["supportedVersions"] as? [String] == ["2026-07-28"] && discR["resultType"] as? String == "complete"
     && ((discR["_meta"] as? [String: Any])?[ConnectorServer.serverInfoKey] as? [String: Any])?["name"] as? String == "justscope",
     "server/discover: supportedVersions [2026-07-28], resultType complete, serverInfo")
var bad = request(3, "tools/list", modern: false)
bad = bad.replacingOccurrences(of: #""params":{}"#, with: #""params":{"_meta":{"io.modelcontextprotocol/protocolVersion":"1900-01-01"}}"#)
let unsup = json(blocking { await server.handle(line: bad, session: ConnectorSession()) })
let unsupE = unsup["error"] as? [String: Any] ?? [:]
gate(unsupE["code"] as? Int == -32022 && (unsupE["data"] as? [String: Any])?["supported"] as? [String] == ["2026-07-28"], "unsupported version: -32022 with the supported list")
let noVer = json(blocking { await server.handle(line: request(4, "tools/list", modern: false), session: ConnectorSession()) })
gate(((noVer["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String == "no_protocol_version", "no initialize and no _meta version: no_protocol_version")

for (era, session, isModern) in [("handshake", legacy, false), ("modern", modern, true)] {
    let list = json(blocking { await server.handle(line: request(5, "tools/list", modern: isModern), session: session) })
    let tools = ((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
    gate(tools == ["review_status", "list_recent_photos", "get_setup_record"], "\(era): tools/list gives the 3 tools")
    func res(_ line: String) -> [String: Any] { json(blocking { await server.handle(line: line, session: session) })["result"] as? [String: Any] ?? [:] }
    let st = res(callLine(6, "review_status", nil, modern: isModern))
    let sc = st["structuredContent"] as? [String: Any] ?? [:]
    gate(st["isError"] as? Bool == false && (sc["counts"] as? [String: Int])?["all"] == 120 && sc["arriving"] as? Int == 1
         && ((st["content"] as? [[String: Any]])?.first?["text"] as? String ?? "").contains("All photos: 120"),
         "\(era): review_status (counts, arriving, text)")
    let li = res(callLine(7, "list_recent_photos", ["source": "all", "limit": 1], modern: isModern))
    let lp = (li["structuredContent"] as? [String: Any])?["photos"] as? [[String: Any]] ?? []
    gate(li["isError"] as? Bool == false && lp.count == 1 && lp.first?["id"] as? String == longID && lp.first?["flagged"] as? Bool == true
         && (li["structuredContent"] as? [String: Any])?["total"] as? Int == 120, "\(era): list_recent_photos all, limit 1")
    let sr = res(callLine(8, "get_setup_record", ["photo": longID], modern: isModern))
    let fields = (sr["structuredContent"] as? [String: Any])?["fields"] as? [String: String] ?? [:]
    gate(sr["isError"] as? Bool == false && fields["scope"] == "Spotting scope 80" && fields["gpsLatitude"] == nil
         && (sr["structuredContent"] as? [String: Any])?["hasPlace"] as? Bool == true,
         "\(era): get_setup_record (fields; no coordinates; place only as present)")
    let nf = res(callLine(9, "get_setup_record", ["photo": "not-a-photo"], modern: isModern))
    gate((nf["structuredContent"] as? [String: Any])?["error"] as? String == "photo_not_found" && nf["isError"] as? Bool == true, "\(era): unknown photo id: photo_not_found")
    gate(isModern == (st["resultType"] as? String == "complete"), "\(era): resultType only in the modern era")
}

print("\n== Every refusal path: a structured error and one log line (both eras)")
for (era, session, isModern) in [("handshake", legacy, false), ("modern", modern, true)] {
    let cases: [(String, String, (([String: Any]) -> String?))] = [
        ("unknown tool", callLine(20, "format_disk", nil, modern: isModern), { (($0["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }),
        ("delete_photo", callLine(21, "delete_photo", ["photo": longID], modern: isModern), { (($0["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String }),
        ("share_photo", callLine(22, "share_photo", nil, modern: isModern), { (($0["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String }),
        ("send_photo", callLine(23, "send_photo", nil, modern: isModern), { (($0["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String }),
        ("malformed JSON", "{\"jsonrpc\":\"2.0\",\"id\":24,", { (($0["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }),
        ("not an object", "[1,2,3]", { (($0["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }),
        ("no method", #"{"jsonrpc":"2.0","id":25}"#, { (($0["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }),
        ("bad arguments", callLine(26, "list_recent_photos", ["source": "secret-album-name"], modern: isModern), { (($0["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }),
        ("unknown method", request(27, "resources/list", modern: isModern), { (($0["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }),
        ("tools/call without a name", request(28, "tools/call", ["arguments": [:]], modern: isModern), { (($0["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }),
    ]
    let expected = ["unknown_tool", "not_for_assistants", "not_for_assistants", "not_for_assistants", "parse_error", "invalid_request",
                    "invalid_request", "bad_arguments", "method_not_found", "bad_arguments"]
    for (i, c) in cases.enumerated() {
        let before = logCount()
        let answer = json(blocking { await server.handle(line: c.1, session: session) })
        let got = c.2(answer)
        let logOK = logCount() == before + 1 && lastLog().contains(expected[i])
        gate(got == expected[i] && logOK, "\(era): \(c.0): \(got ?? "no code") + log line\(logOK ? "" : " MISSING (\(lastLog()))")")
    }
}
stoppedSwitch = true
let stoppedAnswer = json(blocking { await server.handle(line: callLine(29, "review_status", nil, modern: true), session: modern) })
gate(((stoppedAnswer["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String == "stopped" && lastLog().contains("refused:stopped"),
     "Stop on: review_status refused (stopped) + log line")
stoppedSwitch = false
source.access = "denied"
let noAccess = json(blocking { await server.handle(line: callLine(30, "list_recent_photos", nil, modern: true), session: modern) })
gate(((noAccess["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String == "no_photos_access", "Photos access off: no_photos_access")
source.access = "allowed"

print("\n== The always-on log line")
let logLine = logLines.first { $0.hasPrefix("connector: get_setup_record ") } ?? ""
let pattern = #"^connector: get_setup_record client=Claude args=\{photo=8F3C2A71\} decision=ran ms=\d+ result=ok$"#
gate(logLine.range(of: pattern, options: .regularExpression) != nil, "form: \(logLine)")
gate(!logLines.contains { $0.contains(longID) || $0.contains("secret-album-name") }, "no full photo id and no typed text in \(logLines.count) log lines")
gate(logLines.contains { $0.contains("args={source=‹text 17›}") }, "typed text logged as its length only")

// MARK: 3. Through the helper and the socket host

print("\n== Through the helper (justscope-mcp) and the app-group socket")
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("lc-\(getpid())")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
let socketPath = dir.appendingPathComponent("mcp.sock").path

final class Helper {
    let process = Process()
    let toHelper = Pipe(), fromHelper = Pipe(), errors = Pipe()
    let reader: ConnectorLineReader
    var stderrText = ""
    private let errLock = NSLock()
    init(socket: String) throws {
        process.executableURL = URL(fileURLWithPath: helperPath)
        process.environment = ["JUSTSCOPE_CONNECTOR_SOCKET": socket, "PATH": "/usr/bin:/bin"]
        process.standardInput = toHelper
        process.standardOutput = fromHelper
        process.standardError = errors
        reader = ConnectorLineReader(fd: fromHelper.fileHandleForReading.fileDescriptor)
        errors.fileHandleForReading.readabilityHandler = { [weak self] h in
            let d = h.availableData
            guard let self, !d.isEmpty else { return }
            self.errLock.lock(); self.stderrText += String(decoding: d, as: UTF8.self); self.errLock.unlock()
        }
        try process.run()
    }
    var stderrNow: String { errLock.lock(); defer { errLock.unlock() }; return stderrText }
    /// Sends a line; returns the answer line (nil for a notification, or after 5 s).
    func send(_ line: String, expectAnswer: Bool = true) -> String? {
        toHelper.fileHandleForWriting.write(Data((line + "\n").utf8))
        guard expectAnswer else { return nil }
        let done = DispatchSemaphore(value: 0)
        var answer: String?
        DispatchQueue.global().async { answer = self.reader.next(); done.signal() }
        return done.wait(timeout: .now() + 5) == .timedOut ? nil : answer
    }
    func close() -> Bool {
        try? toHelper.fileHandleForWriting.close()
        let deadline = Date().addingTimeInterval(2)
        while process.isRunning && Date() < deadline { usleep(20_000) }
        let exited = !process.isRunning
        if !exited { process.terminate() }
        return exited
    }
}

let hostServer = ConnectorServer(runner: ConnectorReviewRunner(source: source, appVersion: "1.0 (6)"), appVersion: "1.0 (6)", log: logged)
var host = ConnectorSocketHost(path: socketPath, server: hostServer, log: logged)
do { try host.start() } catch { gate(false, "host starts: \(error)") }
gate(FileManager.default.fileExists(atPath: socketPath), "host listening at a \(socketPath.utf8.count)-byte socket path")

// The script: both eras, the three tools, every refusal path a client can send.
let script: [String] = [
    initializeLine,
    request(2, "tools/list", modern: false),
    callLine(3, "review_status", nil, modern: false),
    callLine(4, "list_recent_photos", ["source": "recent", "limit": 2], modern: false),
    callLine(5, "get_setup_record", ["photo": secondID], modern: false),
    request(6, "server/discover", modern: true),
    callLine(7, "list_recent_photos", ["source": "album"], modern: true),
    callLine(8, "format_disk", nil, modern: true),
    callLine(9, "delete_photo", ["photo": longID], modern: true),
    callLine(10, "share_photo", nil, modern: false),
    callLine(11, "send_photo", nil, modern: true),
    callLine(12, "list_recent_photos", ["limit": 99], modern: false),
    "{\"jsonrpc\":\"2.0\",\"id\":13,",
    request(14, "prompts/list", modern: true),
]
if let helper = try? Helper(socket: socketPath) {
    usleep(200_000)
    let directSession = ConnectorSession()
    var identical = 0
    var pinned = 0, pinnable = 0
    for line in script {
        let viaHelper = helper.send(line)
        let direct = blocking { await server.handle(line: line, session: directSession) }
        if viaHelper != nil && viaHelper == direct { identical += 1 } else { print("  differs: \(line.prefix(80))\n    helper: \(viaHelper ?? "nil")\n    direct: \(direct ?? "nil")") }
        // Pinned policy: the decision in the answer equals decide() called directly.
        let m = json(line)
        if m["method"] as? String == "tools/call", let p = m["params"] as? [String: Any], let name = p["name"] as? String {
            pinnable += 1
            let a = json(viaHelper)
            let shown = ((a["result"] as? [String: Any])?["_meta"] as? [String: Any])?[ConnectorServer.decisionKey] as? String
                ?? ((a["error"] as? [String: Any])?["data"] as? [String: Any])?["decision"] as? String
            if shown == ConnectorPolicy.decide(tool: name, arguments: p["arguments"], stopped: false).logText { pinned += 1 }
            else { print("  decision differs for \(name): \(shown ?? "nil")") }
        }
    }
    _ = helper.send(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, expectAnswer: false)
    gate(identical == script.count, "scripted client, both eras: \(identical)/\(script.count) answers byte-identical to the server called directly")
    gate(pinnable > 0 && pinned == pinnable, "one policy: \(pinned)/\(pinnable) tool-call decisions through the helper equal ConnectorPolicy.decide")
    gate(hostServer !== server && helper.stderrNow.contains("connected to justScope"), "helper log: connected to justScope")
    gate(helper.close(), "helper exits when its input closes")
} else { gate(false, "helper starts") }

print("\n== App not running, opening and quitting mid-session")
host.stop()
gate(!FileManager.default.fileExists(atPath: socketPath), "app quit: socket removed")
if let helper = try? Helper(socket: socketPath) {
    let iniAnswer = json(helper.send(initializeLine))
    gate((iniAnswer["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-11-25", "no app: the client still connects (initialize answered by the helper)")
    let list = json(helper.send(request(2, "tools/list", modern: false)))
    gate(((list["result"] as? [String: Any])?["tools"] as? [Any])?.count == 3, "no app: tools/list still gives the 3 tools")
    var worst = 0.0
    var codes: [String] = []
    for i in 0..<5 {
        let t0 = Date()
        let a = json(helper.send(callLine(3 + i, "review_status", nil, modern: i % 2 == 1)))
        worst = max(worst, Date().timeIntervalSince(t0))
        codes.append(((a["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String ?? "none")
    }
    gate(codes.allSatisfy { $0 == "app_not_running" } && worst < 0.5,
         "no app: review_status fails fast with app_not_running, 5 calls, slowest \(String(format: "%.1f", worst * 1000)) ms (limit 500 ms)")
    let refused = json(helper.send(callLine(9, "delete_photo", nil, modern: true)))
    gate(((refused["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String == "not_for_assistants", "no app: delete still refused the same way (not app_not_running)")
    // One policy without the app too: the helper's own answers carry the same decisions as decide().
    var pinnedLocal = 0, pinnableLocal = 0
    for line in script {
        let m = json(line)
        guard m["method"] as? String == "tools/call", let p = m["params"] as? [String: Any], let name = p["name"] as? String else { continue }
        pinnableLocal += 1
        let a = json(helper.send(line))
        let shown = ((a["result"] as? [String: Any])?["_meta"] as? [String: Any])?[ConnectorServer.decisionKey] as? String
            ?? ((a["error"] as? [String: Any])?["data"] as? [String: Any])?["decision"] as? String
        if shown == ConnectorPolicy.decide(tool: name, arguments: p["arguments"], stopped: false).logText { pinnedLocal += 1 }
        else { print("  no app: decision differs for \(name): \(shown ?? "nil")") }
    }
    gate(pinnableLocal > 0 && pinnedLocal == pinnableLocal, "no app: one policy: \(pinnedLocal)/\(pinnableLocal) helper decisions equal ConnectorPolicy.decide")
    usleep(100_000)
    let err = helper.stderrNow
    gate(err.contains("app not running (app_not_running") && err.contains("result=error:app_not_running"), "no app: helper log lines (app not running; the call's line)")

    // The app opens mid-session: the next call reaches it (the handshake is replayed first).
    host = ConnectorSocketHost(path: socketPath, server: hostServer, log: logged)
    try? host.start()
    let opened = json(helper.send(callLine(20, "review_status", nil, modern: false)))
    gate(((opened["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["counts"] != nil, "app opened mid-session: the next handshake-era call is answered by the app")
    usleep(100_000)
    gate(helper.stderrNow.contains("initialize replayed to justScope"), "app opened mid-session: initialize replayed (logged)")

    // The app quits mid-session.
    host.stop()
    usleep(100_000)
    let t0 = Date()
    let quit = json(helper.send(callLine(21, "review_status", nil, modern: true)))
    let quitTime = Date().timeIntervalSince(t0)
    gate(((quit["result"] as? [String: Any])?["structuredContent"] as? [String: Any])?["error"] as? String == "app_not_running" && quitTime < 0.5,
         "app quit mid-session: app_not_running in \(String(format: "%.1f", quitTime * 1000)) ms")
    usleep(100_000)
    gate(helper.stderrNow.contains("justScope connection closed"), "app quit mid-session: logged")
    gate(helper.close(), "helper exits when its input closes")
} else { gate(false, "helper starts without the app") }

let longPath = "/tmp/" + String(repeating: "x", count: 120) + "/mcp.sock"
var pathCode = ""
do { _ = try ConnectorSocket.connect(path: longPath) } catch let e as ConnectorSocketError { pathCode = e.code } catch {}
var listenCode = ""
do { _ = try ConnectorSocket.listen(path: longPath) } catch let e as ConnectorSocketError { listenCode = e.code } catch {}
gate(pathCode == "path_too_long" && listenCode == "path_too_long", "socket path over \(ConnectorSocket.maxPathBytes) bytes: path_too_long (connect and listen)")
gate(ConnectorSocket.appGroup(bundleID: "com.example.digiscope") == "group.com.example.digiscope"
     && ConnectorSocket.appGroup(bundleID: "com.example.digiscope.justscope-mcp") == "group.com.example.digiscope"
     && ConnectorSocket.appGroup(bundleID: nil) == nil, "app group from the bundle id (app and helper give the same group)")
try? FileManager.default.removeItem(at: dir)

print(failures == 0 ? "\nALL GATES PASSED" : "\n\(failures) GATE(S) FAILED")
exit(failures == 0 ? 0 : 1)
