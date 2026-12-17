//
// File: DigiScope/Review/PhotoEditPipeline.swift
// Description: The review module's non-destructive edits as one Core Image pipeline: colour fringe
//              (lateral chromatic aberration), scope vignette correction, noise reduction, exposure,
//              white balance, haze, straighten, crop, sharpening. The edits are a small Codable value;
//              PhotoKit stores it as the asset's adjustment data, so Photos shows the edit, can revert it,
//              and the app can reopen it from the original (ReviewPhotoLibrary.swift).
//              Core Image only (plus HazeFilter.swift), so it is tested on a Mac:
//              Tools/ReviewMeasurements/EditPipelineCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-b6review, 2026-12-14-worker-b6review-01)
// Created: 2026-12-14
//

import CoreGraphics
import CoreImage
import Foundation

/// One photo's edits. Every field's neutral value leaves the photo unchanged.
struct PhotoEdits: Codable, Equatable {
    /// PhotoKit adjustment-data format; a different identifier or version is not reopened as editable.
    static let formatIdentifier = "com.liborballaty.digiscope.review-edit"
    static let formatVersion = "1"

    /// Crop in the straightened picture, as fractions of its width and height, origin top left.
    var crop = CropRect.full
    /// Straighten, degrees, -45...45; positive turns the picture anticlockwise. Fills the frame (no corners).
    var straightenDegrees = 0.0
    /// Exposure, EV, -3...3.
    var exposureEV = 0.0
    /// White balance shift in kelvin, -3000...3000 (positive = warmer), and tint, -100...100 (positive = more magenta).
    var temperatureShift = 0.0
    var tint = 0.0
    /// Scope vignette correction, 0...1: the corners are brightened by 1 + amount, the centre is unchanged,
    /// rising with the square of the distance from the centre.
    var vignetteCorrection = 0.0
    /// Lateral colour fringe, per mille of the half-diagonal, -10...10: red is scaled by (1 - f) and blue
    /// by (1 + f) about the centre, which undoes red spread outward and blue inward by f.
    var colourFringe = 0.0
    /// Sharpening, 0...2 (unsharp mask intensity, radius 2 px).
    var sharpening = 0.0
    /// Noise reduction, 0...0.2 (Core Image noise level; edges above it are kept). Its own sharpening is off:
    /// measured 2026-12-14, sharpness 0.4 cancelled the smoothing (noise 0.030 -> 0.029 at level 0.05).
    /// Sharpening is the separate `sharpening` edit.
    var noiseReduction = 0.0
    /// Haze, as the camera's own haze filter.
    var haze = HazeLevel.off

    struct CropRect: Codable, Equatable {
        var x = 0.0, y = 0.0, width = 1.0, height = 1.0
        static let full = CropRect()
        var isFull: Bool { self == .full }
        /// Clamped into 0...1 with at least 5 % per side.
        var clamped: CropRect {
            let w = min(max(width, 0.05), 1), h = min(max(height, 0.05), 1)
            return CropRect(x: min(max(x, 0), 1 - w), y: min(max(y, 0), 1 - h), width: w, height: h)
        }
    }

    static let none = PhotoEdits()
    var isNeutral: Bool { self == .none }

    /// Short text for the log: only the fields that differ from neutral, with their values.
    var summary: String {
        var parts: [String] = []
        func f(_ v: Double) -> String { String(format: "%.3g", v) }
        if !crop.isFull { parts.append("crop \(f(crop.x)),\(f(crop.y)) \(f(crop.width))x\(f(crop.height))") }
        if straightenDegrees != 0 { parts.append("straighten \(f(straightenDegrees))°") }
        if exposureEV != 0 { parts.append("exposure \(f(exposureEV)) EV") }
        if temperatureShift != 0 || tint != 0 { parts.append("white balance \(f(temperatureShift)) K tint \(f(tint))") }
        if vignetteCorrection != 0 { parts.append("vignette \(f(vignetteCorrection))") }
        if colourFringe != 0 { parts.append("fringe \(f(colourFringe))‰") }
        if sharpening != 0 { parts.append("sharpen \(f(sharpening))") }
        if noiseReduction != 0 { parts.append("noise \(f(noiseReduction))") }
        if haze != .off { parts.append("haze \(haze.rawValue)") }
        return parts.isEmpty ? "no edits" : parts.joined(separator: ", ")
    }

    func encoded() throws -> Data { try JSONEncoder().encode(self) }
    static func decoded(from data: Data) throws -> PhotoEdits { try JSONDecoder().decode(PhotoEdits.self, from: data) }
}

enum PhotoEditPipeline {
    /// Applies the edits to an upright image. Optical corrections first (they refer to the lens centre),
    /// then tone and colour, then geometry, then sharpening at the output size.
    static func apply(_ edits: PhotoEdits, to input: CIImage, context: CIContext) -> CIImage {
        let original = input.extent
        var image = input
        if edits.colourFringe != 0 { image = correctFringe(image, perMille: edits.colourFringe, in: original) }
        if edits.vignetteCorrection != 0 { image = correctVignette(image, amount: edits.vignetteCorrection, in: original) }
        if edits.noiseReduction > 0 {
            image = image.applyingFilter("CINoiseReduction", parameters: [
                "inputNoiseLevel": edits.noiseReduction, "inputSharpness": 0.0,
            ]).cropped(to: original)
        }
        if edits.exposureEV != 0 { image = image.applyingFilter("CIExposureAdjust", parameters: [kCIInputEVKey: edits.exposureEV]) }
        if edits.temperatureShift != 0 || edits.tint != 0 {
            // Moves what looked neutral at 6500 K towards the chosen shift (positive = warmer picture).
            image = image.applyingFilter("CITemperatureAndTint", parameters: [
                "inputNeutral": CIVector(x: 6500, y: 0),
                "inputTargetNeutral": CIVector(x: 6500 - edits.temperatureShift, y: -edits.tint),
            ])
        }
        if edits.haze != .off { image = HazeFilter.apply(image.cropped(to: original), level: edits.haze, context: context) }
        if edits.straightenDegrees != 0 {
            image = image.cropped(to: original)
                .applyingFilter("CIStraightenFilter", parameters: [kCIInputAngleKey: edits.straightenDegrees * .pi / 180])
                .cropped(to: original)
        }
        image = image.cropped(to: original)
        if !edits.crop.isFull {
            let c = edits.crop.clamped
            // Top-left fractions -> Core Image's bottom-left coordinates.
            let rect = CGRect(x: original.minX + c.x * original.width,
                              y: original.minY + (1 - c.y - c.height) * original.height,
                              width: c.width * original.width, height: c.height * original.height).integral
            image = image.cropped(to: rect)
                .transformed(by: CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
        }
        if edits.sharpening > 0 {
            let extent = image.extent
            image = image.clampedToExtent()
                .applyingFilter("CIUnsharpMask", parameters: [kCIInputRadiusKey: 2.0, kCIInputIntensityKey: edits.sharpening])
                .cropped(to: extent)
        }
        return image
    }

    /// Scales red by (1 - f) and blue by (1 + f) about the centre; green stays.
    static func correctFringe(_ image: CIImage, perMille: Double, in extent: CGRect) -> CIImage {
        let f = perMille / 1000
        let centre = CGPoint(x: extent.midX, y: extent.midY)
        func channel(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat) -> CIImage {
            image.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: r, y: 0, z: 0, w: 0),
                "inputGVector": CIVector(x: 0, y: g, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: b, w: 0),
                "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            ])
        }
        func scaled(_ c: CIImage, _ s: Double) -> CIImage {
            c.clampedToExtent().transformed(by: CGAffineTransform(translationX: centre.x, y: centre.y)
                .scaledBy(x: s, y: s).translatedBy(x: -centre.x, y: -centre.y)).cropped(to: extent)
        }
        let red = scaled(channel(1, 0, 0), 1 - f)
        let green = channel(0, 1, 0).cropped(to: extent)
        let blue = scaled(channel(0, 0, 1), 1 + f)
        let alpha = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 1)).cropped(to: extent)
        return red.applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: green])
            .applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: blue])
            .applyingFilter("CIAdditionCompositing", parameters: [kCIInputBackgroundImageKey: alpha])
            .cropped(to: extent)
    }

    /// Multiplies by 1 + amount * (r / R)^2, where R is the half-diagonal: the centre is unchanged, the corners
    /// gain 1 + amount. Built from Core Image's built-in filters only (no custom kernel).
    static func correctVignette(_ image: CIImage, amount: Double, in extent: CGRect) -> CIImage {
        let centre = CIVector(x: extent.midX, y: extent.midY)
        let radius = hypot(extent.width, extent.height) / 2
        // (r / R) from a linear radial ramp, squared by multiplying it with itself.
        let ramp = CIFilter(name: "CIRadialGradient", parameters: [
            "inputCenter": centre, "inputRadius0": 0.0, "inputRadius1": radius,
            "inputColor0": CIColor(red: 0, green: 0, blue: 0), "inputColor1": CIColor(red: 1, green: 1, blue: 1),
        ])!.outputImage!.cropped(to: extent)
        let squared = ramp.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: ramp])
        // gain = 1 + amount * squared
        let gain = squared.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: amount, y: 0, z: 0, w: 0),
            "inputGVector": CIVector(x: 0, y: amount, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: amount, w: 0),
            "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
            "inputBiasVector": CIVector(x: 1, y: 1, z: 1, w: 1),
        ])
        return image.applyingFilter("CIMultiplyCompositing", parameters: [kCIInputBackgroundImageKey: gain]).cropped(to: extent)
    }
}
