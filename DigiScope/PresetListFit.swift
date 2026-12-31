//
// File: DigiScope/PresetListFit.swift
// Description: How tall the shutter's preset list (PresetHold.swift) may be. The list is a popover above the shutter
//              (its arrow on the bottom edge, so it never covers the shutter). It used to take its full height (up to
//              520 pt) wherever the shutter was; on the iPad remote held sideways the shutter sits about 275 pt from the
//              top, the popover could not grow past the screen's top, and its rows were drawn above the screen (iPad Air
//              run 2026-12-31, IOS-REM-STATE-MOUNTING-PRESETS: presets.row.1 at y -6 pt in English, -28 pt in Czech).
//              Now the list is at most the room between the safe area's top and the shutter, less the popover's arrow
//              and margin, and scrolls inside that. UIKit-free (Mac check Tools/PresetHold/PresetListFitCheck).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 iPad run fixes)
// Created: 2026-12-31
//

import CoreGraphics

enum PresetListFit {
    /// The list's tallest (as before): about the heading, nine rows and All settings….
    static let tallest: CGFloat = 520
    /// What the popover needs above the shutter besides the list: its arrow (13 pt), the system's margin to the safe
    /// area (about 10 pt) and a few points to spare.
    static let chrome: CGFloat = 30
    /// The least the list is given: the heading and about two rows (it scrolls). Less room than that is logged.
    static let smallest: CGFloat = 120

    /// The list's height limit for a shutter whose top is `shutterTop` pt from the window's top, with the window's
    /// safe area starting `safeTop` pt down. `shutterTop` 0 or less: not measured yet, the old limit applies.
    /// `popoverMayLeaveWindow`: on the Mac the popover is a window of its own and is not held inside the app's window.
    static func height(shutterTop: CGFloat, safeTop: CGFloat, popoverMayLeaveWindow: Bool = false) -> CGFloat {
        guard shutterTop > 0, !popoverMayLeaveWindow else { return tallest }
        return min(tallest, max(smallest, room(shutterTop: shutterTop, safeTop: safeTop)))
    }

    /// The room above the shutter for the list (may be negative on a tiny window).
    static func room(shutterTop: CGFloat, safeTop: CGFloat) -> CGFloat {
        shutterTop - max(0, safeTop) - chrome
    }

    /// The always-on line when the list opens.
    static func logLine(phone: String, shutterTop: CGFloat, safeTop: CGFloat, popoverMayLeaveWindow: Bool = false) -> String {
        let limit = height(shutterTop: shutterTop, safeTop: safeTop, popoverMayLeaveWindow: popoverMayLeaveWindow)
        if shutterTop <= 0 { return "hold.presets: list height up to \(Int(limit)) pt on the \(phone) (shutter not measured yet)" }
        if popoverMayLeaveWindow { return "hold.presets: list height up to \(Int(limit)) pt on the \(phone) (Mac: the popover may leave the window)" }
        let r = room(shutterTop: shutterTop, safeTop: safeTop)
        let note = r < smallest ? "; TOO LITTLE ROOM above the shutter, the list may reach past the top" : (limit < tallest ? "; scrolls if longer" : "")
        return "hold.presets: list height up to \(Int(limit)) pt on the \(phone) (shutter top \(Int(shutterTop)) pt, safe area top \(Int(safeTop)) pt, room \(Int(r)) pt\(note))"
    }
}
