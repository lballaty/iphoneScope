// File: android/app/src/test/java/com/searchingfool/justscope/ScopeFocusRuleTest.kt
// Description: Scope focus at infinity (ScopeFocusRule.kt): the rule for every mode × profile × event, the tap rule, the
//              save rule, the ready-made Scope presets, the one-time migration and its counts, the saved file key, that
//              "focusChosen" never counts as changed, and the shared log lines word for word (the iPhone writes the same).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/scopefocusinfinity)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScopeFocusRuleTest {
    private val nearest = 10f
    private fun profile(chosen: Boolean, manual: Boolean, lens: Double) = ScopeFocusRule.Profile("Mine", chosen, manual, lens)

    @Test fun decisionTableEveryEvent() {
        // The rule does not depend on the event: start, switch, resume, restart and load all decide the same way.
        for (e in ScopeFocusRule.Event.values()) {
            val label = e.label
            assertEquals(label, ScopeFocusRule.Decision.Leave("no scope"),
                ScopeFocusRule.decide(CameraMode.NO_SCOPE, false, false, profile(true, true, 0.4)))
            assertEquals(label, ScopeFocusRule.Decision.Leave("mounting"), ScopeFocusRule.decide(CameraMode.SCOPE, true, false, null))
            assertEquals(label, ScopeFocusRule.Decision.Leave("focus assistant"), ScopeFocusRule.decide(CameraMode.SCOPE, false, true, null))
            assertEquals(label, ScopeFocusRule.Decision.Infinity, ScopeFocusRule.decide(CameraMode.SCOPE, false, false, null))
            // A profile whose focus only came along (not chosen) never wins, whatever it holds.
            assertEquals(label, ScopeFocusRule.Decision.Infinity, ScopeFocusRule.decide(CameraMode.SCOPE, false, false, profile(false, true, 0.83)))
            assertEquals(label, ScopeFocusRule.Decision.Infinity, ScopeFocusRule.decide(CameraMode.SCOPE, false, false, profile(false, false, 0.0)))
            // Chosen on purpose: manual, auto, or ∞.
            assertEquals(label, ScopeFocusRule.Decision.Manual(0.83, "Mine"), ScopeFocusRule.decide(CameraMode.SCOPE, false, false, profile(true, true, 0.83)))
            assertEquals(label, ScopeFocusRule.Decision.Auto("Mine"), ScopeFocusRule.decide(CameraMode.SCOPE, false, false, profile(true, false, 0.0)))
            assertEquals(label, ScopeFocusRule.Decision.Infinity, ScopeFocusRule.decide(CameraMode.SCOPE, false, false, profile(true, true, 0.995)))
        }
        assertEquals(listOf("camera start", "switched to Scope", "resume", "session restart", "configuration loaded"),
            ScopeFocusRule.Event.values().map { it.label })
    }

    @Test fun lensScaleAndInfinity() {
        assertEquals(1.0, ScopeFocusRule.lensOf(0f, nearest), 1e-9)
        assertEquals(0.0, ScopeFocusRule.lensOf(nearest, nearest), 1e-9)
        assertTrue(ScopeFocusRule.atInfinity(CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = 0f), nearest))
        assertFalse("auto focus is never 'at infinity'", ScopeFocusRule.atInfinity(CameraSettings(focusMode = FocusMode.AUTO), nearest))
        // 0.8314 on the lens scale: (1 - 0.8314)^2 × 10 D.
        val d = ((1 - 0.8314) * (1 - 0.8314) * nearest).toFloat()
        assertFalse(ScopeFocusRule.atInfinity(CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = d), nearest))
        assertEquals(0.8314, ScopeFocusRule.lensOf(d, nearest), 1e-4)
        // An unknown camera (0) uses the default nearest focus, not a divide by zero.
        assertEquals(1.0, ScopeFocusRule.lensOf(0f, 0f), 1e-9)
    }

    @Test fun tapAndSaveRules() {
        assertFalse("Scope at ∞: exposure only", ScopeFocusRule.tapSetsFocus(CameraMode.SCOPE, true))
        assertTrue("Scope off ∞: the tap setting", ScopeFocusRule.tapSetsFocus(CameraMode.SCOPE, false))
        assertTrue("No scope: the tap setting", ScopeFocusRule.tapSetsFocus(CameraMode.NO_SCOPE, true))
        assertTrue(ScopeFocusRule.focusChosenOnSave(CameraMode.SCOPE, false))
        assertFalse(ScopeFocusRule.focusChosenOnSave(CameraMode.SCOPE, true))
        assertFalse(ScopeFocusRule.focusChosenOnSave(CameraMode.NO_SCOPE, false))
        val manual = CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = 0.5f)
        val m = SetupsModel().saveNew("Mine", manual, focusChosen = true).saveNew("Plain", manual)
        assertEquals(true, m.configs.getValue("Mine")[ScopeFocusRule.CHOSEN_KEY])
        assertNull(m.configs.getValue("Plain")[ScopeFocusRule.CHOSEN_KEY])
        // How it was saved is not a setting: never "changed", and loading ignores it.
        assertTrue(SetupsModel.changes(manual, m.configs.getValue("Mine")).isEmpty())
        assertEquals(manual.focusDiopters, SetupsModel.apply(m.configs.getValue("Mine"), CameraSettings()).focusDiopters, 0f)
        val p = ScopeFocusRule.profileOf("Mine", m.configs.getValue("Mine"), nearest)
        assertTrue(p.focusChosen && p.manual); assertEquals(ScopeFocusRule.lensOf(0.5f, nearest), p.lens, 1e-9)
    }

    @Test fun readyMadeScopePresetsAtInfinity() {
        val scope = SetupsModel.configOf(CameraSettings(focusMode = FocusMode.AUTO, tapMode = TapMode.FOCUS))
        val s = SetupsModel.apply(ScopeFocusRule.readyMadeAtInfinity(scope), CameraSettings())
        assertEquals(FocusMode.MANUAL, s.focusMode); assertEquals(0f, s.focusDiopters, 0f); assertEquals(TapMode.EXPOSURE, s.tapMode)
        val no = SetupsModel.configOf(CameraSettings(cameraMode = CameraMode.NO_SCOPE, tapMode = TapMode.FOCUS))
        assertEquals(no, ScopeFocusRule.readyMadeAtInfinity(no))
        // Every Scope ready-made offered: Action, the night ones, Meteors, Aurora, Birds, Landscape.
        val base = CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = 0.3f, tapMode = TapMode.FOCUS_EXPOSURE)
        val all = SetupsModel().withActionOnce(base).withNightOnce(base).first.withSkyOnce(base).first.withScenesOnce(base, emptyList()).first
        val scopeOnes = all.configs.filterValues { ScopeFocusRule.modeOf(it) == CameraMode.SCOPE }
        assertEquals(setOf("Action", "Moon", "Planets", "Stars", "Night scene", "Meteors", "Aurora", "Birds and wildlife", "Landscape"),
            scopeOnes.keys)
        for ((name, c) in scopeOnes) {
            val x = SetupsModel.apply(c, CameraSettings())
            assertEquals(name, FocusMode.MANUAL, x.focusMode); assertEquals(name, 0f, x.focusDiopters, 0f)
            assertEquals(name, TapMode.EXPOSURE, x.tapMode)
        }
    }

    @Test fun migrationCountsAndFileKey() {
        val off = CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = 0.3f)
        val configs = linkedMapOf(
            "Moon" to SetupsModel.configOf(CameraSettings(focusMode = FocusMode.AUTO, tapMode = TapMode.FOCUS_EXPOSURE)),
            "Action" to SetupsModel.configOf(off),
            "My auto" to SetupsModel.configOf(CameraSettings(focusMode = FocusMode.AUTO)),
            "My near" to SetupsModel.configOf(off),
            "Portrait" to SetupsModel.configOf(CameraSettings(cameraMode = CameraMode.NO_SCOPE, focusMode = FocusMode.AUTO)),
        )
        val model = SetupsModel(configs = configs, readyMade = mapOf("Moon" to "moon", "Action" to "action"))
        val last = CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = ((1 - 0.8314) * (1 - 0.8314) * 10).toFloat())
        val (next, nextLast, counts) = model.withScopeFocus(last)!!
        assertEquals(ScopeFocusRule.Migration(2, 1, 1, 1, counts.lastBefore), counts)
        assertEquals(0.8314, counts.lastBefore!!, 1e-4)
        fun s(n: String) = SetupsModel.apply(next.configs.getValue(n), CameraSettings())
        assertEquals(0f, s("Moon").focusDiopters, 0f); assertEquals(TapMode.EXPOSURE, s("Moon").tapMode)
        assertEquals(FocusMode.MANUAL, s("My auto").focusMode); assertEquals(0f, s("My auto").focusDiopters, 0f)
        assertEquals(0.3f, s("My near").focusDiopters, 0f); assertEquals(true, next.configs.getValue("My near")[ScopeFocusRule.CHOSEN_KEY])
        assertEquals(configs.getValue("Portrait"), next.configs.getValue("Portrait"))
        assertEquals(FocusMode.MANUAL, nextLast.focusMode); assertEquals(0f, nextLast.focusDiopters, 0f)
        assertEquals("scope focus: migration [SCOPE_FOCUS_MIGRATION] v1 – configurations: 2 ready-made and 1 own set to infinity, " +
            "1 own kept (chosen), 1 no scope unchanged; last settings: 0.8314 -> infinity", ScopeFocusRule.migrationLine(counts))
        // Once: saved as "scopeFocus": 1 and read back as done.
        val json = next.toJson()
        assertEquals(1, json.getInt(ScopeFocusRule.MIGRATION_KEY))
        assertNull(SetupsStore.parse(json).withScopeFocus(last))
        assertNull(SetupsModel().toJson().opt(ScopeFocusRule.MIGRATION_KEY))
        // Last settings already at ∞, or in No scope: unchanged.
        val atInf = CameraSettings(focusMode = FocusMode.MANUAL, focusDiopters = 0f)
        assertNull(SetupsModel().withScopeFocus(atInf)!!.third.lastBefore)
        assertNull(SetupsModel().withScopeFocus(last.copy(cameraMode = CameraMode.NO_SCOPE))!!.third.lastBefore)
        val auto = SetupsModel().withScopeFocus(CameraSettings(focusMode = FocusMode.AUTO))!!
        assertEquals(-1.0, auto.third.lastBefore!!, 0.0)
        assertTrue(ScopeFocusRule.migrationLine(auto.third).endsWith("last settings: auto -> infinity"))
        assertTrue(ScopeFocusRule.migrationLine(SetupsModel().withScopeFocus(atInf)!!.third).endsWith("last settings: unchanged"))
    }

    @Test fun logLinesWordForWord() {
        assertEquals("scope focus: infinity (camera start) [SCOPE_FOCUS_INFINITY] lens was 0.8314",
            ScopeFocusRule.infinityLine(ScopeFocusRule.Event.START, 0.8314))
        assertEquals("scope focus: infinity (resume) [SCOPE_FOCUS_INFINITY] lens was auto", ScopeFocusRule.infinityLine(ScopeFocusRule.Event.RESUME, null))
        assertEquals("scope focus: manual 0.8300 (by user) [SCOPE_FOCUS_MANUAL]", ScopeFocusRule.manualLine(0.83, null))
        assertEquals("scope focus: manual 0.6000 (by profile “Owls”) [SCOPE_FOCUS_MANUAL]", ScopeFocusRule.manualLine(0.6, "Owls"))
        assertEquals("scope focus: auto (by user) [SCOPE_FOCUS_MANUAL]", ScopeFocusRule.autoLine(null))
        assertEquals("scope focus: at infinity [SCOPE_FOCUS_CHECK] lens 1.0000 after 1 s (camera start)",
            ScopeFocusRule.checkLine(ScopeFocusRule.Event.START, 1.0, ScopeFocusRule.reached(1.0)))
        assertEquals("scope focus: WARN not at infinity [SCOPE_FOCUS_CHECK] lens 0.8314 after 1 s (camera start)",
            ScopeFocusRule.checkLine(ScopeFocusRule.Event.START, 0.8314, ScopeFocusRule.reached(0.8314)))
        assertFalse(ScopeFocusRule.reached(null))
        assertEquals("scope focus: tap sets exposure only [SCOPE_FOCUS_TAP] focus stays at infinity", ScopeFocusRule.TAP_LINE)
        assertEquals(true to "scope focus: SELF-CHECK PASS [SCOPE_FOCUS_SELF_CHECK] mode=scope want=infinity lens=1.0000 locked=yes tap=exposure",
            ScopeFocusRule.selfCheck(CameraMode.SCOPE, "infinity", 1.0, true, true))
        assertEquals(false to "scope focus: SELF-CHECK FAIL [SCOPE_FOCUS_SELF_CHECK] mode=scope want=infinity lens=0.8314 locked=yes tap=exposure",
            ScopeFocusRule.selfCheck(CameraMode.SCOPE, "infinity", 0.8314, true, true))
        assertTrue(ScopeFocusRule.selfCheck(CameraMode.SCOPE, "manual", 0.6, true, false).first)
        assertTrue(ScopeFocusRule.selfCheck(CameraMode.SCOPE, "auto", 0.6, false, false).first)
    }

    @Test fun chipShownOnlyOffInfinityInScope() {
        assertTrue(ScopeFocusRule.showsChip(CameraMode.SCOPE, mounting = false, focusHelper = false, atInfinity = false))
        assertFalse(ScopeFocusRule.showsChip(CameraMode.SCOPE, mounting = false, focusHelper = false, atInfinity = true))
        assertFalse(ScopeFocusRule.showsChip(CameraMode.NO_SCOPE, mounting = false, focusHelper = false, atInfinity = false))
        assertFalse(ScopeFocusRule.showsChip(CameraMode.SCOPE, mounting = true, focusHelper = false, atInfinity = false))
        assertFalse(ScopeFocusRule.showsChip(CameraMode.SCOPE, mounting = false, focusHelper = true, atInfinity = false))
    }
}
