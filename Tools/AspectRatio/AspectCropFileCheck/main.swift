//
// File: Tools/AspectRatio/AspectCropFileCheck/main.swift
// Description: Checks the aspect-ratio crop on real photo files (DigiScope/PhotoTools.swift `cropped`, with the app's
//              rules in AspectRatio.swift and the setup-record stamp in CaptureGeo.swift / SetupRecord.swift) on a Mac:
//              a drawn 3024x4032 HEIC and JPEG carrying EXIF (camera, date, exposure), GPS and orientation are cropped
//              to 16:9, 1:1, 3:2 and an Eyepiece square; each result keeps its file type, has the size asked for
//              (EXIF pixel sizes too), keeps the EXIF and GPS values, shows the right part of the picture (a marked
//              square lands where the crop puts it), and takes the setup record (aspectRatio, cropRect, cropSource)
//              written after the crop, read back from the file. A photo whose orientation turns it upright is cropped
//              in its upright pixels. A crop outside the photo is refused (nil), never a wrong picture. Exit 1 on any
//              failure.
//              Build: xcrun swiftc -o /tmp/AspectCropFileCheck Tools/AspectRatio/AspectCropFileCheck/main.swift \
//                     DigiScope/AspectRatio.swift DigiScope/PhotoTools.swift DigiScope/PictureFilter.swift \
//                     DigiScope/HazeFilter.swift DigiScope/EdgeProtection.swift DigiScope/CaptureGeo.swift \
//                     DigiScope/SetupRecord.swift DigiScope/PhotoNamePattern.swift DigiScope/ImageMotionMeter.swift \
//                     DigiScope/DiagnosticsText.swift
//              (run by Tools/run-mac-checks.sh)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
// Created: 2026-12-30
//

import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

let context = CIContext()
let W = 3024, H = 4032
/// The marked square: red, 400 px, top left at (2300, 300) in the upright picture; the rest mid grey.
let mark = (x: 2300, y: 300, side: 400)

/// An upright W x H picture (or stored turned a quarter with orientation 6 when `turned`), with EXIF and GPS.
func makePhoto(_ type: UTType, turned: Bool = false) -> Data {
    let (pw, ph) = turned ? (H, W) : (W, H)
    let space = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(data: nil, width: pw, height: ph, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.setFillColor(CGColor(red: 0.5, green: 0.5, blue: 0.5, alpha: 1))
    ctx.fill(CGRect(x: 0, y: 0, width: pw, height: ph))
    ctx.setFillColor(CGColor(red: 1, green: 0, blue: 0, alpha: 1))
    if turned {
        // Stored landscape; orientation 6 turns it a quarter clockwise to show. Upright (ux, uy) is stored at
        // (uy, pw - ... ): stored x = upright y, stored y (from the top) = W - upright x - size.
        let sx = mark.y, syTop = W - mark.x - mark.side
        ctx.fill(CGRect(x: sx, y: ph - syTop - mark.side, width: mark.side, height: mark.side))
    } else {
        ctx.fill(CGRect(x: mark.x, y: ph - mark.y - mark.side, width: mark.side, height: mark.side))
    }
    let image = ctx.makeImage()!
    let out = NSMutableData()
    let dest = CGImageDestinationCreateWithData(out, type.identifier as CFString, 1, nil)!
    let props: [CFString: Any] = [
        kCGImagePropertyOrientation: turned ? 6 : 1,
        kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFMake: "Apple", kCGImagePropertyTIFFModel: "iPhone 13",
                                         kCGImagePropertyTIFFOrientation: turned ? 6 : 1],
        kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2026:12:30 10:11:12",
                                         kCGImagePropertyExifExposureTime: 0.004, kCGImagePropertyExifISOSpeedRatings: [64],
                                         kCGImagePropertyExifPixelXDimension: pw, kCGImagePropertyExifPixelYDimension: ph],
        kCGImagePropertyGPSDictionary: [kCGImagePropertyGPSLatitude: 50.0875, kCGImagePropertyGPSLatitudeRef: "N",
                                        kCGImagePropertyGPSLongitude: 14.4214, kCGImagePropertyGPSLongitudeRef: "E"],
        kCGImageDestinationLossyCompressionQuality: 0.95,
    ]
    CGImageDestinationAddImage(dest, image, props as CFDictionary)
    CGImageDestinationFinalize(dest)
    return out as Data
}

func props(_ data: Data) -> [CFString: Any] {
    guard let s = CGImageSourceCreateWithData(data as CFData, nil),
          let p = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any] else { return [:] }
    return p
}
func typeOf(_ data: Data) -> String { CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceGetType($0) as String? } ?? "?" }
/// Upright size, as the app reads it (orientation applied).
func uprightSize(_ data: Data) -> (Int, Int) {
    let p = props(data)
    let w = p[kCGImagePropertyPixelWidth] as? Int ?? 0, h = p[kCGImagePropertyPixelHeight] as? Int ?? 0
    return (p[kCGImagePropertyOrientation] as? Int ?? 1) >= 5 ? (h, w) : (w, h)
}
/// Red share at an upright point (x, y from the top left) of a photo.
func isRed(_ data: Data, _ x: Int, _ y: Int) -> Bool {
    guard let img = PhotoTools.uprightImage(data) else { return false }
    var px = [UInt8](repeating: 0, count: 4)
    let e = img.extent
    context.render(img, toBitmap: &px, rowBytes: 4, bounds: CGRect(x: CGFloat(x), y: e.height - CGFloat(y) - 1, width: 1, height: 1),
                   format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    return px[0] > 180 && px[1] < 80 && px[2] < 80
}

for (type, name) in [(UTType.heic, "HEIC"), (UTType.jpeg, "JPEG")] {
    let photo = makePhoto(type)
    check("\(name): test photo made", uprightSize(photo) == (W, H) && isRed(photo, mark.x + 200, mark.y + 200), "\(uprightSize(photo))")
    for ratio in [AspectRatio.sixteenNine, .square, .threeTwo] {
        var crop = AspectCrop.centred(ratio, frameAspect: 0.75)
        crop.captureAngle = 90
        let rect = crop.photoRect(width: W, height: H)
        guard let out = PhotoTools.cropped(photo, to: rect, context: context) else {
            check("\(name) \(ratio.rawValue): cropped", false, "nil"); continue
        }
        let p = props(out)
        let exif = p[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
        let tiff = p[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
        let gps = p[kCGImagePropertyGPSDictionary] as? [CFString: Any] ?? [:]
        check("\(name) \(ratio.rawValue): same file type", typeOf(out) == typeOf(photo), typeOf(out))
        check("\(name) \(ratio.rawValue): size \(rect.width)x\(rect.height)", uprightSize(out) == (rect.width, rect.height), "\(uprightSize(out))")
        check("\(name) \(ratio.rawValue): EXIF pixel sizes follow the crop",
              exif[kCGImagePropertyExifPixelXDimension] as? Int == rect.width && exif[kCGImagePropertyExifPixelYDimension] as? Int == rect.height,
              "\(exif[kCGImagePropertyExifPixelXDimension] ?? "-") x \(exif[kCGImagePropertyExifPixelYDimension] ?? "-")")
        check("\(name) \(ratio.rawValue): EXIF date and exposure kept", exif[kCGImagePropertyExifDateTimeOriginal] as? String == "2026:12:30 10:11:12"
              && abs((exif[kCGImagePropertyExifExposureTime] as? Double ?? 0) - 0.004) < 1e-6)
        check("\(name) \(ratio.rawValue): camera kept", tiff[kCGImagePropertyTIFFModel] as? String == "iPhone 13")
        check("\(name) \(ratio.rawValue): GPS kept", abs((gps[kCGImagePropertyGPSLatitude] as? Double ?? 0) - 50.0875) < 1e-4
              && gps[kCGImagePropertyGPSLongitudeRef] as? String == "E")
        // The marked square moves by the crop's offset (16:9 and 3:2 cut the sides, 1:1 the top and bottom).
        let mx = mark.x + 200 - rect.x, my = mark.y + 200 - rect.y
        let inside = mx >= 0 && my >= 0 && mx < rect.width && my < rect.height
        check("\(name) \(ratio.rawValue): the right part of the picture", !inside || isRed(out, mx, my), "mark at \(mx),\(my)")
    }
    // Eyepiece square around a circle centred on the mark: the mark lands in the square's middle.
    let cx = Double(mark.x + 200) / Double(W), cy = Double(mark.y + 200) / Double(H)
    let e = AspectCrop.eyepiece(centreX: cx, centreY: cy, radius: 0.1, frameAspect: 0.75)
    let er = e.photoRect(width: W, height: H)
    if let out = PhotoTools.cropped(photo, to: er, context: context) {
        let (w, h) = uprightSize(out)
        check("\(name) eyepiece: square \(er.width) px", w == h && w == er.width, "\(w)x\(h)")
        check("\(name) eyepiece: the circle's centre in the middle", isRed(out, w / 2, h / 2))
        // The record written after the crop reads back from the file, with the location kept.
        var record = SetupRecord()
        record.mode = .single
        record.aspectRatio = e.ratio.recordName
        record.cropRect = AspectCrop.rectText(er)
        record.cropSource = e.source
        let stamped = CaptureStamp.stamped(out, setup: record, geo: nil)
        if let bytes = stamped.data {
            let back = SetupRecord.readFields(from: bytes).fields
            check("\(name) eyepiece: setup record in the cropped file", back["aspectRatio"] == "Eyepiece square"
                  && back["cropRect"] == AspectCrop.rectText(er) && back["cropSource"] == "ring", "\(back.filter { $0.key.hasPrefix("a") || $0.key.hasPrefix("c") })")
            check("\(name) eyepiece: GPS still there after the record", CaptureStamp.readGPS(from: bytes) != nil)
            check("\(name) eyepiece: size unchanged by the record", uprightSize(bytes) == (w, h))
        } else { check("\(name) eyepiece: stamped", false, stamped.problem ?? "nil") }
    } else { check("\(name) eyepiece: cropped", false, "nil") }
    check("\(name): a crop outside the photo is refused", PhotoTools.cropped(photo, to: (W - 10, 0, 100, 100), context: context) == nil)
}

// Stored sideways with orientation 6 (as the camera writes some photos): cropped in its upright pixels.
let turned = makePhoto(.heic, turned: true)
check("turned photo reads upright \(W)x\(H) with the mark in place", uprightSize(turned) == (W, H) && isRed(turned, mark.x + 200, mark.y + 200),
      "\(uprightSize(turned))")
var c169 = AspectCrop.centred(.sixteenNine, frameAspect: 0.75)
c169.captureAngle = 90
let tr = c169.photoRect(width: W, height: H)
if let out = PhotoTools.cropped(turned, to: tr, context: context) {
    check("turned photo cropped upright: \(tr.width)x\(tr.height), orientation 1", uprightSize(out) == (tr.width, tr.height)
          && (props(out)[kCGImagePropertyOrientation] as? Int ?? 1) == 1, "\(uprightSize(out))")
    check("turned photo: the mark where the crop puts it", isRed(out, mark.x + 200 - tr.x, mark.y + 200 - tr.y))
} else { check("turned photo cropped", false, "nil") }

print(failures == 0 ? "AspectCropFileCheck: all passed" : "AspectCropFileCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
