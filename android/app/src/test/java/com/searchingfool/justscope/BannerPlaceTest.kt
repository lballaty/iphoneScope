// File: android/app/src/test/java/com/searchingfool/justscope/BannerPlaceTest.kt
// Description: The camera screen's banner ("Photo saved", errors) sits below the top-left badge column (BannerPlace in
//              CameraScreen.kt). Build 13 layout matrix 2026-12-31 (AND-STATE-TRIGGER-SAVED, the emulator at 320 dp): the
//              banner, centred at 30 dp, lay over the ARMED badge when a trigger photo was saved.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 leftovers)
// Created: 2026-12-31
package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class BannerPlaceTest {
    @Test
    fun onlyTheShakeDotKeepsTheBannerAt30dp() {
        assertEquals(30f, BannerPlace.top(10f), 0.01f)
        assertEquals(30f, BannerPlace.top(0f), 0.01f)
    }

    @Test
    fun anArmedBadgePutsTheBannerBelowIt() {
        // Shake dot (10 dp) + ARMED badge (4 dp gap + 22 dp) = 36 dp of column: the banner starts under its bottom.
        val column = 36f
        val top = BannerPlace.top(column)
        assertTrue("banner at $top dp must start below the column's bottom (${BannerPlace.COLUMN_PAD_DP + column} dp)",
            top >= BannerPlace.COLUMN_PAD_DP + column + BannerPlace.GAP_DP)
    }

    @Test
    fun moreBadgesPushItFurther() {
        assertTrue(BannerPlace.top(80f) > BannerPlace.top(36f))
    }
}
