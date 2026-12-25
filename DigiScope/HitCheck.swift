//
// File: DigiScope/HitCheck.swift
// Description: Always-on check that the camera screen's main controls really receive their taps. Field report
//              2026-12-15 (iPhone 13, Build 4): with the loupe on, the camera preview, a UIKit view enlarged 4× by
//              the loupe's scaleEffect, lay invisibly over the top bar and the panel (mask and clip hide it but do not
//              limit its touches) and took their taps; even the loupe button could not be reached ("stuck").
//              - Controls register their on-screen frame with .hitCheckTarget("Loupe").
//              - HitCheck.run(reason:) hit-tests the window at the centre of each and logs PASS, or an error FAILED
//                line naming each control whose tap would go to the camera preview instead. Run after a layout or
//                loupe change, in the field too.
//              - HitCheck.control(at:) names the control under a screen point, for the preview's own error line when
//                a touch reaches it from outside its frame.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope worker-d03fd7, 2026-12-15-worker-d03fd7-11)
// Created: 2026-12-15
// Last Updated: 2026-12-16 by Claude Opus 5.5 (iphonescope worker-3e75cc, 2026-12-16-worker-3e75cc-03): tap-area size check. A
//               control registered with .hitCheckTarget(name, minimumTapArea: true) must take taps over at least 44 × 44 pt;
//               under that it logs "layout self-check FAILED: tap area of …" (so the language runs fail too) and shows in
//               the UI-test readback ("hit.small="). Other registered controls under 44 pt are listed in one NOTE line.
//
import SwiftUI
import UIKit

/// The size check's result, observed by the UI-test readback (UITestBridge "hit.small=").
@MainActor @Observable
final class HitCheckReport {
    static let shared = HitCheckReport()
    /// Controls that must reach 44 × 44 pt and do not: "More 30×28".
    var undersized: [String] = []
}

@MainActor
enum HitCheck {
    /// The least tap area, both ways (Apple's Human Interface Guidelines).
    nonisolated static let minimumTap: CGFloat = 44
    /// Registered controls and their tap areas in screen (window) coordinates.
    private static var frames: [String: CGRect] = [:]
    /// Controls held to the 44 × 44 pt minimum.
    private static var sized: Set<String> = []
    private static var pending = false
    private static var lastResult = ""
    private static var lastSizeResult = ""
    private static var lastNotedNames: [String] = []

    static func register(_ name: String, frame: CGRect, requireMinimum: Bool = false) {
        if requireMinimum { sized.insert(name) }
        guard frames[name] != frame else { return }
        frames[name] = frame
        schedule(reason: "layout")
    }

    static func unregister(_ name: String) {
        frames[name] = nil
        sized.remove(name)
        schedule(reason: "layout")
    }

    /// The registered control under a screen point, if any.
    static func control(at point: CGPoint) -> String? {
        frames.filter { $0.value.contains(point) }.min { $0.value.width * $0.value.height < $1.value.width * $1.value.height }?.key
    }

    /// Runs the check once the layout has settled (several changes in a row give one run).
    static func schedule(reason: String) {
        guard !pending else { return }
        pending = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            pending = false
            run(reason: reason)
        }
    }

    /// Hit-tests the window at the centre of every registered control; a control whose tap lands in the camera
    /// preview fails. Logged when the result changes (PASS lines would otherwise repeat at every layout pass).
    static func run(reason: String) {
        guard let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first,
              !frames.isEmpty else { return }
        var covered: [String] = []
        for (name, frame) in frames.sorted(by: { $0.key < $1.key }) where window.bounds.contains(CGPoint(x: frame.midX, y: frame.midY)) {
            let hit = window.hitTest(CGPoint(x: frame.midX, y: frame.midY), with: nil)
            if sequence(first: hit, next: { $0?.superview }).contains(where: { $0 is CameraPreview.PreviewView }) {
                covered.append(name)
            }
        }
        let result = covered.isEmpty ? "PASS" : "FAILED"
        let line = covered.isEmpty
            ? "hit check PASS: \(frames.count) controls receive their taps (\(reason))"
            : "hit check FAILED: the camera preview takes the taps of \(covered.joined(separator: ", ")) (\(reason))"
        checkSizes(in: window, reason: reason)
        guard line != lastResult else { return }
        lastResult = line
        CaptureDiagnostics.mark(line, level: result == "PASS" ? .info : .error)
    }

    /// Tap areas under 44 pt either way: FAILED for the controls held to it, one NOTE line for the others.
    private static func checkSizes(in window: UIWindow, reason: String) {
        var failed: [String] = [], noted: [String] = [], notedNames: [String] = []
        for (name, frame) in frames.sorted(by: { $0.key < $1.key })
        where window.bounds.contains(CGPoint(x: frame.midX, y: frame.midY))
            && (frame.width < minimumTap - 0.5 || frame.height < minimumTap - 0.5) {
            let size = "\(name) \(Int(frame.width.rounded()))×\(Int(frame.height.rounded()))"
            if sized.contains(name) { failed.append(size) } else { noted.append(size); notedNames.append(name) }
        }
        HitCheckReport.shared.undersized = failed
        let language = Locale.preferredLanguages.first ?? "?"
        let failedLine = failed.isEmpty ? "" : "layout self-check FAILED: tap area of \(failed.joined(separator: ", ")) pt, under 44 × 44 pt (language \(language), \(reason))"
        if failedLine != lastSizeResult {
            lastSizeResult = failedLine
            if !failedLine.isEmpty { CaptureDiagnostics.mark(failedLine, level: .error) }
        }
        // The NOTE is logged when its list of controls changes, not when a width moves by a point (language runs
        // 2026-12-16: 18 near-identical lines per run).
        if notedNames != lastNotedNames {
            lastNotedNames = notedNames
            if !noted.isEmpty { CaptureDiagnostics.mark("hit check NOTE: tap areas under 44 pt, not held to it: \(noted.joined(separator: ", "))") }
        }
    }
}

extension View {
    /// Registers this control for HitCheck by name (its frame on screen). With `minimumTapArea`, the control is held
    /// to a 44 × 44 pt tap area (the size check's FAILED line otherwise). `enabled: false` registers nothing (the
    /// control panel's hidden sizing copy, which is never shown or tapped).
    func hitCheckTarget(_ name: String, minimumTapArea: Bool = false, enabled: Bool = true) -> some View {
        modifier(HitCheckTarget(name: name, minimumTapArea: minimumTapArea, enabled: enabled))
    }

    /// Takes taps over at least 44 × 44 pt around the control without changing its drawn size or the layout: the
    /// tap area reaches past the drawn edges (at most `leadingRoom` to the left, the gap to the neighbour there;
    /// the rest to the right and equally up and down), and HitCheck checks that area. For a control in a row that has
    /// no room to grow (the Shoot tab's More…, 28 pt tall, its "…" form about 30 pt wide; 2026-12-16).
    func minimumTapArea(_ name: String, leadingRoom: CGFloat = .infinity, enabled: Bool = true) -> some View {
        modifier(MinimumTapArea(name: name, leadingRoom: leadingRoom, enabled: enabled))
    }
}

/// How far a tap area reaches past a control's drawn edges so it is at least 44 × 44 pt.
struct TapOutsets: Equatable {
    var leading: CGFloat = 0, trailing: CGFloat = 0, vertical: CGFloat = 0

    init() {}
    init(size: CGSize, leadingRoom: CGFloat) {
        let dx = max(0, HitCheck.minimumTap - size.width)
        leading = min(dx / 2, max(0, leadingRoom))
        trailing = dx - leading
        vertical = max(0, HitCheck.minimumTap - size.height) / 2
    }

    func apply(to rect: CGRect) -> CGRect {
        CGRect(x: rect.minX - leading, y: rect.minY - vertical,
               width: rect.width + leading + trailing, height: rect.height + 2 * vertical)
    }
}

/// The control's rectangle reaching past its edges by the outsets (its tap area).
private struct OutsetRectangle: Shape {
    let outsets: TapOutsets
    func path(in rect: CGRect) -> Path { Path(outsets.apply(to: rect)) }
}

private struct MinimumTapArea: ViewModifier {
    let name: String
    let leadingRoom: CGFloat
    let enabled: Bool
    @State private var size: CGSize = .zero

    func body(content: Content) -> some View {
        let outsets = TapOutsets(size: size, leadingRoom: leadingRoom)
        content
            .onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
            .contentShape(OutsetRectangle(outsets: outsets))
            .modifier(HitCheckTarget(name: name, minimumTapArea: true, enabled: enabled, outsets: outsets))
    }
}

/// Registers only while the control is shown (onAppear to onDisappear), with its tap area: the drawn frame, or the
/// larger area of minimumTapArea.
private struct HitCheckTarget: ViewModifier {
    let name: String
    let minimumTapArea: Bool
    let enabled: Bool
    var outsets = TapOutsets()
    @State private var shown = false
    @State private var frame: CGRect?

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled { registering(content) } else { content }
    }

    private func registering(_ content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { new in
                frame = new
                if shown { register(new) }
            }
            .onChange(of: outsets) { if shown, let frame { register(frame) } }
            .onAppear {
                shown = true
                if let frame { register(frame) }
            }
            .onDisappear {
                shown = false
                MainActor.assumeIsolated { HitCheck.unregister(name) }
            }
    }

    private func register(_ drawn: CGRect) {
        MainActor.assumeIsolated { HitCheck.register(name, frame: outsets.apply(to: drawn), requireMinimum: minimumTapArea) }
    }
}
