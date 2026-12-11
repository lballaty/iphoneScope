//
// File: DigiScope/Loupe.swift
// Description: Movable loupe shared by the camera phone and the remote: the magnified area's position
//              (portrait picture coordinates 0...1, origin top-left), the maths that maps touches on the
//              magnified view back to the true frame position, the camera's crop rectangle, the
//              mini-map inset, the touch surface (drag to move, double-tap to centre, tap to focus),
//              throttled logging, and a self-test (-diagCapture YES -diagLoupeTest YES).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-01)
// Created: 2026-12-11
//

import CoreGraphics
import SwiftUI

/// Centre of the magnified area, in portrait picture coordinates (0...1, origin top-left).
struct LoupeArea: Codable, Equatable {
    var x: Double
    var y: Double

    static let magnification = 4.0
    static let centre = LoupeArea(x: 0.5, y: 0.5)
    /// The area is a quarter of the frame each way, so its centre stays this far from the edges.
    static let margin = 0.5 / magnification

    init(x: Double, y: Double) {
        self.x = min(max(x, Self.margin), 1 - Self.margin)
        self.y = min(max(y, Self.margin), 1 - Self.margin)
    }

    /// Saved form ("x,y"); anything unreadable is the centre.
    init(text: String) {
        let parts = text.split(separator: ",").compactMap { Double($0) }
        if parts.count == 2, parts.allSatisfy({ $0.isFinite }) {
            self.init(x: parts[0], y: parts[1])
        } else {
            self = .centre
        }
    }

    var text: String { String(format: "%.4f,%.4f", x, y) }
    var isCentre: Bool { abs(x - 0.5) < 0.0005 && abs(y - 0.5) < 0.0005 }
    var logText: String { String(format: "%.3f,%.3f", x, y) }

    /// Moved by a drag. The picture follows the finger, so the area moves the other way;
    /// `fraction` is the drag as a fraction of the magnified view's size.
    func dragged(by fraction: CGSize) -> LoupeArea {
        LoupeArea(x: x - fraction.width / Self.magnification, y: y - fraction.height / Self.magnification)
    }

    /// A point on the magnified picture (0...1 of the loupe view) to the true frame position.
    func framePoint(fromLoupePoint p: CGPoint) -> CGPoint {
        CGPoint(x: x + (p.x - 0.5) / Self.magnification, y: y + (p.y - 0.5) / Self.magnification)
    }

    /// The camera's crop for the remote's stream, in Core Image coordinates (origin bottom-left)
    /// of a portrait frame with extent `full`.
    func cropRect(in full: CGRect) -> CGRect {
        let w = full.width / Self.magnification, h = full.height / Self.magnification
        let cx = full.minX + x * full.width
        let cy = full.minY + (1 - y) * full.height
        return CGRect(x: cx - w / 2, y: cy - h / 2, width: w, height: h)
    }

    /// Portrait picture point to the back camera's sensor point (the sensor is landscape).
    static func devicePoint(fromPicturePoint p: CGPoint) -> CGPoint {
        CGPoint(x: p.y, y: 1 - p.x)
    }
}

/// Camera phone: its own loupe magnifies the live preview (whole 3:4 frame, aspect fit) 4× on screen.
enum LoupeView {
    /// Where the 3:4 portrait picture sits in a view of this size (aspect fit, as the preview).
    static func pictureRect(in size: CGSize) -> CGRect {
        guard size.width > 0, size.height > 0 else { return .zero }
        let scale = min(size.width / 3, size.height / 4)
        let w = 3 * scale, h = 4 * scale
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    /// Scale anchor that puts the area in the middle of the 4× view. The visible part of a view
    /// magnified about anchor a is centred at a + (0.5 - a) / 4, solved here for the area's place.
    static func anchor(for area: LoupeArea, viewSize size: CGSize) -> UnitPoint {
        let r = pictureRect(in: size)
        guard r.width > 0 else { return .center }
        let m = LoupeArea.magnification
        func solve(_ u: Double) -> Double { min(max((u - 0.5 / m) / (1 - 1 / m), 0), 1) }
        let ux = (r.minX + area.x * r.width) / size.width
        let uy = (r.minY + area.y * r.height) / size.height
        return UnitPoint(x: solve(ux), y: solve(uy))
    }

    /// A touch on the magnified screen to the true picture position (0...1), or nil off the picture.
    static func picturePoint(fromScreen s: CGPoint, area: LoupeArea, viewSize size: CGSize) -> CGPoint? {
        let r = pictureRect(in: size)
        guard r.width > 0 else { return nil }
        let a = anchor(for: area, viewSize: size)
        let m = LoupeArea.magnification
        let ax = a.x * size.width, ay = a.y * size.height
        let vx = ax + (s.x - ax) / m, vy = ay + (s.y - ay) / m
        let p = CGPoint(x: (vx - r.minX) / r.width, y: (vy - r.minY) / r.height)
        guard (0...1).contains(p.x), (0...1).contains(p.y) else { return nil }
        return p
    }
}

/// Small inset showing where the loupe is in the whole frame while it is on.
struct LoupeMiniMap: View {
    let area: LoupeArea
    var width: CGFloat = 45

    var body: some View {
        let height = width * 4 / 3
        let m = CGFloat(LoupeArea.magnification)
        ZStack(alignment: .topLeading) {
            Rectangle().fill(Color.black.opacity(0.55))
            Rectangle().stroke(Color.white.opacity(0.8), lineWidth: 1)
            Rectangle()
                .fill(Color.yellow.opacity(0.25))
                .overlay(Rectangle().stroke(Color.yellow, lineWidth: 1.5))
                .frame(width: width / m, height: height / m)
                .offset(x: area.x * width - width / m / 2, y: area.y * height - height / m / 2)
        }
        .frame(width: width, height: height)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel("Loupe position")
        .accessibilityValue(String(format: "%.0f%% across, %.0f%% down", area.x * 100, area.y * 100))
    }
}

/// Touches on the magnified picture: drag moves the area, double-tap centres it, a tap focuses.
/// Dragging never focuses (a tap fails once the finger moves).
struct LoupeTouchSurface: View {
    /// Drag since the last call, in points.
    var onDrag: (CGSize) -> Void
    var onDragEnded: () -> Void
    var onDoubleTap: () -> Void
    var onTap: (CGPoint) -> Void

    @State private var lastTranslation = CGSize.zero

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .simultaneousGesture(
                DragGesture(minimumDistance: 8)
                    .onChanged { value in
                        if lastTranslation == .zero {
                            CaptureDiagnostics.mark(String(format: "touch: loupe surface drag started at %.0f,%.0f pt: moves the loupe",
                                                           value.startLocation.x, value.startLocation.y))
                        }
                        let delta = CGSize(width: value.translation.width - lastTranslation.width,
                                           height: value.translation.height - lastTranslation.height)
                        lastTranslation = value.translation
                        onDrag(delta)
                    }
                    .onEnded { value in
                        CaptureDiagnostics.mark(String(format: "touch: loupe surface drag ended at %.0f,%.0f pt", value.location.x, value.location.y))
                        lastTranslation = .zero
                        onDragEnded()
                    }
            )
            .gesture(
                SpatialTapGesture(count: 2).onEnded { value in
                    CaptureDiagnostics.mark(String(format: "touch: loupe surface double-tap at %.0f,%.0f pt: centres the loupe", value.location.x, value.location.y))
                    onDoubleTap()
                }
                .exclusively(before: SpatialTapGesture().onEnded { value in
                    CaptureDiagnostics.mark(String(format: "touch: loupe surface tap at %.0f,%.0f pt: focus there", value.location.x, value.location.y))
                    onTap(value.location)
                })
            )
            .accessibilityLabel("Loupe picture")
            .accessibilityHint("Drag to move the magnified area, double-tap to centre it, tap to focus")
    }
}

/// Loupe events in the diagnostics log; area moves at most twice a second, plus where a drag ended.
enum LoupeLog {
    private static var lastMove: [String: Date] = [:]
    private static let moveInterval = 0.5

    static func toggled(_ on: Bool, area: LoupeArea, phone: String) {
        CaptureDiagnostics.mark("loupe \(on ? "on" : "off") (\(phone)), area \(area.logText)")
    }

    static func moving(_ area: LoupeArea, phone: String) {
        let now = Date()
        if let last = lastMove[phone], now.timeIntervalSince(last) < moveInterval { return }
        lastMove[phone] = now
        CaptureDiagnostics.mark("loupe moving (\(phone)): area \(area.logText)")
    }

    static func moved(_ area: LoupeArea, phone: String, how: String) {
        lastMove[phone] = nil
        CaptureDiagnostics.mark("loupe \(how) (\(phone)): area \(area.logText)")
    }

    static func focusTap(loupePoint: CGPoint, picturePoint: CGPoint, area: LoupeArea, phone: String) {
        CaptureDiagnostics.mark(String(format: "loupe focus tap (%@): at %.3f,%.3f of the loupe, area %@ -> picture %.3f,%.3f",
                                       phone, loupePoint.x, loupePoint.y, area.logText, picturePoint.x, picturePoint.y))
    }
}

/// Self-test of the loupe maths, run at launch with -diagCapture YES -diagLoupeTest YES.
/// Writes "loupe test: PASS/FAIL ..." lines to the diagnostics log.
enum LoupeSelfTest {
    private static var ran = false

    static func runIfRequested() {
        guard CaptureDiagnostics.isEnabled, UserDefaults.standard.bool(forKey: "diagLoupeTest"), !ran else { return }
        ran = true
        let failures = run()
        CaptureDiagnostics.mark(failures.isEmpty ? "loupe test: PASS (all checks)"
                                                 : "loupe test: FAIL \(failures.count): \(failures.joined(separator: "; "))")
    }

    /// Returns the failed checks (empty when all pass).
    static func run() -> [String] {
        var failures: [String] = []
        func check(_ name: String, _ ok: Bool) { if !ok { failures.append(name) } }
        func near(_ a: Double, _ b: Double) -> Bool { abs(a - b) < 1e-6 }

        // Clamping keeps the area inside the frame.
        let corner = LoupeArea(x: -1, y: 2)
        check("clamp", near(corner.x, 0.125) && near(corner.y, 0.875))
        check("saved text", LoupeArea(text: LoupeArea(x: 0.3, y: 0.7).text) == LoupeArea(x: 0.3, y: 0.7))
        check("bad text is centre", LoupeArea(text: "nan,x") == .centre && LoupeArea(text: "") == .centre)

        // Centre loupe matches the old fixed mapping: 0.5 + (p - 0.5) / 4.
        let p = LoupeArea.centre.framePoint(fromLoupePoint: CGPoint(x: 0, y: 1))
        check("centre mapping", near(p.x, 0.375) && near(p.y, 0.625))
        // The loupe's middle is the area centre; its corners are the crop's corners.
        let area = LoupeArea(x: 0.2, y: 0.8)
        let mid = area.framePoint(fromLoupePoint: CGPoint(x: 0.5, y: 0.5))
        check("area middle", near(mid.x, 0.2) && near(mid.y, 0.8))
        let topLeft = area.framePoint(fromLoupePoint: .zero)
        check("area corner", near(topLeft.x, 0.075) && near(topLeft.y, 0.675))

        // Crop in Core Image coordinates (origin bottom-left) of a 3024x4032 portrait frame.
        let full = CGRect(x: 0, y: 0, width: 3024, height: 4032)
        let crop = area.cropRect(in: full)
        check("crop size", near(crop.width, 756) && near(crop.height, 1008))
        check("crop place", near(crop.midX, 604.8) && near(crop.midY, 806.4))
        check("crop inside", full.contains(LoupeArea(x: 0.125, y: 0.125).cropRect(in: full).insetBy(dx: 0.01, dy: 0.01)))
        check("centre crop", LoupeArea.centre.cropRect(in: full) == CGRect(x: 1134, y: 1512, width: 756, height: 1008))

        // Drag: the picture follows the finger, the area goes the other way.
        let moved = LoupeArea.centre.dragged(by: CGSize(width: 0.4, height: -0.4))
        check("drag", near(moved.x, 0.4) && near(moved.y, 0.6))

        // Sensor point matches the remote's existing focusAt conversion.
        let d = LoupeArea.devicePoint(fromPicturePoint: CGPoint(x: 0.25, y: 0.75))
        check("device point", near(d.x, 0.75) && near(d.y, 0.75))

        // Camera phone screen: the screen's middle shows the area centre; taps map back exactly.
        for size in [CGSize(width: 320, height: 420), CGSize(width: 390, height: 560), CGSize(width: 1024, height: 900)] {
            for a in [LoupeArea.centre, LoupeArea(x: 0.125, y: 0.875), LoupeArea(x: 0.7, y: 0.3)] {
                let anchor = LoupeView.anchor(for: a, viewSize: size)
                check("anchor in range \(size) \(a.logText)", (0...1).contains(anchor.x) && (0...1).contains(anchor.y))
                if let c = LoupeView.picturePoint(fromScreen: CGPoint(x: size.width / 2, y: size.height / 2), area: a, viewSize: size) {
                    check("screen middle \(size) \(a.logText)", abs(c.x - a.x) < 1e-6 && abs(c.y - a.y) < 1e-6)
                } else {
                    check("screen middle on picture \(size) \(a.logText)", false)
                }
            }
        }
        return failures
    }
}
