//
// File: DigiScope/RemotePreview.swift
// Description: Shows the camera phone's live picture on the remote phone, with grid,
//              and reports taps as picture coordinates (0...1, origin top-left). In loupe mode the
//              picture is the camera's unscaled crop of the chosen area: drag moves the area,
//              double-tap centres it, a tap focuses, and a mini-map shows where it is.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-364b67)
// Created: 2026-12-09
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): taps outside the photo ignored and logged; layout and loupe-box log checks
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): loupe frame and "Loupe 4×" label
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix): loupe label left out when the photo is too narrow for it
//

import SwiftUI

struct RemotePreview: View {
    let image: UIImage?
    let showGrid: Bool
    /// The loupe's area while the loupe is on; nil when off.
    let loupeArea: LoupeArea?
    /// The chosen aim survives toggling the loupe and connecting to a centre-only camera.
    let savedLoupeArea: LoupeArea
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
    /// What the screen's layout is (tab, full screen, panel, screen): with the photo's place, one
    /// always-on log line whenever any of it changes (LayoutLog).
    var layoutContext: [String] = []

    @State private var tapMark: CGPoint?

    var body: some View {
        GeometryReader { geo in
            // Both the portrait stream and its loupe crop cover the same normalized 3:4 region.
            // A rounded JPEG size must not move that region or its hit targets.
            let rect = LoupeView.pictureRect(in: geo.size)
            // Device tests: a tap anywhere on this view (0...1 of it), margins included, as a finger.
            let _ = ControlProbe.handler("Screen tap") { (p: CGPoint) in
                let point = CGPoint(x: p.x * geo.size.width, y: p.y * geo.size.height)
                if loupeArea != nil, rect.contains(point) {
                    onTap(CGPoint(x: (point.x - rect.minX) / rect.width, y: (point.y - rect.minY) / rect.height))
                } else {
                    screenTap(point, rect: rect)
                }
            }
            // Where the photo sits in that space (0...1), so the test taps only real margins.
            let _ = ControlProbe.binding("Photo in screen", Binding(get: {
                CameraScreen.unitRect(rect, in: geo.size)
            }, set: { (_: CGRect) in }))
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
                    // No "LOUPE" banner over the photo: the magnifier button shows it is on (operator 23:34). A frame
                    // round the photo and a small "Loupe 4×" over the box instead (on-scope test 2026-12-25: the
                    // enlarged picture was taken for the whole one).
                    LoupeFrame()
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                    LoupeMiniMap(area: loupeArea, width: Self.miniMapWidth, phone: "remote",
                                 showsLabel: LoupeMiniMap.labelFits(photoWidth: rect.width, mapWidth: Self.miniMapWidth, inset: 8))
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
            .onTapGesture { location in screenTap(location, rect: rect) }
            .onChange(of: loupeArea == nil) { _, _ in tapMark = nil }
            // Always-on layout and loupe checks (see LayoutLog in Loupe.swift).
            .onChange(of: layoutContext + [Self.rectKey(rect.offsetBy(dx: geo.frame(in: .global).minX,
                                                                      dy: geo.frame(in: .global).minY))],
                      initial: true) { old, new in
                let photo = rect.offsetBy(dx: geo.frame(in: .global).minX, dy: geo.frame(in: .global).minY)
                let changes = zip(old, new).filter { $0 != $1 }.map { "\($0.0) → \($0.1)" }
                LayoutLog.changed(phone: "remote", reason: changes.isEmpty ? "first layout" : changes.joined(separator: ", "),
                                  context: layoutContext, photo: photo,
                                  loupeOn: loupeArea != nil, area: savedLoupeArea)
                checkLoupeBox(rect: rect, geo: geo)
            }
            .onChange(of: loupeArea) { _, _ in checkLoupeBox(rect: rect, geo: geo) }
        }
    }

    private static var miniMapWidth: CGFloat { DeviceKind.isPad ? LoupeMiniMap.padWidth : LoupeMiniMap.phoneWidth }

    /// A tap on this view outside the loupe's touch surface. Only the photo takes taps: outside it a
    /// tap does nothing and is logged as ignored (operator 2026-12-11 23:18, both phones).
    private func screenTap(_ location: CGPoint, rect: CGRect) {
        guard rect.contains(location) else {
            CaptureDiagnostics.mark(String(format: "tap ignored: outside the photo%@ (%.0f,%.0f pt; photo rect %.0f,%.0f %.0fx%.0f pt)",
                                           loupeArea != nil ? ", loupe on" : "",
                                           location.x, location.y, rect.minX, rect.minY, rect.width, rect.height))
            return
        }
        // In loupe mode the loupe's touch surface (over the photo) takes the taps.
        guard loupeArea == nil else { return }
        let p = CGPoint(x: (location.x - rect.minX) / rect.width, y: (location.y - rect.minY) / rect.height)
        CaptureDiagnostics.mark(String(format: "tap on the photo at %.0f,%.0f pt (photo rect %.0f,%.0f %.0fx%.0f pt): focus at photo point %.3f,%.3f",
                                       location.x, location.y, rect.minX, rect.minY, rect.width, rect.height, p.x, p.y))
        tapMark = location
        onTap(p)
    }

    private static func rectKey(_ r: CGRect) -> String {
        String(format: "photo %.0f,%.0f %.0fx%.0f", r.minX, r.minY, r.width, r.height)
    }

    /// The loupe's position box (mini-map) must lie inside the photo as shown.
    private func checkLoupeBox(rect: CGRect, geo: GeometryProxy) {
        guard let loupeArea else { return }
        let w = Self.miniMapWidth, h = w * 4 / 3
        let origin = geo.frame(in: .global).origin
        let centre = CGPoint(x: rect.minX + 8 + w / 2, y: min(rect.maxY, geo.size.height - bottomInset) - 8 - w * 2 / 3)
        let box = CGRect(x: centre.x - w / 2 + origin.x, y: centre.y - h / 2 + origin.y, width: w, height: h)
        LayoutLog.loupeBox(phone: "remote", area: loupeArea, box: box, photo: rect.offsetBy(dx: origin.x, dy: origin.y))
    }

}
