// File: android/app/src/test/java/com/searchingfool/justscope/ZebraLevelTest.kt
// Description: Unit tests for zebras at a chosen level and Review's blinking blown areas (ZebraLevel.kt): thresholds per
//              level, solid against striped, unknown stored levels, and the blink mask's share.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Test

class ZebraLevelTest {
    @Test fun thresholds() {
        assertEquals(listOf(255, 250, 242, 230), ZebraLevel.CHOICES.map { ZebraLevel.threshold(it) })
        assertEquals(255, ZebraLevel.solid(100)); assertEquals(250, ZebraLevel.solid(90))
        assertEquals(98, ZebraLevel.from(97)); assertEquals(90, ZebraLevel.from(90)); assertEquals(98, ZebraLevel.from(null))
    }

    @Test fun marks() {
        assertEquals(2, ZebraLevel.mark(250, 98, 1, 0))
        assertEquals(0, ZebraLevel.mark(249, 98, 0, 0))
        assertEquals(1, ZebraLevel.mark(235, 90, 0, 0))   // (0+0)/3 = 0: on a stripe
        assertEquals(0, ZebraLevel.mark(235, 90, 3, 0))   // (3+0)/3 = 1: off
        assertEquals(2, ZebraLevel.mark(252, 90, 3, 0))
        assertEquals(0, ZebraLevel.mark(254, 100, 0, 0))
        assertEquals(2, ZebraLevel.mark(255, 100, 0, 0))
    }

    @Test fun blinkMask() {
        val px = intArrayOf(0xFFFFFFFF.toInt(), 0xFF000000.toInt(), 0xFFF00000.toInt(), 0xFF00FA00.toInt())
        val m = BlownBlink.mask(px, 2, 2, 98)
        assertEquals(listOf(true, false, false, true), m.marked.toList())
        assertEquals(0.5, m.share, 1e-9)
        assertEquals(0.75, BlownBlink.mask(px, 2, 2, 90).share, 1e-9)
    }
}
