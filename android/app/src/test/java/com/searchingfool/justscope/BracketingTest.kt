// File: android/app/src/test/java/com/searchingfool/justscope/BracketingTest.kt
// Description: Unit tests for exposure bracketing (Bracketing.kt, the iPhone's Bracketing.swift): settings and clamping,
//              the order of offsets, EV texts, the auto plan within the camera's range, the manual plan (shutter first,
//              then ISO), the log line, record fields and caption.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BracketingTest {
    @Test fun settings() {
        assertFalse(BracketSettings().isOn)
        assertEquals(listOf(0.0), BracketSettings().offsets)
        assertEquals(listOf(0.0, -1.0, 1.0, -2.0, 2.0), BracketSettings(5, 3).offsets)
        assertEquals(listOf(0.0, -2.0, 2.0), BracketSettings(3, 6).offsets)
        assertEquals(BracketSettings(5, 6), BracketSettings(9, 7).clamped())
        assertEquals(BracketSettings(3, 3), BracketSettings(4, 4).clamped())
        assertEquals(BracketSettings(0, 1), BracketSettings(1, 1).clamped())
        assertEquals("3 photos, ⅔ EV steps (0, -0.7, +0.7)", BracketSettings(3, 2).summary)
        assertEquals("off", BracketSettings.OFF.summary)
        assertEquals("⅓ EV", BracketSettings.stepText(1))
        assertEquals("2 EV", BracketSettings.stepText(6))
    }

    @Test fun evTexts() {
        assertEquals("-0.7", Bracketing.evText(-2.0 / 3))
        assertEquals("+1", Bracketing.evText(1.0))
        assertEquals("-1", Bracketing.evText(-1.0))
        assertEquals("+0.3", Bracketing.evText(1.0 / 3))
        assertEquals("0", Bracketing.evText(0.0))
        assertEquals("-2", Bracketing.evText(-2.0))
    }

    @Test fun autoPlanClamped() {
        val p = Bracketing.autoPlan(BracketSettings(5, 6), currentBias = 1.0, minBias = -8.0, maxBias = 4.0)
        assertEquals(listOf(1.0, -1.0, 3.0, -3.0, 4.0), p.map { it.targetBias })
        assertEquals(listOf(false, false, false, false, true), p.map { it.limited })
        assertEquals(listOf(1, 2, 3, 4, 5), p.map { it.index })
    }

    @Test fun manualPlanShutterThenIso() {
        val p = Bracketing.manualPlan(BracketSettings(3, 6), duration = 1.0 / 500, iso = 100.0,
            minDuration = 1.0 / 4000, maxDuration = 1.0 / 250, minISO = 50.0, maxISO = 3200.0)
        assertEquals(1.0 / 500, p[0].duration!!, 1e-12); assertEquals(100.0, p[0].iso!!, 1e-9)
        assertEquals(1.0 / 2000, p[1].duration!!, 1e-12); assertEquals(100.0, p[1].iso!!, 1e-9)
        // +2 EV: shutter stops at 1/250 (+1), ISO makes up the other stop.
        assertEquals(1.0 / 250, p[2].duration!!, 1e-12); assertEquals(200.0, p[2].iso!!, 1e-6)
        assertFalse(p[2].limited)
        val lim = Bracketing.manualPlan(BracketSettings(3, 6), 1.0 / 4000, 50.0, 1.0 / 4000, 1.0 / 250, 50.0, 3200.0)
        assertTrue(lim[1].limited)
    }

    @Test fun lineFieldsCaption() {
        val s = Bracketing.Shot(2, -1.0, targetBias = -0.5)
        assertEquals("bracket B1234ABCD: photo 2 of 3 at -1 EV, camera bias -0.50 [BRACKET]", Bracketing.shotLine("B1234ABCD", s, 3))
        val m = Bracketing.Shot(3, 2.0, duration = 0.004, iso = 200.0, limited = true)
        assertEquals("bracket B1: photo 3 of 5 at +2 EV, 1/250 s ISO 200 (limited by the camera's range) [BRACKET]", Bracketing.shotLine("B1", m, 5))
        assertEquals(mapOf("bracketId" to "B1", "bracketIndex" to 2, "bracketCount" to 3, "bracketEV" to "-1"), Bracketing.recordFields("B1", s, 3))
        assertEquals("Bracket 2 of 3, -1 EV", Bracketing.caption(s, 3))
        // bracketEV as the iPhone's record writes it (SetupRecord.number, 2 decimals).
        assertEquals(listOf("-0.67", "1", "0", "0.33", "-4"), listOf(-2.0 / 3, 1.0, 0.0, 1.0 / 3, -4.0).map(Bracketing::recordEV))
        assertTrue(Bracketing.newId().matches(Regex("B[0-9A-F]{8}")))
    }
}
