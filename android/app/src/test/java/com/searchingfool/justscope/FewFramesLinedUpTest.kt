// File: android/app/src/test/java/com/searchingfool/justscope/FewFramesLinedUpTest.kt
// Description: Lucky and Stack say so when fewer than half of their frames lined up (FewFramesLinedUp in Stacker.kt;
//              the iPhone's FewFramesLinedUp in PhotoStacker.swift): the half boundary, the 4-frame minimum, and
//              Stack's own numbers (12 taken, the sharpest 9 meant to be combined).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FewFramesLinedUpTest {
    @Test fun fewerThanHalfIsFew() {
        assertTrue(FewFramesLinedUp.isFew(used = 4, intended = 9))
        assertFalse("4.5 is not reached by 4, but 5 of 9 is more than half", FewFramesLinedUp.isFew(used = 5, intended = 9))
        assertFalse("exactly half is not few", FewFramesLinedUp.isFew(used = 5, intended = 10))
        assertTrue(FewFramesLinedUp.isFew(used = 4, intended = 10))
        assertTrue(FewFramesLinedUp.isFew(used = 1, intended = 4))
        assertFalse("under 4 meant: not judged", FewFramesLinedUp.isFew(used = 1, intended = 3))
        assertFalse(FewFramesLinedUp.isFew(used = 0, intended = 0))
    }

    @Test fun stackMeansItsSharpestNine() {
        assertEquals(9, Stacker.keep(List(Stacker.FRAMES) { it.toDouble() }).size)
        assertEquals(Stacker.FRAMES - Stacker.DROP, Stacker.keep(List(Stacker.FRAMES) { 1.0 }).size)
    }
}
