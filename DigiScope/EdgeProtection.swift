import CoreImage
import os

enum EdgeProtection {
    // Work in perceptual RGB so the same overshoot tolerance applies to bright and dark edges.
    // Preserve the processed channel differences while bringing excess brightness toward range.
    private static let kernel: CIColorKernel? = {
        let kernel = CIColorKernel(source: """
            kernel vec4 limitEdge(__sample adjusted, __sample low, __sample high, float strength) {
                vec3 weights = vec3(0.2126, 0.7152, 0.0722);
                float luma = dot(adjusted.rgb, weights);
                float limited = clamp(luma, low.r - 0.004, high.r + 0.004);
                float change = limited - luma;
                float weight = smoothstep(0.0, 0.016, abs(change));
                return vec4(adjusted.rgb + vec3(strength * weight * change), adjusted.a);
            }
            """)
        if kernel == nil {
            Logger(subsystem: "com.liborballaty.digiscope", category: "picture")
                .error("Edge protection unavailable: unable to compile the Core Image kernel")
        }
        return kernel
    }()

    static func limit(_ adjusted: CIImage, reference: CIImage, strength: Double) -> CIImage {
        guard strength > 0, let kernel else { return adjusted }
        let extent = adjusted.extent
        let weights = CIVector(x: 0.2126, y: 0.7152, z: 0.0722, w: 0)
        let luma = reference.cropped(to: extent).clampedToExtent()
            .applyingFilter("CILinearToSRGBToneCurve")
            .applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": weights, "inputGVector": weights, "inputBVector": weights,
            ])
        let radius = max(1, (max(extent.width, extent.height) / 1600).rounded())
        let parameters = [kCIInputRadiusKey: radius]
        let low = luma.applyingFilter("CIMorphologyMinimum", parameters: parameters)
        let high = luma.applyingFilter("CIMorphologyMaximum", parameters: parameters)
        let perceptual = adjusted.applyingFilter("CILinearToSRGBToneCurve")
        let corrected = kernel.apply(extent: extent, arguments: [perceptual, low, high, strength])
        return corrected?.applyingFilter("CISRGBToneCurveToLinear") ?? adjusted
    }
}
