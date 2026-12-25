//
// File: Tools/AstroMeasurements/SyntheticFocusImage.swift
// Description: Software Gaussian blur for the synthetic grayscale focus checks.
// Author: Libor Ballaty, with Codex (iphonescope worker-b3rawcheck)
// Created: 2026-12-12
//

import Foundation

/// Separable Gaussian convolution with clamped edges, independent of the Mac's rendering backend.
func syntheticFocusBlur(_ image: [Float], width: Int, height: Int, sigma: Double) -> [Float] {
    guard sigma > 0.05 else { return image }
    let radius = Int(ceil(3 * sigma))
    let weights = (-radius...radius).map { offset in
        let distance = Double(offset) / sigma
        return Float(exp(-0.5 * distance * distance))
    }
    let sum = weights.reduce(0, +)
    let kernel = weights.map { $0 / sum }
    var across = image
    var blurred = image
    for y in 0..<height {
        let row = y * width
        for x in 0..<width {
            var value: Float = 0
            for i in kernel.indices {
                value += kernel[i] * image[row + min(width - 1, max(0, x + i - radius))]
            }
            across[row + x] = value
        }
    }
    for y in 0..<height {
        for x in 0..<width {
            var value: Float = 0
            for i in kernel.indices {
                value += kernel[i] * across[min(height - 1, max(0, y + i - radius)) * width + x]
            }
            blurred[y * width + x] = value
        }
    }
    return blurred
}
