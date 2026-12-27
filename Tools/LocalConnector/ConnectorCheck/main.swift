//
// File: Tools/LocalConnector/ConnectorCheck/main.swift
// Description: Mac proof of the local connector (Design/Mac-Local-Connector.md), with pass/fail gates:
//              - policy: unknown tool, refused class (delete, share, send), Stop, every bad-argument form for every
//                tool (numbers, booleans, choices, "at least one edit"), defaults, revert_edit always asks;
//              - server, both eras (initialize handshake 2025-11-25; per-request _meta 2026-07-28, server/discover,
//                unsupported version -32022, no version): every tool on a fake photo source, and every refusal path
//                (unknown tool, refused class, malformed JSON, non-object, no method, bad arguments for each tool,
//                unknown method, no tool name), each a structured error plus exactly one always-on log line;
//              - approvals through the real queue: allowed, not allowed, timed out, stopped; one request shown at a
//                time, the rest waiting in order; Stop answers all; no question about a photo that isn't there;
//              - the list of recent calls (20, newest first, no photo ids) and the log line's form;
//              - through the real helper (justscope-mcp) and the app-group socket host, driven by a scripted client
//                in both eras: every answer byte-identical to the server called directly, and one policy pinned:
//                the decision in each answer equals ConnectorPolicy.decide called directly (stands in for the relay);
//              - app not running: the helper still connects, refuses the same way, asks nothing, and fails a tool
//                call fast with app_not_running and a log line (time measured); the app opening and quitting;
//              - socket path too long: a structured error.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root): Tools/LocalConnector/test.sh
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): the reversible
//               tools, revert_edit and the approval queue; recent calls; the one-policy and refusal gates extended
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               assistants-off-by-default): section 4, Assistants off by default (new install off, used before kept on,
//               a stored choice stands) and nothing listening while off, listening after Turn on, stopped when off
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

// MARK: Fake photo source (keeps what the tools change)

let longID = "8F3C2A71-5D0E-4B7C-9A11-2C3D4E5F6071/L0/001"
let secondID = "1A2B3C4D-0000-4B7C-9A11-2C3D4E5F6071/L0/001"
final class FakeSource: ConnectorPhotoSource {
    var access = "allowed"
    private let lock = NSLock()
    private var store: [ConnectorPhotoSummary] = [
        ConnectorPhotoSummary(id: longID, taken: Date(timeIntervalSince1970: 1_797_000_000), width: 4032, height: 3024,
                              favourite: true, rejected: false, edited: true),
        ConnectorPhotoSummary(id: secondID, taken: Date(timeIntervalSince1970: 1_796_990_000), width: 3024, height: 4032,
                              favourite: false, rejected: true, edited: false),
    ]
    private(set) var shown: [String] = []
    private(set) var edits: [String: ConnectorEditChange] = [:]
    private(set) var reverts = 0

    private func find(_ id: String) throws -> ConnectorPhotoSummary {
        guard access == "allowed" else { throw ConnectorToolFailure.noPhotosAccess }
        lock.lock(); defer { lock.unlock() }
        guard let p = store.first(where: { $0.id == id }) else { throw ConnectorToolFailure.photoNotFound }
        return p
    }
    private func change(_ id: String, _ body: (inout ConnectorPhotoSummary) -> Void) throws -> ConnectorPhotoSummary {
        _ = try find(id)
        lock.lock(); defer { lock.unlock() }
        let i = store.firstIndex { $0.id == id }!
        body(&store[i])
        return store[i]
    }
    func status() async -> ConnectorLibraryStatus {
        access == "allowed" ? ConnectorLibraryStatus(access: access, counts: ["recent": 2, "album": 1, "all": 120], arriving: 1)
                            : ConnectorLibraryStatus(access: access)
    }
    func photos(source: String, limit: Int) async throws -> (list: [ConnectorPhotoSummary], total: Int) {
        guard access == "allowed" else { throw ConnectorToolFailure.noPhotosAccess }
        lock.lock(); defer { lock.unlock() }
        return (Array(store.prefix(limit)), source == "all" ? 120 : 2)
    }
    func setupRecord(photo id: String) async throws -> ConnectorSetupRecord {
        let p = try find(id)
        return ConnectorSetupRecord(photo: p, caption: "Moon, 20x",
                                    fields: ["scope": "Spotting scope 80", "magnification": "20", "gpsLatitude": "51.5"],
                                    framing: ["Scope", "Eyepiece"], hasPlace: true)
    }
    func photo(_ id: String) async throws -> ConnectorPhotoSummary { try find(id) }
    func show(_ id: String) async throws { _ = try find(id); lock.lock(); shown.append(id); lock.unlock() }
    func setFlagged(_ id: String, _ value: Bool) async throws -> ConnectorPhotoSummary { try change(id) { $0.favourite = value } }
    func setRejected(_ id: String, _ value: Bool) async throws -> ConnectorPhotoSummary { try change(id) { $0.rejected = value } }
    func applyEdit(_ id: String, _ c: ConnectorEditChange) async throws -> (photo: ConnectorPhotoSummary, edits: String) {
        let p = try change(id) { $0.edited = true }
        lock.lock(); edits[id] = c; lock.unlock()
        return (p, "exposure \(c.exposureEV.map { String($0) } ?? "unchanged") EV")
    }
    func revert(_ id: String) async throws -> ConnectorPhotoSummary {
        lock.lock(); reverts += 1; lock.unlock()
        return try change(id) { $0.edited = false }
    }
}

var logLines: [String] = []
let logLock = NSLock()
func logged(_ s: String) { logLock.lock(); logLines.append(s); logLock.unlock() }
func logCount() -> Int { logLock.lock(); defer { logLock.unlock() }; return logLines.count }
func lastLog() -> String { logLock.lock(); defer { logLock.unlock() }; return logLines.last ?? "" }
func logsSince(_ n: Int) -> [String] { logLock.lock(); defer { logLock.unlock() }; return Array(logLines[n...]) }

// The user in the app: answers each shown request by mode ("allow", "deny"), or not at all ("none").
var userMode = "deny"
let approvals = ConnectorApprovalQueue(timeout: 0.3, log: logged)
approvals.onChange = {
    guard let r = approvals.current, userMode != "none" else { return }
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.02) { approvals.answer(id: r.id, allowed: userMode == "allow") }
}
let source = FakeSource()
var stoppedSwitch = false
var recent = ConnectorRecentCalls()
let recentLock = NSLock()
let runner = ConnectorReviewRunner(source: source, appVersion: "1.0 (6)", approver: { await approvals.ask($0) })
let reviewTools = ConnectorReviewToolSet()
let server = ConnectorServer(toolSet: reviewTools, runner: runner, appVersion: "1.0 (6)", stopped: { stoppedSwitch }, log: logged)
server.onCall = { r in recentLock.lock(); recent.add(r); recentLock.unlock() }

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
func structured(_ a: [String: Any]) -> [String: Any] { (a["result"] as? [String: Any])?["structuredContent"] as? [String: Any] ?? [:] }
func errorCode(_ a: [String: Any]) -> String? { ((a["error"] as? [String: Any])?["data"] as? [String: Any])?["code"] as? String }
/// The decision an answer carries (result _meta, or error data).
func decisionIn(_ a: [String: Any]) -> String? {
    ((a["result"] as? [String: Any])?["_meta"] as? [String: Any])?[ConnectorServer.decisionKey] as? String
        ?? ((a["error"] as? [String: Any])?["data"] as? [String: Any])?["decision"] as? String
}
/// The answer's decision as the policy names it: every "asked:…" outcome is the policy's "asks".
func policyName(_ shown: String?) -> String? { shown.map { $0.hasPrefix("asked:") ? "asks" : $0 } }
let initializeLine = request(1, "initialize", ["protocolVersion": "2025-11-25", "clientInfo": ["name": "claude-ai", "version": "1"], "capabilities": [:]], modern: false)
let allTools = ["review_status", "list_recent_photos", "get_setup_record", "open_photo", "flag_photo", "reject_photo", "apply_edit", "revert_edit"]

// MARK: 1. Policy

print("== Policy (the only classifier)")
func code(_ d: ConnectorDecision) -> String { if case .refuse(let c, _) = d { return c }; return d.logText }
func decide(_ tool: String, _ args: Any?, stopped: Bool = false) -> String { code(ConnectorPolicy.decide(tool: tool, arguments: args, stopped: stopped)) }
gate(decide("format_disk", nil) == "unknown_tool", "unknown tool refused: unknown_tool")
for t in ["delete_photo", "share_photo", "send_photo"] {
    gate(decide(t, ["photo": longID]) == "not_for_assistants", "\(t) refused: not_for_assistants")
}
for t in allTools {
    gate(decide(t, ["photo": longID], stopped: true) == "stopped", "Stop on: \(t) refused (stopped)")
}
gate(decide("delete_photo", nil, stopped: true) == "not_for_assistants", "Stop on: delete still says not_for_assistants")
let badArgs: [(String, String, Any?)] = [
    ("list_recent_photos", "extra argument", ["source": "all", "colour": "red"]),
    ("list_recent_photos", "source not a choice", ["source": "camera roll"]),
    ("list_recent_photos", "limit 0", ["limit": 0]), ("list_recent_photos", "limit 51", ["limit": 51]),
    ("list_recent_photos", "limit as text", ["limit": "5"]), ("list_recent_photos", "limit true", ["limit": true]),
    ("list_recent_photos", "limit 2.5", ["limit": 2.5]), ("list_recent_photos", "arguments an array", [1, 2]),
    ("get_setup_record", "no photo", [:]), ("get_setup_record", "empty photo", ["photo": ""]),
    ("open_photo", "no photo", [:]), ("open_photo", "photo a number", ["photo": 7]),
    ("flag_photo", "no flagged", ["photo": longID]), ("flag_photo", "flagged as text", ["photo": longID, "flagged": "yes"]),
    ("flag_photo", "flagged 1", ["photo": longID, "flagged": 1]),
    ("reject_photo", "no rejected", ["photo": longID]), ("reject_photo", "rejected as text", ["photo": longID, "rejected": "true"]),
    ("apply_edit", "no edit value", ["photo": longID]), ("apply_edit", "exposure 4", ["photo": longID, "exposure_ev": 4]),
    ("apply_edit", "exposure as text", ["photo": longID, "exposure_ev": "1"]), ("apply_edit", "exposure true", ["photo": longID, "exposure_ev": true]),
    ("apply_edit", "noise 0.3", ["photo": longID, "noise_reduction": 0.3]), ("apply_edit", "haze medium", ["photo": longID, "haze": "medium"]),
    ("apply_edit", "unknown edit", ["photo": longID, "saturation": 1]), ("apply_edit", "no photo", ["exposure_ev": 1]),
    ("revert_edit", "no photo", [:]), ("revert_edit", "extra argument", ["photo": longID, "keep": true]),
]
for (tool, what, args) in badArgs {
    gate(decide(tool, args) == "bad_arguments", "\(tool) \(what): bad_arguments")
}
if case .run(let a) = ConnectorPolicy.decide(tool: "list_recent_photos", arguments: nil, stopped: false) {
    gate(a.strings["source"] == "recent" && a.integers["limit"] == 20, "defaults filled: source recent, limit 20")
} else { gate(false, "defaults filled") }
if case .run(let a) = ConnectorPolicy.decide(tool: "apply_edit", arguments: ["photo": longID, "exposure_ev": 0.5, "haze": "low", "sharpening": 1], stopped: false) {
    gate(a.numbers["exposure_ev"] == 0.5 && a.numbers["sharpening"] == 1 && a.strings["haze"] == "low" && a.numbers["tint"] == nil,
         "apply_edit: given values only (exposure 0.5, sharpening 1, haze low; tint left out)")
} else { gate(false, "apply_edit runs") }
if case .run(let a) = ConnectorPolicy.decide(tool: "flag_photo", arguments: ["photo": longID, "flagged": false], stopped: false) {
    gate(a.booleans["flagged"] == false, "flag_photo flagged false: a boolean")
} else { gate(false, "flag_photo runs") }
for t in ["open_photo", "flag_photo", "reject_photo", "apply_edit"] {
    let args: [String: Any] = t == "flag_photo" ? ["photo": longID, "flagged": true] : t == "reject_photo" ? ["photo": longID, "rejected": true]
        : t == "apply_edit" ? ["photo": longID, "tint": 5] : ["photo": longID]
    gate(decide(t, args) == "ran", "\(t): runs without asking (reversible)")
}
gate(decide("revert_edit", ["photo": longID]) == "asks", "revert_edit: always asks")
gate(ConnectorCatalog.listed.map(\.name) == allTools, "listed: the 8 tools; delete, share and send never listed")
func hint(_ t: ConnectorTool, _ k: String) -> Bool? { t.annotations[k] as? Bool }
gate(ConnectorCatalog.listed.allSatisfy { t in
        (hint(t, "readOnlyHint") == (t.toolClass == .read)) && (hint(t, "destructiveHint") == (t.name == "revert_edit"))
        && (t.inputSchema["type"] as? String) == "object" },
     "annotations: readOnlyHint only on the 3 read tools, destructiveHint only on revert_edit; object schemas")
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
let unsupLine = ConnectorServer.encode(["jsonrpc": "2.0", "id": 3, "method": "tools/list",
                                        "params": ["_meta": [ConnectorServer.versionKey: "1900-01-01"]]])
let unsupE = json(blocking { await server.handle(line: unsupLine, session: ConnectorSession()) })["error"] as? [String: Any] ?? [:]
gate(unsupE["code"] as? Int == -32022 && (unsupE["data"] as? [String: Any])?["supported"] as? [String] == ["2026-07-28"], "unsupported version: -32022 with the supported list")
let noVer = json(blocking { await server.handle(line: request(4, "tools/list", modern: false), session: ConnectorSession()) })
gate(errorCode(noVer) == "no_protocol_version", "no initialize and no _meta version: no_protocol_version")

for (era, session, isModern) in [("handshake", legacy, false), ("modern", modern, true)] {
    func send(_ line: String) -> [String: Any] { json(blocking { await server.handle(line: line, session: session) }) }
    let list = send(request(5, "tools/list", modern: isModern))
    let tools = ((list["result"] as? [String: Any])?["tools"] as? [[String: Any]])?.compactMap { $0["name"] as? String } ?? []
    gate(tools == allTools, "\(era): tools/list gives the 8 tools")
    let st = send(callLine(6, "review_status", nil, modern: isModern))
    let sc = structured(st)
    gate((st["result"] as? [String: Any])?["isError"] as? Bool == false && (sc["counts"] as? [String: Int])?["all"] == 120 && sc["arriving"] as? Int == 1,
         "\(era): review_status (counts, arriving)")
    let lp = structured(send(callLine(7, "list_recent_photos", ["source": "all", "limit": 1], modern: isModern)))["photos"] as? [[String: Any]] ?? []
    gate(lp.count == 1 && lp.first?["id"] as? String == longID, "\(era): list_recent_photos all, limit 1")
    let fields = structured(send(callLine(8, "get_setup_record", ["photo": longID], modern: isModern)))["fields"] as? [String: String] ?? [:]
    gate(fields["scope"] == "Spotting scope 80" && fields["gpsLatitude"] == nil, "\(era): get_setup_record (fields; no coordinates)")
    gate(structured(send(callLine(9, "get_setup_record", ["photo": "not-a-photo"], modern: isModern)))["error"] as? String == "photo_not_found",
         "\(era): unknown photo id: photo_not_found")
    gate(isModern == ((st["result"] as? [String: Any])?["resultType"] as? String == "complete"), "\(era): resultType only in the modern era")

    // The reversible tools.
    let shownBefore = source.shown.count
    let op = send(callLine(10, "open_photo", ["photo": secondID], modern: isModern))
    gate(structured(op)["shown"] as? Bool == true && source.shown.count == shownBefore + 1 && source.shown.last == secondID
         && !((op["result"] as? [String: Any])?["content"] as? [[String: Any]] ?? []).contains { $0["type"] as? String == "image" },
         "\(era): open_photo shows it in the app, returns no picture")
    let fl = send(callLine(11, "flag_photo", ["photo": secondID, "flagged": true], modern: isModern))
    let fl2 = send(callLine(12, "flag_photo", ["photo": secondID, "flagged": false], modern: isModern))
    gate((structured(fl)["photo"] as? [String: Any])?["flagged"] as? Bool == true && (structured(fl2)["photo"] as? [String: Any])?["flagged"] as? Bool == false
         && decisionIn(fl) == "ran", "\(era): flag_photo on, then off (reversible, not asked)")
    let rj = send(callLine(13, "reject_photo", ["photo": longID, "rejected": true], modern: isModern))
    let rj2 = send(callLine(14, "reject_photo", ["photo": longID, "rejected": false], modern: isModern))
    gate((structured(rj)["photo"] as? [String: Any])?["rejected"] as? Bool == true && (structured(rj2)["photo"] as? [String: Any])?["rejected"] as? Bool == false,
         "\(era): reject_photo on, then off (nothing deleted)")
    let ed = send(callLine(15, "apply_edit", ["photo": secondID, "exposure_ev": 0.7], modern: isModern))
    gate((structured(ed)["photo"] as? [String: Any])?["edited"] as? Bool == true && source.edits[secondID]?.exposureEV == 0.7
         && source.edits[secondID]?.tint == nil && decisionIn(ed) == "ran", "\(era): apply_edit exposure 0.7 only (tint untouched), not asked")
    gate(structured(send(callLine(16, "flag_photo", ["photo": "gone", "flagged": true], modern: isModern)))["error"] as? String == "photo_not_found",
         "\(era): flag_photo on a missing photo: photo_not_found")
}

print("\n== revert_edit: approvals through the real queue (both eras)")
for (era, session, isModern) in [("handshake", legacy, false), ("modern", modern, true)] {
    func send(_ line: String) -> [String: Any] { json(blocking { await server.handle(line: line, session: session) }) }
    let revertsBefore = source.reverts
    userMode = "allow"
    let allowed = send(callLine(30, "revert_edit", ["photo": secondID], modern: isModern))
    gate(decisionIn(allowed) == "asked:allowed" && (structured(allowed)["photo"] as? [String: Any])?["edited"] as? Bool == false
         && source.reverts == revertsBefore + 1, "\(era): allowed: reverted (asked:allowed)")
    userMode = "deny"
    let refused = send(callLine(31, "revert_edit", ["photo": secondID], modern: isModern))
    gate(decisionIn(refused) == "asked:refused" && structured(refused)["error"] as? String == "not_allowed" && source.reverts == revertsBefore + 1,
         "\(era): Don't allow: not reverted (asked:refused, not_allowed)")
    userMode = "none"
    let t0 = Date()
    let timedOut = send(callLine(32, "revert_edit", ["photo": secondID], modern: isModern))
    let waited = Date().timeIntervalSince(t0)
    gate(decisionIn(timedOut) == "asked:timeout" && structured(timedOut)["error"] as? String == "approval_timeout" && source.reverts == revertsBefore + 1
         && waited >= 0.3 && waited < 1.5 && logLines.contains { $0.contains("timed out (no answer counts as Don't allow)") },
         "\(era): no answer: not reverted after \(String(format: "%.2f", waited)) s (limit 0.3 s; asked:timeout, logged)")
    let n = logCount()
    let missing = send(callLine(33, "revert_edit", ["photo": "gone"], modern: isModern))
    gate(structured(missing)["error"] as? String == "photo_not_found" && !logsSince(n).contains { $0.contains("approval asked") },
         "\(era): missing photo: photo_not_found, the user is never asked")
}

print("\n== The approval queue: one at a time, in order; Stop answers all")
userMode = "none"
let queue = ConnectorApprovalQueue(timeout: 30, log: logged)
var outcomes: [Int: ConnectorApprovalOutcome] = [:]
let outLock = NSLock()
let group = DispatchGroup()
for i in 1...3 {
    group.enter()
    Task {
        let o = await queue.ask(ConnectorApprovalRequest(client: "Claude", tool: "revert_edit", photoTaken: nil, photoWidth: 1, photoHeight: 1, photoRef: "p\(i)"))
        outLock.lock(); outcomes[i] = o; outLock.unlock()
        group.leave()
    }
    usleep(50_000)
}
usleep(100_000)
let first = queue.current
gate(first?.photoRef == "p1" && queue.waiting == 2, "3 requests: the first shown, 2 waiting")
queue.answer(id: first?.id ?? -1, allowed: true)
usleep(100_000)
let second = queue.current
gate(second?.photoRef == "p2" && queue.waiting == 1, "first answered: the second shown, 1 waiting")
queue.answer(id: first?.id ?? -1, allowed: false)
usleep(50_000)
gate(queue.current?.photoRef == "p2", "an answer to a request no longer shown is ignored")
queue.answer(id: second?.id ?? -1, allowed: false)
usleep(100_000)
gate(queue.current?.photoRef == "p3" && queue.currentDeadline != nil, "second answered: the third shown, with its own deadline")
let stoppedCount = queue.stopAll()
gate(group.wait(timeout: .now() + 2) == .success && stoppedCount == 1 && queue.current == nil, "Stop: the remaining request answered, queue empty")
gate(outcomes[1] == .allowed && outcomes[2] == .refused && outcomes[3] == .stopped, "outcomes: allowed, not allowed, stopped")
gate(logLines.contains { $0.contains("connector: Stop: 1 approval(s) answered as refused") }, "Stop logged")
// Stop while a revert waits, through the server.
let stopQueue = ConnectorApprovalQueue(timeout: 30, log: logged)
let stopServer = ConnectorServer(toolSet: reviewTools, runner: ConnectorReviewRunner(source: source, appVersion: "1.0 (6)", approver: { await stopQueue.ask($0) }),
                                 appVersion: "1.0 (6)", log: logged)
DispatchQueue.global().asyncAfter(deadline: .now() + 0.2) { stopQueue.stopAll() }
let stoppedRevert = json(blocking { await stopServer.handle(line: callLine(40, "revert_edit", ["photo": secondID], modern: true), session: modern) })
gate(decisionIn(stoppedRevert) == "asked:stopped" && structured(stoppedRevert)["error"] as? String == "stopped", "Stop while a revert waits: asked:stopped")

print("\n== Every refusal path: a structured error and one log line (both eras)")
for (era, session, isModern) in [("handshake", legacy, false), ("modern", modern, true)] {
    let resultCode: ([String: Any]) -> String? = { structured($0)["error"] as? String }
    var cases: [(String, String, ([String: Any]) -> String?, String)] = [
        ("unknown tool", callLine(20, "format_disk", nil, modern: isModern), errorCode, "unknown_tool"),
        ("delete_photo", callLine(21, "delete_photo", ["photo": longID], modern: isModern), resultCode, "not_for_assistants"),
        ("share_photo", callLine(22, "share_photo", nil, modern: isModern), resultCode, "not_for_assistants"),
        ("send_photo", callLine(23, "send_photo", nil, modern: isModern), resultCode, "not_for_assistants"),
        ("malformed JSON", "{\"jsonrpc\":\"2.0\",\"id\":24,", errorCode, "parse_error"),
        ("not an object", "[1,2,3]", errorCode, "invalid_request"),
        ("no method", #"{"jsonrpc":"2.0","id":25}"#, errorCode, "invalid_request"),
        ("unknown method", request(27, "resources/list", modern: isModern), errorCode, "method_not_found"),
        ("tools/call without a name", request(28, "tools/call", ["arguments": [:]], modern: isModern), errorCode, "bad_arguments"),
    ]
    for (tool, what, args) in badArgs {
        cases.append(("\(tool) \(what)", callLine(26, tool, args, modern: isModern), errorCode, "bad_arguments"))
    }
    var passed = 0
    for c in cases {
        let before = logCount()
        let answer = json(blocking { await server.handle(line: c.1, session: session) })
        let got = c.2(answer)
        let logOK = logCount() == before + 1 && lastLog().contains(c.3)
        if got == c.3 && logOK { passed += 1 } else { print("  \(era): \(c.0): \(got ?? "no code"), log \(logOK ? "ok" : "MISSING (\(lastLog()))")") }
    }
    gate(passed == cases.count, "\(era): \(passed)/\(cases.count) refusal paths (incl. bad arguments for every tool) give their code + one log line")
}
stoppedSwitch = true
var stoppedOK = 0
for t in allTools {
    let a = json(blocking { await server.handle(line: callLine(29, t, ["photo": longID], modern: true), session: modern) })
    if structured(a)["error"] as? String == "stopped" && lastLog().contains("refused:stopped") { stoppedOK += 1 }
}
gate(stoppedOK == allTools.count, "Stop on: \(stoppedOK)/\(allTools.count) tools refused (stopped) + log line")
stoppedSwitch = false
source.access = "denied"
let noAccess = json(blocking { await server.handle(line: callLine(30, "list_recent_photos", nil, modern: true), session: modern) })
gate(structured(noAccess)["error"] as? String == "no_photos_access", "Photos access off: no_photos_access")
source.access = "allowed"

print("\n== Recent calls and the always-on log line")
recentLock.lock(); let items = recent.items; recentLock.unlock()
gate(items.count == ConnectorRecentCalls.limit && items.first?.tool == "list_recent_photos" && items.first?.result == "error:no_photos_access",
     "recent calls: the last \(items.count), newest first (\(items.first.map { "\($0.tool) \($0.decision) \($0.result)" } ?? "none"))")
gate(!items.contains { $0.tool.contains("8F3C") || $0.decision.contains("8F3C") || $0.result.contains("8F3C") }, "recent calls keep no photo id")
gate(items.contains { $0.client == "Claude" } && items.allSatisfy { $0.time <= Date() }, "recent calls: assistant and time")
var ring = ConnectorRecentCalls()
for i in 0..<25 { ring.add(ConnectorCallRecord(time: Date(), client: "Claude", tool: "t\(i)", decision: "ran", result: "ok")) }
gate(ring.items.count == 20 && ring.items.first?.tool == "t24" && ring.items.last?.tool == "t5", "recent calls: 25 added, the newest 20 kept")
let logLine = logLines.first { $0.hasPrefix("connector: get_setup_record ") } ?? ""
let pattern = #"^connector: get_setup_record client=Claude args=\{photo=8F3C2A71\} decision=ran ms=\d+ result=ok$"#
gate(logLine.range(of: pattern, options: .regularExpression) != nil, "form: \(logLine)")
gate(logLines.contains { $0.contains("connector: flag_photo client=Claude args={flagged=true,photo=1A2B3C4D} decision=ran") }, "booleans logged as true/false")
gate(!logLines.contains { $0.contains(longID) || $0.contains(secondID) }, "no full photo id in \(logLines.count) log lines")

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

// The app's side shares the runner (same source, same approvals), like the app's one server.
let hostServer = ConnectorServer(toolSet: reviewTools, runner: runner, appVersion: "1.0 (6)", log: logged)
var host = ConnectorSocketHost(path: socketPath, server: hostServer, log: logged)
do { try host.start() } catch { gate(false, "host starts: \(error)") }
gate(FileManager.default.fileExists(atPath: socketPath), "host listening at a \(socketPath.utf8.count)-byte socket path")

// The script: both eras, every tool, every refusal path a client can send. The user answers Don't allow.
var script: [String] = [
    initializeLine,
    request(2, "tools/list", modern: false),
    callLine(3, "review_status", nil, modern: false),
    callLine(4, "list_recent_photos", ["source": "recent", "limit": 2], modern: false),
    callLine(5, "get_setup_record", ["photo": secondID], modern: false),
    request(6, "server/discover", modern: true),
    callLine(7, "list_recent_photos", ["source": "album"], modern: true),
    callLine(8, "open_photo", ["photo": longID], modern: true),
    callLine(9, "flag_photo", ["photo": longID, "flagged": true], modern: false),
    callLine(10, "reject_photo", ["photo": longID, "rejected": false], modern: true),
    callLine(11, "apply_edit", ["photo": longID, "sharpening": 0.5, "haze": "low"], modern: false),
    callLine(12, "revert_edit", ["photo": longID], modern: true),
    callLine(13, "revert_edit", ["photo": "gone"], modern: false),
    callLine(14, "format_disk", nil, modern: true),
    callLine(15, "delete_photo", ["photo": longID], modern: true),
    callLine(16, "share_photo", nil, modern: false),
    callLine(17, "send_photo", nil, modern: true),
    "{\"jsonrpc\":\"2.0\",\"id\":18,",
    request(19, "prompts/list", modern: true),
]
for (i, b) in badArgs.enumerated() { script.append(callLine(100 + i, b.0, b.2, modern: i % 2 == 0)) }
userMode = "deny"
if let helper = try? Helper(socket: socketPath) {
    usleep(200_000)
    let directSession = ConnectorSession()
    var identical = 0
    var pinned = 0, pinnable = 0
    for line in script {
        let viaHelper = helper.send(line)
        let direct = blocking { await server.handle(line: line, session: directSession) }
        if viaHelper != nil && viaHelper == direct { identical += 1 } else { print("  differs: \(line.prefix(80))\n    helper: \(viaHelper ?? "nil")\n    direct: \(direct ?? "nil")") }
        let m = json(line)
        if m["method"] as? String == "tools/call", let p = m["params"] as? [String: Any], let name = p["name"] as? String {
            pinnable += 1
            let shown = policyName(decisionIn(json(viaHelper)))
            if shown == ConnectorPolicy.decide(tool: name, arguments: p["arguments"], stopped: false).logText { pinned += 1 }
            else { print("  decision differs for \(name): \(shown ?? "nil")") }
        }
    }
    _ = helper.send(#"{"jsonrpc":"2.0","method":"notifications/initialized"}"#, expectAnswer: false)
    gate(identical == script.count, "scripted client, both eras: \(identical)/\(script.count) answers byte-identical to the server called directly")
    gate(pinnable > 30 && pinned == pinnable, "one policy: \(pinned)/\(pinnable) tool-call decisions through the helper equal ConnectorPolicy.decide (every tool, every refusal)")
    gate(helper.stderrNow.contains("connected to justScope"), "helper log: connected to justScope")
    gate(helper.close(), "helper exits when its input closes")
} else { gate(false, "helper starts") }

print("\n== App not running, opening and quitting mid-session")
host.stop()
gate(!FileManager.default.fileExists(atPath: socketPath), "app quit: socket removed")
if let helper = try? Helper(socket: socketPath) {
    let iniAnswer = json(helper.send(initializeLine))
    gate((iniAnswer["result"] as? [String: Any])?["protocolVersion"] as? String == "2025-11-25", "no app: the client still connects (initialize answered by the helper)")
    let list = json(helper.send(request(2, "tools/list", modern: false)))
    gate(((list["result"] as? [String: Any])?["tools"] as? [Any])?.count == allTools.count, "no app: tools/list still gives the 8 tools")
    var worst = 0.0
    var codes: [String] = []
    for (i, t) in allTools.enumerated() {
        let args: [String: Any] = t == "flag_photo" ? ["photo": longID, "flagged": true] : t == "reject_photo" ? ["photo": longID, "rejected": true]
            : t == "apply_edit" ? ["photo": longID, "tint": 5] : ["photo": longID]
        let t0 = Date()
        let a = json(helper.send(callLine(3 + i, t, ["review_status", "list_recent_photos"].contains(t) ? nil : args, modern: i % 2 == 1)))
        worst = max(worst, Date().timeIntervalSince(t0))
        codes.append(structured(a)["error"] as? String ?? "none")
    }
    gate(codes.allSatisfy { $0 == "app_not_running" } && worst < 0.5,
         "no app: all \(allTools.count) tools (revert_edit too, nothing asked) fail fast with app_not_running, slowest \(String(format: "%.1f", worst * 1000)) ms (limit 500 ms)")
    let refused = json(helper.send(callLine(19, "delete_photo", nil, modern: true)))
    gate(structured(refused)["error"] as? String == "not_for_assistants", "no app: delete still refused the same way (not app_not_running)")
    var pinnedLocal = 0, pinnableLocal = 0
    for line in script {
        let m = json(line)
        guard m["method"] as? String == "tools/call", let p = m["params"] as? [String: Any], let name = p["name"] as? String else { continue }
        pinnableLocal += 1
        let shown = policyName(decisionIn(json(helper.send(line))))
        if shown == ConnectorPolicy.decide(tool: name, arguments: p["arguments"], stopped: false).logText { pinnedLocal += 1 }
        else { print("  no app: decision differs for \(name): \(shown ?? "nil")") }
    }
    gate(pinnableLocal > 30 && pinnedLocal == pinnableLocal, "no app: one policy: \(pinnedLocal)/\(pinnableLocal) helper decisions equal ConnectorPolicy.decide")
    usleep(100_000)
    let err = helper.stderrNow
    gate(err.contains("app not running (app_not_running") && err.contains("result=error:app_not_running"), "no app: helper log lines (app not running; the call's line)")

    host = ConnectorSocketHost(path: socketPath, server: hostServer, log: logged)
    try? host.start()
    let opened = json(helper.send(callLine(40, "review_status", nil, modern: false)))
    gate(structured(opened)["counts"] != nil, "app opened mid-session: the next handshake-era call is answered by the app")
    usleep(100_000)
    gate(helper.stderrNow.contains("initialize replayed to justScope"), "app opened mid-session: initialize replayed (logged)")

    host.stop()
    usleep(100_000)
    let t0 = Date()
    let quit = json(helper.send(callLine(41, "review_status", nil, modern: true)))
    let quitTime = Date().timeIntervalSince(t0)
    gate(structured(quit)["error"] as? String == "app_not_running" && quitTime < 0.5,
         "app quit mid-session: app_not_running in \(String(format: "%.1f", quitTime * 1000)) ms")
    usleep(100_000)
    gate(helper.stderrNow.contains("justScope connection closed"), "app quit mid-session: logged")
    gate(helper.close(), "helper exits when its input closes")
} else { gate(false, "helper starts without the app") }

// MARK: 4. Off by default, listening only while on (ConnectorSwitch, operator 2026-12-27)

let fresh = ConnectorSwitch.initial(explicit: nil, used: false)
gate(!fresh.on && fresh.reason.hasPrefix("off by default"), "switch: a new install starts off (\(fresh.reason))")
let usedBefore = ConnectorSwitch.initial(explicit: nil, used: true)
gate(usedBefore.on && usedBefore.reason.contains("kept"), "switch: someone who already used or set it up keeps it on (\(usedBefore.reason))")
gate(ConnectorSwitch.initial(explicit: true, used: false).on && !ConnectorSwitch.initial(explicit: false, used: true).on,
     "switch: a choice made on the Assistants screen stands, either way")
let suite = "connector-check-\(getpid())"
if let d = UserDefaults(suiteName: suite) {
    gate(!ConnectorSwitch.initial(d).on, "switch: nothing stored reads as off")
    d.set(true, forKey: ConnectorSwitch.usedKey)
    gate(ConnectorSwitch.initial(d).on, "switch: \(ConnectorSwitch.usedKey) stored reads as on")
    d.set(false, forKey: ConnectorSwitch.enabledKey)
    gate(!ConnectorSwitch.initial(d).on, "switch: \(ConnectorSwitch.enabledKey)=false beats \(ConnectorSwitch.usedKey)")
    d.removePersistentDomain(forName: suite)
} else { gate(false, "switch: a scratch defaults suite") }

let gatePath = dir.appendingPathComponent("gate.sock").path
func canConnect(_ path: String) -> Bool {
    guard let fd = try? ConnectorSocket.connect(path: path) else { return false }
    Darwin.close(fd)
    return true
}
let listenGate = ConnectorListenGate(makeHost: { ConnectorSocketHost(path: gatePath, server: hostServer, log: logged) },
                                     start: { try $0.start() }, stop: { $0.stop() })
try? listenGate.apply(on: fresh.on)
gate(!listenGate.isListening && !canConnect(gatePath), "off: nothing listens, a program on the Mac can't connect")
try? listenGate.apply(on: true)
gate(listenGate.isListening && canConnect(gatePath), "Turn on: listening, a program can connect")
try? listenGate.apply(on: true)
gate(listenGate.isListening && canConnect(gatePath), "Turn on twice: still one listener")
try? listenGate.apply(on: false)
usleep(50_000)
gate(!listenGate.isListening && !canConnect(gatePath), "turned off again: not listening, can't connect")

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
