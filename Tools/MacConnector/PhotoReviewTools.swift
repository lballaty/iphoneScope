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

    /// A shot's lines from the camera's log: the "shot N (mode) taken" line (photo `number`, or the newest when nil)
    /// gives its capture ID, then every line of that capture (at most 25).
    static func shotLines(_ p: LogPackage, number: Int? = nil) -> [String] {
        let prefix = number.map { "shot \($0) (" } ?? "shot "
        guard let shot = p.lines.last(where: { $0.event.hasPrefix(prefix) && $0.capture != nil }), let cap = shot.capture else {
            return []
        }
        return p.lines.filter { $0.capture == cap }.suffix(25).map(\.text)
    }

    /// The shot's log lines appended to `text` (or why they are missing).
    static func withLog(_ text: String, number: Int?, tool: String) async -> String {
        do {
            let p = try await LogTools.package(for: tool, range: "")
            let lines = shotLines(p, number: number)
            return text + (lines.isEmpty ? "\nNo lines for this shot in the camera's log." : "\nThe shot in the camera's log:\n" + lines.joined(separator: "\n"))
        } catch {
            return text + "\n(The shot's log lines are not available: \((error as? AssistantError)?.message ?? "\(error)"))"
        }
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
            description: "One of the last 5 photos (back 0 = the newest): an overview and the full-resolution centre (judge focus there, at 100%), with the settings it was taken with (shutter, ISO, EV, lens, white balance, zoom, picture), its motion peak, burst/stack frame scores and its log lines." + guide,
            properties: ["back": ["type": "integer", "minimum": 0, "maximum": 4, "default": 0, "description": "0 = the newest photo, 1 = the one before, … (the camera keeps 5)."],
                         "include_log": ["type": "boolean", "default": true, "description": "Add the shot's lines from the camera's log (asks the phone for its log once)."]],
            required: [], readOnly: true, run: { _ in "" },
            runImages: { args in
                let target = ConnectorTarget.shared
                let s = try await target.ready()
                let back = max(0, min(4, (args["back"] as? Int) ?? (args["back"] as? Double).map(Int.init) ?? 0))
                if s.lastShot != nil {
                    // A camera that keeps its last photos: the asked one, with the settings it was taken with.
                    let answer = try await target.requestShot(back: back, frames: false)
                    guard let info = answer.reply.info else { throw AssistantError("The camera phone sent no photo.") }
                    guard let parts = splitReview(answer.review) else {
                        throw AssistantError("Photo \(info.number) has no review yet (still being processed?). Ask again in a moment.")
                    }
                    var text = "Photo \(info.number), taken \(info.time) UTC: overview (1280 px long side), then the full-resolution centre (1024 × 1024 px, 100%).\nTaken with: \(info.summary)."
                    if (args["include_log"] as? Bool) ?? true { text = await withLog(text, number: info.number, tool: "latest_photo") }
                    target.note(String(format: "connector: photo %d given to the assistant (%d KB)", info.number, (parts.overview.count + parts.centre.count) / 1024))
                    return (text, [parts.overview, parts.centre])
                }
                guard back == 0 else { throw AssistantError("This camera phone's justScope keeps only the newest photo for an assistant (older build).") }
                guard let review = target.lastReview else {
                    throw AssistantError("No photo since the connector connected. Take one (take_photo); the camera sends each new photo's review to its remote.")
                }
                guard let parts = splitReview(review.payload) else { throw AssistantError("The last photo's review could not be read.") }
                var text = String(format: "Photo received %.0f s ago: overview (1280 px long side), then the full-resolution centre (1024 × 1024 px, 100%%).\nCamera settings now: %@.",
                                  Date().timeIntervalSince(review.at), AssistantActions.settingsText(s))
                if (args["include_log"] as? Bool) ?? true { text = await withLog(text, number: nil, tool: "latest_photo") }
                target.note(String(format: "connector: latest photo given to the assistant (%d KB)", (parts.overview.count + parts.centre.count) / 1024))
                return (text, [parts.overview, parts.centre])
            }),
        ConnectorTool(
            name: "burst_or_stack_frames", title: "Burst or Stack Frames",
            description: "Every frame of a burst or stack (back 0 = the newest photo) as a small picture (320 px), with its sharpness score (halved when the phone moved), its motion peak and whether it was kept: to explain the ranking, or why a stack is soft (frames that moved, shimmer between frames).",
            properties: ["back": ["type": "integer", "minimum": 0, "maximum": 4, "default": 0, "description": "0 = the newest photo, 1 = the one before, …"]],
            required: [], readOnly: true, run: { _ in "" },
            runImages: { args in
                let target = ConnectorTarget.shared
                let back = max(0, min(4, (args["back"] as? Int) ?? (args["back"] as? Double).map(Int.init) ?? 0))
                let answer = try await target.requestShot(back: back, frames: true)
                guard let info = answer.reply.info else { throw AssistantError("The camera phone sent no photo.") }
                guard let frames = info.frames, !frames.isEmpty else {
                    throw AssistantError("Photo \(info.number) is a \(info.mode) photo, not a burst or stack: it has no frames.")
                }
                let thumbs = (answer.reply.frameThumbnails ?? []).compactMap { Data(base64Encoded: $0) }
                let list = frames.map { f in
                    String(format: "frame %d: score %.0f, motion peak %.3f rad/s, %@", f.frame, f.score, f.motionPeak, f.kept ? "kept" : "not kept")
                }
                let text = "Photo \(info.number) (\(info.mode)), \(frames.count) frames, \(frames.filter(\.kept).count) kept; pictures below in frame order (\(thumbs.count) of \(frames.count)).\n"
                    + list.joined(separator: "\n")
                target.note("connector: \(thumbs.count) frame pictures of photo \(info.number) given to the assistant")
                return (text, thumbs)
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
