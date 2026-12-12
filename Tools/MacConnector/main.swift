// File: Tools/MacConnector/main.swift
// Description: justscope-connector: lets Claude (Claude Desktop, Claude Code) and other local MCP clients control the
//              justScope camera phone from this Mac, as one remote on the phones' Network.framework link.
//              TEST ONLY: the link has no encryption yet, so the connector refuses to start without
//              --test-network (anyone nearby on the network could read or send link messages). TLS and pairing
//              come with the link work before testers get it.
//              Usage: justscope-connector --test-network     (MCP server on stdin/stdout, joins the link)
//                     justscope-connector --no-link          (MCP server without the link: tool listing, tests)
//                     justscope-connector --list-tools       (prints the tool list as JSON and exits)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
import Foundation

let arguments = Set(CommandLine.arguments.dropFirst())
let known: Set<String> = ["--test-network", "--no-link", "--list-tools"]
if let unknown = arguments.subtracting(known).first {
    FileHandle.standardError.write(Data("justscope-connector: unknown option \(unknown) (use --test-network, --no-link or --list-tools)\n".utf8))
    exit(2)
}

MainActor.assumeIsolated {
    if arguments.contains("--list-tools") {
        let list = ConnectorTools.all.map(\.listing)
        if let data = try? JSONSerialization.data(withJSONObject: ["tools": list], options: [.prettyPrinted, .sortedKeys]) {
            FileHandle.standardOutput.write(data + Data([0x0A]))
        }
        exit(0)
    }
    let noLink = arguments.contains("--no-link")
    guard noLink || arguments.contains("--test-network") else {
        FileHandle.standardError.write(Data("""
            justscope-connector: not started. The phones' Network.framework link has no encryption yet, so this \
            connector runs only for testing, on a network you trust, when started with --test-network. \
            (Encryption and pairing come before it is offered to testers.)

            """.utf8))
        exit(2)
    }
    let target = ConnectorTarget.shared
    target.linkDisabled = noLink
    let server = MCPServer { data in FileHandle.standardOutput.write(data) }
    server.onClient = { name in target.setClient(name) }
    CaptureDiagnostics.mark("connector: started \(MCPServer.version)\(noLink ? " without the link (--no-link)" : " on the TEST network link (no encryption)")")
    target.start()
    server.serve()
}
// The main run loop, not dispatchMain(): NWLink's reconnect timer is a run-loop timer.
RunLoop.main.run()
