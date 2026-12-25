//
// File: DigiScope/Review/ReviewTopBarCheck.swift
// Description: Layout self-check of the review module's top: the toolbar items (Done, the scope quick check, the
//              title, Compare or Cancel, More) and the source row (Recent · justScope · All) must not overlap one
//              another and must lie inside the screen's width (operator 2026-12-25, iPhone 12 at 320 × 693 pt Display
//              Zoom: "the tabs seem to overlap in the photo review making them unreadable at some times").
//              ReviewRootView reports each item's frame on screen; `problems` names every overlap and every item
//              outside; ReviewRootView logs "review top bar check PASS …" or "layout self-check FAILED: review top
//              bar: …" when the result changes. Pure (CoreGraphics), checked on a Mac:
//              Tools/ReviewMeasurements/ReviewTopBarCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review bar)
// Created: 2026-12-25
//

import CoreGraphics
import Foundation

enum ReviewTopBarCheck {
    /// Overlaps up to this (pt) are rounding, not an overlap.
    static let tolerance: CGFloat = 0.5

    /// Every pair of items that overlap and every item that reaches outside `screen` horizontally (by more than the
    /// tolerance), as readable lines. Empty: the top fits. Items with an empty frame (not shown) are skipped.
    static func problems(_ items: [(name: String, frame: CGRect)], screen: CGRect) -> [String] {
        let shown = items.filter { $0.frame.width > 0 && $0.frame.height > 0 }
        var out: [String] = []
        for item in shown where item.frame.minX < screen.minX - tolerance || item.frame.maxX > screen.maxX + tolerance {
            out.append("\(item.name) \(text(item.frame)) outside the screen \(Int(screen.minX.rounded()))–\(Int(screen.maxX.rounded())) pt")
        }
        for i in shown.indices {
            for j in shown.indices where j > i {
                let o = shown[i].frame.intersection(shown[j].frame)
                if !o.isNull, o.width > tolerance, o.height > tolerance {
                    out.append("\(shown[i].name) \(text(shown[i].frame)) overlaps \(shown[j].name) \(text(shown[j].frame)) by \(Int(o.width.rounded())) pt")
                }
            }
        }
        return out
    }

    /// The log line for a check: PASS with the items, or FAILED with the problems. `state` names the screen state
    /// ("browsing", "comparing", "with quick check"), `language` the phone's language.
    static func line(_ items: [(name: String, frame: CGRect)], screen: CGRect, state: String, language: String) -> String {
        let p = problems(items, screen: screen)
        let names = items.filter { $0.frame.width > 0 }.map(\.name).joined(separator: ", ")
        return p.isEmpty
            ? "review top bar check PASS: \(names) fit \(Int(screen.width.rounded())) pt (\(state), language \(language))"
            : "layout self-check FAILED: review top bar: \(p.joined(separator: "; ")) (\(state), language \(language))"
    }

    private static func text(_ r: CGRect) -> String {
        "\(Int(r.minX.rounded()))–\(Int(r.maxX.rounded()))"
    }
}
