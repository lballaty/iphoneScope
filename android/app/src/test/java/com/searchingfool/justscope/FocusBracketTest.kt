// File: android/app/src/test/java/com/searchingfool/justscope/FocusBracketTest.kt
// Description: Focus bracket (FocusBracket.kt, the iPhone's FocusBracket.swift with grid = nil): the plan centred on
//              the lens now, slid back inside 0..1 at both ends, 9 photos at No scope's wide step, spread evenly when the
//              steps do not fit, the diopter mapping both ways, the check of reached positions, log lines, record fields
//              and caption, the unsupported reasons, and the settings' exclusivity, menu value and JSON.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a816bb968860087ff, E3/E14 Android)
// Created: 2026-12-31

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class FocusBracketTest {
    private val scope = FocusBracket.step(true)
    private val noScope = FocusBracket.step(false)

    @Test fun steps() {
        assertEquals(3 / 255.0, scope, 1e-12)
        assertEquals(10 / 255.0, noScope, 1e-12)
    }

    @Test fun planCentred() {
        val p = FocusBracket.plan(5, 0.5, scope)
        assertEquals(listOf(0.476, 0.488, 0.5, 0.512, 0.524), p)
        assertEquals(listOf(0.461, 0.5, 0.539), FocusBracket.plan(3, 0.5, noScope))
        // Near to far: ascending.
        assertEquals(p.sorted(), p)
    }

    @Test fun slidesInsideAtBothEnds() {
        // At infinity (t = 1, the Scope case): the window slides below 1, keeping the step and N distinct positions.
        val far = FocusBracket.plan(5, 1.0, scope)
        assertEquals(1.0, far.last(), 1e-9)
        assertEquals(5, far.toSet().size)
        assertEquals(4 * scope, far.last() - far.first(), 0.002)
        val near = FocusBracket.plan(5, 0.0, scope)
        assertEquals(0.0, near.first(), 1e-9)
        assertEquals(5, near.toSet().size)
        // Out-of-range current values are clamped first.
        assertEquals(far, FocusBracket.plan(5, 1.7, scope))
    }

    @Test fun nineAtWideStep() {
        val p = FocusBracket.plan(9, 0.95, noScope)
        assertEquals(9, p.size)
        assertEquals(1.0, p.last(), 1e-9)
        assertEquals(8 * noScope, p.last() - p.first(), 0.002)
        for (i in 1 until p.size) assertEquals(noScope, p[i] - p[i - 1], 0.0015)
        // Steps that do not fit (9 x 0.2): spread evenly over 0..1.
        assertEquals(listOf(0.0, 0.125, 0.25, 0.375, 0.5, 0.625, 0.75, 0.875, 1.0), FocusBracket.plan(9, 0.3, 0.2))
        assertEquals(listOf(0.4), FocusBracket.plan(1, 0.4, scope))
    }

    @Test fun diopterMapping() {
        val minFocus = 10f
        assertEquals(10f, FocusBracket.diopters(0.0, minFocus), 1e-6f)
        assertEquals(0f, FocusBracket.diopters(1.0, minFocus), 1e-6f)
        assertEquals(2.5f, FocusBracket.diopters(0.75, minFocus), 1e-6f)
        assertEquals(0.75, FocusBracket.travel(2.5f, minFocus), 1e-6)
        assertEquals(1.0, FocusBracket.travel(0f, minFocus), 1e-9)
        assertEquals(0.0, FocusBracket.travel(12f, minFocus), 1e-9)
        assertEquals(1.0, FocusBracket.travel(3f, 0f), 1e-9)   // fixed focus
        for (t in listOf(0.0, 0.123, 0.5, 0.988, 1.0)) assertEquals(t, FocusBracket.travel(FocusBracket.diopters(t, 7.5f), 7.5f), 1e-6)
    }

    @Test fun checkAndLines() {
        val ok = listOf(FocusBracket.Taken(1, 0.976, 0.975, 120), FocusBracket.Taken(2, 0.988, 0.99, 80), FocusBracket.Taken(3, 1.0, 1.0, 60))
        assertNull(FocusBracket.check(ok))
        val off = ok.toMutableList().also { it[1] = FocusBracket.Taken(2, 0.988, 0.95, 600) }
        assertEquals("photo 2: asked lens 0.988, reached 0.950", FocusBracket.check(off))
        assertEquals("photo 1: asked lens 0.500, reached unknown", FocusBracket.check(listOf(FocusBracket.Taken(1, 0.5, null))))
        assertEquals("no photo taken", FocusBracket.check(emptyList()))
        assertFalse(off[1].reachedOK)
        assertTrue(ok[0].reachedOK)
        assertEquals("focus bracket F1: photo 2 of 3, lens asked 0.988, reached 0.990 (ok) after 80 ms [FOCUS_BRACKET]",
            FocusBracket.shotLine("F1", ok[1], 3))
        assertEquals("focus bracket F1: lens positions as asked [FOCUS_BRACKET]", FocusBracket.verdictLine("F1", ok))
        assertTrue(FocusBracket.verdictLine("F1", off).contains("NOT as asked"))
        assertEquals("focus bracket F1 start: 3 photos, lens now 1.000, step 0.0118 (3 of 255, Scope), positions 0.976 0.988 1.000, camera 0 [FOCUS_BRACKET]",
            FocusBracket.planLine("F1", 1.0, scope, listOf(0.976, 0.988, 1.0), "0", true))
    }

    @Test fun recordAndCaption() {
        val t = FocusBracket.Taken(2, 0.612, 0.6104)
        assertEquals(mapOf("mode" to "FocusBracket", "bracketId" to "F1234ABCD", "bracketIndex" to 2, "bracketCount" to 5,
            "focusBracketLens" to "0.612", "lensPosition" to "0.610", "focusBracketStep" to "0.0118"),
            FocusBracket.recordFields("F1234ABCD", t, 5, scope))
        assertEquals("justScope · Focus bracket 2 of 5, lens 0.612", FocusBracket.caption(2, 5, 0.612))
        assertTrue(FocusBracket.newId().matches(Regex("F[0-9A-F]{8}")))
    }

    @Test fun unsupported() {
        assertNotNull(FocusBracket.unsupportedReason(0f, true))
        assertNotNull(FocusBracket.unsupportedReason(10f, false))
        assertNull(FocusBracket.unsupportedReason(10f, true))
    }

    @Test fun settingsExclusiveAndMenu() {
        // A focus bracket turns the exposure bracket off; unknown counts go to the nearest offered.
        assertEquals(BracketSettings(0, 3, null, 5), BracketSettings(3, 3, null, 5).clamped())
        assertEquals(9, BracketSettings(focusShots = 8).clamped().focusShots)
        assertNull(BracketSettings(focusShots = 1).clamped().focusShots)
        assertTrue(BracketSettings(focusShots = 5).clamped().isFocusOn)
        assertFalse(BracketSettings(focusShots = 5).clamped().isOn)
        // The one menu: the step and Merge kept, the other kind of bracket off.
        val b = BracketSettings(3, 6, true)
        assertEquals(3, b.menuValue)
        val f = b.choosing(-9)
        assertEquals(BracketSettings(0, 6, true, 9), f)
        assertEquals(-9, f.menuValue)
        assertEquals(BracketSettings(5, 6, true, null), f.choosing(5))
        assertEquals(0, f.choosing(0).menuValue)
        assertEquals(BracketSettings.MENU_CHOICES, BracketSettings.MENU_CHOICES.map { BracketSettings().choosing(it).menuValue })
        assertEquals("focus 5 photos", BracketSettings(focusShots = 5).clamped().summary)
    }

    @Test fun cameraSettingsRoundTrip() {
        val s = CameraSettings(bracketShots = 3, focusBracketShots = 5, bracketMerge = true)
        // The focus bracket wins over a stored exposure bracket.
        assertEquals(BracketSettings(0, 3, true, 5), s.bracket)
        val back = CameraSettings.fromMap(s.toMap())
        assertEquals(s.bracket, back.bracket)
        assertEquals(true, back.bracketMerge)
        assertEquals(5, back.focusBracketShots)
        // Older saves (no keys) read as off; an unknown count reads as the nearest offered.
        assertEquals(BracketSettings(), CameraSettings.fromMap(emptyMap<String, Any>()).bracket)
        assertEquals(9, CameraSettings.fromMap(mapOf(BracketSettings.FOCUS_KEY to 12)).focusBracketShots)
    }
}
