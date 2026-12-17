// Run from the repo root with swiftc, compiling this file together with
// DigiScope/{PictureFilter,HazeFilter,EdgeProtection,PhotoTools}.swift.
import CoreImage
import Foundation
import ImageIO

let context = CIContext()
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let width = 4032, height = 560, middle = width / 2
var pixels = [UInt8](repeating: 255, count: width * height * 4)
for x in 0..<width {
    let d = Double(x - middle)
    let step = 54 + 146 / (1 + exp(-d / 1.4))
    for y in 0..<height {
        let texture = (180..<360).contains(y) ? 5 * sin(d * .pi / 4) : 0
        let fringe = y >= 360 ? exp(-pow((d - 5) / 3, 2)) : 0
        let base = step + texture
        let channels = [base + 20 * fringe, base - 23 * fringe, base + 32 * fringe]
        for c in 0..<3 { pixels[(y * width + x) * 4 + c] = UInt8(clamping: Int(channels[c].rounded())) }
    }
}
let input = CIImage(bitmapData: Data(pixels), bytesPerRow: width * 4, size: CGSize(width: width, height: height),
                    format: .RGBA8, colorSpace: sRGB)
let original = context.pngRepresentation(of: input, format: .RGBA8, colorSpace: sRGB)!
let legacyJSON = Data(#"{"haze":"Off","detail":7,"contrast":0,"shadows":0,"highlights":0}"#.utf8)
let decoder = JSONDecoder()
let encoder = JSONEncoder()
let legacy = try decoder.decode(PictureSettings.self, from: legacyJSON)
precondition(legacy.edgeProtectionStrength == 0 && legacy.edgeProtection == nil)
precondition(context.createCGImage(input, from: input.extent) != nil)
let overRange = PictureSettings(edgeProtection: 12).clamped
precondition(overRange.edgeProtection == 10 && PictureSettings(edgeProtection: -1).clamped.edgeProtection == nil)
precondition(PhotoTools.adjusted(original, settings: PictureSettings(edgeProtection: 10), context: context) == nil)
let explicitOff = PhotoTools.adjusted(original, settings: PictureSettings(detail: 7, edgeProtection: 0), context: context)!
let implicitOff = PhotoTools.adjusted(original, settings: legacy, context: context)!
precondition(explicitOff == implicitOff, "Existing settings must save identical bytes with protection off")
print("PASS legacy settings, explicit Off, neutral photos and range limits")

func row(_ image: CIImage, x: Int, y: Int, width: Int) -> [Double] {
    var rgba = [UInt8](repeating: 0, count: width * 4)
    context.render(image, toBitmap: &rgba, rowBytes: width * 4, bounds: CGRect(x: x, y: y, width: width, height: 1),
                   format: .RGBA8, colorSpace: sRGB)
    return stride(from: 0, to: rgba.count, by: 4).map {
        Double(rgba[$0]) * 0.2126 + Double(rgba[$0+1]) * 0.7152 + Double(rgba[$0+2]) * 0.0722
    }
}

func average(_ values: ArraySlice<Double>) -> Double { values.reduce(0, +) / Double(values.count) }

func crop(_ image: CIImage, area: CGRect, file: String) throws {
    let cropped = image.cropped(to: area).transformed(by: .init(translationX: -area.minX, y: -area.minY))
    try context.writePNGRepresentation(of: cropped, to: out.appendingPathComponent(file),
                                       format: .RGBA8, colorSpace: sRGB)
}

for haze in [HazeLevel.off, .high] {
    var peaks: [Double] = []
    for amount in [0, 5, 10] {
        let settings = PictureSettings(haze: haze, detail: 7, edgeProtection: amount).clamped
        let readback = try decoder.decode(PictureSettings.self, from: encoder.encode(settings))
        precondition(readback == settings && readback.edgeProtectionStrength == amount)
        let saved = PhotoTools.adjusted(original, settings: readback, context: context)!
        let image = PhotoTools.uprightImage(saved)!
        precondition(image.extent == input.extent)
        let flat = row(image, x: middle-256, y: 120, width: 512)
        let dark = average(flat[0..<64]) - flat[128..<256].min()!
        let bright = flat[256..<384].max()! - average(flat[448..<512])
        let fine = row(image, x: middle+320, y: 270, width: 256)
        let mean = average(fine[...])
        let texture = sqrt(fine.map { pow($0-mean, 2) }.reduce(0, +) / Double(fine.count))
        peaks.append(dark + bright)
        precondition(texture >= 3.5, "Protection must preserve the test texture")
        print(String(format: "%@ %d, dark %.2f, bright %.2f, texture RMS %.2f", haze.rawValue, amount, dark, bright, texture))
        try crop(image, area: CGRect(x: middle-220, y: 100, width: 440, height: 380),
                 file: "edge-\(haze.rawValue.lowercased())-\(amount).png")
    }
    precondition(peaks[0] > peaks[1] && peaks[1] > peaks[2] && peaks[2] < peaks[0] * 0.45,
                 "Both strengths must progressively reduce the measured halo")
}

if CommandLine.arguments.count > 2 {
    let source = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[2]))
    let original = PhotoTools.uprightImage(source)!
    let sourceType = CGImageSourceGetType(CGImageSourceCreateWithData(source as CFData, nil)!) as String?
    for amount in [0, 5, 10] {
        let settings = PictureSettings(detail: 7, edgeProtection: amount)
        let saved = PhotoTools.adjusted(source, settings: settings, context: context)!
        let photo = PhotoTools.uprightImage(saved)!
        let savedType = CGImageSourceGetType(CGImageSourceCreateWithData(saved as CFData, nil)!) as String?
        precondition(sourceType != nil && savedType == sourceType)
        precondition(photo.extent == original.extent)
        // The archived branch scene is upright 3024 × 4032.
        let area = CGRect(x: 540, y: photo.extent.height-1800, width: 440, height: 380)
        try crop(photo, area: area, file: "branch-detail-\(amount).png")
    }
    print("PASS original HEIC type and upright dimensions through the saved-photo path")
}
print("ALL PASS")
