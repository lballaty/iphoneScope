//
// File: DigiScope/Loupe.swift
// Description: Movable loupe shared by the camera phone and the remote: the magnified area's position
//              (portrait picture coordinates 0...1, origin top-left), the maths that maps touches on the
//              magnified view back to the true frame position, the camera's crop rectangle, the
//              mini-map inset, the touch surface (drag to move, double-tap to centre, tap to focus),
//              throttled logging, and a self-test (-diagCapture YES -diagLoupeTest YES).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-loupe, 2026-12-11-worker-loupe-01)
// Created: 2026-12-11
// Last Updated: 2026-12-11 by Claude Opus 5.5 (iphonescope worker-loupe): loupe shown and mapped within the photo's rectangle; always-on LayoutLog checks
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): frame round
//              the photo and a "Loupe 4×" label while the loupe is on (it was taken for the whole picture), label place checked
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build7-devicefix):
//              label beside the box (above it, it reached the focus area on a small photo); its place is checked once the
//              layout has settled, against the photo of the same layout
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb,
//               themes-everywhere): box, frame and label in the theme's On colour (Design/Themes.md)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build10-verify): the box alone is the "Loupe position" element and the "Loupe 4×" label its own text, so the
//               layout matrix sees what is drawn over the label; the loupe picture is loupe.picture
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, build 10 final
//               regression): "overlay ERROR" judged 0.35 s after a change, on the places then current (a warning measured
//               mid-layout against the next photo: run 12, iPhone 12, full screen off)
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

    /// Portrait picture point (as shown, so flipped when Flip picture is on) to the back camera's sensor point (the
    /// sensor is landscape, and never flipped: focus and exposure points are the camera's own).
    static func devicePoint(fromPicturePoint p: CGPoint, flip: FlipMode = FlipMode.current) -> CGPoint {
        let q = flip.unflipped(p)
        return CGPoint(x: q.y, y: 1 - q.x)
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

    /// Scale anchor for the 4× loupe. The magnified view is shown only inside the photo's own
    /// rectangle (masked to it): the part shown is centred at A + (c - A) / m, c being that
    /// rectangle's centre; solved for A so it is the area's centre. For an area within its 1/8–7/8
    /// limits A stays inside the photo, so the loupe shows exactly the area and never the margins
    /// (operator 2026-12-11 23:16: the loupe sat over the controls and side margins when the
    /// magnified view filled the whole preview space).
    static func anchor(for area: LoupeArea, viewSize size: CGSize) -> UnitPoint {
        let r = pictureRect(in: size)
        guard r.width > 0, size.width > 0, size.height > 0 else { return .center }
        let m = LoupeArea.magnification
        let px = r.minX + area.x * r.width, py = r.minY + area.y * r.height
        let ax = (px - r.midX / m) / (1 - 1 / m), ay = (py - r.midY / m) / (1 - 1 / m)
        return UnitPoint(x: ax / size.width, y: ay / size.height)
    }

    /// A touch on the magnified photo to the true picture position (0...1), or nil when the touch
    /// is outside the photo's rectangle (the loupe is not shown there).
    static func picturePoint(fromScreen s: CGPoint, area: LoupeArea, viewSize size: CGSize) -> CGPoint? {
        let r = pictureRect(in: size)
        guard r.width > 0, r.contains(s) else { return nil }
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
    /// Small and see-through, in the photo's corner (operator 2026-12-11 23:34: minimise what covers the photo).
    static let phoneWidth: CGFloat = 36
    static let padWidth: CGFloat = 56
    var width: CGFloat = LoupeMiniMap.phoneWidth
    /// Which screen it is on, for the label's layout check ("camera phone", "remote").
    var phone = "camera phone"
    /// "Loupe 4×" beside the box; off when the photo is too narrow for it (see `labelFits`).
    var showsLabel = true

    /// Room the label needs beside a box `mapWidth` wide placed `inset` from the photo's left edge (the longest
    /// translation of "Loupe 4×" at caption2 is under 80 pt). With the More… card open on a 320 pt iPhone the photo
    /// is 78 pt wide (build 7 device run 2026-12-25: label 166,201 outside photo 121,118 78×104): the label is left
    /// out there; the yellow frame round the photo still says the loupe is on.
    static func labelFits(photoWidth: CGFloat, mapWidth: CGFloat, inset: CGFloat) -> Bool {
        photoWidth >= inset + mapWidth + 3 + 80 + inset
    }

    var body: some View {
        let height = width * 4 / 3
        let m = CGFloat(LoupeArea.magnification)
        ZStack(alignment: .topLeading) {
            Rectangle().fill(.themeBackground.opacity(0.3))
            Rectangle().stroke(.themeText.opacity(0.6), lineWidth: 1)
            Rectangle()
                .fill(.themeOn.opacity(0.25))
                .overlay(Rectangle().stroke(.themeOn, lineWidth: 1.5))
                .frame(width: width / m, height: height / m)
                .offset(x: area.x * width - width / m / 2, y: area.y * height - height / m / 2)
        }
        .frame(width: width, height: height)
        // The box alone is the "Loupe position" element; the "Loupe 4×" label beside it is its own text. Inside the box's
        // element the label had no frame of its own, so the layout matrix could not see the drift arrow badge drawn over
        // it (iPhone 12 run 2026-12-26).
        .accessibilityElement()
        .accessibilityLabel("Loupe position")
        .accessibilityValue(Text("\(Int((area.x * 100).rounded()))% across, \(Int((area.y * 100).rounded()))% down",
                                 comment: "VoiceOver: where the loupe box is on the picture"))
        // "Loupe 4×" beside the box, level with its bottom edge: away from the focus area in the middle. Above the
        // box it reached into the focus area on a small photo (iPhone 12, Shoot tab, photo 198×265 pt: build 7
        // device run 2026-12-25, "clear of the focus area: NO").
        // Bottom-left corners together, then moved right past the box: an alignment guide on the trailing edge was not
        // applied (device run 2026-12-25, second pass: label 41,362 left of a box at 67,...).
        .overlay(alignment: .bottomLeading) {
            if showsLabel {
                LoupeLabel(phone: phone).offset(x: width + 3)
            }
        }
        .opacity(0.8)
        .allowsHitTesting(false)
        // The loupe is turned on by the user: its box counts as user-opened.
        .photoOverlay("loupe box", userOpened: true)
    }
}

/// While the loupe is on, a frame round the photo, so the enlarged area is not taken for the whole picture (on-scope
/// test 2026-12-25: the operator did). Drawn only, takes no touches.
struct LoupeFrame: View {
    var body: some View {
        Rectangle()
            .strokeBorder(.themeOn.opacity(0.9), lineWidth: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// "Loupe 4×" next to the loupe's position box (with LoupeFrame, 2026-12-25). Its place is checked: inside the photo
/// and clear of the focus area in the photo's middle (LayoutLog.loupeLabel).
struct LoupeLabel: View {
    var phone: String

    var body: some View {
        Text("Loupe \(Int(LoupeArea.magnification))×")
            .font(.caption2.weight(.semibold))
            .foregroundStyle(.themeInk(on: .on))
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(.themeOn, in: Capsule())
            .fixedSize()
            .allowsHitTesting(false)
            .photoOverlay("loupe label", userOpened: true)
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { LayoutLog.loupeLabel(phone: phone, label: $0) }
            .onDisappear { LayoutLog.loupeLabelGone(phone: phone) }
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
            // The layout matrix leaves it out of the overlap check by this (its label is in the phone's language).
            .accessibilityIdentifier("loupe.picture")
            .accessibilityHint("Drag to move the magnified area, double-tap to centre it, tap to focus")
    }
}

/// Loupe events in the diagnostics log; area moves at most twice a second, plus where a drag ended.
/// Always-on layout and loupe checks (operator 2026-12-11 23:18: "add logs as necessary to catch that
/// in the future"). They would have shown tonight's defects without a report: the photo changing
/// size with the tab, the loupe box outside the photo, and the loupe's aim moving with the layout.
/// "ERROR" lines are logged at error level. Device tests read these lines as their oracle.
enum LayoutLog {
    /// The loupe area each screen last had from the user (drag, double-tap, on/off, launch restore).
    private static var userArea: [String: LoupeArea] = [:]
    private static var lastLoupeCheck: [String: String] = [:]

    private static func key(_ phone: String) -> String { phone.replacingOccurrences(of: ", restored", with: "") }

    /// A user (or saved-state) change of the loupe area: the baseline the layout must keep.
    static func userSet(_ area: LoupeArea, phone: String) { userArea[key(phone)] = area }

    private static var lastTooWide: [String: Int] = [:]

    /// Self-check (always on, error level): the screen's content must not be wider than the display.
    /// With several warnings in full text the strip below the photo pushed the camera screen to
    /// 344–575 pt on a 320 pt phone, beyond both edges (device pass 2026-12-12 02:54).
    static func checkWidth(phone: String, width: CGFloat, display: CGFloat) {
        guard display > 0, width > 0 else { return }
        let over = Int((width - display).rounded())
        if over >= 1 {
            guard lastTooWide[phone] != over else { return }
            lastTooWide[phone] = over
            CaptureDiagnostics.mark(String(format: "layout ERROR (%@): screen content %.0f pt wide on a %.0f pt display (%d pt off screen)",
                                           phone, width, display, over))
        } else {
            lastTooWide[phone] = nil
        }
    }

    static func rectText(_ r: CGRect) -> String {
        String(format: "%.0f,%.0f %.0fx%.0f pt", r.minX, r.minY, r.width, r.height)
    }

    /// One line per layout change (call it only when something changed): what changed, the screen,
    /// the control panel's height and where the photo is shown, in screen points. Also checks that the
    /// layout change left the loupe's aim (its area in the photo) exactly where the user put it.
    /// `context`: the whole layout ("tab Shoot", "full screen off", "screen 320x693", "panel 214"),
    /// logged every time so each line stands on its own.
    static func changed(phone: String, reason: String, context: [String], photo: CGRect,
                        loupeOn: Bool, area: LoupeArea) {
        ControlProbe.photoFrame = photo
        OverlayLog.photoChanged(photo, phone: phone)
        CaptureDiagnostics.mark("layout (\(phone)): \(reason); now \(context.joined(separator: ", ")); photo \(rectText(photo)); loupe \(loupeOn ? "on" : "off") \(area.logText)")
        if let before = userArea[key(phone)], before != area {
            CaptureDiagnostics.mark("layout ERROR (\(phone)): loupe aim changed by layout: \(before.logText) -> \(area.logText) (\(reason))")
        }
        userArea[key(phone)] = area
        // The photo moved: the label is checked again against it once the layout has settled.
        scheduleLabelCheck(phone: phone)
    }

    /// The loupe box (its position marker) must lie inside the photo as shown. Logged when the area or
    /// the display changes; "NO" at error level.
    static func loupeBox(phone: String, area: LoupeArea, box: CGRect, photo: CGRect) {
        let inside = photo.insetBy(dx: -0.5, dy: -0.5).contains(box)
        let text = "area \(area.logText), box \(rectText(box)), photo \(rectText(photo)), box inside photo: \(inside ? "yes" : "NO")"
        guard lastLoupeCheck[key(phone)] != text else { return }
        lastLoupeCheck[key(phone)] = text
        CaptureDiagnostics.mark(inside ? "loupe check (\(phone)): \(text)" : "loupe ERROR (\(phone)): box outside the photo: \(text)")
    }

    private static var lastLabelCheck: [String: String] = [:]
    /// The label's latest place per phone (nil while the loupe is off), and a counter so only the last of a burst of
    /// layout reports is checked.
    private static var labelPlace: [String: CGRect] = [:]
    private static var labelGeneration = 0
    /// How long a layout change has to settle before the label is checked against the photo.
    static let labelSettleSeconds = 0.4

    /// The label moved: checked once the layout has settled. The label and the photo report their new places in
    /// separate callbacks, in either order; checked at once, a label could be paired with the previous layout's photo
    /// (build 7 device run 2026-12-25: remote label 134,777 read against the full-screen photo 338,0 697×929 as "inside
    /// photo: NO" while it was inside the photo it belonged to).
    static func loupeLabel(phone: String, label: CGRect) {
        labelPlace[key(phone)] = label
        scheduleLabelCheck(phone: phone)
    }

    /// The label is gone (loupe off): nothing to check until it is shown again.
    static func loupeLabelGone(phone: String) {
        labelPlace[key(phone)] = nil
        lastLabelCheck[key(phone)] = nil
    }

    private static func scheduleLabelCheck(phone: String) {
        guard labelPlace[key(phone)] != nil else { return }
        labelGeneration += 1
        let generation = labelGeneration
        DispatchQueue.main.asyncAfter(deadline: .now() + labelSettleSeconds) {
            guard generation == labelGeneration, let label = labelPlace[key(phone)] else { return }
            checkLabel(phone: phone, label: label)
        }
    }

    /// The "Loupe 4×" label must lie inside the photo and clear of the focus area (the middle half of the photo each
    /// way). Logged when its place changes; "loupe ERROR" at error level.
    private static func checkLabel(phone: String, label: CGRect) {
        let photo = ControlProbe.photoFrame
        guard photo.width > 1, label.width > 0 else { return }
        let inside = photo.insetBy(dx: -0.5, dy: -0.5).contains(label)
        let clear = !label.intersects(photo.insetBy(dx: photo.width / 4, dy: photo.height / 4))
        let text = "label \(rectText(label)), photo \(rectText(photo)), inside photo: \(inside ? "yes" : "NO"), clear of the focus area: \(clear ? "yes" : "NO")"
        guard lastLabelCheck[key(phone)] != text else { return }
        lastLabelCheck[key(phone)] = text
        CaptureDiagnostics.mark(inside && clear ? "loupe check (\(phone)): \(text)" : "loupe ERROR (\(phone)): label misplaced: \(text)")
    }
}

/// What is drawn over the photo, and how much of it each thing covers (operator 2026-12-11 23:34–23:36:
/// "minimize notifications overlapping the photo itself"). Every message, warning, chip and box that
/// could sit on the photo reports its place (`photoOverlay`); one always-on line lists them with their
/// share of the photo whenever that changes, and anything not opened by the user that covers 5% or
/// more is logged as "overlay ERROR". Read by Tools/DeviceTests/check-layout-logs.py.
enum OverlayLog {
    private static var phone = "this phone"
    private static var photo: CGRect = .zero
    private static var items: [String: (rect: CGRect, userOpened: Bool)] = [:]
    private static var lastLine = ""
    static let errorShare = 5.0

    static func photoChanged(_ rect: CGRect, phone: String) {
        photo = rect
        self.phone = phone
        evaluate()
    }

    /// An overlay's place on screen (nil: gone).
    static func report(_ name: String, rect: CGRect?, userOpened: Bool) {
        if let rect, rect.width > 0, rect.height > 0 { items[name] = (rect, userOpened) } else { items[name] = nil }
        evaluate()
    }

    private static func share(_ r: CGRect) -> Int {
        let i = r.intersection(photo)
        guard !i.isNull, photo.width > 0, photo.height > 0 else { return 0 }
        return Int((i.width * i.height / (photo.width * photo.height) * 100).rounded())
    }

    private static func evaluate() {
        guard photo.width > 1 else { return }
        let sorted = items.sorted { $0.key < $1.key }
        let parts = sorted.map { "\($0.key) \(share($0.value.rect))%\($0.value.userOpened ? " (opened by the user)" : "")" }
        let line = "overlays on the photo (\(phone)): " + (parts.isEmpty ? "none" : parts.joined(separator: ", "))
        guard line != lastLine else { return }
        lastLine = line
        CaptureDiagnostics.mark(line)
        scheduleErrorCheck()
    }

    /// Main thread. The ERROR is judged once the layout has settled: during a layout change (full screen off) the
    /// photo and an overlay report their new places in different passes, so for one moment an amber warning still at
    /// its full-screen place was measured against the smaller photo ("warning thermal covers 5%" six times at one
    /// instant, then 0 %; build 10 run 12, iPhone 12). Only what still covers 5 % after `settle` is an error. Every
    /// change gets its own check of the places then current (no cancelling), so a screen that keeps changing cannot
    /// postpone a real overlap forever.
    static let settle: TimeInterval = 0.35

    private static func scheduleErrorCheck() {
        DispatchQueue.main.asyncAfter(deadline: .now() + settle) {
            guard photo.width > 1 else { return }
            for (name, item) in items.sorted(by: { $0.key < $1.key }) where !item.userOpened && Double(share(item.rect)) >= errorShare {
                CaptureDiagnostics.mark("overlay ERROR (\(phone)): \(name) covers \(share(item.rect))% of the photo")
            }
        }
    }
}

extension View {
    /// Reports this view's place to OverlayLog (what covers the photo, and how much).
    func photoOverlay(_ name: String, userOpened: Bool = false) -> some View {
        onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { rect in
            OverlayLog.report(name, rect: rect, userOpened: userOpened)
        }
        .onDisappear { OverlayLog.report(name, rect: nil, userOpened: userOpened) }
    }
}

enum LoupeLog {
    private static var lastMove: [String: Date] = [:]
    private static let moveInterval = 0.5

    static func toggled(_ on: Bool, area: LoupeArea, phone: String) {
        LayoutLog.userSet(area, phone: phone)
        CaptureDiagnostics.mark("loupe \(on ? "on" : "off") (\(phone)), area \(area.logText)\(on ? "; shown with a frame round the photo and the label Loupe \(Int(LoupeArea.magnification))×" : "")")
    }

    static func moving(_ area: LoupeArea, phone: String) {
        LayoutLog.userSet(area, phone: phone)
        let now = Date()
        if let last = lastMove[phone], now.timeIntervalSince(last) < moveInterval { return }
        lastMove[phone] = now
        CaptureDiagnostics.mark("loupe moving (\(phone)): area \(area.logText)")
    }

    static func moved(_ area: LoupeArea, phone: String, how: String) {
        LayoutLog.userSet(area, phone: phone)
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

        // Sensor point matches the remote's existing focusAt conversion (unflipped: the expected values are Off's, and the
        // check must not depend on the user's Flip picture; review E13 2026-12-27).
        let d = LoupeArea.devicePoint(fromPicturePoint: CGPoint(x: 0.25, y: 0.75), flip: .off)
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
