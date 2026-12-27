//
// File: DigiScope/StableMenu.swift
// Description: Keeps a menu from being rebuilt while it is open. The screens redraw many times a second (camera state,
//              focus readings, exposure); a Menu drawn inside them was rebuilt each time, and iOS cancels a finger
//              already on a menu row when the open menu is rebuilt, so the row never acted (operator 2026-12-19: "the
//              buttons and the menu items activating and deactivating are super unreliable"; touch trace 13:22:46: a
//              tap on a ⋯ menu row CANCELLED 0 ms after it came down, no pinch involved). A finger stays down about
//              a quarter of a second, XCUITest's tap 0.06 s, which is why tests rarely met it. The wrapped content is
//              drawn again only when `key` changes: the key holds every value the menu shows.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope-worker-stabilize session, operator 2026-12-19)
// Created: 2026-12-19
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               batch fixes): SheetRedrawMeter, the sheets' shared redraw self-check (was the Repeat sheet's own)
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 10 run 4b Every menu): QuietSheet, a sheet the screen's per-picture redraws never reach
//

import SwiftUI

struct StableMenu<Content: View>: View, Equatable {
    /// Everything the menu shows, as text: the menu is drawn again only when this changes.
    let key: String
    private let content: () -> Content

    init(key: String, @ViewBuilder content: @escaping () -> Content) {
        self.key = key
        self.content = content
    }

    /// Test only (-diagCapture YES -diagUnstableMenus YES): drawn on every redraw as before the fix, for an A/B run.
    static var unstable: Bool { CaptureDiagnostics.isEnabled && UserDefaults.standard.bool(forKey: "diagUnstableMenus") }

    static func == (a: Self, b: Self) -> Bool { !unstable && a.key == b.key }

    var body: some View { content() }
}

extension StableMenu {
    /// As an EquatableView, so SwiftUI compares the key before drawing it again.
    func stable() -> EquatableView<Self> { EquatableView(content: self) }
}

/// The redraw self-check of a sheet presented over a screen that redraws with every live picture (RedrawRateWatch.swift):
/// `note` on every drawing with what the sheet shows, `closed` when it goes. An error line when it is drawn more than 3
/// times a second with nothing changed for 3 s (an open menu in it is rebuilt each time and the app never idles; build 10
/// regression run 2, the Repeat sheet), and a PASS/FAIL summary line when it closes. Held in @State: a class, so
/// counting never causes a drawing itself.
final class SheetRedrawMeter {
    /// "Repeat sheet", "Settings sheet", …: the log lines' subject.
    let name: String
    /// The log code, e.g. "REPEAT_SHEET_REDRAWS".
    let code: String
    private var watch = RedrawRateWatch()
    private var lastKey: String?
    private let opened = Date()

    init(name: String, code: String) {
        self.name = name
        self.code = code
    }

    func note(_ key: String) {
        let changed = key != lastKey
        lastKey = key
        if let r = watch.redraw(at: Date().timeIntervalSinceReferenceDate, changed: changed) {
            let line = "\(name) SELF-CHECK FAIL [\(code)]: drawn again \(r.perSecond) times a second with nothing changed, \(r.consecutive) s in a row (an open menu in it is rebuilt each time; the app never idles)"
            DispatchQueue.main.async { CaptureDiagnostics.mark(line, level: .error) }
        }
    }

    func closed() {
        let verdict = watch.passed ? "PASS" : "FAIL"
        CaptureDiagnostics.mark("\(name) closed: SELF-CHECK \(verdict) [\(code)]: \(watch.summary(openSeconds: Date().timeIntervalSince(opened)))",
                                level: watch.passed ? .info : .error)
    }
}

extension SheetRedrawMeter {
    /// One drawing where the caller already knows whether anything changed (QuietSheet's presentation updates).
    func note(changed: Bool) {
        note(changed ? UUID().uuidString : "same")
    }
}

/// Two values as one Equatable key (nest for more): what a QuietSheet's content shows.
struct SheetKey<A: Equatable, B: Equatable>: Equatable {
    let a: A
    let b: B
    init(_ a: A, _ b: B) { self.a = a; self.b = b }
}

/// A sheet whose presentation is not touched by the screen's redraws. An Equatable content view (RepeatPanel,
/// SetupsSheet, AppearanceSheet) stops its own body being drawn again, but a .sheet modifier on a view that redraws
/// still runs its content closure and hands the presented sheet a new view with every redraw: on the remote that is
/// every live picture (about 7 a second). Build 10 run 4b (62c4bd6, iPad Air remote sideways): the Repeat sheet's body
/// was drawn twice in 655 s, yet while its Every menu was open XCUITest never saw the app idle (60 s waits from 174 s
/// to 664 s, exactly while the menu was open), the "30 s" row tap was CANCELLED (touch trace) and UR25-UR28 failed.
/// The camera phone, whose screen does not redraw per picture, passed the same steps. Here the .sheet sits on an
/// empty view that SwiftUI draws again only when `isPresented` or `key` changes, so between changes the presented
/// sheet gets no update at all. Self-check [<code>]: the content closure's runs with nothing changed are counted like
/// a sheet's redraws (SheetRedrawMeter), an error when they keep coming, PASS/FAIL when the sheet closes.
/// -diagUnstableMenus YES (diagnostics) turns the isolation off for an A/B run.
struct QuietSheet<Key: Equatable, Content: View>: View, Equatable {
    @Binding var isPresented: Bool
    /// Everything the content shows: the presented sheet is updated only when this changes.
    let key: Key
    /// Log subject and code, e.g. "Repeat sheet presentation", "REPEAT_SHEET_UPDATES".
    let name: String
    let code: String
    @ViewBuilder let content: () -> Content

    static func == (a: Self, b: Self) -> Bool {
        !StableMenu<EmptyView>.unstable && a.isPresented == b.isPresented && a.key == b.key
    }

    /// The open sheet's meter and the key it last showed (a class, so counting never causes a drawing).
    final class Box {
        var meter: SheetRedrawMeter?
        var lastKey: Key?
    }
    @State private var box = Box()

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
            .sheet(isPresented: $isPresented) {
                let _ = noteUpdate()
                content()
                    .onDisappear {
                        box.meter?.closed()
                        box.meter = nil
                        box.lastKey = nil
                    }
            }
    }

    private func noteUpdate() {
        if box.meter == nil { box.meter = SheetRedrawMeter(name: name, code: code) }
        let changed = box.lastKey != key
        box.lastKey = key
        box.meter?.note(changed: changed)
    }
}

extension QuietSheet {
    /// As an EquatableView, so SwiftUI compares before drawing it (and its sheet) again.
    func quiet() -> EquatableView<Self> { EquatableView(content: self) }
}
