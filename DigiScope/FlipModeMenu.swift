//
// File: DigiScope/FlipModeMenu.swift
// Description: The ⋯ menu's Flip picture row (Screen and power) for FlipMode.swift, kept apart so FlipMode stays free of
//              UIKit and SwiftUI for its Mac check.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
// Created: 2026-12-27
//

import SwiftUI

extension FlipMode {
    /// The ⋯ menu's row (in Screen and power): a choice showing the mode in use.
    @MainActor
    static func menuRow(selected: Binding<Int>) -> HoldMenuItem {
        .choice(String(localized: "Flip picture", comment: "⋯ menu: flip or mirror the live picture and photos for a star diagonal or refractor"),
                image: "arrow.left.and.right.righttriangle.left.righttriangle.right",
                options: allCases.map { (title: $0.shownName, value: $0.index) }, selected: selected)
    }

}
