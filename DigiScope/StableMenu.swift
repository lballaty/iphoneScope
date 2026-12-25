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
