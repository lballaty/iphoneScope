//
// File: DigiScope/Connector/ConnectorCatalog.swift
// Description: The local connector's tool catalogue (Design/Mac-Local-Connector.md §4.1): every tool's name, title,
//              description, input schema, MCP annotations and class (read, reversible, asks, refused). The one list
//              that the Mac app's local connector serves today and the hosted relay will copy later. Refused tools
//              (delete, share, send) are in the catalogue but never listed, so a call to one gets a clear refusal
//              instead of "unknown tool". Pure Foundation: compiled into the app, the helper and the Mac checks.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
//

import Foundation

/// What a tool may do, which decides whether it runs, asks in the app, or never runs (ConnectorPolicy).
enum ConnectorToolClass: String {
    /// Reads only.
    case read
    /// Changes something the user can undo (flag, reject, an edit Photos can revert).
    case reversible
    /// Asks in the app every time (discarding an edit; any irreversible action if ever offered).
    case asks
    /// Never available to an assistant (delete, share, send).
    case refused
}

/// One argument's rule, checked by ConnectorPolicy before anything runs.
enum ConnectorArgument {
    case choice([String], defaultValue: String)
    case integer(min: Int, max: Int, defaultValue: Int)
    case photoID
}

struct ConnectorTool {
    let name: String
    let title: String
    let description: String
    let toolClass: ConnectorToolClass
    /// Argument name -> rule, and which are required.
    let arguments: [(name: String, rule: ConnectorArgument, about: String)]
    let required: [String]
    /// Why the tool is refused (refused class only).
    var refusal: String = ""

    var listed: Bool { toolClass != .refused }

    var inputSchema: [String: Any] {
        var properties: [String: Any] = [:]
        for a in arguments {
            switch a.rule {
            case .choice(let values, let d):
                properties[a.name] = ["type": "string", "enum": values, "default": d, "description": a.about]
            case .integer(let lo, let hi, let d):
                properties[a.name] = ["type": "integer", "minimum": lo, "maximum": hi, "default": d, "description": a.about]
            case .photoID:
                properties[a.name] = ["type": "string", "minLength": 1, "maxLength": 200, "description": a.about]
            }
        }
        var schema: [String: Any] = ["type": "object", "properties": properties, "additionalProperties": false]
        if !required.isEmpty { schema["required"] = required }
        return schema
    }

    /// MCP tool annotations (readOnlyHint, destructiveHint, idempotentHint, openWorldHint).
    var annotations: [String: Any] {
        ["title": title,
         "readOnlyHint": toolClass == .read,
         "destructiveHint": toolClass == .asks || toolClass == .refused,
         "idempotentHint": toolClass == .read,
         "openWorldHint": false]
    }

    /// The tools/list entry.
    var listEntry: [String: Any] {
        ["name": name, "title": title, "description": description, "inputSchema": inputSchema, "annotations": annotations]
    }
}

enum ConnectorCatalog {
    static let serverName = "justscope"
    /// Photo sources, the review module's three (ReviewSource).
    static let sources = ["recent", "album", "all"]

    static let tools: [ConnectorTool] = [
        ConnectorTool(
            name: "review_status",
            title: "justScope review status",
            description: "What justScope on this Mac can see: app version, Photos access, how many photos are in Recent (last 24 hours), the justScope album and All photos, and photos still arriving from the camera. Read-only.",
            toolClass: .read, arguments: [], required: []),
        ConnectorTool(
            name: "list_recent_photos",
            title: "List photos",
            description: "Newest photos first, from Recent (last 24 hours), the justScope album or All photos: when each was taken, its size in pixels, whether it is a favourite (flagged), rejected in justScope, or edited. Each has a photo id for get_setup_record. Read-only.",
            toolClass: .read,
            arguments: [("source", .choice(sources, defaultValue: "recent"), "recent (last 24 hours), album (the justScope album) or all"),
                        ("limit", .integer(min: 1, max: 50, defaultValue: 20), "How many photos, 1 to 50")],
            required: []),
        ConnectorTool(
            name: "get_setup_record",
            title: "Photo's setup record",
            description: "The setup record justScope wrote into a photo when it was taken (scope, eyepiece, adapter, magnification, framing fields, capture place and settings), as the review module's info sheet shows it. Read-only.",
            toolClass: .read,
            arguments: [("photo", .photoID, "A photo id from list_recent_photos")],
            required: ["photo"]),
        ConnectorTool(name: "delete_photo", title: "Delete photo", description: "", toolClass: .refused, arguments: [], required: [],
                      refusal: "Deleting photos is not available to assistants. Delete it in justScope or Photos."),
        ConnectorTool(name: "share_photo", title: "Share photo", description: "", toolClass: .refused, arguments: [], required: [],
                      refusal: "Sharing photos is not available to assistants. Share it from justScope or Photos."),
        ConnectorTool(name: "send_photo", title: "Send photo", description: "", toolClass: .refused, arguments: [], required: [],
                      refusal: "Sending photos is not available to assistants. Send it from justScope or Photos."),
    ]

    static func tool(named name: String) -> ConnectorTool? { tools.first { $0.name == name } }
    static var listed: [ConnectorTool] { tools.filter(\.listed) }
    static var listJSON: [[String: Any]] { listed.map(\.listEntry) }
}
