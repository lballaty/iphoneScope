// File: Tools/MacConnector/PhotoReviewTools.swift
// Description: The connector's picture tools (stage C, first part), returning MCP image content the assistant can
//              look at, plus the facts it needs to judge it:
//              - latest_photo: the review the camera phone sends its remote after every photo (an overview, 1280 px
//                on the long side, and the full-resolution 1024 × 1024 centre, where focus can be judged at 100%),
//                the camera's settings, and that shot's lines from the camera's log (motion peak, mode, picture
//                adjustments, save), found by its capture ID;
//              - live_frame: one fresh live picture (asked for with one frame acknowledgement; about 540 px wide).
//              The camera phone sends each photo's review to its connected remote as it does to a phone remote, and
//              logs "photo review sent to the remote Mac connector"; the connector keeps only the latest one in
//              memory and gives it to the assistant only when latest_photo is called. Nothing is saved on the Mac.
//              Per-shot metadata as its own message, photos by index and burst/stack frame scores need camera-side
//              work (planned, see Design/Mac-Connector.md).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-assist, 2026-12-11-worker-assist-01)
// Created: 2026-12-12
import Foundation

@MainActor
enum PhotoReviewTools {
    /// [4-byte big-endian length][overview JPEG][centre JPEG] (DigiScope/PhotoTools.swift: reviewPayload).
    static func splitReview(_ payload: Data) -> (overview: Data, centre: Data)? {
        guard payload.count > 4 else { return nil }
        let length = payload.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
        let start = payload.startIndex + 4
        guard length > 0, payload.count >= 4 + length else { return nil }
        let overview = payload[start..<(start + length)], centre = payload[(start + length)...]
        guard overview.starts(with: [0xFF, 0xD8]), centre.starts(with: [0xFF, 0xD8]) else { return nil }
        return (Data(overview), Data(centre))
    }

    /// The last shot's lines from the camera's log: the newest "shot N (mode) taken" line's capture ID, then every
    /// line of that capture (at most 25).
    static func shotLines(_ p: LogPackage) -> [String] {
        guard let shot = p.lines.last(where: { $0.event.hasPrefix("shot ") && $0.capture != nil }), let cap = shot.capture else {
            return []
        }
        return p.lines.filter { $0.capture == cap }.suffix(25).map(\.text)
    }

    static let guide = """
         Judging: focus on the 100% centre (crisp detail, no doubled edges). Blur with a direction or a high motion \
        peak = shake (when_steady or a timer); wavy detail that changes between shots = heat shimmer (shoot early or \
        late; stack or burst); soft everywhere = focus (set_focus centre, or infinity for far objects). Exposure from \
        the overview: blown whites = set_exposure minus_half/minus_1; too dark = plus_half. A dark ring or cut-off \
        corners = eyepiece vignetting (zoom in, centre the phone). Suggest changes as tool calls for the user to \
        confirm; don't change settings from an analysis unless asked.
        """

    static let all: [ConnectorTool] = [
        ConnectorTool(
            name: "latest_photo", title: "Latest Photo",
            description: "The last photo taken (since the connector connected): an overview and the full-resolution centre crop (judge focus there, at 100%), with the camera's settings and the shot's log lines (mode, motion peak, picture adjustments, save)." + guide,
            properties: ["include_log": ["type": "boolean", "default": true, "description": "Add the shot's lines from the camera's log (asks the phone for its log once)."]],
            required: [], readOnly: true, run: { _ in "" },
            runImages: { args in
                let target = ConnectorTarget.shared
                let s = try await target.ready()
                guard let review = target.lastReview else {
                    throw AssistantError("No photo since the connector connected. Take one (take_photo); the camera sends each new photo's review to its remote.")
                }
                guard let parts = splitReview(review.payload) else { throw AssistantError("The last photo's review could not be read.") }
                var text = String(format: "Photo received %.0f s ago: overview (1280 px long side), then the full-resolution centre (1024 × 1024 px, 100%%).\nCamera settings now: %@.",
                                  Date().timeIntervalSince(review.at), AssistantActions.settingsText(s))
                if (args["include_log"] as? Bool) ?? true {
                    do {
                        let p = try await LogTools.package(for: "latest_photo", range: "")
                        let lines = shotLines(p)
                        text += lines.isEmpty ? "\nNo shot lines in the camera's log." : "\nThe shot in the camera's log:\n" + lines.joined(separator: "\n")
                    } catch {
                        text += "\n(The shot's log lines are not available: \((error as? AssistantError)?.message ?? "\(error)"))"
                    }
                }
                target.note(String(format: "connector: latest photo given to the assistant (%d KB)", (parts.overview.count + parts.centre.count) / 1024))
                return (text, [parts.overview, parts.centre])
            }),
        ConnectorTool(
            name: "live_frame", title: "Live Frame",
            description: "One current live picture from the camera phone (about 540 px wide; the loupe area when a remote's loupe is on), to check framing and rough focus before shooting. For real focus checks use latest_photo's 100% centre." + guide,
            properties: [:], required: [], readOnly: true, run: { _ in "" },
            runImages: { _ in
                let target = ConnectorTarget.shared
                let jpeg = try await target.freshFrame()
                let s = try await target.ready()
                target.note("connector: live frame given to the assistant (\(jpeg.count / 1024) KB)")
                return ("Live picture now. Camera settings: \(AssistantActions.settingsText(s)).", [jpeg])
            }),
    ]
}
