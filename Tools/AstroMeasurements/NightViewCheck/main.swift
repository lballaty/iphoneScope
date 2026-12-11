//
// File: Tools/AstroMeasurements/NightViewCheck/main.swift
// Description: Mac checks for the night features that change pictures (build 5), with pass/fail gates.
//              Bright view (DigiScope/BrightView.swift): Off leaves the picture identical; +N stops multiplies the light
//              by 2^N in linear light; the setting is clamped to 0...4; and, read from the app's source, it is applied
//              only in the live view and the remote stream (two places in CameraModel's frame handler), never in a
//              path that makes a photo or a video.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root, so the source check can read DigiScope/):
//                swiftc -O -o /tmp/night-check Tools/AstroMeasurements/NightViewCheck/main.swift DigiScope/BrightView.swift
//                /tmp/night-check
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-astro, 2026-12-11-worker-astro-01)
// Created: 2026-12-11
//

import CoreImage
import Foundation

let linear = CGColorSpace(name: CGColorSpace.linearSRGB)!
let context = CIContext(options: [.workingColorSpace: linear, .outputColorSpace: linear])
var failures: [String] = []
func gate(_ ok: Bool, _ text: String) {
    print("  \(ok ? "PASS" : "FAIL")  \(text)")
    if !ok { failures.append(text) }
}

let W = 64, H = 48
func image(_ value: Float) -> CIImage {
    var rgba = [Float](repeating: 1, count: W * H * 4)
    for i in 0..<(W * H) { rgba[i * 4] = value; rgba[i * 4 + 1] = value * 0.8; rgba[i * 4 + 2] = value * 0.6 }
    let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: W * 16, size: CGSize(width: W, height: H), format: .RGBAf, colorSpace: linear)
}
func pixel(_ img: CIImage) -> [Float] {
    var out = [Float](repeating: 0, count: 4)
    context.render(img, toBitmap: &out, rowBytes: 16, bounds: CGRect(x: 10, y: 10, width: 1, height: 1), format: .RGBAf, colorSpace: linear)
    return out
}

print("== Bright view")
let dim = image(0.02)
let off = BrightView.apply(dim, stops: 0)
gate(off === dim, "Off returns the picture itself, untouched")
for s in 1...4 {
    let p = pixel(BrightView.apply(dim, stops: s)), base = pixel(dim)
    let ratios = (0..<3).map { p[$0] / base[$0] }
    let want = Float(1 << s)
    gate(ratios.allSatisfy { abs($0 / want - 1) < 0.01 },
         String(format: "+%d: light x%.0f in linear light (got %.2f, %.2f, %.2f)", s, want, ratios[0], ratios[1], ratios[2]))
}
gate(BrightView.clamped(9) == 4 && BrightView.clamped(-2) == 0 && BrightView.label(0) == nil && BrightView.label(2) == "Bright +2",
     "setting clamped to 0...4; label \"Bright +2\", none when off")

print("\n== Bright view never reaches photos or videos (read from the app's source)")
let dir = URL(fileURLWithPath: "DigiScope")
let files = ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
    .filter { $0.pathExtension == "swift" }
var uses: [(file: String, line: Int, text: String)] = []
for f in files {
    guard let text = try? String(contentsOf: f, encoding: .utf8) else { continue }
    for (n, line) in text.components(separatedBy: "\n").enumerated() where line.contains("BrightView.apply(") {
        uses.append((f.lastPathComponent, n + 1, line.trimmingCharacters(in: .whitespaces)))
    }
}
for u in uses { print("  use: \(u.file):\(u.line)  \(u.text)") }
let model = uses.filter { $0.file == "CameraModel.swift" }
gate(!files.isEmpty && uses.allSatisfy { $0.file == "CameraModel.swift" } && model.count == 2,
     "applied in exactly two places, both in CameraModel.swift")
if let text = try? String(contentsOf: dir.appendingPathComponent("CameraModel.swift"), encoding: .utf8) {
    let lines = text.components(separatedBy: "\n")
    // The frame handler runs from "private func handleFrame" to the next "    private func" / "    func" / "    static func".
    let start = lines.firstIndex { $0.contains("private func handleFrame(") } ?? -1
    let end = lines.indices.first { start >= 0 && $0 > start
        && (lines[$0].hasPrefix("    private func ") || lines[$0].hasPrefix("    func ") || lines[$0].hasPrefix("    static func ")) } ?? -1
    let inside = model.allSatisfy { $0.line - 1 > start && $0.line - 1 < end }
    gate(start >= 0 && end > start && inside, "both inside the live-frame handler (lines \(start + 1)–\(end)), which makes no photo or video")
    let recordAt = lines.indices.first { $0 > start && $0 < end && lines[$0].contains("self.recordFrame(pixelBuffer") } ?? -1
    let firstBright = model.map { $0.line - 1 }.min() ?? -1
    gate(recordAt > start && recordAt < firstBright,
         "the video recording is handed the camera's own frame (line \(recordAt + 1)) before any brightening (line \(firstBright + 1))")
} else {
    gate(false, "CameraModel.swift readable (run from the repo root)")
}

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
