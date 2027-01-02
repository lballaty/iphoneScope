//
// File: DigiScope/RawAndResolution.swift
// Description: The rules for RAW and high-resolution photos (release plan J15 + E7, Design/RAW-And-High-Resolution.md),
//              kept free of AVFoundation so they are checked on a Mac (Tools/RawCapture/RawRulesCheck) and ported to
//              Android word for word (RawAndResolution.kt): which RAW kind a shot takes (Bayer or Apple ProRAW), in
//              which modes and at which zoom; a zoomed Bayer shot gets the whole sensor's RAW from a second
//              capture at 1x; Stack saves its combined result as a 16-bit TIFF too; Burst takes RAW for up to 10
//              frames; the large files are refused when free storage would fall under 1 GB; which photo sizes are
//              offered (Standard ~12 MP, Full = the sensor's largest, e.g. 48 MP) and that Full applies to Single
//              photos only; and the always-on log lines ([RAW_PLAN], [PHOTO_SAVED], [PHOTO_RESOLUTION]).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30
//

import Foundation

/// Which RAW the person wants where the camera has both. Bayer: the sensor's own data (DNG), every camera with RAW.
/// ProRAW: Apple's demosaiced, multi-frame "Linear DNG" (Pro iPhones from the 12 Pro), works zoomed and keeps the
/// full processing; much larger files.
enum RawKind: String, Codable, CaseIterable {
    case bayer
    case proRAW
    /// For logs and file notes (never shown translated: see shownName in the UI).
    var logName: String { self == .bayer ? "Bayer" : "ProRAW" }
    static let key = "rawKind"
    static func from(_ raw: String?) -> RawKind { raw.flatMap(RawKind.init(rawValue:)) ?? .bayer }
}

/// Photo size: Standard (the camera's usual ~12 MP) or Full (the sensor's largest, e.g. 48 MP on a 48 MP sensor).
enum PhotoResolution: String, Codable, CaseIterable {
    case standard
    case full
    /// Per Scope mode ("scope" / "noScope"): in No scope it is a size choice, in Scope a "Full resolution" switch.
    static func key(mode: String) -> String { "photoResolution.\(mode)" }
    static func from(_ raw: String?) -> PhotoResolution { raw.flatMap(PhotoResolution.init(rawValue:)) ?? .standard }
}

/// A photo size in pixels (landscape order as the camera lists them).
struct PixelSize: Codable, Equatable, Hashable {
    var width: Int
    var height: Int
    var pixels: Int { width * height }
    /// Whole megapixels, as people say them (4032 x 3024 = 12, 8064 x 6048 = 48, 5712 x 4284 = 24, 8160 x 6144 = 50).
    var megapixels: Int { pixels / 1_000_000 }
    var text: String { "\(width)x\(height)" }
}

/// The kind of shot, as far as RAW is concerned.
enum RawShot: String {
    case single, burst, stack, longStack, lucky, video, repeatSingle
}

enum RawRule {
    /// Burst with RAW: every frame's RAW is held until the sharpest are picked (12-25 MB each); above 10 frames the
    /// burst is taken without RAW, so a 30-frame burst cannot hold 750 MB.
    static let burstMaxShots = 10

    /// Why a shot is taken without RAW (log codes; the screen says it in words).
    enum Skip: String {
        case off = "RAW off"
        case unsupported = "no RAW on this camera"
        case mode = "no RAW in this mode"
        case zoomedBurst = "zoomed burst (Bayer RAW needs 1x; the whole-sensor RAW is Single only)"
        case zoomedLens = "zoomed on a lens-switching camera (Bayer RAW needs 1x)"
        case burstTooLong = "burst of more than 10 frames"
        case lowStorage = "storage low"
    }

    struct Plan: Equatable {
        /// The RAW asked in the same capture as the photo (nil: none).
        var inCapture: RawKind?
        /// Zoomed Bayer: a second capture (RAW kept, its processed partner dropped) of the whole sensor at 1x right after the photo (Single, Repeat).
        var sensorFrameAfter = false
        /// Stack: the combined result is saved as a 16-bit TIFF as well (no RAW per frame).
        var stackTIFF = false
        var skipped: Skip?

        var takesRaw: Bool { inCapture != nil || sensorFrameAfter }
        /// The RAW kind the saved photo carries (nil: none).
        var kind: RawKind? { inCapture ?? (sensorFrameAfter ? .bayer : nil) }
    }

    /// The kind to use: the person's choice where the camera has it, else the one it has, else none.
    static func kind(chosen: RawKind, bayer: Bool, proRAW: Bool) -> RawKind? {
        switch chosen {
        case .proRAW: return proRAW ? .proRAW : bayer ? .bayer : nil
        case .bayer: return bayer ? .bayer : proRAW ? .proRAW : nil
        }
    }

    /// The choice "RAW: Bayer / ProRAW" is offered only where the camera has both.
    static func offersKindChoice(bayer: Bool, proRAW: Bool) -> Bool { bayer && proRAW }

    /// What one shot takes. `zoomed`: the camera's zoom is not 1 (iOS refuses Bayer RAW then: AVCapturePhotoOutput.h,
    /// "the videoZoomFactor of the source device ... must be 1.0"; ProRAW has no such rule). `lensSwitching`: a virtual
    /// camera (No scope), where 1x on the device can be another lens, so no zoom jump is made for a RAW.
    static func plan(shot: RawShot, wanted: Bool, chosen: RawKind, bayer: Bool, proRAW: Bool,
                     zoomed: Bool, lensSwitching: Bool, burstShots: Int = 0) -> Plan {
        guard wanted else { return Plan(skipped: .off) }
        switch shot {
        case .lucky, .video:
            return Plan(skipped: .mode)
        case .stack, .longStack:
            // The combined result is the photo worth keeping: 16-bit TIFF (the frames' RAW is not kept, decision in the
            // design note: 12-300 DNGs per stack, and the stack is made from the processed frames).
            return Plan(stackTIFF: true)
        case .single, .repeatSingle, .burst:
            guard let k = kind(chosen: chosen, bayer: bayer, proRAW: proRAW) else { return Plan(skipped: .unsupported) }
            if shot == .burst && burstShots > burstMaxShots { return Plan(skipped: .burstTooLong) }
            if k == .proRAW || !zoomed { return Plan(inCapture: k) }
            // Zoomed Bayer.
            if shot == .burst { return Plan(skipped: .zoomedBurst) }
            if lensSwitching { return Plan(skipped: .zoomedLens) }
            return Plan(sensorFrameAfter: true)
        }
    }

    /// [RAW_PLAN] line per shot.
    static func planLine(_ shot: RawShot, _ plan: Plan, zoom: Double) -> String {
        let what: String
        if plan.stackTIFF {
            what = "combined result saved as 16-bit TIFF too (no RAW per frame)"
        } else if let k = plan.inCapture {
            what = "\(k.logName) RAW in the same capture"
        } else if plan.sensorFrameAfter {
            what = "Bayer RAW of the whole sensor at 1x right after the photo (zoomed in)"
        } else {
            what = "no RAW: \(plan.skipped?.rawValue ?? "none")"
        }
        return String(format: "raw plan [RAW_PLAN] shot=%@ zoom=%.2f: %@", shot.rawValue, zoom, what)
    }
}

/// Large files (RAW, Full resolution, 16-bit TIFF) are only made while enough storage stays free.
enum LargeFileGuard {
    /// What must stay free after the files are written: iOS and Android both get unreliable below about 1 GB.
    static let reserveBytes: Int64 = 1_000_000_000

    /// Estimated bytes of one file, from measurements and the formats' sizes: Bayer DNG ~ 2 bytes a pixel (12 MP:
    /// ~24 MB uncompressed, ~10-14 MB as Apple writes it); ProRAW ~ 2.1 bytes a pixel (12 MP ~25 MB, 48 MP ~75-100 MB);
    /// a 16-bit RGBA TIFF 8 bytes a pixel before LZW (estimate 6); a HEIC/JPEG ~ 0.5 bytes a pixel at Full size.
    static func estimate(rawKind: RawKind?, rawPixels: Int, tiffPixels: Int = 0, fullPhotoPixels: Int = 0) -> Int64 {
        var bytes: Double = 0
        switch rawKind {
        case .bayer?: bytes += Double(rawPixels) * 2
        case .proRAW?: bytes += Double(rawPixels) * 2.1
        case nil: break
        }
        bytes += Double(tiffPixels) * 6
        bytes += Double(fullPhotoPixels) * 0.5
        return Int64(bytes)
    }

    /// True when `needed` bytes can be written and `reserveBytes` still stays free. Unknown free space (nil) allows.
    static func allows(freeBytes: Int64?, needed: Int64) -> Bool {
        guard let freeBytes else { return true }
        return freeBytes - needed >= reserveBytes
    }

    static func megabytes(_ bytes: Int64) -> String { String(format: "%.1f MB", Double(bytes) / 1_000_000) }
}

enum ResolutionRule {
    /// Standard is the largest size up to this many pixels (12.2 MP sensors: 4032 x 3024 = 12.19 MP).
    static let standardMaxPixels = 13_000_000
    /// 24 MP (5712 x 4284) is served by iOS only through deferred photo delivery (AVCapturePhotoOutput.h), which the
    /// save pipeline does not use: never offered as a size.
    static let deferredOnly = PixelSize(width: 5712, height: 4284)

    /// Sizes the app may ask for (the deferred-only 24 MP removed).
    static func usable(_ sizes: [PixelSize]) -> [PixelSize] {
        sizes.filter { $0 != deferredOnly }.sorted { $0.pixels < $1.pixels }
    }

    static func standard(_ sizes: [PixelSize]) -> PixelSize? {
        let u = usable(sizes)
        return u.last { $0.pixels <= standardMaxPixels } ?? u.first
    }

    /// Full: the largest, offered only when it is clearly bigger than Standard (at least 1.5 times the pixels).
    static func full(_ sizes: [PixelSize]) -> PixelSize? {
        guard let s = standard(sizes), let l = usable(sizes).last, Double(l.pixels) >= 1.5 * Double(s.pixels) else { return nil }
        return l
    }

    static func offersFull(_ sizes: [PixelSize]) -> Bool { full(sizes) != nil }

    /// Full resolution is for Single photos (and Repeat's Single photos): Burst and Stack hold many frames in memory,
    /// Lucky and Video use the live picture.
    static func appliesFull(to shot: RawShot) -> Bool { shot == .single || shot == .repeatSingle }

    /// The size one shot asks for.
    static func size(for shot: RawShot, choice: PhotoResolution, sizes: [PixelSize]) -> PixelSize? {
        if choice == .full, appliesFull(to: shot), let f = full(sizes) { return f }
        return standard(sizes)
    }

    /// [PHOTO_RESOLUTION] line (at start, after a camera change, on a change of the choice).
    static func line(mode: String, choice: PhotoResolution, sizes: [PixelSize], when: String) -> String {
        let s = standard(sizes)?.text ?? "none"
        let f = full(sizes)?.text ?? "not offered"
        return "photo resolution [PHOTO_RESOLUTION] \(when): mode=\(mode) choice=\(choice.rawValue) standard=\(s) full=\(f) sizes=\(sizes.map(\.text).joined(separator: ","))"
    }
}

/// [PHOTO_SAVED] line: every saved photo's format, pixel size, bytes, and its RAW (kind, size, bytes).
enum SavedPhotoLine {
    struct Part: Equatable {
        var format: String
        var size: PixelSize?
        var bytes: Int
    }

    /// `session` is the session name the photo was named with: the name is logged with it as ‹session›, as the
    /// "photo name:" line does (PhotoNamePattern.logText; typed text never goes to the always-on log).
    static func text(name: String?, session: String, photo: Part?, raw: Part?, rawKind: RawKind?, rawNote: String? = nil) -> String {
        func part(_ p: Part) -> String {
            "\(p.format) \(p.size?.text ?? "?x?") \(LargeFileGuard.megabytes(Int64(p.bytes)))"
        }
        var line = "photo saved [PHOTO_SAVED] name=\(name.map { PhotoNamePattern.logText($0, session: session) } ?? "-")"
        line += " photo=" + (photo.map(part) ?? "none")
        if let raw {
            line += " raw=\(rawKind?.logName ?? "RAW") " + part(raw)
            if let rawNote { line += " (\(rawNote))" }
        } else {
            line += " raw=none"
        }
        return line
    }

    /// Format name from a uniform type identifier.
    static func format(uti: String?) -> String {
        guard let uti else { return "unknown" }
        switch uti {
        case "public.heic": return "HEIC"
        case "public.jpeg": return "JPEG"
        case "public.tiff": return "TIFF"
        case "com.adobe.raw-image", "com.apple.raw-image": return "DNG"
        default: return uti.contains("raw") || uti.contains("dng") ? "DNG" : uti
        }
    }
}
