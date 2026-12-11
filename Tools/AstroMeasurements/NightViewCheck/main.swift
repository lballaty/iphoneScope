//
// File: Tools/AstroMeasurements/NightViewCheck/main.swift
// Description: Mac checks for the night features that change pictures (build 5), with pass/fail gates.
//              Bright view (DigiScope/BrightView.swift): Off leaves the picture identical; +N stops multiplies the light
//              by 2^N in linear light; the setting is clamped to 0...4; and, read from the app's source, it is applied
//              only in the live view and the remote stream (two places in CameraModel's frame handler), never in a
//              path that makes a photo or a video.
//              Dark frames (DigiScope/DarkFrames.swift): a synthetic sensor with 50 hot pixels and corner glow; the master
//              from 8 capped frames is accepted and finds the hot pixels; uncapped frames are refused; subtraction brings a
//              frame back to the scene with no hot pixel left and never below black; matching by shutter, ISO and size;
//              the kept master reads back the same (16-bit TIFF) and can be removed.
//              Exit status 0 = all gates passed.
//              Build and run (from the repo root, so the source check can read DigiScope/):
//                swiftc -O -o /tmp/night-check Tools/AstroMeasurements/NightViewCheck/main.swift DigiScope/BrightView.swift \
//                  DigiScope/DarkFrames.swift DigiScope/LuckyImaging.swift DigiScope/PhotoStacker.swift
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

// MARK: - Dark frames

struct SplitMix {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
        z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
        return z ^ (z >> 31)
    }
    mutating func uniform() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func normal() -> Double {
        let u = max(1e-12, uniform()), v = uniform()
        return (-2 * log(u)).squareRoot() * cos(2 * .pi * v)
    }
}

let DW = 240, DH = 320
func greyImage(_ g: [Float]) -> CIImage {
    var rgba = [Float](repeating: 1, count: DW * DH * 4)
    for i in 0..<(DW * DH) { rgba[i * 4] = g[i]; rgba[i * 4 + 1] = g[i]; rgba[i * 4 + 2] = g[i] }
    let data = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
    return CIImage(bitmapData: data, bytesPerRow: DW * 16, size: CGSize(width: DW, height: DH), format: .RGBAf, colorSpace: linear)
}
func greyOf(_ img: CIImage) -> [Float] {
    LuckyImaging.grey(img, rect: CGRect(x: 0, y: 0, width: DW, height: DH), scale: 1, width: DW, height: DH, context: context)
}

print("\n== Dark frames (sensor with 50 hot pixels and corner glow; noise 0.01)")
var rng = SplitMix(state: 77)
var pattern = [Float](repeating: 0.01, count: DW * DH)
for y in 0..<DH { for x in 0..<DW { pattern[y * DW + x] += 0.04 * Float(exp(-Double((DW - x) * (DW - x) + y * y) / 6000)) } }
var hot = Set<Int>()
while hot.count < 50 { hot.insert(Int(rng.uniform() * Double(DW * DH))) }
for i in hot { pattern[i] = 0.5 }
func withNoise(_ g: [Float]) -> [Float] { g.map { max(0, $0 + Float(0.01 * rng.normal())) } }
var scene = [Float](repeating: 0, count: DW * DH)
for y in 0..<DH { for x in 0..<DW { scene[y * DW + x] = 0.05 + 0.25 * Float(sin(Double(x) * 0.05) * cos(Double(y) * 0.04) + 1) / 2 } }

let darks = (0..<DarkFrames.frameCount).map { _ in greyImage(withNoise(pattern)) }
guard let master = DarkFrames.master(darks) else { gate(false, "master made"); exit(1) }
let m = DarkFrames.measure(master, context: context)
gate(DarkFrames.problem(mean: m.mean) == nil && abs(m.hotPixels - 50) <= 3,
     String(format: "capped-scope master accepted: mean %.4f, %d hot pixels (50 made)", m.mean, m.hotPixels))
let lightMean = DarkFrames.measure(greyImage(scene), context: context).mean
gate(DarkFrames.problem(mean: lightMean) != nil, String(format: "uncapped frames refused (mean %.3f): \"%@\"", lightMean, DarkFrames.problem(mean: lightMean) ?? ""))

let light = greyImage(withNoise(zip(scene, pattern).map { $0 + $1 }))
let corrected = greyOf(DarkFrames.subtract(master, from: light))
func rms(_ a: [Float], _ b: [Float]) -> Double { (zip(a, b).map { Double($0 - $1) * Double($0 - $1) }.reduce(0, +) / Double(a.count)).squareRoot() }
let before = rms(greyOf(light), scene), after = rms(corrected, scene)
// What is left should be only noise: the frame's own (0.01) and the master's (0.01 / sqrt(8)), nothing systematic.
let noiseFloor = (0.01 * 0.01 + 0.01 * 0.01 / Double(DarkFrames.frameCount)).squareRoot()
gate(after <= noiseFloor * 1.1 && after < before,
     String(format: "subtraction leaves only noise (error %.4f -> %.4f; noise alone %.4f)", before, after, noiseFloor))
let hotLeft = hot.filter { corrected[$0] > scene[$0] + 0.1 }.count
gate(hotLeft == 0, "no hot pixel left after subtraction (\(hotLeft) of 50)")
gate((corrected.min() ?? -1) >= 0, "never below black")
let blackFrame = greyOf(DarkFrames.subtract(master, from: greyImage(withNoise(pattern))))
gate((blackFrame.min() ?? -1) >= 0 && Double(blackFrame.reduce(0, +)) / Double(blackFrame.count) < 0.01,
     "a dark frame minus the master is black (clamped at 0)")

let info = DarkFrameInfo(exposureSeconds: 0.25, iso: 800, width: DW, height: DH, frames: 8, mean: m.mean, hotPixels: m.hotPixels,
                         taken: Date(timeIntervalSince1970: 1_797_033_600))
gate(DarkFrames.matches(info, exposureSeconds: 0.25, iso: 800, width: DW, height: DH)
     && DarkFrames.matches(info, exposureSeconds: 0.26, iso: 860, width: DW, height: DH)
     && !DarkFrames.matches(info, exposureSeconds: 0.5, iso: 800, width: DW, height: DH)
     && !DarkFrames.matches(info, exposureSeconds: 0.25, iso: 1600, width: DW, height: DH)
     && !DarkFrames.matches(info, exposureSeconds: 0.25, iso: 800, width: DH, height: DW),
     "matches the same shutter (5%), ISO (10%) and size only (turned phone = no match)")
gate(info.summary == "1/4 s ISO 800, 8 frames, \(m.hotPixels) hot pixels", "summary text: \(info.summary)")

let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("night-check-\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
do {
    try DarkFrames.save(master, info: info, context: context, in: tmp)
    if let loaded = DarkFrames.load(from: tmp) {
        let a = greyOf(master), b = greyOf(loaded.master)
        let diff = zip(a, b).map { abs($0 - $1) }.max() ?? 1
        gate(loaded.info == info && diff < 0.001, String(format: "kept and read back: same description, pixels within %.5f (16-bit)", diff))
    } else {
        gate(false, "kept and read back")
    }
    DarkFrames.remove(in: tmp)
    gate(DarkFrames.load(from: tmp) == nil, "removed: nothing to read back")
} catch {
    gate(false, "kept: \(error)")
}
try? FileManager.default.removeItem(at: tmp)

print(failures.isEmpty ? "\nALL GATES PASSED" : "\n\(failures.count) GATE(S) FAILED:\n  " + failures.joined(separator: "\n  "))
exit(failures.isEmpty ? 0 : 1)
