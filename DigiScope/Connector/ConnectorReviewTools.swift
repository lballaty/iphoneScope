//
// File: DigiScope/Connector/ConnectorReviewTools.swift
// Description: The first slice of the local connector's tools (Design/Mac-Local-Connector.md §3a), all read-only:
//              review_status, list_recent_photos and get_setup_record. They read through ConnectorPhotoSource:
//              in the app the review module's own PhotoKit code (ConnectorPhotoKitSource.swift), in the checks a
//              fake. Each answer is text for the assistant plus the same facts as structured content. Photo ids are
//              PhotoKit's local identifiers (opaque, this Mac only). The capture place is reported as present or
//              not, never as coordinates (first version: status and small facts only). Pure Foundation.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-15-worker-b6review-05)
// Created: 2026-12-15
//

import Foundation

struct ConnectorLibraryStatus {
    /// "allowed", "limited", "denied" or "not asked".
    var access: String
    /// Photos per source ("recent", "album", "all"); empty without access.
    var counts: [String: Int] = [:]
    var albumMissing = false
    /// Photos the camera phone is still sending to this device.
    var arriving = 0
}

struct ConnectorPhotoSummary {
    var id: String
    var taken: Date?
    var width: Int
    var height: Int
    var favourite: Bool
    var rejected: Bool
    var edited: Bool
}

struct ConnectorSetupRecord {
    var photo: ConnectorPhotoSummary
    var caption: String?
    var fields: [String: String]
    var framing: [String]
    var hasPlace: Bool
}

/// Where the tools read photos from.
protocol ConnectorPhotoSource: AnyObject {
    func status() async -> ConnectorLibraryStatus
    /// Newest first. Throws ConnectorToolFailure (no_photos_access, album_missing).
    func photos(source: String, limit: Int) async throws -> (list: [ConnectorPhotoSummary], total: Int)
    /// Throws ConnectorToolFailure (no_photos_access, photo_not_found).
    func setupRecord(photo id: String) async throws -> ConnectorSetupRecord
}

extension ConnectorToolFailure {
    static let noPhotosAccess = ConnectorToolFailure(code: "no_photos_access",
        message: "Photos access is off for justScope. Allow it in System Settings → Privacy & Security → Photos, or open justScope's review to be asked.")
    static let photoNotFound = ConnectorToolFailure(code: "photo_not_found",
        message: "No photo with that id on this Mac. Use a photo id from list_recent_photos.")
    static let albumMissing = ConnectorToolFailure(code: "album_missing",
        message: "There is no justScope album in Photos on this Mac yet.")
    static let appNotRunning = ConnectorToolFailure(code: "app_not_running",
        message: "justScope isn't open on this Mac. Open it, then ask again.")
}

final class ConnectorReviewRunner: ConnectorToolRunner {
    let source: ConnectorPhotoSource
    let appVersion: String

    init(source: ConnectorPhotoSource, appVersion: String) {
        self.source = source
        self.appVersion = appVersion
    }

    func run(_ tool: ConnectorTool, _ arguments: ConnectorArguments) async throws -> ConnectorToolOutput {
        switch tool.name {
        case "review_status": return await reviewStatus()
        case "list_recent_photos":
            return try await listPhotos(source: arguments.strings["source"] ?? "recent", limit: arguments.integers["limit"] ?? 20)
        case "get_setup_record":
            return try await setupRecord(arguments.strings["photo"] ?? "")
        default:
            throw ConnectorToolFailure(code: "not_built", message: "\(tool.name) is not available in this version of justScope.")
        }
    }

    /// No tool in this slice asks; the approval sheet comes with the first "asks" tool (revert_edit).
    func approve(_ tool: ConnectorTool, _ arguments: ConnectorArguments) async -> Bool { false }

    // MARK: Tools

    private func reviewStatus() async -> ConnectorToolOutput {
        let s = await source.status()
        var lines = ["justScope \(appVersion) on this Mac.", "Photos access: \(s.access)."]
        if s.counts.isEmpty {
            lines.append("No photo counts without Photos access.")
        } else {
            lines.append("Recent (last 24 hours): \(s.counts["recent"] ?? 0); justScope album: "
                         + (s.albumMissing ? "none yet" : "\(s.counts["album"] ?? 0)") + "; All photos: \(s.counts["all"] ?? 0).")
        }
        if s.arriving > 0 { lines.append("\(s.arriving) photo(s) still arriving from the camera phone.") }
        var structured: [String: Any] = ["appVersion": appVersion, "photosAccess": s.access, "arriving": s.arriving,
                                         "albumMissing": s.albumMissing]
        if !s.counts.isEmpty { structured["counts"] = s.counts }
        return ConnectorToolOutput(text: lines.joined(separator: "\n"), structured: structured)
    }

    private func listPhotos(source name: String, limit: Int) async throws -> ConnectorToolOutput {
        let (list, total) = try await source.photos(source: name, limit: limit)
        let label = ["recent": "Recent (last 24 hours)", "album": "the justScope album", "all": "All photos"][name] ?? name
        var lines = ["\(list.count) of \(total) photo(s) in \(label), newest first:"]
        for p in list { lines.append("- \(Self.describe(p))") }
        if list.isEmpty { lines = ["No photos in \(label)."] }
        return ConnectorToolOutput(text: lines.joined(separator: "\n"),
                                   structured: ["source": name, "total": total, "photos": list.map(Self.json)])
    }

    private func setupRecord(_ id: String) async throws -> ConnectorToolOutput {
        var r = try await source.setupRecord(photo: id)
        // The setup record holds no coordinates today; this keeps it so if a field is ever added.
        r.fields = r.fields.filter { key, _ in !["latitude", "longitude", "gps"].contains { key.lowercased().contains($0) } }
        var lines = ["Photo \(Self.describe(r.photo))."]
        if r.fields.isEmpty && r.caption == nil {
            lines.append("No justScope setup record in this photo.")
        } else {
            if let c = r.caption, !c.isEmpty { lines.append("Caption: \(c)") }
            for key in r.fields.keys.sorted() { lines.append("\(key): \(r.fields[key] ?? "")") }
            if !r.framing.isEmpty { lines.append("Framing fields: \(r.framing.joined(separator: "; "))") }
        }
        lines.append(r.hasPlace ? "Capture place: recorded (not shared with assistants)." : "Capture place: none.")
        var structured: [String: Any] = ["photo": Self.json(r.photo), "fields": r.fields, "framing": r.framing,
                                         "hasPlace": r.hasPlace, "hasSetupRecord": !(r.fields.isEmpty && r.caption == nil)]
        if let c = r.caption { structured["caption"] = c }
        return ConnectorToolOutput(text: lines.joined(separator: "\n"), structured: structured)
    }

    // MARK: Formatting

    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func describe(_ p: ConnectorPhotoSummary) -> String {
        var flags: [String] = []
        if p.favourite { flags.append("flagged") }
        if p.rejected { flags.append("rejected") }
        if p.edited { flags.append("edited") }
        let taken = p.taken.map { iso.string(from: $0) } ?? "date unknown"
        return "\(taken), \(p.width)×\(p.height) px" + (flags.isEmpty ? "" : ", " + flags.joined(separator: ", ")) + " (id \(p.id))"
    }

    static func json(_ p: ConnectorPhotoSummary) -> [String: Any] {
        var d: [String: Any] = ["id": p.id, "width": p.width, "height": p.height,
                                "flagged": p.favourite, "rejected": p.rejected, "edited": p.edited]
        if let t = p.taken { d["taken"] = iso.string(from: t) }
        return d
    }
}

/// The helper's stand-in when the app is not open: every tool fails fast with app_not_running (the policy still
/// decides first, so a refused tool is refused the same way as in the app).
final class ConnectorAppNotRunningRunner: ConnectorToolRunner {
    func run(_ tool: ConnectorTool, _ arguments: ConnectorArguments) async throws -> ConnectorToolOutput {
        throw ConnectorToolFailure.appNotRunning
    }
    func approve(_ tool: ConnectorTool, _ arguments: ConnectorArguments) async -> Bool { false }
}
