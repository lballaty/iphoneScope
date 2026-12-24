// File: android/app/src/test/java/com/searchingfool/justscope/WhiteBalanceTest.kt
// Description: Unit tests for manual white balance: daylight is near neutral, warm light boosts blue (picture
//              gets bluer when Temp is set low), gains never drop below 1, tint changes green only, and the
//              temperature read back from gains matches the one set.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class WhiteBalanceTest {
    @Test fun daylightIsNearNeutral() {
        val g = WhiteBalance.gains(6500f, 0f)
        assertTrue("R ${g[0]} B ${g[2]}", g[0] < 1.15f && g[2] < 1.15f)
    }

    @Test fun lowTemperatureBoostsBlue() {
        val g = WhiteBalance.gains(3000f, 0f)
        assertTrue("blue gain ${g[2]} > red gain ${g[0]}", g[2] > g[0] * 1.5f)
        assertEquals(1f, g.min(), 1e-6f)
    }

    @Test fun tintChangesGreenOnly() {
        val a = WhiteBalance.gains(5000f, 0f); val b = WhiteBalance.gains(5000f, 50f)
        assertEquals(a[0] / a[2], b[0] / b[2], 1e-4f)
        assertTrue("magenta tint lowers green relative to red", b[1] / b[0] < a[1] / a[0])
    }

    @Test fun roundTrip() {
        for (k in listOf(3000, 4500, 5500, 7000, 9000)) {
            val g = WhiteBalance.gains(k.toFloat(), 0f)
            val back = WhiteBalance.kelvinFromGains(g[0], g[2])
            assertTrue("$k -> $back", kotlin.math.abs(back - k) <= 100)
        }
    }
}
