//
// File: DigiScope/Bracketing.swift
// Description: Exposure bracketing (release plan J13, research R2; Design/Bracketing.md): a drive option of Single in
//              the Shoot tab's More… card. Off, 3 or 5 photos per press, steps of 1/3, 2/3, 1 or 2 EV, around the
//              exposure the camera has now: in auto exposure as exposure-bias brackets (on top of the person's EV and
//              the metering correction), in manual exposure as shutter-time brackets at the same ISO (ISO raised or
//              lowered only where the shutter reaches the camera's limit).
//              Order as dedicated cameras take them: the metered photo first, then under, over (0, −1, +1, −2, +2
//              steps), so the first photo is always usable if the subject moves away.
//              Every photo of a bracket is saved as its own photo, with the same bracket id and its own place and EV in
//              the setup record (bracketId, bracketIndex, bracketCount, bracketEV) so they can be merged later (E3).
//              iPhone: AVCapturePhotoBracketSettings with AVCaptureAutoExposureBracketedStillImageSettings (or the
//              manual kind), split into requests of at most maxBracketedCapturePhotoCount photos (3 on an iPhone 12/13,
//              so 5 photos are 3 + 2); Android: a burst of still requests with AE compensation or manual exposure.
//              Pure (Foundation only), checked on a Mac: Tools/Metering/MeteringCheck. Same rules as Android
//              (Bracketing.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14): BracketSettings.merge (Merge bracket) and focusShots (focus
//               bracket, FocusBracket.swift), one Bracket menu value for both kinds
//

import Foundation

/// The bracket setting: photos per press (0 = off, 3, 5) and the step in thirds of an EV (1, 2, 3, 6); since build 13
/// E3/E14 also Merge bracket (one merged photo after an exposure bracket, Design/Merge-Exposures.md) and the focus
/// bracket (3, 5 or 9 photos from near to far, Design/Focus-Bracketing.md). The two new fields are optional, so the
/// JSON of older builds still decodes (absent = off) and older builds ignore them; a focus bracket has `shots` 0, so an
/// older camera phone reads it as "off", never as an exposure bracket.
struct BracketSettings: Codable, Equatable {
    var shots: Int = 0
    var stepThirds: Int = 3
    /// Merge bracket: after an exposure bracket, one merged photo too (the bracket's photos are kept). A preference kept
    /// while the bracket is off; nil = off.
    var merge: Bool? = nil
    /// Focus bracket: photos per press (3, 5, 9); nil = off. Never together with the exposure bracket.
    var focusShots: Int? = nil

    static let off = BracketSettings()
    static let shotChoices = [0, 3, 5]
    static let stepChoices = [1, 2, 3, 6]
    static let focusChoices = [3, 5, 9]

    var isOn: Bool { shots >= 3 }
    var stepEV: Double { Double(stepThirds) / 3 }
    /// The merged photo is made (exposure bracket on and Merge bracket on).
    var mergesExposures: Bool { isOn && merge == true }
    var isFocusOn: Bool { (focusShots ?? 0) >= 3 }

    /// Only the offered values (an older or newer build's value reads as the nearest offered, off when unknown). A focus
    /// bracket turns the exposure bracket off.
    var clamped: BracketSettings {
        let focus = focusShots.flatMap { n in n >= 3 ? (Self.focusChoices.contains(n) ? n : Self.focusChoices.min { abs($0 - n) < abs($1 - n) }) : nil }
        return BracketSettings(shots: focus != nil ? 0 : Self.shotChoices.contains(shots) ? shots : (shots >= 5 ? 5 : shots >= 3 ? 3 : 0),
                               stepThirds: Self.stepChoices.contains(stepThirds) ? stepThirds
                                   : Self.stepChoices.min { abs($0 - stepThirds) < abs($1 - stepThirds) } ?? 3,
                               merge: merge == true ? true : nil,
                               focusShots: focus)
    }

    /// The one Bracket menu's choice (exposure 0/3/5, or focus 3/5/9) as one value: 0 off, 3 and 5 exposure, -3, -5, -9
    /// focus. The menu on both phones uses it so the card keeps one row.
    var menuValue: Int { isFocusOn ? -(focusShots ?? 0) : (isOn ? shots : 0) }
    static let menuChoices = [0, 3, 5, -3, -5, -9]
    /// The setting after a choice in the Bracket menu: the step and Merge kept, the other kind of bracket off.
    func choosing(menu value: Int) -> BracketSettings {
        var b = self
        if value < 0 { b.shots = 0; b.focusShots = -value } else { b.shots = value; b.focusShots = nil }
        return b.clamped
    }

    /// The offsets from the metered exposure, in the order taken (EV): 0, −s, +s (, −2s, +2s).
    var offsets: [Double] {
        guard isOn else { return [0] }
        let s = stepEV
        return shots == 5 ? [0, -s, s, -2 * s, 2 * s] : [0, -s, s]
    }

    /// "⅓ EV", "⅔ EV", "1 EV", "2 EV": the step as shown (and in the log).
    static func stepText(_ thirds: Int) -> String {
        switch thirds {
        case 1: return "⅓ EV"
        case 2: return "⅔ EV"
        default: return thirds % 3 == 0 ? "\(thirds / 3) EV" : String(format: "%.1f EV", Double(thirds) / 3)
        }
    }

    /// For the log: "3 photos, 1 EV steps (0, -1, +1)" or "off".
    var summary: String {
        if isFocusOn { return "focus \(focusShots ?? 0) photos" }
        guard isOn else { return merge == true ? "off (merge kept on)" : "off" }
        return "\(shots) photos, \(Self.stepText(stepThirds)) steps (" + offsets.map { Bracketing.evText($0) }.joined(separator: ", ") + ")"
            + (merge == true ? ", merge on" : "")
    }
}

enum Bracketing {
    /// One photo of a bracket as asked of the camera.
    struct Shot: Equatable {
        var index: Int          // 1-based, in the order taken
        var offsetEV: Double    // from the metered exposure
        /// Auto exposure: the camera's exposure target bias for this photo (EV, absolute, within the camera's range).
        var targetBias: Double?
        /// Manual exposure: shutter time (s) and ISO for this photo.
        var duration: Double?
        var iso: Double?
        /// The offset could not be reached within the camera's range (the photo is taken at the nearest).
        var limited: Bool
    }

    /// Auto exposure: each photo's target bias, the current bias (the person's EV plus the metering correction) plus the
    /// offset, within the camera's range.
    static func autoPlan(_ s: BracketSettings, currentBias: Double, minBias: Double, maxBias: Double) -> [Shot] {
        s.offsets.enumerated().map { i, off in
            let want = currentBias + off
            let got = max(minBias, min(maxBias, want))
            return Shot(index: i + 1, offsetEV: off, targetBias: got, duration: nil, iso: nil, limited: abs(got - want) > 0.01)
        }
    }

    /// Manual exposure: each photo's shutter time (the current one × 2^offset) at the same ISO; where the shutter is at
    /// the camera's limit the ISO makes up the rest, within its range.
    static func manualPlan(_ s: BracketSettings, duration: Double, iso: Double, minDuration: Double, maxDuration: Double,
                           minISO: Double, maxISO: Double) -> [Shot] {
        s.offsets.enumerated().map { i, off in
            let wantDuration = duration * pow(2, off)
            let d = max(minDuration, min(maxDuration, wantDuration))
            let rest = wantDuration / d                       // what the shutter could not do
            let wantISO = iso * rest
            let q = max(minISO, min(maxISO, wantISO))
            let reached = log2(d * q / (duration * iso))
            return Shot(index: i + 1, offsetEV: off, targetBias: nil, duration: d, iso: q, limited: abs(reached - off) > 0.02)
        }
    }

    /// The bracket split into camera requests of at most `maxPerRequest` photos (iPhone maxBracketedCapturePhotoCount);
    /// nil when the camera takes no bracket at all (0), so the app takes the photos one by one.
    static func requests(_ shots: [Shot], maxPerRequest: Int) -> [[Shot]]? {
        guard maxPerRequest >= 1 else { return nil }
        return stride(from: 0, to: shots.count, by: maxPerRequest).map { Array(shots[$0..<min(shots.count, $0 + maxPerRequest)]) }
    }

    /// A short id shared by the photos of one bracket ("B" and 8 hex digits).
    static func newId() -> String { "B" + String(UUID().uuidString.replacingOccurrences(of: "-", with: "").prefix(8)) }

    /// "+1", "-0.7", "0": an EV offset as written in the caption, the record and the log.
    static func evText(_ ev: Double) -> String {
        let r = (ev * 10).rounded() / 10
        if r == 0 { return "0" }
        let s = r == r.rounded() ? String(Int(r)) : String(format: "%.1f", abs(r))
        return r > 0 ? "+\(s)" : (r == r.rounded() ? s : "-\(s)")
    }

    /// One photo of a bracket as saved: its offset and the exposure the camera wrote into it (EXIF), for the device test.
    struct Delivered: Equatable {
        var offsetEV: Double
        var seconds: Double
        var iso: Double
        var exifBias: Double
        var limited: Bool
        /// The exposure as one number (EV of shutter × ISO): one stop more light is +1.
        var exposureEV: Double { log2(max(seconds, 1e-9) * max(iso, 1)) }
    }

    /// The camera's exposure range at the press: auto exposure never goes past its longest auto shutter
    /// (activeMaxExposureDuration) and the format's highest ISO, so a brighter photo in a dark scene stops there (device
    /// run 2026-12-30, iPhone 12 in a dark room: 1/15 s ISO 5000 metered, the +1 EV photo got 1/15 s ISO 6400).
    struct Range: Equatable {
        var minSeconds: Double, maxSeconds: Double, minISO: Double, maxISO: Double
        /// A photo at the end of the range in the offset's direction (within 3 %): it could not go further.
        func atLimit(seconds: Double, iso: Double, towards offset: Double) -> Bool {
            if offset > 0 { return seconds >= maxSeconds * 0.97 && iso >= maxISO * 0.97 }
            if offset < 0 { return seconds <= minSeconds * 1.03 && iso <= minISO * 1.03 }
            return false
        }
    }

    /// How far each photo's exposure lies from the metered (first) one, against its offset: nil when fine (each within
    /// `tolerance` EV of its offset, a limited photo only on the right side), else why not. The camera may round the
    /// shutter and ISO to its own steps, so the tolerance is 0.4 EV by default.
    static func checkDelivered(_ d: [Delivered], tolerance: Double = 0.4) -> String? {
        guard let first = d.first(where: { $0.offsetEV == 0 }) else { return "no metered (0 EV) photo" }
        for p in d where p.offsetEV != 0 {
            let got = p.exposureEV - first.exposureEV
            if p.limited {
                if got * p.offsetEV < 0 { return String(format: "photo at %@ EV went the wrong way (%+.2f EV)", evText(p.offsetEV), got) }
            } else if abs(got - p.offsetEV) > tolerance {
                return String(format: "photo at %@ EV is %+.2f EV from the metered one", evText(p.offsetEV), got)
            }
        }
        return nil
    }

    /// The always-on log line of one photo as asked (BRACKET).
    static func shotLine(id: String, _ shot: Shot, of count: Int) -> String {
        var t = "bracket \(id): photo \(shot.index) of \(count) at \(evText(shot.offsetEV)) EV"
        if let b = shot.targetBias { t += String(format: ", camera bias %+.2f", b) }
        if let d = shot.duration, let q = shot.iso { t += String(format: ", 1/%.0f s ISO %.0f", 1 / max(d, 1e-9), q) }
        if shot.limited { t += " (limited by the camera's range)" }
        return t + " [BRACKET]"
    }
}
