//
// File: DigiScope/Review/BlownBlink.swift
// Description: Blinking blown areas ("blinkies") in Review's single-photo view (release plan J8, research R8;
//              Design/Zebras-And-Blinkies.md): the parts of the shown photo whose brightest colour channel is at or over
//              this phone's zebra level (ZebraLevel, the same test as the live exposure warnings) flash red twice a second
//              while the toggle is on. The mask is made once per photo from a copy at most 480 px wide (one pass, about
//              0.3 million pixels at most: a few milliseconds, off the main thread), never per frame; the blinking is
//              only the overlay's opacity. The share marked is logged when it is turned on and for each photo shown.
//              BlownBlink.mask is CoreGraphics only, so Tools/Metering/MeteringCheck checks it on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30
//

import CoreGraphics
import Foundation

enum BlownBlink {
    /// UserDefaults key: the toggle, remembered on this phone.
    static let key = "reviewBlinkBlown"
    /// The copy the mask is made from: at most this wide (the screen shows the photo fitted, so more adds nothing).
    static let maxWidth = 480
    /// On and off, seconds each.
    static let period = 0.5

    /// The marked share (0...1) and a red, mostly opaque mask the size of the copy, where the brightest channel is at or
    /// over ZebraLevel.threshold(level); nil mask when nothing is marked or the image cannot be read.
    static func mask(_ image: CGImage, level: Int) -> (mask: CGImage?, share: Double) {
        let scale = min(1, Double(maxWidth) / Double(max(1, image.width)))
        let w = max(1, Int((Double(image.width) * scale).rounded())), h = max(1, Int((Double(image.height) * scale).rounded()))
        let rowBytes = w * 4
        var pixels = [UInt8](repeating: 0, count: rowBytes * h)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return (nil, 0) }
        let drawn = pixels.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: rowBytes,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            ctx.interpolationQuality = .low
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard drawn else { return (nil, 0) }
        let from = UInt8(ZebraLevel.threshold(level))
        var mask = [UInt8](repeating: 0, count: rowBytes * h)
        var marked = 0
        var i = 0
        while i < pixels.count {
            if max(pixels[i], pixels[i + 1], pixels[i + 2]) >= from {
                marked += 1
                mask[i] = 230
                mask[i + 3] = 230
            }
            i += 4
        }
        let share = Double(marked) / Double(w * h)
        guard marked > 0, let provider = CGDataProvider(data: Data(mask) as CFData) else { return (nil, share) }
        let image = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes, space: space,
                            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        return (image, share)
    }

    /// Shown (on) at time `t` (seconds): on for `period`, off for `period`.
    static func shown(at t: Double) -> Bool { Int((t / period).rounded(.down)) % 2 == 0 }
}
