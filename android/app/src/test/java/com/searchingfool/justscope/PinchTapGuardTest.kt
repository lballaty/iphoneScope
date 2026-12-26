// File: android/app/src/test/java/com/searchingfool/justscope/PinchTapGuardTest.kt
// Description: A tap within 0.5 s of two or more fingers being down is ignored (PinchTapGuard in PinchGestures.kt;
//              the iPhone's PinchTapGuard): the window's edges, the reason text, and a tap with no pinch before it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test

class PinchTapGuardTest {
    @Test fun tapAfterAPinchIsIgnoredForHalfASecond() {
        val g = PinchTapGuard()
        assertNull("no pinch yet: a real tap", g.ignoreReason(10_000))
        g.noteMultiTouch(10_000)
        assertEquals("two or more fingers were on the screen 0.12 s before (the end of a pinch)", g.ignoreReason(10_120))
        assertNotNull(g.ignoreReason(10_499))
        assertNull("0.5 s later it is a tap again", g.ignoreReason(10_500))
        assertNull("a clock going backwards is not a pinch", g.ignoreReason(9_000))
        assertEquals(500L, PinchTapGuard.WINDOW_MS)
    }
}
