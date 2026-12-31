// File: android/app/src/test/java/com/searchingfool/justscope/HintPlaceTest.kt
// Description: JVM tests of HintPlace (HoldUi.kt, build 13 leftovers): the camera screen's one-time hold hint sits
//              above the drift arrow badge whenever the badge shows (it covered the badge on the first screen after the
//              app's data was cleared, layout matrix AND-TAB-SHOOT 320 dp EN), and at its usual 40 dp otherwise.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 leftovers)
// Created: 2026-12-31

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class HintPlaceTest {
    @Test fun usualPlaceWithoutTheBadge() {
        assertEquals(40f, HintPlace.bottom(false, 8f))
        assertEquals(40f, HintPlace.bottom(false, 100f))
    }

    @Test fun aboveTheBadgeWhenItShows() {
        // Badge at 8 dp (the usual), 40 dp (Photo / Video switch beside it on a narrow picture), with Repeat and the loupe.
        for (lift in listOf(8f, 40f, 68f, 120f)) {
            val hint = HintPlace.bottom(true, lift)
            assertTrue("hint at $hint dp clears the badge's top at ${lift + HintPlace.DRIFT_BADGE_DP} dp",
                hint >= lift + HintPlace.DRIFT_BADGE_DP + HintPlace.GAP_DP - 0.01f)
            assertTrue(hint >= HintPlace.BOTTOM_DP)
        }
        assertEquals(42f, HintPlace.bottom(true, 8f))
    }

    @Test fun cameraScreenUsesIt() {
        val src = java.io.File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        assertTrue(src.contains("HintPlace.bottom(driftShown, driftLift)"))
        // The hint is placed after the badge's lift is known (not a fixed 40 dp).
        assertTrue(src.indexOf("HoldHintChip(hintHolds, \"camera\"") > src.indexOf("val driftLift"))
    }
}
