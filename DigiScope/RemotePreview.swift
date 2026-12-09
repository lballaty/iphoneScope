//
// File: DigiScope/RemotePreview.swift
// Description: Shows the camera phone's live picture on the remote phone, with grid,
//              and reports taps as picture coordinates (0...1, origin top-left).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
//

import SwiftUI

struct RemotePreview: View {
    let image: UIImage?
    let showGrid: Bool
    let loupe: Bool
    /// Blown-highlight marks for the current picture (exposure warnings).
    var clipMask: CGImage? = nil
    var onTap: (CGPoint) -> Void

    @State private var tapMark: CGPoint?

    var body: some View {
        GeometryReader { geo in
            let rect = fittedRect(in: geo.size)
            ZStack {
                Color.black
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                } else {
                    VStack(spacing: 8) {
                        ProgressView()
                        Text("Waiting for picture…").font(.caption).foregroundStyle(.secondary)
                    }
                }
                if image != nil, let clipMask {
                    Image(decorative: clipMask, scale: 1)
                        .resizable()
                        .interpolation(.none)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .allowsHitTesting(false)
                }
                if showGrid {
                    GridOverlay()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .allowsHitTesting(false)
                }
                if loupe {
                    Text("LOUPE — centre, full resolution")
                        .font(.caption.bold())
                        .padding(4)
                        .background(.black.opacity(0.6))
                        .position(x: rect.midX, y: rect.minY + 14)
                        .allowsHitTesting(false)
                }
                if let tapMark, !loupe {
                    Rectangle()
                        .stroke(Color.yellow, lineWidth: 1.5)
                        .frame(width: 50, height: 50)
                        .position(tapMark)
                        .allowsHitTesting(false)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard rect.contains(location) else { return }
                tapMark = location
                onTap(CGPoint(x: (location.x - rect.minX) / rect.width,
                              y: (location.y - rect.minY) / rect.height))
            }
            .onChange(of: loupe) { _, _ in tapMark = nil }
        }
    }

    /// Where the picture sits inside the view (aspect fit). Before the first frame, assume 3:4 portrait.
    private func fittedRect(in size: CGSize) -> CGRect {
        let picture = image?.size ?? CGSize(width: 3, height: 4)
        let scale = min(size.width / picture.width, size.height / picture.height)
        let w = picture.width * scale, h = picture.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }
}
