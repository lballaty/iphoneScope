//
// File: Tools/AstroMeasurements/TrailsCheck/main.swift
// Description: Mac proof of the star-trails Repeat option's builder (DigiScope/StarTrails.swift), with pass/fail gates.
//              Twelve synthetic HEIC photos of a turning star field (as a Repeat run saves them) go through TrailBuilder
//              exactly as the app calls it (on one serial queue, a timelapse frame written after each). Gates: every
//              photo added; every timelapse frame written, 1920 px on the long side, each at least as bright as the one
//              before (a trail only grows); the result is a HEIC of the photos' size that keeps each pixel's brightest
//              value (a star's start and end both bright); the in-app self-check passes; a photo of another size is
//              refused with a reason. The app's logger is replaced by a stand-in that records the lines.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/trails-check Tools/AstroMeasurements/TrailsCheck/main.swift DigiScope/StarTrails.swift \
//                  DigiScope/StarStack.swift DigiScope/DarkFrames.swift DigiScope/LuckyImaging.swift \
//                  DigiScope/PhotoStacker.swift DigiScope/PhotoTools.swift DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift \
//                  DigiScope/EdgeProtection.swift
//                /tmp/trails-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-12
//

import CoreImage
import Foundation
import ImageIO

// Stand-ins for the app's logging (DiagnosticsLog / CaptureDiagnostics are iOS-only).
enum DiagLevel { case info, warning, error }
enum CaptureDiagnostics {
    static var lines: [String] = []
    static func mark(_ event: String, level: DiagLevel? = nil, capture: String? = nil, file: String = #fileID, line: Int = #line) {
        lines.append(event)
    }
}

setvbuf(stdout, nil, _IONBF, 0)
var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

let context = CIContext()
let W = 2400, H = 1800
let centre = CGPoint(x: Double(W) / 2, y: Double(H) / 2)
var seed: UInt64 = 11
func rnd() -> Double { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return Double(seed >> 11) / Double(1 << 53) }
let stars = (0..<120).map { _ in (x: rnd() * Double(W), y: rnd() * Double(H), amp: 0.3 + 0.7 * rnd()) }

/// Photo k of the run: the sky turned by k x 0.4 deg about the centre, saved as HEIC (as the app saves photos).
func photo(_ k: Int, width: Int = W, height: Int = H) -> Data {
    var g = [Float](repeating: 0.04, count: width * height)
    let a = Double(k) * 0.4 * .pi / 180
    for s in stars {
        let dx = s.x - centre.x, dy = s.y - centre.y
        let x = centre.x + dx * cos(a) - dy * sin(a), y = centre.y + dx * sin(a) + dy * cos(a)
        let col = Int(x), row = Int(Double(height) - y)
        guard col > 3, row > 3, col < width - 4, row < height - 4 else { continue }
        for j in -3...3 { for i in -3...3 {
            g[(row + j) * width + col + i] += Float(s.amp * exp(-Double(i * i + j * j) / 3))
        } }
    }
    var rgba = [UInt8](repeating: 255, count: width * height * 4)
    for i in 0..<(width * height) { let v = UInt8(min(255, g[i] * 255)); rgba[i * 4] = v; rgba[i * 4 + 1] = v; rgba[i * 4 + 2] = v }
    let image = CIImage(bitmapData: rgba.withUnsafeBufferPointer { Data(buffer: $0) }, bytesPerRow: width * 4,
                        size: CGSize(width: width, height: height), format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    return context.heifRepresentation(of: image, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)!
}

func meanOf(_ data: Data) -> Double {
    guard let img = PhotoTools.uprightImage(data) else { return -1 }
    return DarkFrames.measure(img.transformed(by: CGAffineTransform(scaleX: 0.25, y: 0.25)), context: context).mean
}

print("== Star trails: 12 Repeat photos (sky turning 0.4 deg a photo) through TrailBuilder, timelapse on")
let queue = DispatchQueue(label: "trails-check")
let builder = TrailBuilder(queue: queue, context: context)
let dir = FileManager.default.temporaryDirectory.appendingPathComponent("trails-check-\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
var snapshots: [URL] = []
for k in 0..<12 {
    let url = dir.appendingPathComponent("trail-\(k).heic")
    snapshots.append(url)
    let data = photo(k)
    queue.sync { builder.add(data, snapshot: url) }
}
queue.sync { builder.add(photo(12, width: 1200, height: 900), snapshot: nil) }
gate(builder.added == 12, "12 photos added (\(builder.added))")
gate(CaptureDiagnostics.lines.contains { $0.contains("size differs from the first") }, "a photo of another size is refused with the reason")

let frames = snapshots.compactMap { url -> (Int, Int, Double)? in
    guard let d = try? Data(contentsOf: url), let src = CGImageSourceCreateWithData(d as CFData, nil),
          let p = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return nil }
    return (p[kCGImagePropertyPixelWidth] as? Int ?? 0, p[kCGImagePropertyPixelHeight] as? Int ?? 0, meanOf(d))
}
gate(frames.count == 12 && frames.allSatisfy { $0.0 == 1920 && $0.1 == 1440 }, "12 timelapse frames written at 1920 x 1440")
gate(zip(frames, frames.dropFirst()).allSatisfy { $1.2 >= $0.2 - 0.0005 },
     "each timelapse frame at least as bright as the one before (the trail only grows): " + frames.map { String(format: "%.4f", $0.2) }.joined(separator: " "))

var result: Data?
queue.sync { result = builder.finish() }
guard let result, let img = PhotoTools.uprightImage(result), let src = CGImageSourceCreateWithData(result as CFData, nil) else {
    gate(false, "trail photo made"); exit(1)
}
gate(CGImageSourceGetType(src) as String? == "public.heic" && img.extent.size == CGSize(width: W, height: H),
     "trail photo is HEIC at the photos' size (\(Int(img.extent.width))x\(Int(img.extent.height)))")
gate(CaptureDiagnostics.lines.contains { $0.hasPrefix("star trails SELF-CHECK PASS") }, "in-app self-check: " + (CaptureDiagnostics.lines.first { $0.hasPrefix("star trails SELF-CHECK") } ?? "missing"))
// The brightest star's place in the first and the last photo: both bright in the trail.
let s = stars.max { $0.amp < $1.amp }!
func at(_ k: Int) -> Float {
    let a = Double(k) * 0.4 * .pi / 180, dx = s.x - centre.x, dy = s.y - centre.y
    let p = CGPoint(x: centre.x + dx * cos(a) - dy * sin(a), y: centre.y + dx * sin(a) + dy * cos(a))
    return LuckyImaging.grey(img, rect: CGRect(x: floor(p.x) - 1, y: floor(p.y) - 1, width: 3, height: 3), scale: 1, width: 3, height: 3, context: context).max() ?? 0
}
gate(at(0) > 0.5 && at(11) > 0.5, String(format: "the brightest star is bright at both ends of its trail (start %.2f, end %.2f; sky 0.04)", at(0), at(11)))
try? FileManager.default.removeItem(at: dir)

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
