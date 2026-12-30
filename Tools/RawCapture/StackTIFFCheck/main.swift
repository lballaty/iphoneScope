//
// File: Tools/RawCapture/StackTIFFCheck/main.swift
// Description: Checks the Stack 16-bit TIFF writer (DigiScope/StackTIFF.swift) on a Mac with a real ImageIO round trip:
//              a smooth floating-point gradient (what averaging many frames gives) is written as TIFF, read back as
//              16 bits per sample at the same size, with far more distinct grey levels than 8 bits can hold, LZW
//              compressed (smaller than the raw 8 bytes a pixel), and with the camera frame's EXIF kept and its pixel
//              size updated. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/StackTIFFCheck Tools/RawCapture/StackTIFFCheck/main.swift DigiScope/StackTIFF.swift
//              Run: /tmp/StackTIFFCheck   (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30
//

import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

let context = CIContext(options: [.workingFormat: CIFormat.RGBAf])
let width = 1200, height = 800
// A dim, smooth gradient (0 to 0.06): in 8 bits that is about 15 levels; in 16 bits thousands.
let gradient = CIFilter(name: "CILinearGradient", parameters: [
    "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: CGFloat(width), y: 0),
    "inputColor0": CIColor(red: 0, green: 0, blue: 0), "inputColor1": CIColor(red: 0.06, green: 0.06, blue: 0.06)
])!.outputImage!.cropped(to: CGRect(x: 0, y: 0, width: width, height: height))

// A camera-like original with EXIF (a small JPEG made here).
let exifIn: [CFString: Any] = [kCGImagePropertyExifDictionary: [kCGImagePropertyExifISOSpeedRatings: [800],
                                                                kCGImagePropertyExifExposureTime: 0.25,
                                                                kCGImagePropertyExifPixelXDimension: 64]]
let small = context.createCGImage(CIImage(color: CIColor(red: 0.2, green: 0.2, blue: 0.2)).cropped(to: CGRect(x: 0, y: 0, width: 64, height: 48)),
                                  from: CGRect(x: 0, y: 0, width: 64, height: 48))!
let jpeg = NSMutableData()
let jd = CGImageDestinationCreateWithData(jpeg, UTType.jpeg.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(jd, small, exifIn as CFDictionary)
_ = CGImageDestinationFinalize(jd)

guard let tiff = StackTIFF.encode(gradient, likeOriginal: jpeg as Data, context: context) else {
    print("FAIL encode returned nil"); exit(1)
}
let d = StackTIFF.describe(tiff)
check("type TIFF", d?.type == UTType.tiff.identifier, "\(String(describing: d))")
check("16 bits per sample", d?.bits == 16, "\(String(describing: d))")
check("size kept", d?.width == width && d?.height == height, "\(String(describing: d))")
check("LZW: smaller than 8 bytes a pixel", tiff.count < width * height * 8, "\(tiff.count) bytes")

// Distinct grey levels along a row, read back at 16 bits.
let source = CGImageSourceCreateWithData(tiff as CFData, nil)!
let img = CGImageSourceCreateImageAtIndex(source, 0, nil)!
var row = [UInt16](repeating: 0, count: width * 4)
let space = CGColorSpace(name: CGColorSpace.displayP3)!
let ctx = CGContext(data: &row, width: width, height: 1, bitsPerComponent: 16, bytesPerRow: width * 8, space: space,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder16Little.rawValue)!
ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
let levels = Set(stride(from: 0, to: width * 4, by: 4).map { row[$0] }).count
check("far more than 8-bit levels (> 200 distinct in a dim row)", levels > 200, "\(levels) levels")

let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
check("EXIF exposure kept", (exif[kCGImagePropertyExifExposureTime] as? Double) == 0.25, "\(exif)")
check("EXIF pixel size updated", (exif[kCGImagePropertyExifPixelXDimension] as? Int) == width, "\(exif)")
let tiffDict = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
check("LZW compression tag", (tiffDict[kCGImagePropertyTIFFCompression] as? Int) == StackTIFF.lzw, "\(tiffDict)")
check("no original: still writes", StackTIFF.encode(gradient, likeOriginal: nil, context: context) != nil)

print(failures == 0 ? "StackTIFFCheck: all passed" : "StackTIFFCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
