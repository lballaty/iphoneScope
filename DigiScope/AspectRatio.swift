//
// File: DigiScope/AspectRatio.swift
// Description: Photo aspect ratio (operator 2026-12-30: "we need to be able to change the aspect ratio too";
//              Design/Aspect-Ratio.md). The rules, pure (Foundation only), so Tools/AspectRatio/AspectRatioCheck checks
//              them on a Mac; Android's AspectRatio.kt has the same names, numbers and log lines:
//                - AspectRatio: 4:3 (the whole sensor, default), 3:2, 16:9, 1:1, and in Scope only "Eyepiece square" (a
//                  square around the eyepiece circle the app already finds, EyepieceRing.swift);
//                - AspectCrop: the crop as a rectangle of the upright portrait live picture (0...1, origin top left), the
//                  same space the preview, the remote's picture and the ring use, so the live mask and the photo agree;
//                - photoRect: that rectangle in a saved photo's upright pixels (a photo held sideways is landscape);
//                - AspectRatioLog: the always-on log lines ("ASPECT_RATIO", "ASPECT_CROP").
//              Photos only: the camera's format is not changed (no session restart, stacking margins as they were);
//              the photo is cropped when it is saved, RAW stays the whole frame, video and timelapse are not cropped.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
// Created: 2026-12-30
//

import Foundation

// MARK: - The choice

enum AspectRatio: String, CaseIterable, Codable {
    case fourThree = "4:3"
    case threeTwo = "3:2"
    case sixteenNine = "16:9"
    case square = "1:1"
    /// Scope only: a square around the eyepiece's image circle, sized to its diameter.
    case eyepieceSquare = "eyepiece"

    /// The default in both modes: the whole sensor, as before.
    static let standard = AspectRatio.fourThree

    /// A stored or sent value; nil or unknown (a newer phone's) reads as 4:3.
    static func from(_ raw: String?) -> AspectRatio { raw.flatMap(AspectRatio.init(rawValue:)) ?? .standard }

    /// The choices offered in a mode (raw ScopeMode value "scope" / "noScope"): Eyepiece square only in Scope.
    static func offered(scopeMode: String?) -> [AspectRatio] {
        scopeMode == "noScope" ? allCases.filter { $0 != .eyepieceSquare } : allCases
    }

    /// The value a mode can use: Eyepiece square in No scope becomes 1:1 (the nearest; a configuration saved in Scope
    /// and loaded in No scope, or an older remote's command).
    static func usable(_ ratio: AspectRatio, scopeMode: String?) -> AspectRatio {
        offered(scopeMode: scopeMode).contains(ratio) ? ratio : .square
    }

    /// Short side over long side (1 for the squares). The ratio follows the photo: 16:9 held upright is 9:16.
    var shortOverLong: Double {
        switch self {
        case .fourThree: return 3.0 / 4
        case .threeTwo: return 2.0 / 3
        case .sixteenNine: return 9.0 / 16
        case .square, .eyepieceSquare: return 1
        }
    }

    /// English, for the log and the setup record in photos (not translated: other programs read them).
    var recordName: String { self == .eyepieceSquare ? "Eyepiece square" : rawValue }

    /// Saved in camera settings and configurations only when not the default, so older saves compare equal.
    var storedValue: String? { self == .standard ? nil : rawValue }
}

// MARK: - The crop

/// A crop of the upright portrait live picture (0...1 of its width and height, origin top left).
struct AspectCrop: Codable, Equatable {
    var ratio: AspectRatio
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    /// Eyepiece square only: "ring" (around the circle found), "centre" (no ring: the frame's centre); else "frame".
    var source: String
    /// Eyepiece square only: the square was larger than the frame and was made smaller to fit, or moved to stay in it.
    var clamped: Bool = false
    /// The phone's hold when the photo was taken, as the camera's horizon-level capture angle (90 upright, 270 upside
    /// down, 0 and 180 sideways): only an off-centre square needs it, to turn its place into a sideways photo.
    var captureAngle: Double = 90

    /// The whole picture (nothing to crop).
    var isWhole: Bool { width >= 0.9999 && height >= 0.9999 }

    /// Highest quality used when a cropped photo is encoded again (the camera's HEIC or JPEG type is kept).
    static let encodeQuality = 0.95

    /// The centred crop for a ratio in a portrait picture `frameAspect` wide per 1 high (0.75 for the 4:3 sensor).
    /// Keeps the whole long side, or the whole short side for the squares; the same part of the sensor whichever way the
    /// phone is held (16:9 held sideways crops the same rows as 9:16 upright).
    static func centred(_ ratio: AspectRatio, frameAspect: Double) -> AspectCrop {
        let r = ratio.shortOverLong   // the crop is portrait in a portrait picture: width / height = r
        var w = 1.0, h = 1.0
        if r <= frameAspect { w = r / frameAspect } else { h = frameAspect / r }
        return AspectCrop(ratio: ratio, x: (1 - w) / 2, y: (1 - h) / 2, width: w, height: h, source: "frame")
    }

    /// Eyepiece square: the square around a circle (centre as fractions of the picture, radius as a fraction of its
    /// height, both at the zoom the photo is taken at), sized to its diameter, made smaller when larger than the picture
    /// and moved to stay inside it. No circle: the largest square at the picture's centre.
    static func eyepiece(centreX: Double?, centreY: Double?, radius: Double?, frameAspect: Double) -> AspectCrop {
        guard let cx = centreX, let cy = centreY, let r = radius, r > 0, cx.isFinite, cy.isFinite, r.isFinite else {
            var c = centred(.square, frameAspect: frameAspect)
            c.ratio = .eyepieceSquare
            c.source = "centre"
            return c
        }
        let biggest = min(1, frameAspect)          // in picture heights
        var side = 2 * r
        var clamped = false
        if side > biggest { side = biggest; clamped = true }
        let w = side / frameAspect, h = side
        var x = cx - w / 2, y = cy - h / 2
        let fx = min(max(x, 0), 1 - w), fy = min(max(y, 0), 1 - h)
        if abs(fx - x) > 1e-9 || abs(fy - y) > 1e-9 { clamped = true }
        x = fx; y = fy
        return AspectCrop(ratio: .eyepieceSquare, x: x, y: y, width: w, height: h, source: "ring", clamped: clamped)
    }

    /// The crop for the setting now: centred for the ratios, around the circle for Eyepiece square.
    static func plan(_ ratio: AspectRatio, frameAspect: Double, ringCentreX: Double?, ringCentreY: Double?,
                     ringRadius: Double?) -> AspectCrop {
        ratio == .eyepieceSquare
            ? eyepiece(centreX: ringCentreX, centreY: ringCentreY, radius: ringRadius, frameAspect: frameAspect)
            : centred(ratio, frameAspect: frameAspect)
    }

    /// The same rectangle in a saved photo's upright pixels (origin top left), whole pixels inside the photo.
    /// An upright photo (taller than wide) is the live picture's space; held upside down (angle 270) it is turned
    /// round; a sideways photo (wider than tall) is the sensor's own space turned by the capture angle (0: the live
    /// picture's y runs left to right across the photo, its x from the bottom up; 180 the opposite). Centred crops come out the same
    /// whichever way the phone is held.
    func photoRect(width pw: Int, height ph: Int) -> (x: Int, y: Int, width: Int, height: Int) {
        guard pw > 0, ph > 0 else { return (0, 0, max(pw, 0), max(ph, 0)) }
        if ratio != .eyepieceSquare {
            // Centred: exact from the photo's own size (a photo that is not 4:3 still gets the ratio asked).
            let long = Double(max(pw, ph)), short = Double(min(pw, ph))
            var keepLong = long, keepShort = long * ratio.shortOverLong
            if keepShort > short { keepShort = short; keepLong = short / ratio.shortOverLong }
            var cl = min(Int(keepLong.rounded()), max(pw, ph)), cs = min(Int(keepShort.rounded()), min(pw, ph))
            if ratio == .square { let s = min(cl, cs); cl = s; cs = s }
            let (rw, rh) = pw >= ph ? (cl, cs) : (cs, cl)
            return ((pw - rw) / 2, (ph - rh) / 2, rw, rh)
        }
        var (nx, ny, nw, nh) = (x, y, width, height)
        let angle = Int(captureAngle.rounded()) % 360
        if ph >= pw {
            if angle == 270 { nx = 1 - x - width; ny = 1 - y - height }
        } else if angle == 180 {
            // Turned the other way: the live picture's y runs right to left across the photo, its x top to bottom.
            nx = 1 - y - height; ny = x; nw = height; nh = width
        } else {
            // The sensor's own orientation (angle 0): the live picture's y runs left to right, its x from the bottom up.
            nx = y; ny = 1 - x - width; nw = height; nh = width
        }
        let W = Double(pw), H = Double(ph)
        var rw = Int((nw * W).rounded()), rh = Int((nh * H).rounded())
        rw = max(1, min(pw, rw)); rh = max(1, min(ph, rh))
        // A square stays square in pixels (rounding the two sides apart could differ by one).
        if ratio == .square || ratio == .eyepieceSquare { let s = min(rw, rh); rw = s; rh = s }
        var rx = Int((nx * W).rounded()), ry = Int((ny * H).rounded())
        rx = max(0, min(pw - rw, rx)); ry = max(0, min(ph - rh, ry))
        return (rx, ry, rw, rh)
    }

    /// "x,y,w,h" for the setup record and the log (photo pixels).
    static func rectText(_ r: (x: Int, y: Int, width: Int, height: Int)) -> String { "\(r.x),\(r.y),\(r.width),\(r.height)" }

    /// The rectangle as sent to the remotes: [x, y, width, height] of the portrait picture, 4 decimals.
    var sent: [Double] { [x, y, width, height].map { ($0 * 10_000).rounded() / 10_000 } }

    /// A rectangle the remote received, if it is a usable one.
    static func received(_ v: [Double]?) -> (x: Double, y: Double, width: Double, height: Double)? {
        guard let v, v.count == 4, v.allSatisfy({ $0.isFinite }), v[2] > 0, v[3] > 0,
              v[0] >= -0.001, v[1] >= -0.001, v[0] + v[2] <= 1.001, v[1] + v[3] <= 1.001 else { return nil }
        return (v[0], v[1], v[2], v[3])
    }

    /// This crop for frames from the live picture (pre-capture, high-speed burst): they are saved upright whatever the
    /// hold, so the crop is taken as for an upright photo.
    var forLiveFrames: AspectCrop { var c = self; c.captureAngle = 90; return c }
}

/// A crop made on a saved photo, for its setup record: the ratio's record name, "x,y,w,h" in the photo's whole upright
/// pixels, and the source ("frame", "ring", "centre").
struct AspectApplied: Equatable {
    var ratio: String
    var rect: String
    var source: String
}

// MARK: - Log lines (always on; Android writes the same words and codes)

enum AspectRatioLog {
    /// A change: "aspect ratio: 4:3 -> 16:9 (asked by remote) [ASPECT_RATIO]".
    static func changed(from old: AspectRatio, to new: AspectRatio, source: String, note: String = "") -> String {
        "aspect ratio: \(old.recordName) -> \(new.recordName) (asked by \(source))\(note.isEmpty ? "" : "; \(note)") [ASPECT_RATIO]"
    }

    /// A refusal or a substitution: "aspect ratio: Eyepiece square not offered in No scope, 1:1 used [ASPECT_RATIO]".
    static func substituted(_ asked: AspectRatio, used: AspectRatio, scopeMode: String?, source: String) -> String {
        "aspect ratio: \(asked.recordName) not offered in \(scopeMode == "noScope" ? "No scope" : "Scope"), \(used.recordName) used (asked by \(source)) [ASPECT_RATIO]"
    }

    /// One saved photo: "aspect ratio: photo cropped 16:9, 3024x4032 -> 2268x4032 at 378,0 (frame) [ASPECT_CROP]".
    static func cropped(_ crop: AspectCrop, photoWidth: Int, photoHeight: Int,
                        rect: (x: Int, y: Int, width: Int, height: Int), ring: String = "") -> String {
        let how: String
        switch crop.source {
        case "ring": how = "around the eyepiece circle\(ring.isEmpty ? "" : " \(ring)")\(crop.clamped ? ", clamped to the frame" : "")"
        case "centre": how = "no eyepiece circle seen, frame centre"
        default: how = "centred"
        }
        return "aspect ratio: photo cropped \(crop.ratio.recordName), \(photoWidth)x\(photoHeight) -> \(rect.width)x\(rect.height) at \(rect.x),\(rect.y) (\(how), hold \(Int(crop.captureAngle))°) [ASPECT_CROP]"
    }

    /// A crop that could not be made: the photo is saved whole, never lost.
    static func failed(_ crop: AspectCrop, reason: String) -> String {
        "aspect ratio: photo NOT cropped to \(crop.ratio.recordName), saved whole: \(reason) [ASPECT_CROP]"
    }
}
