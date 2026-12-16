//
// File: Tools/StabilizeMeasurements/SharpnessMeasures/main.swift
// Description: Can a sharpness measure pick out a slightly blurred frame among real stack frames? Scores each
//              frame with (1) the app's PhotoTools.sharpness (mean CIEdges, central half), (2) Laplacian
//              variance, (3) mid-band detail (Gaussian 1.5 px minus 3 px, RMS); prints how much the real frames
//              differ (sd as % of mean), then blurs one frame (Gaussian 0.4/0.7/1.0 px, motion 1/2 px) and prints
//              how many sd below the mean it lands. This decided item 2 of 2026-12-11-worker-steady-01 (see
//              Design/Stabilize-Tremor-and-Shimmer.md). Not part of the app.
//              Build and run (from the repo root; keep the test material out of git):
//                swiftc -O -o /tmp/sharpness Tools/StabilizeMeasurements/SharpnessMeasures/main.swift \
//                  DigiScope/PhotoTools.swift DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift
//                /tmp/sharpness <folder with stack-frame-<n>-camera.heic> 7 18
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-steady, 2026-12-11-worker-steady-01)
// Created: 2026-12-11
//

import CoreImage
import Foundation

let arguments = CommandLine.arguments
guard arguments.count == 4, let first = Int(arguments[2]), let last = Int(arguments[3]), last - first >= 3 else {
    print("usage: sharpness <folder with stack-frame-<n>-camera.heic> <first n> <last n>")
    exit(2)
}
let dir = URL(fileURLWithPath: arguments[1])
let ctx = CIContext()
var images: [CIImage] = []
for n in first...last {
    guard let data = try? Data(contentsOf: dir.appendingPathComponent("stack-frame-\(n)-camera.heic")),
          let image = PhotoTools.uprightImage(data) else { print("cannot read frame \(n)"); exit(1) }
    images.append(image)
}
let E = images[0].extent
let centre = CGRect(x: E.width / 4, y: E.height / 4, width: E.width / 2, height: E.height / 2)

func areaSum(_ img: CIImage) -> Float {
    let avg = img.applyingFilter("CIAreaAverage", parameters: [kCIInputExtentKey: CIVector(cgRect: centre)])
    var p = [Float](repeating: 0, count: 4)
    ctx.render(avg, toBitmap: &p, rowBytes: 16, bounds: CGRect(x: avg.extent.minX, y: avg.extent.minY, width: 1, height: 1),
               format: .RGBAf, colorSpace: nil)
    return p[0] + p[1] + p[2]
}
func edges(_ img: CIImage) -> Float {
    areaSum(img.cropped(to: centre).applyingFilter("CIEdges", parameters: [kCIInputIntensityKey: 1.0]))
}
func laplacian(_ img: CIImage) -> Float {
    let k = CIVector(values: [0, -1, 0, -1, 4, -1, 0, -1, 0], count: 9)
    let l = img.applyingFilter("CIConvolution3X3", parameters: ["inputWeights": k, "inputBias": 0.5])
        .applyingFilter("CIColorMatrix", parameters: ["inputBiasVector": CIVector(x: -0.5, y: -0.5, z: -0.5, w: 0)])
    return areaSum(l.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: l]))
}
func midBand(_ img: CIImage) -> Float {
    let c = img.clampedToExtent()
    let a = c.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 1.5])
    let b = c.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 3.0])
    // |a - b|² as the sum of the two one-sided (clipped) differences squared.
    let up = a.applyingFilter("CISubtractBlendMode", parameters: [kCIInputBackgroundImageKey: b])
    let down = b.applyingFilter("CISubtractBlendMode", parameters: [kCIInputBackgroundImageKey: a])
    let s1 = up.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: up])
    let s2 = down.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: down])
    return (areaSum(s1) + areaSum(s2)).squareRoot()
}

let measures: [(String, (CIImage) -> Float)] = [("app edges", edges), ("laplacian", laplacian), ("mid-band", midBand)]
func gauss(_ r: Double) -> (CIImage) -> CIImage {
    { $0.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: r]).cropped(to: E) }
}
func motion(_ r: Double) -> (CIImage) -> CIImage {
    { $0.clampedToExtent().applyingFilter("CIMotionBlur", parameters: [kCIInputRadiusKey: r, kCIInputAngleKey: 0.3]).cropped(to: E) }
}
let blurs: [(String, (CIImage) -> CIImage)] = [("gauss 0.4", gauss(0.4)), ("gauss 0.7", gauss(0.7)), ("gauss 1.0", gauss(1.0)),
                                               ("motion 1 px", motion(1)), ("motion 2 px", motion(2))]
for (name, measure) in measures {
    let v = images.map(measure)
    let mean = v.reduce(0, +) / Float(v.count)
    let sd = (v.map { ($0 - mean) * ($0 - mean) }.reduce(0, +) / Float(v.count - 1)).squareRoot()
    var line = String(format: "%-10@ real frames differ by sd %.2f%% of mean | one frame blurred, sd below the mean:",
                      name as NSString, sd / mean * 100)
    for (label, blur) in blurs { line += String(format: "  %@ %.1f", label, (mean - measure(blur(images[3]))) / sd) }
    print(line)
}
