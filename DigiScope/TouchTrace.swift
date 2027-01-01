//
// File: DigiScope/TouchTrace.swift
// Description: One log line per real touch, in every window of the app, always on (operator 2026-12-19: "the buttons
//              and the menu items activating and deactivating are super unreliable … you need to figure out why").
//              XCUITest's taps on the same menu items always worked, so the difference is in real touches; this
//              records them: where the finger came down (screen points), what was under it (view class, e.g. a menu
//              cell, the camera preview or the SwiftUI screen), the window, how many fingers were down, how long it
//              lasted, how far it moved, and whether iOS CANCELLED it (a touch taken over by a gesture, so the control
//              under it never acted). It only watches: it never recognises, never delays or cancels a touch and
//              cannot prevent any other gesture.
//              Logged: "touch trace: tap 212,530 on _UIContextMenuCell (window 2), 1 finger, 140 ms, moved 2 pt, ended"
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 gate4): lastTouch (down/up timestamps, delivery time) for the late-tap rule of holds
//

import UIKit

@MainActor
enum TouchTrace {
    private static var observer: NSObjectProtocol?
    private static var windowNumbers: [ObjectIdentifier: Int] = [:]

    /// The last touch to come down: its own down/up timestamps and when the app got it (seconds since boot), so a hold
    /// can tell a late-delivered tap from a real hold (LateHoldRule, PressAndHold.swift; build 13 gate round 4).
    struct LastTouch: Equatable { var down: TimeInterval; var delivered: TimeInterval; var up: TimeInterval? }
    static var lastTouch: LastTouch?

    /// Puts a watcher on every window that appears (menus and sheets may come in windows of their own).
    static func start() {
        guard observer == nil else { return }
        observer = NotificationCenter.default.addObserver(forName: UIWindow.didBecomeVisibleNotification, object: nil, queue: .main) { note in
            guard let window = note.object as? UIWindow else { return }
            MainActor.assumeIsolated { install(on: window) }
        }
        for scene in UIApplication.shared.connectedScenes {
            (scene as? UIWindowScene)?.windows.forEach(install(on:))
        }
    }

    private static func install(on window: UIWindow) {
        guard !(window.gestureRecognizers ?? []).contains(where: { $0 is Watcher }) else { return }
        let n = windowNumbers.count + 1
        windowNumbers[ObjectIdentifier(window)] = n
        let w = Watcher(target: nil, action: nil)
        w.windowNumber = n
        window.addGestureRecognizer(w)
        CaptureDiagnostics.mark("touch trace: watching window \(n) (\(type(of: window)), level \(window.windowLevel.rawValue))")
    }

    /// Watches touches; always fails at the end, so it never acts or blocks.
    final class Watcher: UIGestureRecognizer, UIGestureRecognizerDelegate {
        var windowNumber = 0
        private struct Down { let start: CGPoint; let time: TimeInterval; let viewName: String; var moved: CGFloat }
        private var down: [ObjectIdentifier: Down] = [:]

        override init(target: Any?, action: Selector?) {
            super.init(target: target, action: action)
            cancelsTouchesInView = false
            delaysTouchesBegan = false
            delaysTouchesEnded = false
            delegate = self
        }

        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            for t in touches {
                let name = t.view.map { String(describing: type(of: $0)) } ?? "nothing"
                down[ObjectIdentifier(t)] = Down(start: t.location(in: nil), time: t.timestamp, viewName: name, moved: 0)
                TouchTrace.lastTouch = LastTouch(down: t.timestamp, delivered: ProcessInfo.processInfo.systemUptime, up: nil)
            }
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
            for t in touches {
                guard var d = down[ObjectIdentifier(t)] else { continue }
                let p = t.location(in: nil)
                d.moved = max(d.moved, hypot(p.x - d.start.x, p.y - d.start.y))
                down[ObjectIdentifier(t)] = d
            }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(touches, event, "ended") }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(touches, event, "CANCELLED") }

        private func finish(_ touches: Set<UITouch>, _ event: UIEvent, _ how: String) {
            let fingers = event.allTouches?.count ?? touches.count
            for t in touches {
                guard let d = down.removeValue(forKey: ObjectIdentifier(t)) else { continue }
                if TouchTrace.lastTouch?.down == d.time { TouchTrace.lastTouch?.up = t.timestamp }
                let ms = Int((t.timestamp - d.time) * 1000)
                let kind = d.moved < 10 ? "tap" : "drag"
                CaptureDiagnostics.mark(String(format: "touch trace: %@ %.0f,%.0f on %@ (window %d), %d finger%@, %d ms, moved %.0f pt, %@",
                                               kind, d.start.x, d.start.y, d.viewName, windowNumber, fingers, fingers == 1 ? "" : "s",
                                               ms, d.moved, how), level: how == "ended" ? nil : .warning)
            }
            if down.isEmpty { state = .failed }
        }

        override func reset() {
            super.reset()
            down = [:]
        }
    }
}
