//
// File: DigiScope/MoreCardSizing.swift
// Description: How tall the control panel's More… card may be (Colour, Shoot and Focus tabs; camera phone and remote),
//              and where it is drawn.
//              Operator 2026-12-29 (iPhone 13, Display Zoom, build 10): "for the more color settings it opens not as an
//              overlap slide out but it reduces the display image too tiny, which is useless of course". Since
//              2026-12-25 the card had grown to its content inside the panel, and the live picture above gave way (on
//              a 320 x 693 pt iPhone it was 78 x 104 pt with the Colour card open, build 7 device run). The rule now:
//                - stacked layout (picture above the controls; every iPhone, the iPad upright, a small Mac window):
//                  the card slides up OVER the bottom of the screen. Its bottom edge is the panel's bottom; it covers
//                  the panel (tab row, tab and shutter row) and reaches over the picture only as far as its content
//                  needs, up to 45 % of the screen's height on a phone and 55 % on an iPad or Mac. The panel keeps its
//                  height, so the live picture keeps its size and place. Panel at the over-the-picture opacity.
//                  Closed by Done, a tap outside it, or a swipe down.
//                - side column (iPad on its side, wide Mac window: controls right of the picture): the card takes the
//                  column's free height below the panel, inside the column; the picture does not change at all.
//                - never smaller than what it covers (stacked: the whole panel; column: the tallest tab), and it
//                  scrolls only when the content is taller than its limit.
//              Earlier rules this replaces: 2026-12-18 "tools should not obstruct the display window where the image
//              is" (the card then sat in the panel at the tab's height) and 2026-12-25 "compressed into a tiny window
//              that scrolls" on the iPad (the card then grew inside the panel and shrank the picture).
//              Pure (CoreGraphics only), so Tools/MoreCard/MoreCardSizingCheck checks the rule on the Mac.
//              Self-check lines: "layout self-check FAILED: More… card …" when the content would fit within the
//              limit but the card still cuts it (scrolls), or when the picture changed size while the card opened;
//              Tools/DeviceTests/check-morecard-logs.py and check-layout-logs.py fail a run on them.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
// Created: 2026-12-25
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the card is an overlay over the bottom of the screen in the stacked layout; the
//               picture keeps its size (pictureCover, pictureKept, openLine, closeLine)
//

import CoreGraphics

enum MoreCardSizing {
    /// Share of the screen's height the card may take in the stacked layout on a phone (operator brief: ~45 %).
    static let phoneShare: CGFloat = 0.45
    /// The same on an iPad or a Mac, where the picture is usually limited by its width and has room to spare.
    static let largeShare: CGFloat = 0.55
    /// Rounding allowance (points) before a card counts as scrolling or a content as not fitting.
    static let slack: CGFloat = 1

    /// Where the panel sits, and so how much room the card has.
    enum Room: Equatable {
        /// Picture above the controls: the screen's height (points) and whether it is an iPad or a Mac. The card is an
        /// overlay over the bottom of the screen (the panel and the picture's lower part); the picture keeps its size.
        case stacked(screenHeight: CGFloat, large: Bool)
        /// Controls in a column beside the picture: the height the whole panel may take in that column (its own
        /// height plus the column's free space below it), and the panel's parts other than the card (tab row,
        /// shutter row and spacing).
        case column(panelRoom: CGFloat, otherParts: CGFloat)
        /// Not measured yet: the old rule (the tallest tab).
        case unknown

        /// The card is drawn over the screen (stacked, or not measured yet), not inside a side column.
        var isOverlay: Bool {
            if case .column = self { return false }
            return true
        }

        var logText: String {
            switch self {
            case let .stacked(h, large):
                return "stacked, \(Int(((large ? largeShare : phoneShare) * 100).rounded())) % of a \(Int(h.rounded())) pt screen"
            case let .column(room, other):
                return "side column, \(Int(room.rounded())) pt for the panel less \(Int(other.rounded())) pt tab and shutter rows"
            case .unknown:
                return "not measured yet, tab height"
            }
        }
    }

    /// The tallest the card may be (points), never less than `tabArea`: the tallest tab in a side column, the whole
    /// panel in the stacked layout (the card covers it).
    static func limit(_ room: Room, tabArea: CGFloat) -> CGFloat {
        let raw: CGFloat
        switch room {
        case let .stacked(h, large): raw = h * (large ? largeShare : phoneShare)
        case let .column(panelRoom, otherParts): raw = panelRoom - otherParts
        case .unknown: raw = 0
        }
        return max(tabArea, raw.rounded(.down))
    }

    /// The card's height: its content's natural height (title row included), within the limit, never below the tab.
    static func height(natural: CGFloat, tabArea: CGFloat, limit: CGFloat) -> CGFloat {
        max(tabArea, min(natural.rounded(.up), limit))
    }

    /// The content is taller than the card: the card scrolls.
    static func scrolls(natural: CGFloat, card: CGFloat) -> Bool { natural > card + slack }

    /// The content fits within the limit (so it must not scroll).
    static func shouldFit(natural: CGFloat, limit: CGFloat) -> Bool { natural <= limit + slack }

    /// The log line for an open card (always), and whether it is a self-check failure: content that fits the limit
    /// but scrolls all the same (the card did not take its room: the defect of 2026-12-25).
    static func checkLine(tab: String, phone: String, natural: CGFloat, card: CGFloat, limit: CGFloat,
                          room: Room) -> (text: String, failed: Bool) {
        let scroll = scrolls(natural: natural, card: card)
        let failed = scroll && shouldFit(natural: natural, limit: limit)
        let facts = "content \(Int(natural.rounded())) pt, card \(Int(card.rounded())) pt, limit \(Int(limit.rounded())) pt (\(room.logText)), scrolls \(scroll ? "yes" : "no")"
        if failed {
            return ("layout self-check FAILED: More… card on the \(tab) tab (\(phone)) cut while it fits: \(facts)", true)
        }
        return ("More… card layout on the \(tab) tab (\(phone)): \(facts)", false)
    }

    // MARK: The overlay (stacked layout, operator 2026-12-29)

    /// How far the card reaches above the panel it covers (points): at most this much of the picture's bottom (less the
    /// status strip between the picture and the panel).
    static func pictureCover(card: CGFloat, panel: CGFloat) -> CGFloat { max(0, card - panel) }

    /// The picture kept its size (and so its place) while the card opened, within the rounding allowance.
    static func pictureKept(before: CGSize, open: CGSize) -> Bool {
        abs(before.width - open.width) <= slack && abs(before.height - open.height) <= slack
    }

    private static func size(_ s: CGSize) -> String { "\(Int(s.width.rounded()))x\(Int(s.height.rounded())) pt" }

    /// The line for an open card, once it has settled: the picture's size now and before the card opened, the card's
    /// size and how much of the picture it covers. A self-check failure when the picture changed size (the defect of
    /// 2026-12-29). `before` is nil when the card was open from the start (-diagShowMoreCard): nothing to compare.
    static func openLine(tab: String, phone: String, overlay: Bool, preview: CGSize, before: CGSize?, card: CGSize,
                         cover: CGFloat) -> (text: String, failed: Bool) {
        let place = overlay ? "over the picture" : "in the side column"
        let was = before.map { ", before opening \(size($0))" } ?? ""
        let facts = "preview \(size(preview))\(was), card \(size(card)), reaches \(Int(cover.rounded())) pt above the panel"
        if let before, before.width > 0, preview.width > 0, !pictureKept(before: before, open: preview) {
            return ("layout self-check FAILED: More… card on the \(tab) tab (\(phone)) resized the picture: \(facts)", true)
        }
        return ("More… card open \(place) on the \(tab) tab (\(phone)): \(facts)", false)
    }

    /// The line for a closed card: how it was closed and the picture's size.
    static func closeLine(tab: String, closedBy: String, preview: CGSize) -> String {
        "More… card closed on the \(tab) tab (\(closedBy)); preview \(size(preview))"
    }
}
