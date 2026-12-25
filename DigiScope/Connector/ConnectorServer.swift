//
// File: DigiScope/Connector/ConnectorServer.swift
// Description: The MCP server shared by justScope's connectors (Design/Mac-Local-Connector.md §4.4): JSON-RPC 2.0, one
//              message per line, dual-era. It answers `initialize` for the handshake versions (2025-11-25 and earlier),
//              and modern requests carrying `_meta` "io.modelcontextprotocol/protocolVersion" for 2026-07-28, plus the
//              required `server/discover`. What it serves comes from a ConnectorToolSet (its tool list, its one
//              classifier and its instructions): the Mac app's review tools (ConnectorReviewToolSet, policy
//              ConnectorPolicy.decide) and Build 5's camera connector (Tools/MacConnector, MacConnectorToolSet). Every
//              tool call goes through the tool set's decide and writes one always-on line:
//              "connector: <tool> client= args= decision= ms= result=". Every refusal is structured (a JSON-RPC error
//              with data.code, or a tool result with isError and structuredContent) and logged. Tools may answer with
//              pictures (MCP image content). This file and ConnectorApprovals.swift hold no tool of their own, so any
//              connector can compile them. Pure Foundation.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): "asks" calls
//               wait for the app's approval (allowed, not allowed, timed out, stopped; each a structured answer);
//               every call reported to onCall for the connector screen
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07): serves any
//               ConnectorToolSet (Build 5's MacConnector moved onto it); image content; the decision types live here
//

import Foundation

// MARK: Decisions (made by a tool set's one classifier)

enum ConnectorDecision: Equatable {
    /// Runs, with these checked arguments (defaults filled in).
    case run(ConnectorArguments)
    /// Asks in the app first (Allow / Don't allow).
    case ask(ConnectorArguments)
    /// Never runs. `code` is machine-readable, `reason` is for the user.
    case refuse(code: String, reason: String)

    /// For the always-on log line and the response's _meta. An asked call's answer then says how it was
    /// answered ("asked:allowed", "asked:refused", "asked:timeout", "asked:stopped").
    var logText: String {
        switch self {
        case .run: return "ran"
        case .ask: return "asks"
        case .refuse(let code, _): return "refused:\(code)"
        }
    }
}

/// Checked arguments, by type, and the client's arguments as sent (for tools that check their own).
struct ConnectorArguments: Equatable {
    var strings: [String: String] = [:]
    var integers: [String: Int] = [:]
    var numbers: [String: Double] = [:]
    var booleans: [String: Bool] = [:]
    var raw: [String: Any] = [:]

    static func == (a: Self, b: Self) -> Bool {
        a.strings == b.strings && a.integers == b.integers && a.numbers == b.numbers && a.booleans == b.booleans
            && NSDictionary(dictionary: a.raw).isEqual(to: b.raw)
    }
}

/// What a server offers: its tools, its one classifier, and how it introduces itself.
protocol ConnectorToolSet {
    var serverName: String { get }
    /// serverInfo.title (nil: none).
    var serverTitle: String? { get }
    var instructions: String { get }
    /// The tools/list entries.
    var listJSON: [[String: Any]] { get }
    /// The only classifier for this tool set.
    func decide(tool name: String, arguments: Any?, stopped: Bool) -> ConnectorDecision
    /// Argument values the log may show as they are (the tools' fixed choices); any other text shows as its length.
    var plainLogValues: Set<String> { get }
}

// MARK: Running tools

/// A tool's answer: text for the assistant to read, the same facts as structured content (empty: none), and
/// pictures (JPEG, as MCP image content).
struct ConnectorToolOutput {
    var text: String
    var structured: [String: Any]
    var images: [Data] = []
}

/// A tool that could not answer, with a machine-readable code and the reason in the user's words.
struct ConnectorToolFailure: Error {
    var code: String
    var message: String
}

/// What runs the tools (the review module in the app; Build 5's camera tools; stand-ins in the helper and checks).
protocol ConnectorToolRunner: AnyObject {
    func run(name: String, _ arguments: ConnectorArguments) async throws -> ConnectorToolOutput
    /// Ask the user in the app (Allow / Don't allow), naming the assistant, the action and the photo.
    func approve(name: String, _ arguments: ConnectorArguments, client: String) async -> ConnectorApprovalOutcome
}

/// One client connection's state (the handshake era keeps its negotiated version here).
final class ConnectorSession {
    var legacyVersion: String?
    var client = "other"
}

final class ConnectorServer {
    static let modernVersions = ["2026-07-28"]
    static let legacyVersions = ["2025-11-25", "2025-06-18", "2025-03-26", "2024-11-05"]
    static let versionKey = "io.modelcontextprotocol/protocolVersion"
    static let clientInfoKey = "io.modelcontextprotocol/clientInfo"
    static let serverInfoKey = "io.modelcontextprotocol/serverInfo"
    static let decisionKey = "com.justscope/decision"

    let toolSet: ConnectorToolSet
    let runner: ConnectorToolRunner
    let appVersion: String
    let log: (String) -> Void
    let stopped: () -> Bool
    /// Every tools/call, for the app's list of recent requests (no photo ids).
    var onCall: ((ConnectorCallRecord) -> Void)?
    /// The client's own name as it introduced itself (Build 5 marks camera commands with it).
    var onClientName: ((String?) -> Void)?

    init(toolSet: ConnectorToolSet, runner: ConnectorToolRunner, appVersion: String, stopped: @escaping () -> Bool = { false },
         log: @escaping (String) -> Void) {
        self.toolSet = toolSet
        self.runner = runner
        self.appVersion = appVersion
        self.stopped = stopped
        self.log = log
    }

    private var serverInfo: [String: Any] {
        var info: [String: Any] = ["name": toolSet.serverName, "version": appVersion]
        if let title = toolSet.serverTitle { info["title"] = title }
        return info
    }

    // MARK: One message in, at most one message out

    /// The response line for one message, or nil for a notification.
    func handle(line: String, session: ConnectorSession) async -> String? {
        guard let data = line.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
            log("connector: request refused client=\(session.client) decision=refused:parse_error bytes=\(line.utf8.count)")
            return Self.error(id: NSNull(), code: -32700, message: "Parse error: not valid JSON.", data: ["code": "parse_error"])
        }
        guard let message = parsed as? [String: Any] else {
            log("connector: request refused client=\(session.client) decision=refused:invalid_request (not an object)")
            return Self.error(id: NSNull(), code: -32600, message: "Invalid request: a JSON-RPC message must be an object.", data: ["code": "invalid_request"])
        }
        let id = message["id"]
        guard message["jsonrpc"] as? String == "2.0", let method = message["method"] as? String else {
            log("connector: request refused client=\(session.client) decision=refused:invalid_request (no jsonrpc 2.0 or method)")
            return id == nil ? nil : Self.error(id: id!, code: -32600, message: "Invalid request: needs \"jsonrpc\": \"2.0\" and a method.", data: ["code": "invalid_request"])
        }
        guard let id else { return nil }   // notifications (initialized, cancelled): nothing to answer
        let params = message["params"] as? [String: Any] ?? [:]

        if method == "initialize" { return initialize(id: id, params: params, session: session) }

        // Which era is this request in?
        let meta = params["_meta"] as? [String: Any]
        var modern = false
        if let version = meta?[Self.versionKey] as? String {
            guard Self.modernVersions.contains(version) else {
                log("connector: \(method) client=\(session.client) decision=refused:unsupported_version (\(version.prefix(20)))")
                return Self.error(id: id, code: -32022, message: "Unsupported protocol version",
                                  data: ["code": "unsupported_version", "supported": Self.modernVersions, "requested": version])
            }
            modern = true
            if let info = meta?[Self.clientInfoKey] as? [String: Any] {
                session.client = Self.clientLabel(info["name"])
                onClientName?(info["name"] as? String)
            }
        } else if session.legacyVersion == nil && method != "server/discover" {
            log("connector: \(method) client=\(session.client) decision=refused:no_protocol_version")
            return Self.error(id: id, code: -32600, message: "No protocol version: send initialize first, or put \(Self.versionKey) in _meta.",
                              data: ["code": "no_protocol_version", "supported": Self.modernVersions + Self.legacyVersions])
        }

        switch method {
        case "server/discover":
            return Self.result(id: id, modern: true, [
                "supportedVersions": Self.modernVersions,
                "capabilities": ["tools": ["listChanged": false]],
                "_meta": [Self.serverInfoKey: serverInfo],
                "instructions": toolSet.instructions,
            ])
        case "ping":
            return Self.result(id: id, modern: modern, [:])
        case "tools/list":
            return Self.result(id: id, modern: modern, ["tools": toolSet.listJSON])
        case "tools/call":
            return await call(id: id, params: params, modern: modern, session: session)
        default:
            log("connector: \(method.prefix(40)) client=\(session.client) decision=refused:method_not_found")
            return Self.error(id: id, code: -32601, message: "Method not found: \(method.prefix(60))", data: ["code": "method_not_found"])
        }
    }

    private func initialize(id: Any, params: [String: Any], session: ConnectorSession) -> String? {
        let asked = params["protocolVersion"] as? String
        let version = asked.flatMap { Self.legacyVersions.contains($0) ? $0 : nil } ?? Self.legacyVersions[0]
        session.legacyVersion = version
        if let info = params["clientInfo"] as? [String: Any] {
            session.client = Self.clientLabel(info["name"])
            onClientName?(info["name"] as? String)
        }
        log("connector: initialize client=\(session.client) era=handshake version=\(version) asked=\(asked?.prefix(20) ?? "none")")
        return Self.result(id: id, modern: false, [
            "protocolVersion": version,
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": serverInfo,
            "instructions": toolSet.instructions,
        ])
    }

    // MARK: tools/call

    private func call(id: Any, params: [String: Any], modern: Bool, session: ConnectorSession) async -> String? {
        let start = Date()
        guard let name = params["name"] as? String else {
            log("connector: tools/call client=\(session.client) decision=refused:bad_arguments (no tool name)")
            return Self.error(id: id, code: -32602, message: "tools/call needs a tool name.", data: ["code": "bad_arguments", "decision": "refused:bad_arguments"])
        }
        let rawArguments = params["arguments"]
        let decision = toolSet.decide(tool: name, arguments: rawArguments, stopped: stopped())
        let shortName = String(name.prefix(40))
        func line(_ decisionText: String, _ result: String) {
            log("connector: \(shortName) client=\(session.client) args=\(Self.summary(rawArguments, plain: toolSet.plainLogValues)) decision=\(decisionText) ms=\(Int(Date().timeIntervalSince(start) * 1000)) result=\(result)")
            onCall?(ConnectorCallRecord(time: start, client: session.client, tool: shortName, decision: decisionText, result: result))
        }

        switch decision {
        case .refuse(let code, let reason) where code == "unknown_tool" || code == "bad_arguments":
            line(decision.logText, "error:\(code)")
            return Self.error(id: id, code: -32602, message: reason, data: ["code": code, "decision": decision.logText])
        case .refuse(let code, let reason):
            line(decision.logText, "error:\(code)")
            return Self.toolResult(id: id, modern: modern, text: reason, structured: ["error": code, "reason": reason],
                                   isError: true, decision: decision.logText)
        case .run(let arguments), .ask(let arguments):
            var decisionText = decision.logText
            if case .ask = decision {
                let outcome = await runner.approve(name: name, arguments, client: session.client)
                decisionText = outcome.logText
                if outcome != .allowed {
                    let code: String, reason: String
                    switch outcome {
                    case .timedOut: (code, reason) = ("approval_timeout", "No answer in justScope within the time limit, so it was not done.")
                    case .stopped: (code, reason) = ("stopped", "Assistants were stopped in justScope, so it was not done.")
                    case .failed(let c, let m): (code, reason) = (c, m)
                    default: (code, reason) = ("not_allowed", "Not allowed in justScope.")
                    }
                    line(decisionText, "error:\(code)")
                    return Self.toolResult(id: id, modern: modern, text: reason, structured: ["error": code, "reason": reason],
                                           isError: true, decision: decisionText)
                }
            }
            do {
                let output = try await runner.run(name: name, arguments)
                line(decisionText, "ok")
                return Self.toolResult(id: id, modern: modern, text: output.text, structured: output.structured, images: output.images,
                                       isError: false, decision: decisionText)
            } catch let failure as ConnectorToolFailure {
                line(decisionText, "error:\(failure.code)")
                return Self.toolResult(id: id, modern: modern, text: failure.message, structured: ["error": failure.code, "reason": failure.message],
                                       isError: true, decision: decisionText)
            } catch {
                let reason = "justScope could not answer: \(error.localizedDescription)"
                line(decisionText, "error:internal")
                return Self.toolResult(id: id, modern: modern, text: reason, structured: ["error": "internal", "reason": reason],
                                       isError: true, decision: decisionText)
            }
        }
    }

    // MARK: Building messages

    static func result(id: Any, modern: Bool, _ body: [String: Any]) -> String {
        var body = body
        if modern { body["resultType"] = "complete" }
        return encode(["jsonrpc": "2.0", "id": id, "result": body])
    }

    static func toolResult(id: Any, modern: Bool, text: String, structured: [String: Any], images: [Data] = [],
                           isError: Bool, decision: String) -> String {
        var content: [[String: Any]] = [["type": "text", "text": text]]
        content += images.map { ["type": "image", "data": $0.base64EncodedString(), "mimeType": "image/jpeg"] }
        var body: [String: Any] = ["content": content, "isError": isError, "_meta": [decisionKey: decision]]
        if !structured.isEmpty { body["structuredContent"] = structured }
        return result(id: id, modern: modern, body)
    }

    static func error(id: Any, code: Int, message: String, data: [String: Any]) -> String {
        encode(["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message, "data": data]])
    }

    /// One line, no embedded newlines (stdio framing).
    static func encode(_ object: [String: Any]) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return #"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Internal error: could not encode the answer.","data":{"code":"internal"}}}"#
        }
        return text
    }

    // MARK: Log helpers (no typed text, no full ids)

    /// A fixed label for the client, so no client-supplied text reaches the log.
    static func clientLabel(_ name: Any?) -> String {
        let n = (name as? String ?? "").lowercased()
        if n.contains("claude") { return n.contains("code") ? "Claude Code" : "Claude" }
        if n.contains("chatgpt") || n.contains("codex") || n.contains("openai") { return "ChatGPT" }
        if n.contains("antigravity") { return "Antigravity" }
        if n.contains("gemini") { return "Gemini CLI" }
        if n.contains("justscope") && n.contains("check") { return "justScope check" }
        return "other"
    }

    /// The arguments as the log shows them: numbers, booleans and the tool set's fixed choices as given, photo ids
    /// cut to 8 characters, any other text as its length only.
    static func summary(_ arguments: Any?, plain: Set<String>) -> String {
        guard let arguments, !(arguments is NSNull) else { return "{}" }
        guard let dict = arguments as? [String: Any] else { return "invalid" }
        let parts = dict.keys.sorted().map { key -> String in
            let k = String(key.prefix(20))
            switch dict[key] {
            case let n as NSNumber where CFGetTypeID(n) == CFBooleanGetTypeID(): return "\(k)=\(n.boolValue)"
            case let n as NSNumber: return "\(k)=\(n)"
            case let s as String where key == "photo": return "\(k)=\(s.prefix(8))"
            case let s as String where plain.contains(s): return "\(k)=\(s)"
            case let s as String: return "\(k)=‹text \(s.count)›"
            default: return "\(k)=‹other›"
            }
        }
        return "{" + parts.joined(separator: ",") + "}"
    }
}
