//
// File: DigiScope/Overlays.swift
// Description: Shared on-screen overlays: brightness histogram with blown-highlight warning,
//              and the red night mode that keeps eyes adapted to the dark.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import SwiftUI

/// Small brightness histogram (dark on the left, bright on the right).
struct HistogramView: View {
    let analysis: ExposureAnalysis

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            GeometryReader { geo in
                let bins = analysis.histogram
                let w = geo.size.width / CGFloat(max(bins.count, 1))
                Path { p in
                    for (i, value) in bins.enumerated() {
                        let h = geo.size.height * CGFloat(value)
                        p.addRect(CGRect(x: CGFloat(i) * w, y: geo.size.height - h, width: max(w - 0.5, 0.5), height: h))
                    }
                }
                .fill(Color.white.opacity(0.85))
                // The last bin turns red when highlights are blown.
                if analysis.clippedFraction > 0.002 {
                    Rectangle()
                        .fill(Color.red)
                        .frame(width: max(w, 3), height: geo.size.height)
                        .position(x: geo.size.width - max(w, 3) / 2, y: geo.size.height / 2)
                }
            }
            .frame(width: 120, height: 44)
            if analysis.clippedFraction > 0.002 {
                Text(String(format: "Blown %.1f%%", analysis.clippedFraction * 100))
                    .font(.caption2.bold())
                    .foregroundStyle(.red)
            }
        }
        .padding(6)
        .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 6))
    }
}

/// Red, semi-transparent marks over blown highlights. Same aspect as the picture underneath.
struct ClipMaskView: View {
    let mask: CGImage

    var body: some View {
        Image(decorative: mask, scale: 1)
            .resizable()
            .interpolation(.none)
            .scaledToFit()
            .allowsHitTesting(false)
    }
}

extension View {
    /// Night mode: everything shown in dim red, so eyes stay adapted to the dark.
    func nightMode(_ on: Bool) -> some View {
        overlay {
            if on {
                ZStack {
                    Color.red.blendMode(.multiply)
                    Color.black.opacity(0.35)
                }
                .ignoresSafeArea()
                .allowsHitTesting(false)
            }
        }
    }
}
