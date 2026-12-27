// File: android/app/src/test/java/com/searchingfool/justscope/TipsTest.kt
// Description: The "!" tips' rules (Tips.kt, plan E16): the same cases as the iPhone's Tools/Tips/TipsCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class TipsTest {
    private val calm = TipInputs(singleMode = true, iso = 200, meanBrightness = 0.4, clippedFraction = 0.0)

    @Test fun whichTip() {
        assertNull(Tips.applicable(calm, true, emptySet()))
        assertEquals(Tip.DARK, Tips.applicable(calm.copy(iso = 2000), true, emptySet()))
        assertEquals(Tip.DARK, Tips.applicable(calm.copy(meanBrightness = 0.05), true, emptySet()))
        assertNull(Tips.applicable(calm.copy(iso = 2000, singleMode = false), true, emptySet()))
        assertNull(Tips.applicable(calm.copy(iso = 2000, autoExposure = false), true, emptySet()))
        assertEquals(Tip.HIGHLIGHTS, Tips.applicable(calm.copy(clippedFraction = 0.05), true, emptySet()))
        val all = calm.copy(iso = 2000, clippedFraction = 0.05, shaking = true)
        assertEquals(Tip.SHAKE, Tips.applicable(all, true, emptySet()))
        assertEquals(Tip.HIGHLIGHTS, Tips.applicable(all, true, setOf(Tip.SHAKE)))
        assertNull(Tips.applicable(all, true, Tip.entries.toSet()))
        assertNull(Tips.applicable(all, false, emptySet()))
        assertNull(Tips.applicable(all.copy(mounting = true), true, emptySet()))
        assertNull(Tips.applicable(all.copy(videoMode = true), true, emptySet()))
        assertNull(Tips.applicable(all.copy(busy = true), true, emptySet()))
        assertNull(Tips.applicable(all.copy(screenDark = true), true, emptySet()))
    }

    @Test fun briefCaptureRestartsHold() {
        val scene = TipInputs(singleMode = true, iso = 2000)
        val tip = Tips.applicable(scene, true, emptySet())
        var state = Tips.settle(0, tip, null, null)
        state = Tips.settle(3000, tip, state.candidate, state.sinceMs)
        assertEquals(Tip.DARK, state.shown)
        state = Tips.settle(3100, Tips.applicable(scene.copy(busy = true), true, emptySet()), state.candidate, state.sinceMs)
        assertNull(state.shown)
        state = Tips.settle(3200, tip, state.candidate, state.sinceMs)
        assertNull(Tips.settle(6100, tip, state.candidate, state.sinceMs).shown)
        assertEquals(Tip.DARK, Tips.settle(6200, tip, state.candidate, state.sinceMs).shown)
    }

    @Test fun settleAndStore() {
        var s = Tips.settle(1000, Tip.DARK, null, null)
        assertNull(s.shown); assertEquals(Tip.DARK, s.candidate)
        s = Tips.settle(3000, Tip.DARK, s.candidate, s.sinceMs); assertNull(s.shown)
        s = Tips.settle(4100, Tip.DARK, s.candidate, s.sinceMs); assertEquals(Tip.DARK, s.shown)
        s = Tips.settle(5000, Tip.SHAKE, s.candidate, s.sinceMs); assertNull(s.shown); assertEquals(Tip.SHAKE, s.candidate)
        s = Tips.settle(6000, null, s.candidate, s.sinceMs); assertNull(s.shown); assertNull(s.candidate)
        assertEquals(0.0, Tips.meanBrightness(intArrayOf(1, 0, 0, 0))!!, 1e-9)
        assertEquals(1.0, Tips.meanBrightness(intArrayOf(0, 0, 0, 1))!!, 1e-9)
        assertEquals(0.5, Tips.meanBrightness(intArrayOf(1, 0, 0, 1))!!, 1e-9)
        assertNull(Tips.meanBrightness(intArrayOf(0, 0)))
        assertEquals("dark,shake", Tips.stored(setOf(Tip.SHAKE, Tip.DARK)))
        assertEquals(setOf(Tip.DARK), Tips.off("dark,comet"))
    }
}
