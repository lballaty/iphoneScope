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
//
import SwiftUI
import UIKit

@MainActor
enum HitCheck {
    /// Registered controls and their frames in screen (window) coordinates.
    private static var frames: [String: CGRect] = [:]
    private static var pending = false
    private static var lastResult = ""

    static func register(_ name: String, frame: CGRect) {
        guard frames[name] != frame else { return }
        frames[name] = frame
        schedule(reason: "layout")
    }

    static func unregister(_ name: String) { frames[name] = nil }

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
        guard line != lastResult else { return }
        lastResult = line
        CaptureDiagnostics.mark(line, level: result == "PASS" ? .info : .error)
    }
}

extension View {
    /// Registers this control for HitCheck by name (its frame on screen).
    func hitCheckTarget(_ name: String) -> some View {
        onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
            MainActor.assumeIsolated { HitCheck.register(name, frame: frame) }
        }
        .onDisappear { MainActor.assumeIsolated { HitCheck.unregister(name) } }
    }
}
