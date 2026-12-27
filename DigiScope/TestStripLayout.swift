//
// File: DigiScope/TestStripLayout.swift
// Description: The diagnostics test strip's geometry rules that need no UIKit, so the Mac check
//              (Tools/TestStrip/TestStripLayoutCheck) compiles this file as it is: a rectangle laid out inside the
//              strip's own window converted to screen coordinates, and whether the strip's contents (its diag.set
//              field) lie inside that window. iPhone Air simulator 2026-12-27: the window sat at y 818–878 but its
//              field was drawn at y 879.7–892 (and 114–158 in a window at 68–128), because the hosting view added the
//              screen's safe area inside the small window a second time; the self-check [TEST_STRIP_OUTSIDE] uses this.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, test strip contents)
// Created: 2026-12-27
// Last Updated: 2026-12-27 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               strip and keyboard): avoidingKeyboard (the strip above the keyboard on the upright iPad remote)
//

import CoreGraphics
import Foundation

enum TestStripLayout {
    /// A rectangle in the strip window's own coordinates, in screen coordinates (the window is not transformed).
    static func screenRect(_ inWindow: CGRect, windowFrame: CGRect) -> CGRect {
        inWindow.offsetBy(dx: windowFrame.minX, dy: windowFrame.minY)
    }

    /// True when the contents (screen coordinates) are not wholly inside the window's frame, allowing half a point
    /// for rounding. An empty rectangle (not laid out yet) is never outside.
    static func contentOutside(_ content: CGRect, windowFrame: CGRect) -> Bool {
        guard !content.isNull, content.width > 0, content.height > 0 else { return false }
        return !windowFrame.insetBy(dx: -0.5, dy: -0.5).contains(content)
    }

    /// The strip's frame with the keyboard up (both in screen coordinates): a strip the keyboard overlaps sits just
    /// above it, but not above the safe area's top (then it stays at the top). No keyboard, or no overlap: unchanged.
    /// Upright iPad remote 2026-12-27: the screen ignores the keyboard (7cb4046), so the keyboard opened by diag.set
    /// covered the strip's Check button at the bottom ("diag.check covered for 10 s at (52, 1296)").
    static func avoidingKeyboard(_ frame: CGRect, keyboard: CGRect?, safeTop: CGFloat) -> CGRect {
        guard let keyboard, !keyboard.isNull, keyboard.height > 0, keyboard.intersects(frame) else { return frame }
        var moved = frame
        moved.origin.y = max(safeTop, keyboard.minY - frame.height)
        return moved
    }

    /// The error line's text, or nil when the contents fit.
    static func outsideMessage(field: CGRect, windowFrame: CGRect) -> String? {
        guard contentOutside(field, windowFrame: windowFrame) else { return nil }
        func r(_ v: CGFloat) -> String { String(format: "%.1f", Double(v)) }
        return "diag.set field at y \(r(field.minY))–\(r(field.maxY)), x \(r(field.minX))–\(r(field.maxX))"
            + " not inside its own window at y \(r(windowFrame.minY))–\(r(windowFrame.maxY)),"
            + " x \(r(windowFrame.minX))–\(r(windowFrame.maxX)): the strip's contents are drawn outside it"
    }
}
