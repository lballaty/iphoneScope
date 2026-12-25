//
// File: Tools/ReviewMeasurements/MakeTestPhotos/main.swift
// Description: Writes the review module's simulator test photos into a folder: four synthetic JPEGs with
//              different patterns and capture times. Photo 1 (newest) carries a justScope setup record (XMP,
//              written by the app's own SetupRecord.stamped) and a GPS position, so the review info screen has
//              a real record and location to show. Used by Tools/ReviewMeasurements/review-ui-simulator.sh.
//              Build and run (from the repo root):
//                swiftc -O -o /tmp/make-review-photos Tools/ReviewMeasurements/MakeTestPhotos/main.swift \
//                  DigiScope/SetupRecord.swift DigiScope/PhotoNamePattern.swift DigiScope/CaptureGeo.swift DigiScope/ImageMotionMeter.swift DigiScope/PhotoTools.swift \
//                  DigiScope/PictureFilter.swift DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift DigiScope/DiagnosticsText.swift
//                /tmp/make-review-photos <output folder>
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
//

import CoreImage
import Foundation
import ImageIO

guard CommandLine.arguments.count == 2 else {
    print("usage: make-review-photos <output folder>")
    exit(2)
}
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let context = CIContext()
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
let size = CGRect(x: 0, y: 0, width: 2016, height: 1512)
let formatter = DateFormatter()
formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
formatter.timeZone = TimeZone.current

let patterns: [CIImage] = [
    CIFilter(name: "CICheckerboardGenerator", parameters: ["inputWidth": 24, "inputColor0": CIColor(red: 0.9, green: 0.9, blue: 0.85), "inputColor1": CIColor(red: 0.1, green: 0.2, blue: 0.3)])!.outputImage!,
    CIFilter(name: "CIStripesGenerator", parameters: ["inputWidth": 18, "inputColor0": CIColor(red: 0.8, green: 0.3, blue: 0.2), "inputColor1": CIColor(red: 0.95, green: 0.95, blue: 0.9)])!.outputImage!,
    CIFilter(name: "CIRadialGradient", parameters: ["inputCenter": CIVector(x: 1008, y: 756), "inputRadius0": 50, "inputRadius1": 900, "inputColor0": CIColor(red: 1, green: 0.9, blue: 0.6), "inputColor1": CIColor(red: 0.1, green: 0.1, blue: 0.3)])!.outputImage!,
    CIFilter(name: "CILinearGradient", parameters: ["inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: 2016, y: 1512), "inputColor0": CIColor(red: 0.2, green: 0.5, blue: 0.3), "inputColor1": CIColor(red: 0.9, green: 0.8, blue: 0.5)])!.outputImage!,
]

for (i, pattern) in patterns.enumerated() {
    let taken = Date().addingTimeInterval(-Double(i + 1) * 600) // newest first: 10, 20, 30, 40 minutes ago
    let cg = context.createCGImage(pattern.cropped(to: size), from: size, format: .RGBA8, colorSpace: srgb)!
    var properties: [CFString: Any] = [
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: formatter.string(from: taken),
                                         kCGImagePropertyExifDateTimeDigitized: formatter.string(from: taken)],
        kCGImageDestinationLossyCompressionQuality: 0.9,
    ]
    if i == 0 {
        properties[kCGImagePropertyGPSDictionary] = [
            kCGImagePropertyGPSLatitude: 38.69083, kCGImagePropertyGPSLatitudeRef: "N",
            kCGImagePropertyGPSLongitude: 9.21667, kCGImagePropertyGPSLongitudeRef: "W",
        ]
    }
    let data = NSMutableData()
    let dest = CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, cg, properties as CFDictionary)
    guard CGImageDestinationFinalize(dest) else { print("FAIL writing photo \(i + 1)"); exit(1) }
    var bytes = data as Data
    if i == 0 {
        var r = SetupRecord()
        r.appVersion = "1.0"; r.appBuild = "6"; r.mode = .stack; r.framesTaken = 12; r.framesUsed = 9
        r.exposureMode = "manual"; r.exposureSeconds = 1.0 / 332; r.iso = 32; r.zoom = 1
        let stamp = r.stamped(bytes)
        guard let stamped = stamp.data else { print("FAIL stamping photo 1: \(stamp.problem ?? "?")"); exit(1) }
        bytes = stamped
    }
    let url = out.appendingPathComponent("review-test-\(i + 1).jpg")
    try bytes.write(to: url)
    print("wrote \(url.lastPathComponent): \(bytes.count) bytes, taken \(formatter.string(from: taken))\(i == 0 ? ", setup record + GPS" : "")")
}
