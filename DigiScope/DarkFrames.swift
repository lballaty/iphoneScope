//
// File: DigiScope/DarkFrames.swift
// Description: Dark frames for Stack (build 5): with the scope capped, a few frames at the stack's shutter and ISO
//              record what the sensor adds on its own (hot pixels, glow). Their average (the "master dark") is kept
//              with its shutter, ISO and size, and subtracted from each Stack frame taken at the same settings.
//              - check(): a master brighter than `maxMean` was not taken with the scope capped and is refused.
//              - matches(): same size, shutter within 5%, ISO within 10%.
//              - subtract(): frame minus master, never below black.
//              - save()/load(): one master, kept as a 16-bit TIFF plus a JSON description in Application Support.
//              Note: the iPhone's photos are already processed (noise reduction, tone curve), so the subtraction
//              removes hot pixels and glow well but is not the exact raw-sensor correction of astronomy cameras.
//              Core Image only, so it is checked on a Mac (Tools/AstroMeasurements/NightViewCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//              worktree-agent-a206325089ad82cf3): the master records the phone hold it was taken at (audit D3: a master
//              taken one way matched frames taken the other way, so hot pixels were subtracted in the wrong places);
//              turned(): the master turned to a stack's hold (hot pixels sit on the sensor, so a turn is exact);
//              matches() needs the same hold; a master from before build 13 is taken as portrait or the sensor's
//              landscape by its shape (Design/Phone-Hold.md)
//

import CoreImage
import Foundation

/// The kept master dark, as both phones show it.
struct DarkFrameInfo: Codable, Equatable {
    var exposureSeconds: Double
    var iso: Float
    var width: Int
    var height: Int
    var frames: Int
    /// Mean brightness (0...1) and pixels well above it (hot pixels).
    var mean: Double
    var hotPixels: Int
    var taken: Date
    /// The phone hold the master was taken at (PhoneHold capture angle: 90 upright, 0 / 180 sideways, 270 upside down).
    /// Nil from before build 13 (DarkFrames.hold(of:) assumes one from its shape).
    var hold: Int? = nil

    /// "1/4 s ISO 800, 8 frames, 37 hot pixels"
    var summary: String {
        let shutter = exposureSeconds >= 1 ? String(format: "%.0f s", exposureSeconds) : String(format: "1/%.0f s", 1 / exposureSeconds)
        return String(format: "%@ ISO %.0f, %d frames, %d hot pixels", shutter, iso, frames, hotPixels)
    }
}

enum DarkFrames {
    /// Frames taken for one master.
    static let frameCount = 8
    /// A master brighter than this on average was not taken with the scope capped.
    static let maxMean = 0.08
    /// A pixel this far above the mean is counted as hot.
    static let hotAbove: Float = 0.15

    /// Average of the dark frames (upright, equal size).
    static func master(_ frames: [CIImage]) -> CIImage? {
        guard let first = frames.first, frames.allSatisfy({ $0.extent == first.extent }) else { return nil }
        return PhotoStacker.average(frames, extent: first.extent)
    }

    /// Mean brightness and hot-pixel count of a master (full resolution).
    static func measure(_ master: CIImage, context: CIContext) -> (mean: Double, hotPixels: Int) {
        let e = master.extent
        let w = Int(e.width), h = Int(e.height)
        let g = LuckyImaging.grey(master, rect: e, scale: 1, width: w, height: h, context: context)
        guard !g.isEmpty else { return (1, 0) }
        let mean = Double(g.reduce(0, +)) / Double(g.count)
        let limit = Float(mean) + hotAbove
        return (mean, g.reduce(0) { $1 > limit ? $0 + 1 : $0 })
    }

    /// Nil if the master is usable, else why not (for the user and the log).
    static func problem(mean: Double) -> String? {
        mean > maxMean ? String(format: "too bright for a dark frame (average %.3f, at most %.2f): cap the scope and try again", mean, maxMean) : nil
    }

    /// The master fits a stack taken at this shutter, ISO, size and phone hold (nil `hold`: not checked).
    static func matches(_ info: DarkFrameInfo, exposureSeconds: Double, iso: Float, width: Int, height: Int, hold: Int? = nil) -> Bool {
        info.width == width && info.height == height
            && abs(info.exposureSeconds / max(exposureSeconds, 1e-6) - 1) <= 0.05
            && abs(Double(info.iso / max(iso, 1)) - 1) <= 0.10
            && (hold == nil || DarkFrames.hold(of: info) == hold)
    }

    // MARK: - The phone hold (audit D3, Design/Phone-Hold.md)

    /// The master's hold: as recorded, or for a master from before build 13 portrait (taller than wide) or the
    /// sensor's own landscape (0) by its shape. A master taken upside down or top to the right before build 13 is
    /// therefore read wrongly; such masters were taken with the live reading, rarely sideways on a scope.
    static func hold(of info: DarkFrameInfo) -> Int {
        info.hold ?? (info.height >= info.width ? PhoneHold.portrait : 0)
    }

    /// How far (degrees clockwise, 0 / 90 / 180 / 270) a picture at hold `from` turns to be at hold `to`: a photo at
    /// capture angle a is the sensor's picture turned a degrees clockwise, so the difference.
    static func turnDegrees(from: Int, to: Int) -> Int { PhoneHold.quarter(Double(to - from)) }

    /// The master turned from its hold to `to`, its extent at the origin; the description's size and hold follow.
    /// Hot pixels and glow sit on the sensor, so a master taken one way serves a stack taken any other way.
    static func turned(_ master: CIImage, info: DarkFrameInfo, to: Int) -> (master: CIImage, info: DarkFrameInfo) {
        let from = hold(of: info)
        let turn = turnDegrees(from: from, to: to)
        var out = info
        out.hold = PhoneHold.quarter(Double(to))
        guard turn != 0 else { return (master, out) }
        // Clockwise as seen (y down) is a negative angle in Core Image's y-up space; exact quarter-turn matrices, so
        // the extent stays on whole pixels.
        let m: CGAffineTransform
        switch turn {
        case 90: m = CGAffineTransform(a: 0, b: -1, c: 1, d: 0, tx: 0, ty: 0)
        case 180: m = CGAffineTransform(a: -1, b: 0, c: 0, d: -1, tx: 0, ty: 0)
        default: m = CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 0, ty: 0)
        }
        let rotated = master.transformed(by: m)
        let e = rotated.extent
        let placed = rotated.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
        if turn == 90 || turn == 270 { swap(&out.width, &out.height) }
        return (placed, out)
    }

    /// Frame minus master, never below black. Both upright and the same size.
    static func subtract(_ master: CIImage, from frame: CIImage) -> CIImage {
        frame.applyingFilter("CISubtractBlendMode", parameters: [kCIInputBackgroundImageKey: frame, kCIInputImageKey: master])
            .applyingFilter("CIColorClamp", parameters: [
                "inputMinComponents": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputMaxComponents": CIVector(x: 1, y: 1, z: 1, w: 1),
            ])
            .cropped(to: frame.extent)
    }

    // MARK: - Keeping one master

    static func folder() throws -> URL {
        let base = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let dir = base.appendingPathComponent("DarkFrames", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    static func save(_ master: CIImage, info: DarkFrameInfo, context: CIContext, in dir: URL) throws {
        let linear = CGColorSpace(name: CGColorSpace.linearSRGB)!
        try context.writeTIFFRepresentation(of: master, to: dir.appendingPathComponent("master.tiff"), format: .RGBA16, colorSpace: linear)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(info).write(to: dir.appendingPathComponent("master.json"), options: .atomic)
    }

    static func load(from dir: URL) -> (master: CIImage, info: DarkFrameInfo)? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: dir.appendingPathComponent("master.json")),
              let info = try? decoder.decode(DarkFrameInfo.self, from: data),
              let image = CIImage(contentsOf: dir.appendingPathComponent("master.tiff"))
        else { return nil }
        let e = image.extent
        return (image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY)), info)
    }

    /// The kept master's description only (cheap; for the state at launch).
    static func loadInfo() -> DarkFrameInfo? {
        guard let dir = try? folder(), let data = try? Data(contentsOf: dir.appendingPathComponent("master.json")) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(DarkFrameInfo.self, from: data)
    }

    static func remove(in dir: URL) {
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("master.tiff"))
        try? FileManager.default.removeItem(at: dir.appendingPathComponent("master.json"))
    }
}
