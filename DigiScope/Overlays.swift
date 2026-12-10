//
// File: DigiScope/Overlays.swift
// Description: Shared on-screen overlays: brightness histogram with blown-highlight warning,
//              the red night mode that keeps eyes adapted to the dark, and the status row at the
//              top left of the live picture (shake dot, Enhanced/Original chip, Repeat progress).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-10 by Claude Opus 5.5 (iphonescope lead-7fdc9f): shake dot, REC and ARMED labels in the status row; Repeat progress line
//

import SwiftUI

/// Top-left row over the live picture, the same on the camera and the remote phone.
struct PictureStatusRow: View {
    let state: RemoteState
    @Binding var enhanced: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                ShakeDot(level: state.shake)
                if state.isRecording {
                    RecordingLabel(seconds: state.recordingSeconds)
                }
                if state.isArmed {
                    Text("ARMED")
                        .font(.caption.bold())
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .foregroundStyle(.black)
                        .background(Color.yellow, in: Capsule())
                        .accessibilityLabel("Motion trigger armed")
                }
                if !state.picture.isNeutral {
                    EnhancedViewChip(enhanced: $enhanced)
                }
            }
            // Own line: "Repeat 3 of 30 · next 0:07 · 82%" doesn't fit beside the chips at 320 pt.
            if let text = state.repeatStatusText {
                RepeatLabel(text: text)
            }
        }
    }
}

/// Blue "Repeat 3 of 30 · next 0:07 · 82%" while a Repeat run is going.
struct RepeatLabel: View {
    let text: String

    var body: some View {
        Label(text, systemImage: "repeat")
            .font(.caption.bold().monospacedDigit())
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(.white)
            .background(Color.blue, in: Capsule())
    }
}

/// Red "REC 0:12" while a video is recording.
struct RecordingLabel: View {
    let seconds: Int

    var body: some View {
        Text(String(format: "● REC %d:%02d", seconds / 60, seconds % 60))
            .font(.caption.bold().monospacedDigit())
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 8).padding(.vertical, 5)
            .foregroundStyle(.white)
            .background(Color.red, in: Capsule())
            .accessibilityLabel("Recording, \(seconds / 60) minutes \(seconds % 60) seconds")
    }
}

/// Shake meter: green = still, amber = settling, red = shaking.
struct ShakeDot: View {
    let level: ShakeLevel

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 14, height: 14)
            .overlay(Circle().stroke(.black.opacity(0.6), lineWidth: 1))
            .padding(6)
            .background(.black.opacity(0.45), in: Circle())
            .accessibilityElement()
            .accessibilityLabel("Steadiness")
            .accessibilityValue(label)
    }

    private var color: Color {
        switch level {
        case .still: return .green
        case .settling: return .orange
        case .shaking: return .red
        }
    }

    private var label: String {
        switch level {
        case .still: return "Still"
        case .settling: return "Settling"
        case .shaking: return "Shaking"
        }
    }
}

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
