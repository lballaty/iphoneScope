//
// File: Tools/ReviewMeasurements/ReviewSwipeCheck/main.swift
// Description: Mac check of ReviewSwipe (DigiScope/Review/ReviewSwipe.swift): which swipes on the fitted photo move to
//              the next or previous photo (operator 2026-12-26: no swiping between photos in Review).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, review-swipe)
// Created: 2026-12-26
//

import CoreGraphics
import Foundation

var failures = 0
func check(_ label: String, _ ok: Bool, _ detail: @autoclosure () -> String = "") {
    if ok { print("PASS \(label)") } else { print("FAIL \(label): \(detail())"); failures += 1 }
}
func step(_ dx: CGFloat, _ dy: CGFloat, predicted px: CGFloat? = nil) -> Int {
    ReviewSwipe.step(translation: CGSize(width: dx, height: dy), predicted: CGSize(width: px ?? dx, height: dy))
}

check("swipe left 80 pt: next", step(-80, 5) == 1)
check("swipe right 80 pt: previous", step(80, -5) == -1)
check("a short slow drag of 20 pt: no move", step(-20, 0, predicted: -30) == 0)
check("a quick flick of 20 pt carrying to 150 pt: next", step(-20, 0, predicted: -150) == 1)
check("a mostly vertical drag: no move", step(-60, 80) == 0)
check("a tap (no movement): no move", step(0, 0) == 0)
check("a flick predicted the other way: no move", step(-20, 0, predicted: 150) == 0)
check("the photo follows a sideways drag", ReviewSwipe.follow(CGSize(width: -40, height: 5), atFirst: false, atLast: false) == -40)
check("held back past the last photo", ReviewSwipe.follow(CGSize(width: -40, height: 0), atFirst: false, atLast: true) == -10)
check("held back before the first photo", ReviewSwipe.follow(CGSize(width: 40, height: 0), atFirst: true, atLast: false) == 10)
check("a vertical drag does not move the photo", ReviewSwipe.follow(CGSize(width: 10, height: 50), atFirst: false, atLast: false) == 0)

print(failures == 0 ? "ReviewSwipeCheck: all passed" : "ReviewSwipeCheck: \(failures) failed")
exit(failures == 0 ? 0 : 1)
