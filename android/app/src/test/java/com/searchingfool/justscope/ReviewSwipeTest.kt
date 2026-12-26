// File: android/app/src/test/java/com/searchingfool/justscope/ReviewSwipeTest.kt
// Description: Review's swipe between photos (ReviewSwipe.kt): the iPhone's ReviewSwipeCheck ported case by case, plus
//              Android's predicted end of a flick.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Test

class ReviewSwipeTest {
    private fun step(dx: Float, dy: Float, px: Float = dx) = ReviewSwipe.step(dx, dy, px)

    @Test fun swipesMoveOnePhoto() {
        assertEquals("swipe left 80: next", 1, step(-80f, 5f))
        assertEquals("swipe right 80: previous", -1, step(80f, -5f))
        assertEquals("a short slow drag of 20: no move", 0, step(-20f, 0f, -30f))
        assertEquals("a quick flick of 20 carrying to 150: next", 1, step(-20f, 0f, -150f))
        assertEquals("a mostly vertical drag: no move", 0, step(-60f, 80f))
        assertEquals("a tap: no move", 0, step(0f, 0f))
        assertEquals("a flick predicted the other way: no move", 0, step(-20f, 0f, 150f))
        assertEquals("exactly 50 sideways moves", 1, step(-50f, 0f))
    }

    @Test fun photoFollowsTheFinger() {
        assertEquals(-40f, ReviewSwipe.follow(-40f, 5f, atFirst = false, atLast = false))
        assertEquals("held back past the last photo", -10f, ReviewSwipe.follow(-40f, 0f, atFirst = false, atLast = true))
        assertEquals("held back before the first photo", 10f, ReviewSwipe.follow(40f, 0f, atFirst = true, atLast = false))
        assertEquals("a vertical drag does not move the photo", 0f, ReviewSwipe.follow(10f, 50f, atFirst = false, atLast = false))
    }

    @Test fun flickPrediction() {
        assertEquals(-120f, ReviewSwipe.predicted(-20f, -400f), 1e-4f)
        assertEquals(1, step(-20f, 0f, ReviewSwipe.predicted(-20f, -400f)))
        assertEquals(0, step(-20f, 0f, ReviewSwipe.predicted(-20f, -300f)))
    }
}
