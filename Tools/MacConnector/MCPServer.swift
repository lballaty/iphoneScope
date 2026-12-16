// File: Tools/MacConnector/MCPServer.swift
// Description: The Mac connector's Model Context Protocol server over standard input/output, on the protocol code it
//              shares with the Mac app's connector (DigiScope/Connector/ConnectorServer.swift, compiled unchanged):
//              JSON-RPC 2.0, one message per line, dual-era (initialize for 2025-11-25 and earlier; per-request _meta
//              for 2026-07-28, with server/discover). The connector's 22 tools are served through MacConnectorToolSet,
//              whose classifier only refuses an unknown tool or arguments that are not an object; each tool checks its
//              own arguments as before. Tool calls run on the main actor, one at a time, through the rate limiter;
//              errors from a tool are tool results with isError (the assistant reads the reason), protocol errors are
//              JSON-RPC errors. Every call writes one always-on line ("connector: <tool> client= args= decision= ms=
//              result="). Nothing but protocol messages is written to standard output; logs go to standard error.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07): on the shared,
//               dual-era ConnectorServer; tools, answers, rate limit and the --test-network refusal unchanged
import Foundation

/// Build 5's camera, log and picture tools as the shared server serves them.
struct MacConnectorToolSet: ConnectorToolSet {
    let tools: [ConnectorTool]

    var serverName: String { MCPServer.serverName }
    var serverTitle: String? { "justScope camera (Mac connector)" }
    var instructions: String { MCPServer.instructions }
    var listJSON: [[String: Any]] { tools.map(\.listing) }
    /// The tools' fixed choices ("now", "start", "burst" …) may show in the log; names typed by the user may not.
    var plainLogValues: Set<String> {
        Set(ConnectorTools.timings.keys).union(["start", "stop", "arm", "disarm", "single", "burst", "stack", "video", "lucky",
                                                 "auto", "centre", "infinity", "moon", "planet"])
    }

    func decide(tool name: String, arguments: Any?, stopped: Bool) -> ConnectorDecision {
        guard tools.contains(where: { $0.name == name }) else {
            return .refuse(code: "unknown_tool", reason: "Unknown tool: \(name.prefix(60))")
        }
        var checked = ConnectorArguments()
        if let dict = arguments as? [String: Any] {
            checked.raw = dict
        } else if arguments != nil && !(arguments is NSNull) {
            return .refuse(code: "bad_arguments", reason: "Arguments must be an object.")
        }
        return .run(checked)
    }
}

/// Runs the tools on the main actor, through the rate limiter.
@MainActor
final class MacConnectorRunner: ConnectorToolRunner {
    let tools: [ConnectorTool]
    private let limiter = RateLimiter()

    init(tools: [ConnectorTool]) { self.tools = tools }

    func run(name: String, _ arguments: ConnectorArguments) async throws -> ConnectorToolOutput {
        guard let tool = tools.first(where: { $0.name == name }) else {
            throw ConnectorToolFailure(code: "unknown_tool", message: "Unknown tool: \(name)")
        }
        if let refusal = limiter.check(readOnly: tool.readOnly) {
            CaptureDiagnostics.mark("connector: \(name) refused: rate limit")
            throw ConnectorToolFailure(code: "rate_limited", message: refusal)
        }
        do {
            if let runImages = tool.runImages {
                let out = try await runImages(arguments.raw)
                return ConnectorToolOutput(text: out.text, structured: [:], images: out.jpegs)
            }
            return ConnectorToolOutput(text: try await tool.run(arguments.raw), structured: [:])
        } catch let error as AssistantError {
            throw ConnectorToolFailure(code: "camera", message: error.message)
        } catch let failure as ConnectorToolFailure {
            throw failure
        } catch {
            throw ConnectorToolFailure(code: "camera", message: "\(error)")
        }
    }

    /// No Build 5 tool asks: the phone's own questions stay on the phone (preflight refusals).
    func approve(name: String, _ arguments: ConnectorArguments, client: String) async -> ConnectorApprovalOutcome { .refused }
}

@MainActor
final class MCPServer {
    nonisolated static let serverName = "justscope"
    nonisolated static let version = "0.1.0 (test network only)"

    let tools: [ConnectorTool]
    private let write: (Data) -> Void
    private let core: ConnectorServer
    /// One standard input, one client.
    private let session = ConnectorSession()
    /// Called with the client's name (the camera phone's log label).
    var onClient: ((String?) -> Void)? {
        didSet { core.onClientName = { [weak self] name in Task { @MainActor in self?.onClient?(name) } } }
    }

    /// Every tool the connector offers: camera control (stage A), the log (stage B) and pictures (stage C).
    static var allTools: [ConnectorTool] { ConnectorTools.all + LogTools.all + PhotoReviewTools.all }

    init(tools: [ConnectorTool]? = nil, write: @escaping (Data) -> Void) {
        let list = tools ?? Self.allTools
        self.tools = list
        self.write = write
        core = ConnectorServer(toolSet: MacConnectorToolSet(tools: list), runner: MacConnectorRunner(tools: list),
                               appVersion: Self.version, log: { CaptureDiagnostics.mark($0) })
    }

    nonisolated static let instructions = """
        Controls the justScope camera app on an iPhone mounted on a spotting scope or telescope, through this Mac. \
        Tools act like the app's own buttons and answer with what changed. Start with camera_status. \
        Nothing here deletes photos, changes saved setups or sends anything anywhere. Long photos answer \
        "started"; ask camera_status for the outcome. Starts that the phone would ask about (too hot, very low \
        battery, almost no storage) need confirmation on the phone.
        """

    /// The response line for one JSON-RPC message (nil for notifications).
    func handleLine(_ line: String) async -> String? {
        await core.handle(line: line, session: session)
    }

    /// Handles one JSON-RPC message (a line); returns the response as an object (nil for notifications).
    func handle(line: Data) async -> [String: Any]? {
        guard let reply = await handleLine(String(decoding: line, as: UTF8.self)),
              let object = try? JSONSerialization.jsonObject(with: Data(reply.utf8)) as? [String: Any] else { return nil }
        return object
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
                if let reply = await self.handleLine(String(decoding: line, as: UTF8.self)) {
                    self.write(Data(reply.utf8) + Data([0x0A]))
                }
            }
            CaptureDiagnostics.mark("connector: input closed; stopping")
            exit(0)
        }
    }
}
