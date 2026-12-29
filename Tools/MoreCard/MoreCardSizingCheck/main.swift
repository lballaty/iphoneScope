//
// File: Tools/MoreCard/MoreCardSizingCheck/main.swift
// Description: Checks the More… card's sizing rule (DigiScope/MoreCardSizing.swift) on the Mac for the screens that
//              matter (operator 2026-12-25, iPad Pro 12.9: "compressed into a tiny window that scrolls"):
//              iPhone 12 with Display Zoom (320 x 693 pt), iPhone 13 (390 x 844 pt), iPad Pro 12.9 upright (1024 x 1366)
//              and sideways (1366 x 1024, controls in a side column), and a Mac window (wide and small). Content heights
//              are the cards' sizes estimated from their rows (Colour 340 pt: 7 sliders, 2 notes, title row; Shoot
//              300 pt; Focus 140 pt); the device suite (Tools/DeviceTests/morecard.sh) measures the real ones.
//              Also: never smaller than the tallest tab, never over 45 % of a phone's height, the self-check line
//              FAILED only when the content fits the limit but scrolls. Exit 1 on any failure.
//              Build: xcrun swiftc -o /tmp/MoreCardSizingCheck Tools/MoreCard/MoreCardSizingCheck/main.swift \
//                     DigiScope/MoreCardSizing.swift
//              (run by Tools/run-mac-checks.sh).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, morecard)
// Created: 2026-12-25
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               morecardoverlay): the overlay (stacked: floor is the panel, how far it reaches over the picture) and
//               the picture-kept self-check that FAILS a card which shrinks the picture (operator 2026-12-29)
//

import CoreGraphics
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}

let tab: CGFloat = 110  // the tallest tab, as measured on the iPhone 12 (2026-12-18)
let colour: CGFloat = 340, shoot: CGFloat = 300, focus: CGFloat = 140
/// Tab row, shutter row and the panel's spacing (the column case).
let otherParts: CGFloat = 112

func card(_ natural: CGFloat, _ room: MoreCardSizing.Room) -> (card: CGFloat, limit: CGFloat, scrolls: Bool) {
    let limit = MoreCardSizing.limit(room, tabArea: tab)
    let c = MoreCardSizing.height(natural: natural, tabArea: tab, limit: limit)
    return (c, limit, MoreCardSizing.scrolls(natural: natural, card: c))
}

// iPhone 12, Display Zoom: 320 x 693 pt, stacked.
let phone12 = MoreCardSizing.Room.stacked(screenHeight: 693, large: false)
let p12 = card(colour, phone12)
check("iPhone 320x693: limit is 45 % of the height (311 pt)", p12.limit == 311, "\(p12.limit)")
check("iPhone 320x693: the card is far taller than the old tab-height box", p12.card >= 2.5 * tab, "\(p12.card)")
check("iPhone 320x693: never more than 45 % of the screen (picture keeps the rest)", p12.card <= 693 * 0.45, "\(p12.card)")
check("iPhone 320x693: Focus card fits without scrolling", !card(focus, phone12).scrolls)
check("iPhone 320x693: Shoot card (300 pt) fits without scrolling", !card(shoot, phone12).scrolls)
check("iPhone 320x693: Colour card taller than 45 % scrolls (the only case)", p12.scrolls)
check("iPhone 320x693: that scroll is not a self-check failure (content over the limit)",
      !MoreCardSizing.checkLine(tab: "Colour", phone: "camera phone", natural: colour, card: p12.card, limit: p12.limit, room: phone12).failed)

// iPhone 13: 390 x 844 pt.
let phone13 = MoreCardSizing.Room.stacked(screenHeight: 844, large: false)
for (name, h) in [("Colour", colour), ("Shoot", shoot), ("Focus", focus)] {
    let r = card(h, phone13)
    check("iPhone 390x844: \(name) card fits without scrolling", !r.scrolls && r.card == h, "card \(r.card), limit \(r.limit)")
}

// iPad Pro 12.9 upright: stacked, large (55 %).
let padUp = MoreCardSizing.Room.stacked(screenHeight: 1366, large: true)
check("iPad 12.9 upright: limit 55 % (751 pt)", MoreCardSizing.limit(padUp, tabArea: tab) == 751)
for (name, h) in [("Colour", colour), ("Shoot", shoot), ("Focus", focus)] {
    check("iPad 12.9 upright: \(name) card fits without scrolling", !card(h, padUp).scrolls)
}
// A tall Colour card (larger text): still fits on the 12.9.
check("iPad 12.9 upright: a 600 pt card (larger text) fits", !card(600, padUp).scrolls)

// iPad Pro 12.9 sideways: controls column beside the picture. 1024 pt high less the top bar (~52) and badges (~30)
// and spacing: about 930 pt for the panel.
let padSide = MoreCardSizing.Room.column(panelRoom: 930, otherParts: otherParts)
check("iPad 12.9 sideways: the card takes the column's free height (818 pt)", MoreCardSizing.limit(padSide, tabArea: tab) == 818)
for (name, h) in [("Colour", colour), ("Shoot", shoot), ("Focus", focus)] {
    check("iPad 12.9 sideways: \(name) card fits without scrolling", !card(h, padSide).scrolls)
}
// Sideways stacked would also fit (the camera screen on an iPad, 1024 pt high, 55 %).
check("iPad 12.9 sideways stacked: Colour card fits", !card(colour, .stacked(screenHeight: 1024, large: true)).scrolls)

// Mac: a wide window (column, 1280 x 800) and a small upright one (stacked, 600 x 760).
let macWide = MoreCardSizing.Room.column(panelRoom: 800 - 90, otherParts: otherParts)
check("Mac 1280x800 window: Colour card fits in the column", !card(colour, macWide).scrolls)
check("Mac 600x760 window: Colour card fits stacked (55 %)", !card(colour, .stacked(screenHeight: 760, large: true)).scrolls)

// Floors and the unmeasured case.
check("never smaller than the tallest tab (tiny column)", MoreCardSizing.limit(.column(panelRoom: 150, otherParts: otherParts), tabArea: tab) == tab)
check("not measured yet: the old tab height", MoreCardSizing.limit(.unknown, tabArea: tab) == tab)
check("a short card is no taller than its content", card(focus, padUp).card == focus)
check("a card shorter than the tab keeps the tab height", card(60, padUp).card == tab)

// The self-check line.
let cut = MoreCardSizing.checkLine(tab: "Colour", phone: "remote", natural: 300, card: 200, limit: 751, room: padUp)
check("self-check: content that fits but is cut is FAILED", cut.failed && cut.text.hasPrefix("layout self-check FAILED: More… card on the Colour tab (remote)"), cut.text)
let ok = MoreCardSizing.checkLine(tab: "Shoot", phone: "camera phone", natural: 300, card: 300, limit: 379, room: phone13)
check("self-check: a fitting card logs its heights, scrolls no",
      !ok.failed && ok.text == "More… card layout on the Shoot tab (camera phone): content 300 pt, card 300 pt, limit 379 pt (stacked, 45 % of a 844 pt screen), scrolls no", ok.text)
check("self-check: 1 pt rounding is not a scroll", !MoreCardSizing.scrolls(natural: 301, card: 300))

// The overlay (operator 2026-12-29, iPhone 13 with Display Zoom: "it reduces the display image too tiny, which is
// useless"). Stacked, the card is drawn over the panel and the picture's bottom: its floor is the whole panel it covers,
// the panel keeps its height, and the picture its size. The panel heights are estimates (tab 110 pt + tab row, shutter
// row and spacing); the device suite logs the real ones.
check("stacked rooms are overlays", phone12.isOverlay && phone13.isOverlay && padUp.isOverlay && MoreCardSizing.Room.unknown.isOverlay)
check("a side column is not an overlay (the card stays in the column)", !padSide.isOverlay && !macWide.isOverlay)
let panel12: CGFloat = 250
let o12 = MoreCardSizing.height(natural: colour, tabArea: panel12, limit: MoreCardSizing.limit(phone12, tabArea: panel12))
check("overlay 320x693: the Colour card is held to 45 % of the screen (311 pt)", o12 == 311, "\(o12)")
let cover12 = MoreCardSizing.pictureCover(card: o12, panel: panel12)
check("overlay 320x693: it reaches only 61 pt above the panel, over the picture's bottom", cover12 == 61, "\(cover12)")
check("overlay 320x693: a short card (Focus) covers the panel and none of the picture",
      MoreCardSizing.pictureCover(card: MoreCardSizing.height(natural: focus, tabArea: panel12,
                                                              limit: MoreCardSizing.limit(phone12, tabArea: panel12)), panel: panel12) == 0)
let panelPad: CGFloat = 236
let oPad = MoreCardSizing.height(natural: colour, tabArea: panelPad, limit: MoreCardSizing.limit(padUp, tabArea: panelPad))
check("overlay iPad 12.9 upright: the Colour card fits whole (340 pt) and reaches 104 pt above the panel",
      oPad == colour && MoreCardSizing.pictureCover(card: oPad, panel: panelPad) == 104, "card \(oPad)")
check("overlay: a panel taller than the share keeps the panel's height (the card covers it whole)",
      MoreCardSizing.limit(.stacked(screenHeight: 400, large: false), tabArea: panel12) == panel12)

// The picture keeps its size: the self-check that FAILS a card which shrinks it.
let picture12 = CGSize(width: 320, height: 427)
check("picture kept: the same size passes", MoreCardSizing.pictureKept(before: picture12, open: picture12))
check("picture kept: 1 pt rounding passes", MoreCardSizing.pictureKept(before: picture12, open: CGSize(width: 320, height: 426)))
// Build 7 device run 2026-12-25: the photo was 78 x 104 pt with the Colour card open on a 320 pt iPhone.
check("picture kept: the build 7 shrink (78 x 104 pt) FAILS", !MoreCardSizing.pictureKept(before: picture12, open: CGSize(width: 78, height: 104)))
let shrank = MoreCardSizing.openLine(tab: "Colour", phone: "camera phone", overlay: true, preview: CGSize(width: 78, height: 104),
                                     before: picture12, card: CGSize(width: 304, height: 311), cover: 61)
check("open line: a resized picture is a self-check FAILED line",
      shrank.failed && shrank.text.hasPrefix("layout self-check FAILED: More… card on the Colour tab (camera phone) resized the picture"), shrank.text)
let kept = MoreCardSizing.openLine(tab: "Colour", phone: "remote", overlay: true, preview: picture12, before: picture12,
                                   card: CGSize(width: 304, height: 311), cover: 61)
check("open line: picture and card sizes in points",
      !kept.failed && kept.text == "More… card open over the picture on the Colour tab (remote): preview 320x427 pt, before opening 320x427 pt, card 304x311 pt, reaches 61 pt above the panel", kept.text)
let atLaunch = MoreCardSizing.openLine(tab: "Shoot", phone: "camera phone", overlay: false, preview: picture12, before: nil,
                                       card: CGSize(width: 480, height: 300), cover: 0)
check("open line: open from the start has nothing to compare, and names the side column",
      !atLaunch.failed && atLaunch.text.contains("in the side column") && !atLaunch.text.contains("before opening"), atLaunch.text)
check("close line: how it was closed and the picture's size",
      MoreCardSizing.closeLine(tab: "Colour", closedBy: "tap outside", preview: picture12)
        == "More… card closed on the Colour tab (tap outside); preview 320x427 pt")

print(failures == 0 ? "MoreCardSizingCheck: all passed" : "MoreCardSizingCheck: \(failures) FAILED")
exit(failures == 0 ? 0 : 1)
