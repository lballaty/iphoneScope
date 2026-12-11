//
// File: DigiScope/RemotePreview.swift
// Description: Shows the camera phone's live picture on the remote phone, with grid,
//              and reports taps as picture coordinates (0...1, origin top-left). In loupe mode the
//              picture is the camera's unscaled crop of the chosen area: drag moves the area,
//              double-tap centres it, a tap focuses, and a mini-map shows where it is.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): taps logged (acted or ignored outside the picture); picture marker for UI tests
//

import SwiftUI

struct RemotePreview: View {
    let image: UIImage?
    let showGrid: Bool
    /// The loupe's area while the loupe is on; nil when off.
    let loupeArea: LoupeArea?
    /// Blown-highlight marks for the current picture (exposure warnings).
    var clipMask: CGImage? = nil
    /// Focus peaking's marks for the current picture (computed on this phone; RemotePeaking).
    var peakMarks: CGImage? = nil
    /// Space kept free at the bottom (full-screen buttons) for the mini-map.
    var bottomInset: CGFloat = 8
    /// Loupe drag since the last call, as a fraction of the shown picture's size.
    var onMoveLoupe: (CGSize) -> Void = { _ in }
    var onLoupeDragEnded: () -> Void = {}
    var onCentreLoupe: () -> Void = {}
    /// A tap on the picture (0...1 of what is shown; in loupe mode, of the magnified area).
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
                if image != nil, let peakMarks {
                    Image(decorative: peakMarks, scale: 1)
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
                if let loupeArea {
                    LoupeTouchSurface(
                        onDrag: { delta in
                            tapMark = nil
                            onMoveLoupe(CGSize(width: delta.width / rect.width, height: delta.height / rect.height))
                        },
                        onDragEnded: onLoupeDragEnded,
                        onDoubleTap: {
                            tapMark = nil
                            onCentreLoupe()
                        },
                        onTap: { location in
                            tapMark = CGPoint(x: rect.minX + location.x, y: rect.minY + location.y)
                            onTap(CGPoint(x: location.x / rect.width, y: location.y / rect.height))
                        })
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                    Text("LOUPE 4×")
                        .font(.caption.bold())
                        .padding(4)
                        .background(.black.opacity(0.6))
                        .position(x: rect.midX, y: rect.minY + 14)
                        .allowsHitTesting(false)
                    LoupeMiniMap(area: loupeArea, width: Self.miniMapWidth)
                        .position(x: rect.minX + 8 + Self.miniMapWidth / 2,
                                  y: min(rect.maxY, geo.size.height - bottomInset) - 8 - Self.miniMapWidth * 2 / 3)
                }
                if let tapMark {
                    Rectangle()
                        .stroke(Color.yellow, lineWidth: 1.5)
                        .frame(width: 50, height: 50)
                        .position(tapMark)
                        .allowsHitTesting(false)
                }
            }
            .uiTestPictureMarker(rect)
            .contentShape(Rectangle())
            .onTapGesture { location in
                // In loupe mode taps are handled by the loupe's touch surface.
                // Touch log: every tap here, and whether it acted (only on the visible picture).
                let acts = loupeArea == nil && rect.contains(location)
                CaptureDiagnostics.mark(String(format: "touch: remote picture area tap at %.0f,%.0f pt (picture %.0f,%.0f %.0fx%.0f): %@",
                                               location.x, location.y, rect.minX, rect.minY, rect.width, rect.height,
                                               acts ? "focus there" : (loupeArea != nil ? "ignored (loupe surface handles taps)" : "ignored (outside the picture)")))
                guard acts else { return }
                tapMark = location
                onTap(CGPoint(x: (location.x - rect.minX) / rect.width,
                              y: (location.y - rect.minY) / rect.height))
            }
            .onChange(of: loupeArea == nil) { _, _ in tapMark = nil }
        }
    }

    private static var miniMapWidth: CGFloat { DeviceKind.isPad ? 72 : 45 }

    /// Where the picture sits inside the view (aspect fit). Before the first frame, assume 3:4 portrait.
    private func fittedRect(in size: CGSize) -> CGRect {
        let picture = image?.size ?? CGSize(width: 3, height: 4)
        let scale = min(size.width / picture.width, size.height / picture.height)
        let w = picture.width * scale, h = picture.height * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }
}
