//
// File: DigiScope/MoreCardSizing.swift
// Description: How tall the control panel's More… card may be (Colour, Shoot and Focus tabs; camera phone and remote).
//              Operator 2026-12-25 (iPad Pro 12.9, build 1.1.0 (8)): "the setting of colors under more is compressed into
//              a tiny window that scrolls on the ipad this is not usable". The card was held to the tallest tab's height
//              (~110 pt). The rule now, still never over the picture (operator 2026-12-18):
//                - stacked layout (picture above the controls; every iPhone, the iPad upright): the card grows to its
//                  content, up to 45 % of the screen's height on a phone and 55 % on an iPad or Mac; the picture above
//                  gives way while the card is open and comes back on Done. On an iPad the picture is usually limited
//                  by its width, so the card first takes the empty bands beside it.
//                - side column (iPad on its side, wide Mac window: controls right of the picture): the card takes the
//                  column's free height below the panel; the picture does not change at all.
//                - never smaller than the tallest tab (the old height), and it scrolls only when the content is taller
//                  than that limit.
//              Pure (CoreGraphics only), so Tools/MoreCard/MoreCardSizingCheck checks the rule on the Mac.
//              The self-check line: "layout self-check FAILED: More… card …" when the content would fit within the
//              limit but the card still cuts it (scrolls); Tools/DeviceTests/check-morecard-logs.py fails a run on it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
// Created: 2026-12-25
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
        /// Picture above the controls: the screen's height (points) and whether it is an iPad or a Mac.
        case stacked(screenHeight: CGFloat, large: Bool)
        /// Controls in a column beside the picture: the height the whole panel may take in that column (its own
        /// height plus the column's free space below it), and the panel's parts other than the card (tab row,
        /// shutter row and spacing).
        case column(panelRoom: CGFloat, otherParts: CGFloat)
        /// Not measured yet: the old rule (the tallest tab).
        case unknown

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

    /// The tallest the card may be (points), never less than the tallest tab.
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
}
