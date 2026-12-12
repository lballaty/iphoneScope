//
// File: DigiScope/PictureFilter.swift
// Description: Picture adjustments applied to saved photos and, optionally, the live view:
//              haze reduction (HazeFilter), shadows, highlights, contrast and detail
//              (light noise reduction followed by luminance-only sharpening).
//              Core Image only, so it can be tested on a Mac.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-7fdc9f)
// Created: 2026-12-10
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): logText for the per-shot adjustment log
//

import CoreImage

/// Slider values as shown in the Colour tab's Picture view (whole steps).
struct PictureSettings: Codable, Equatable {
    var haze: HazeLevel = .off
    /// Sharpening with matching noise reduction, 0...10.
    var detail: Int = 0
    /// -5...+5.
    var contrast: Int = 0
    /// Brightens dark areas, 0...10.
    var shadows: Int = 0
    /// Pulls back bright areas, 0...10.
    var highlights: Int = 0
    /// An absent value preserves the rendering of older presets and remote messages.
    var edgeProtection: Int? = nil

    static let detailRange = 0...10
    static let contrastRange = -5...5
    static let shadowsRange = 0...10
    static let highlightsRange = 0...10
    static let edgeProtectionRange = 0...10

    var edgeProtectionStrength: Int {
        min(max(edgeProtection ?? 0, Self.edgeProtectionRange.lowerBound), Self.edgeProtectionRange.upperBound)
    }

    var isNeutral: Bool {
        // Edge protection limits other adjustments and has no effect on a neutral photo.
        haze == .off && detail == 0 && contrast == 0 && shadows == 0 && highlights == 0
    }

    /// For the diagnostics log: which adjustments a shot was taken and saved with.
    var logText: String {
        let tone = "haze \(haze.rawValue), detail \(detail), contrast \(contrast), shadows \(shadows), highlights \(highlights)"
        return edgeProtectionStrength == 0 ? tone : "\(tone), edge protection \(edgeProtectionStrength)"
    }

    /// Values clamped to their ranges.
    var clamped: PictureSettings {
        var s = self
        s.detail = min(max(detail, Self.detailRange.lowerBound), Self.detailRange.upperBound)
        s.contrast = min(max(contrast, Self.contrastRange.lowerBound), Self.contrastRange.upperBound)
        s.shadows = min(max(shadows, Self.shadowsRange.lowerBound), Self.shadowsRange.upperBound)
        s.highlights = min(max(highlights, Self.highlightsRange.lowerBound), Self.highlightsRange.upperBound)
        s.edgeProtection = edgeProtectionStrength == 0 ? nil : edgeProtectionStrength
        return s
    }
}

enum PictureFilter {
    /// Long side, in pixels, of a full-size photo; sharpening radius is scaled from it so a
    /// small live-view frame and the full photo look alike when both fill the screen.
    private static let referenceLongSide: CGFloat = 4032

    /// Returns the image with all adjustments applied; unchanged when settings are neutral.
    static func apply(_ image: CIImage, settings: PictureSettings, context: CIContext,
                      hazeBlack: HazeFilter.BlackLevels? = nil) -> CIImage {
        let s = settings.clamped
        guard !s.isNeutral else { return image }
        let extent = image.extent
        let protection = Double(s.edgeProtectionStrength) / Double(PictureSettings.edgeProtectionRange.upperBound)
        var out = HazeFilter.apply(image, level: s.haze, context: context, black: hazeBlack,
                                   edgeProtection: protection)

        if s.shadows != 0 || s.highlights != 0 {
            // Radius 0 = global tone mapping: no halos, and identical on the live view and the photo.
            out = out.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputShadowAmount": Double(s.shadows) / 10 * 0.8,
                "inputHighlightAmount": 1 - Double(s.highlights) / 10 * 0.7,
                kCIInputRadiusKey: 0,
            ])
        }

        if s.contrast != 0 {
            // Linear stretch around mid-grey in gamma-encoded (perceptual) space. Done in linear
            // light it was far too strong: +5 crushed the darkest tenth to black.
            let gain = 1 + CGFloat(s.contrast) * 0.05
            let bias = (1 - gain) * 0.5
            out = out.applyingFilter("CILinearToSRGBToneCurve")
                .applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: gain, y: 0, z: 0, w: 0),
                    "inputGVector": CIVector(x: 0, y: gain, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: gain, w: 0),
                    "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
                    "inputBiasVector": CIVector(x: bias, y: bias, z: bias, w: 0),
                ])
                .applyingFilter("CIColorClamp")
                .applyingFilter("CISRGBToneCurveToLinear")
        }

        if s.detail > 0 {
            let amount = Double(s.detail) / 10
            let scale = max(extent.width, extent.height) / referenceLongSide
            let denoised = out.clampedToExtent()
                .applyingFilter("CINoiseReduction", parameters: [
                    "inputNoiseLevel": 0.01 + 0.015 * amount,
                    kCIInputSharpnessKey: 0,
                ])
            // Radius tuned on real digiscoped photos (2x zoom, 12 MP), whose blur spans several pixels.
            let sharpened = denoised.applyingFilter("CISharpenLuminance", parameters: [
                    kCIInputSharpnessKey: 1.0 * amount,
                    kCIInputRadiusKey: max(0.75, 3.5 * scale),
                ])
                .cropped(to: extent)
            out = EdgeProtection.limit(sharpened, reference: denoised, strength: protection)
        }
        return out
    }
}
