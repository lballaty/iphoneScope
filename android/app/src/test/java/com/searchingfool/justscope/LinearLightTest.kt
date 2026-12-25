// File: android/app/src/test/java/com/searchingfool/justscope/LinearLightTest.kt
// Description: Unit tests for the sRGB <-> linear-light tables: known points of the sRGB curve, every 8-bit level
//              survives linear and back, toLevel rounds at the midpoints between levels, the 16-bit conversions
//              round-trip within a 40th of an 8-bit level, and linear luma uses the iPhone's weights.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.abs

class LinearLightTest {
    @Test fun knownPointsOfTheCurve() {
        assertEquals(0f, LinearLight.fromLevel(0), 0f)
        assertEquals(1f, LinearLight.fromLevel(255), 1e-6f)
        assertEquals(0.2140, LinearLight.toLinear(0.5), 1e-4)              // mid-grey is about 21 % of the light
        assertEquals(0.2159, LinearLight.fromLevel(128).toDouble(), 1e-4)   // level 128 is 0.502 encoded
        assertEquals(10 / 255.0 / 12.92, LinearLight.fromLevel(10).toDouble(), 1e-7)   // the straight part near black
        assertEquals(0.5, LinearLight.toLinear(LinearLight.toEncoded(0.5)), 1e-12)
        assertEquals(0.002, LinearLight.toLinear(LinearLight.toEncoded(0.002)), 1e-12)
    }

    @Test fun levelsSurviveAndRoundAtMidpoints() {
        for (k in 0..255) assertEquals("level $k", k, LinearLight.toLevel(LinearLight.fromLevel(k)))
        for (k in 0..254) {
            val mid = LinearLight.toLinear((k + 0.5) / 255.0)
            assertEquals("just below the midpoint above $k", k, LinearLight.toLevel((mid * 0.9999).toFloat()))
            assertEquals("just above the midpoint above $k", k + 1, LinearLight.toLevel((mid * 1.0001).toFloat()))
        }
        assertEquals(0, LinearLight.toLevel(-0.1f)); assertEquals(0, LinearLight.toLevel(Float.NaN))
        assertEquals(255, LinearLight.toLevel(1.5f))
    }

    @Test fun sixteenBitRoundTrip() {
        var worst = 0
        for (e in 0..65535) worst = maxOf(worst, abs(LinearLight.linear16ToEncoded16(LinearLight.encoded16ToLinear16(e)) - e))
        assertTrue("worst 16-bit round trip $worst (a level is 257)", worst <= 7)
        assertEquals(LinearLight.fromLevel(77).toDouble(), LinearLight.fromEncoded16(77 * 257).toDouble(), 1e-6)
        assertEquals(0, LinearLight.encoded16ToLinear16(0)); assertEquals(65535, LinearLight.encoded16ToLinear16(65535))
    }

    @Test fun lumaUsesTheIphoneWeightsOnLinearChannels() {
        val red = (0xFF shl 24) or (255 shl 16)
        assertEquals(0.299f, LinearLight.luma(red), 1e-6f)
        val grey = (0xFF shl 24) or 0x808080
        assertEquals(LinearLight.fromLevel(128), LinearLight.luma(grey), 1e-6f)
        assertEquals(LinearLight.luma(grey), AstroPixels.linearLuma(grey), 0f)
    }
}
