// File: Tools/MacConnector/MCPServer.swift
// Description: A small Model Context Protocol server over standard input/output (JSON-RPC 2.0, one message per
//              line): initialize, tools/list, tools/call, ping. Tool calls run on the main actor, one at a time,
//              through the rate limiter. Errors from a tool are returned as tool results with isError (the
//              assistant reads the reason), protocol errors as JSON-RPC errors. Nothing but protocol messages
//              is written to standard output; logs go to standard error.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
import Foundation

@MainActor
final class MCPServer {
    static let protocolVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]
    static let serverName = "justscope"
    static let version = "0.1.0 (test network only)"

    let tools: [ConnectorTool]
    private let limiter = RateLimiter()
    private let write: (Data) -> Void
    /// Called with the client's name at initialize (the camera phone's log label).
    var onClient: ((String?) -> Void)?

    /// Every tool the connector offers: camera control (stage A) and the log (stage B).
    static var allTools: [ConnectorTool] { ConnectorTools.all + LogTools.all + PhotoReviewTools.all }

    init(tools: [ConnectorTool]? = nil, write: @escaping (Data) -> Void) {
        self.tools = tools ?? Self.allTools
        self.write = write
    }

    static let instructions = """
        Controls the justScope camera app on an iPhone mounted on a spotting scope or telescope, through this Mac. \
        Tools act like the app's own buttons and answer with what changed. Start with camera_status. \
        Nothing here deletes photos, changes saved setups or sends anything anywhere. Long photos answer \
        "started"; ask camera_status for the outcome. Starts that the phone would ask about (too hot, very low \
        battery, almost no storage) need confirmation on the phone.
        """

    /// Handles one JSON-RPC message (a line); returns the response (nil for notifications).
    func handle(line: Data) async -> [String: Any]? {
        guard let message = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else {
            return Self.error(id: NSNull(), code: -32700, "Parse error")
        }
        let id = message["id"]
        guard let method = message["method"] as? String else {
            return id == nil ? nil : Self.error(id: id!, code: -32600, "Invalid request")
        }
        let params = message["params"] as? [String: Any] ?? [:]
        guard let id else { return nil }   // notifications (notifications/initialized, cancelled …)
        switch method {
        case "initialize":
            let asked = params["protocolVersion"] as? String
            let client = (params["clientInfo"] as? [String: Any])?["name"] as? String
            onClient?(client)
            return Self.result(id: id, [
                "protocolVersion": asked.flatMap { Self.protocolVersions.contains($0) ? $0 : nil } ?? Self.protocolVersions[0],
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": Self.serverName, "title": "justScope camera (Mac connector)", "version": Self.version],
                "instructions": Self.instructions,
            ])
        case "ping":
            return Self.result(id: id, [:])
        case "tools/list":
            return Self.result(id: id, ["tools": tools.map(\.listing)])
        case "tools/call":
            guard let name = params["name"] as? String, let tool = tools.first(where: { $0.name == name }) else {
                return Self.error(id: id, code: -32602, "Unknown tool: \(params["name"] ?? "none")")
            }
            let args = params["arguments"] as? [String: Any] ?? [:]
            if let refusal = limiter.check(readOnly: tool.readOnly) {
                CaptureDiagnostics.mark("connector: \(name) refused: rate limit")
                return Self.result(id: id, Self.toolResult(refusal, isError: true))
            }
            do {
                if let runImages = tool.runImages {
                    let out = try await runImages(args)
                    let images: [[String: Any]] = out.jpegs.map { ["type": "image", "data": $0.base64EncodedString(), "mimeType": "image/jpeg"] }
                    return Self.result(id: id, ["content": [["type": "text", "text": out.text]] + images, "isError": false])
                }
                return Self.result(id: id, Self.toolResult(try await tool.run(args), isError: false))
            } catch {
                return Self.result(id: id, Self.toolResult((error as? AssistantError)?.message ?? "\(error)", isError: true))
            }
        default:
            return Self.error(id: id, code: -32601, "Method not found: \(method)")
        }
    }

    static func toolResult(_ text: String, isError: Bool) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": isError]
    }

    static func result(id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    static func error(id: Any, code: Int, _ message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }

    /// Reads standard input line by line until it closes; answers in order.
    func serve(input: FileHandle = .standardInput) {
        let lines = AsyncStream<Data> { continuation in
            Thread.detachNewThread {
                var buffer = Data()
                while true {
                    let chunk = input.availableData
                    if chunk.isEmpty { break }
                    buffer.append(chunk)
                    while let nl = buffer.firstIndex(of: 0x0A) {
                        let line = buffer[buffer.startIndex..<nl]
                        buffer.removeSubrange(buffer.startIndex...nl)
                        if !line.isEmpty { continuation.yield(Data(line)) }
                    }
                }
                continuation.finish()
            }
        }
        Task { @MainActor in
            for await line in lines {
                if let response = await self.handle(line: line),
                   let data = try? JSONSerialization.data(withJSONObject: response) {
                    self.write(data + Data([0x0A]))
                }
            }
            CaptureDiagnostics.mark("connector: input closed; stopping")
            exit(0)
        }
    }
}
