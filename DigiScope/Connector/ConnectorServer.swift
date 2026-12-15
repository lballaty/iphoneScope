//
// File: DigiScope/Connector/ConnectorServer.swift
// Description: The local connector's MCP server (Design/Mac-Local-Connector.md §4.4): JSON-RPC 2.0, one message per
//              line, dual-era. It answers `initialize` for the handshake versions (2025-11-25 and earlier), and modern
//              requests carrying `_meta` "io.modelcontextprotocol/protocolVersion" for 2026-07-28, plus the required
//              `server/discover`. Every tool call goes through ConnectorPolicy.decide (the only classifier) and
//              writes one always-on line: "connector: <tool> client= args= decision= ms= result=". Every refusal is
//              structured (a JSON-RPC error with data.code, or a tool result with isError and structuredContent) and
//              logged. The same code runs in the Mac app (behind the app-group socket), in the helper when the app
//              is not open, and in the Mac checks. Pure Foundation.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): "asks" calls
//               wait for the app's approval (allowed, not allowed, timed out, stopped; each a structured answer);
//               every call reported to onCall for the connector screen
//

import Foundation

/// A tool's answer: text for the assistant to read, and the same facts as structured content.
struct ConnectorToolOutput {
    var text: String
    var structured: [String: Any]
}

/// A tool that could not answer, with a machine-readable code and the reason in the user's words.
struct ConnectorToolFailure: Error {
    var code: String
    var message: String
}

/// What runs the tools (the review module in the app; a stand-in in the helper and the checks).
protocol ConnectorToolRunner: AnyObject {
    func run(_ tool: ConnectorTool, _ arguments: ConnectorArguments) async throws -> ConnectorToolOutput
    /// Ask the user in the app (Allow / Don't allow), naming the assistant, the action and the photo.
    func approve(_ tool: ConnectorTool, _ arguments: ConnectorArguments, client: String) async -> ConnectorApprovalOutcome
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
    static let instructions = "justScope's photos on this Mac: review_status first, then list_recent_photos and get_setup_record. open_photo shows a photo to the user; flag_photo, reject_photo and apply_edit change it reversibly; revert_edit is confirmed by the user in justScope. Deleting, sharing and sending photos are not available to assistants."

    let runner: ConnectorToolRunner
    let appVersion: String
    let log: (String) -> Void
    let stopped: () -> Bool
    /// Every tools/call, for the app's list of recent requests (no photo ids).
    var onCall: ((ConnectorCallRecord) -> Void)?

    init(runner: ConnectorToolRunner, appVersion: String, stopped: @escaping () -> Bool = { false }, log: @escaping (String) -> Void) {
        self.runner = runner
        self.appVersion = appVersion
        self.stopped = stopped
        self.log = log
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
            if let info = meta?[Self.clientInfoKey] as? [String: Any] { session.client = Self.clientLabel(info["name"]) }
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
                "_meta": [Self.serverInfoKey: ["name": ConnectorCatalog.serverName, "version": appVersion]],
                "instructions": Self.instructions,
            ])
        case "ping":
            return Self.result(id: id, modern: modern, [:])
        case "tools/list":
            return Self.result(id: id, modern: modern, ["tools": ConnectorCatalog.listJSON])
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
        if let info = params["clientInfo"] as? [String: Any] { session.client = Self.clientLabel(info["name"]) }
        log("connector: initialize client=\(session.client) era=handshake version=\(version) asked=\(asked?.prefix(20) ?? "none")")
        return Self.result(id: id, modern: false, [
            "protocolVersion": version,
            "capabilities": ["tools": ["listChanged": false]],
            "serverInfo": ["name": ConnectorCatalog.serverName, "version": appVersion],
            "instructions": Self.instructions,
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
        let decision = ConnectorPolicy.decide(tool: name, arguments: rawArguments, stopped: stopped())
        let shortName = String(name.prefix(40))
        func line(_ decisionText: String, _ result: String) {
            log("connector: \(shortName) client=\(session.client) args=\(Self.summary(rawArguments)) decision=\(decisionText) ms=\(Int(Date().timeIntervalSince(start) * 1000)) result=\(result)")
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
            guard let tool = ConnectorCatalog.tool(named: name) else { return nil }   // decide() refused unknown names
            var decisionText = decision.logText
            if case .ask = decision {
                let outcome = await runner.approve(tool, arguments, client: session.client)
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
                let output = try await runner.run(tool, arguments)
                line(decisionText, "ok")
                return Self.toolResult(id: id, modern: modern, text: output.text, structured: output.structured, isError: false, decision: decisionText)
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

    static func toolResult(id: Any, modern: Bool, text: String, structured: [String: Any], isError: Bool, decision: String) -> String {
        result(id: id, modern: modern, [
            "content": [["type": "text", "text": text]],
            "structuredContent": structured,
            "isError": isError,
            "_meta": [decisionKey: decision],
        ])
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

    /// The arguments as the log shows them: numbers and the catalogue's choices as given, photo ids cut to
    /// 8 characters, any other text as its length only.
    static func summary(_ arguments: Any?) -> String {
        guard let arguments, !(arguments is NSNull) else { return "{}" }
        guard let dict = arguments as? [String: Any] else { return "invalid" }
        let parts = dict.keys.sorted().map { key -> String in
            let k = String(key.prefix(20))
            switch dict[key] {
            case let n as NSNumber where CFGetTypeID(n) == CFBooleanGetTypeID(): return "\(k)=\(n.boolValue)"
            case let n as NSNumber: return "\(k)=\(n)"
            case let s as String where key == "photo": return "\(k)=\(s.prefix(8))"
            case let s as String where ConnectorCatalog.sources.contains(s): return "\(k)=\(s)"
            case let s as String: return "\(k)=‹text \(s.count)›"
            default: return "\(k)=‹other›"
            }
        }
        return "{" + parts.joined(separator: ",") + "}"
    }
}
