//
// File: DigiScope/Connector/ConnectorCatalog.swift
// Description: The local connector's tool catalogue (Design/Mac-Local-Connector.md §4.1): every tool's name, title,
//              description, input schema, MCP annotations and class (read, reversible, asks, refused). The one list
//              that the Mac app's local connector serves today and the hosted relay will copy later. Refused tools
//              (delete, share, send) are in the catalogue but never listed, so a call to one gets a clear refusal
//              instead of "unknown tool". Pure Foundation: compiled into the app, the helper and the Mac checks.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-06): the reversible
//               tools (open_photo, flag_photo, reject_photo, apply_edit) and revert_edit, which always asks; boolean
//               and number arguments; "at least one of" rule
// Last Updated: 2026-12-15 by Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-07): served through
//               ConnectorReviewToolSet (the shared server serves Build 5's camera tools the same way)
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
    /// One of the values; nil default: left out when not given.
    case choice([String], defaultValue: String?)
    case integer(min: Int, max: Int, defaultValue: Int)
    case number(min: Double, max: Double)
    case boolean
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
    /// At least one of these arguments must be given (apply_edit: at least one edit).
    var requiresAnyOf: [String] = []

    var listed: Bool { toolClass != .refused }

    var inputSchema: [String: Any] {
        var properties: [String: Any] = [:]
        for a in arguments {
            switch a.rule {
            case .choice(let values, let d):
                var p: [String: Any] = ["type": "string", "enum": values, "description": a.about]
                if let d { p["default"] = d }
                properties[a.name] = p
            case .integer(let lo, let hi, let d):
                properties[a.name] = ["type": "integer", "minimum": lo, "maximum": hi, "default": d, "description": a.about]
            case .number(let lo, let hi):
                properties[a.name] = ["type": "number", "minimum": lo, "maximum": hi, "description": a.about]
            case .boolean:
                properties[a.name] = ["type": "boolean", "description": a.about]
            case .photoID:
                properties[a.name] = ["type": "string", "minLength": 1, "maxLength": 200, "description": a.about]
            }
        }
        var schema: [String: Any] = ["type": "object", "properties": properties, "additionalProperties": false]
        if !required.isEmpty { schema["required"] = required }
        if !requiresAnyOf.isEmpty { schema["minProperties"] = required.count + 1 }
        return schema
    }

    /// MCP tool annotations (readOnlyHint, destructiveHint, idempotentHint, openWorldHint).
    var annotations: [String: Any] {
        ["title": title,
         "readOnlyHint": toolClass == .read,
         "destructiveHint": toolClass == .asks || toolClass == .refused,
         "idempotentHint": toolClass != .refused,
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
        ConnectorTool(
            name: "open_photo",
            title: "Show a photo",
            description: "Shows a photo in justScope on this Mac, for the user to look at. Returns no picture. Changes nothing in Photos.",
            toolClass: .reversible,
            arguments: [("photo", .photoID, "A photo id from list_recent_photos")],
            required: ["photo"]),
        ConnectorTool(
            name: "flag_photo",
            title: "Flag or unflag a photo",
            description: "Flags a photo (Photos' Favourite) or removes the flag. Reversible: call again with flagged false.",
            toolClass: .reversible,
            arguments: [("photo", .photoID, "A photo id from list_recent_photos"),
                        ("flagged", .boolean, "true to flag, false to remove the flag")],
            required: ["photo", "flagged"]),
        ConnectorTool(
            name: "reject_photo",
            title: "Reject or keep a photo",
            description: "Marks a photo as rejected in justScope, or keeps it. Nothing is deleted: the user deletes rejected photos in justScope. Reversible: call again with rejected false.",
            toolClass: .reversible,
            arguments: [("photo", .photoID, "A photo id from list_recent_photos"),
                        ("rejected", .boolean, "true to reject, false to keep")],
            required: ["photo", "rejected"]),
        ConnectorTool(
            name: "apply_edit",
            title: "Edit a photo",
            description: "Applies justScope's own edits to a photo, the same as its editor: only the values given change, the others stay as they are. Photos keeps the original, so the edit can be reverted (revert_edit, which the user confirms in justScope).",
            toolClass: .reversible,
            arguments: [("photo", .photoID, "A photo id from list_recent_photos"),
                        ("exposure_ev", .number(min: -3, max: 3), "Exposure in EV, -3 to 3"),
                        ("temperature_k", .number(min: -3000, max: 3000), "White balance shift in kelvin, -3000 to 3000 (positive is warmer)"),
                        ("tint", .number(min: -100, max: 100), "Tint, -100 to 100 (positive is more magenta)"),
                        ("vignette", .number(min: 0, max: 1), "Scope vignette correction, 0 to 1"),
                        ("colour_fringe", .number(min: -10, max: 10), "Lateral colour fringe correction, per mille, -10 to 10"),
                        ("sharpening", .number(min: 0, max: 2), "Sharpening, 0 to 2"),
                        ("noise_reduction", .number(min: 0, max: 0.2), "Noise reduction, 0 to 0.2"),
                        ("straighten_degrees", .number(min: -45, max: 45), "Straighten in degrees, -45 to 45"),
                        ("haze", .choice(["off", "low", "high"], defaultValue: nil), "Haze filter: off, low or high")],
            required: ["photo"],
            requiresAnyOf: ["exposure_ev", "temperature_k", "tint", "vignette", "colour_fringe", "sharpening",
                            "noise_reduction", "straighten_degrees", "haze"]),
        ConnectorTool(
            name: "revert_edit",
            title: "Revert a photo to its original",
            description: "Removes every edit from a photo and goes back to the original in Photos. The user is asked in justScope every time; without an answer within a minute it is not done.",
            toolClass: .asks,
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

/// The Mac app's review tools as the shared server serves them; ConnectorPolicy.decide is their one classifier.
struct ConnectorReviewToolSet: ConnectorToolSet {
    var serverName: String { ConnectorCatalog.serverName }
    var serverTitle: String? { nil }
    var instructions: String {
        "justScope's photos on this Mac: review_status first, then list_recent_photos and get_setup_record. open_photo shows a photo to the user; flag_photo, reject_photo and apply_edit change it reversibly; revert_edit is confirmed by the user in justScope. Deleting, sharing and sending photos are not available to assistants."
    }
    var listJSON: [[String: Any]] { ConnectorCatalog.listJSON }
    func decide(tool name: String, arguments: Any?, stopped: Bool) -> ConnectorDecision {
        ConnectorPolicy.decide(tool: name, arguments: arguments, stopped: stopped)
    }
    var plainLogValues: Set<String> { Set(ConnectorCatalog.sources) }
}
