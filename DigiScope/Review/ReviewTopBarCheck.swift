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
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               device evidence): on a Mac the toolbar items are not compared (each in its own title-bar host view)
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

    /// Items laid out in the module's own content (not in the navigation bar's toolbar).
    static let contentItems: Set<String> = ["source row", "select bar"]

    /// The items whose frames can be compared. On a Mac the toolbar items sit in the window's title bar, each in its own
    /// host view, so their "global" frames all start near 0 and are not in one space: compared, Done 0–45, the quick
    /// check 0–30 and More 8–56 "overlapped" while the screenshot showed them apart (Mac remote device run 2026-12-26
    /// 08:08, Review opened from the remote). There macOS lays the toolbar out and only the content items are checked.
    static func comparable(_ items: [(name: String, frame: CGRect)], toolbarApart: Bool) -> [(name: String, frame: CGRect)] {
        toolbarApart ? items.filter { contentItems.contains($0.name) } : items
    }

    /// The log line for a check: PASS with the items, or FAILED with the problems. `state` names the screen state
    /// ("browsing", "comparing", "with quick check"), `language` the phone's language. `toolbarApart`: a Mac, whose
    /// toolbar items are not compared (named as "toolbar by macOS" in the line).
    static func line(_ items: [(name: String, frame: CGRect)], screen: CGRect, state: String, language: String,
                     toolbarApart: Bool = false) -> String {
        let checked = comparable(items, toolbarApart: toolbarApart)
        let p = problems(checked, screen: screen)
        let names = checked.filter { $0.frame.width > 0 }.map(\.name).joined(separator: ", ")
        let skipped = items.count > checked.count ? "; toolbar by macOS, not compared" : ""
        return p.isEmpty
            ? "review top bar check PASS: \(names) fit \(Int(screen.width.rounded())) pt (\(state), language \(language)\(skipped))"
            : "layout self-check FAILED: review top bar: \(p.joined(separator: "; ")) (\(state), language \(language)\(skipped))"
    }

    private static func text(_ r: CGRect) -> String {
        "\(Int(r.minX.rounded()))–\(Int(r.maxX.rounded()))"
    }
}
