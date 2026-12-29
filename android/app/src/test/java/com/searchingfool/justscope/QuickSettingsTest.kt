// File: android/app/src/test/java/com/searchingfool/justscope/QuickSettingsTest.kt
// Description: The Settings button's quick choice (QuickSettings.kt), the iPhone's QuickSettingsCheck ported: pinned
//              first in pin order, then most recent, then the library's order, five at most, missing names left out,
//              a sixth pin refused; and in SetupsModel: loading moves a name to the front of the recent list, renaming
//              and deleting follow, and pins and recents survive the JSON file (older files without them still read).
//              The shutter hold's presets (QuickSettings.presets): pinned first, then the ready-made ones the phone has
//              in their fixed order, then recent, each once, ten at most (the iPhone's QuickSettingsCheck cases).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-screens)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter hold's presets

package com.searchingfool.justscope

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class QuickSettingsTest {
    private val all = listOf("A", "B", "C", "D", "E", "F", "G")
    private fun names(l: List<QuickSettings.Item>) = l.map { it.name }

    @Test fun nothingPinnedNothingRecentGivesTheFirstFive() {
        assertEquals(listOf("A", "B", "C", "D", "E"), names(QuickSettings.list(emptyList(), emptyList(), all)))
    }

    @Test fun pinnedFirstThenRecentThenTheRest() {
        val l = QuickSettings.list(listOf("F", "C"), listOf("G", "C", "A"), all)
        assertEquals(listOf("F", "C", "G", "A", "B"), names(l))
        assertEquals(listOf(QuickSettings.Source.PINNED, QuickSettings.Source.PINNED, QuickSettings.Source.RECENT,
            QuickSettings.Source.RECENT, QuickSettings.Source.OTHER), l.map { it.source })
    }

    @Test fun missingNamesLeftOutAndFewerThanFive() {
        assertEquals(listOf("B", "A"), names(QuickSettings.list(listOf("gone", "B"), listOf("old"), listOf("A", "B"))))
        assertEquals(emptyList<String>(), names(QuickSettings.list(emptyList(), emptyList(), emptyList())))
    }

    @Test fun recentMovesToFrontAndKeepsTen() {
        assertEquals(listOf("C", "A", "B"), QuickSettings.recentAfter("C", listOf("A", "B", "C")))
        val long = (1..12).map { "n$it" }
        assertEquals(QuickSettings.RECENT_KEPT, QuickSettings.recentAfter("x", long).size)
    }

    @Test fun upToFivePinned() {
        val five = listOf("A", "B", "C", "D", "E")
        assertNull("a sixth is refused", QuickSettings.pinned("F", true, five))
        assertEquals(five, QuickSettings.pinned("C", true, five))
        assertEquals(listOf("A", "B", "D", "E"), QuickSettings.pinned("C", false, five))
        assertEquals(listOf("A", "F"), QuickSettings.pinned("F", true, listOf("A")))
    }

    private val s = CameraSettings()
    private fun model() = SetupsModel().saveNew("Day", s).saveNew("Moon", s).saveNew("Birds", s)

    @Test fun modelLoadRenameDeleteFollow() {
        var m = model().loaded("Moon").loaded("Birds")
        assertEquals(listOf("Birds", "Moon"), m.recent)
        m = m.pin("Day", true)!!
        assertEquals(listOf("Day", "Birds", "Moon"), names(m.quickList(CameraMode.SCOPE)))
        m = m.renameConfig("Day", "Daylight")
        assertEquals(listOf("Daylight"), m.pinned)
        m = m.renameConfig("Moon", "Luna")
        assertEquals(listOf("Birds", "Luna"), m.recent)
        m = m.deleteConfig("Birds")
        assertEquals(listOf("Luna"), m.recent)
        assertNull("a configuration that does not exist is not pinned", m.pin("nope", true))
    }

    @Test fun sixthPinRefusedInTheModel() {
        var m = SetupsModel()
        (1..6).forEach { m = m.saveNew("c$it", s) }
        (1..5).forEach { m = m.pin("c$it", true)!! }
        assertNull(m.pin("c6", true))
        assertEquals(5, m.pinned.size)
    }

    @Test fun pinsAndRecentsSurviveTheFile() {
        val m = model().loaded("Moon").pin("Birds", true)!!
        val back = SetupsStore.parse(JSONObject(m.toJson().toString()))
        assertEquals(listOf("Birds"), back.pinned)
        assertEquals(listOf("Moon"), back.recent)
        // A file saved before the quick choice has neither.
        val old = SetupsStore.parse(JSONObject("""{"configs":{}}"""))
        assertEquals(emptyList<String>(), old.pinned)
        assertEquals(emptyList<String>(), old.recent)
    }

    // ---- The shutter hold's presets (Design/Press-And-Hold.md) ----
    private val library = listOf("Action", "Birds", "Moon", "Night scene", "Planets", "Stars", "Sun filter", "Video")
    private val ready = mapOf("Action" to "action", "Moon" to "moon", "Planets" to "planets", "Stars" to "stars", "Night scene" to "nightScene")
    private fun pnames(l: List<QuickSettings.Preset>) = l.map { it.name }

    @Test fun presetsPinnedThenReadyMadeThenRecentEachOnce() {
        val p = QuickSettings.presets(listOf("Video", "Moon"), listOf("Birds", "Stars", "Sun filter"), library, ready)
        assertEquals(listOf("Video", "Moon", "Action", "Planets", "Stars", "Night scene", "Birds", "Sun filter"), pnames(p))
        val P = QuickSettings.PresetSource.PINNED; val R = QuickSettings.PresetSource.READY_MADE; val N = QuickSettings.PresetSource.RECENT
        assertEquals(listOf(P, P, R, R, R, R, N, N), p.map { it.source })
    }

    @Test fun presetsEmptyWithNothingToOffer() {
        assertEquals(emptyList<String>(), pnames(QuickSettings.presets(emptyList(), emptyList(), listOf("Birds"), emptyMap())))
    }

    @Test fun presetsLeaveOutRenamedAndDeletedReadyMade() {
        // A renamed ready-made one has no id (the user's own); a deleted one is gone.
        val p = QuickSettings.presets(emptyList(), listOf("Gone"), listOf("Action", "My moon"), mapOf("Action" to "action"))
        assertEquals(listOf("Action"), pnames(p))
    }

    @Test fun presetsTenAtMostAndFivePinnedAtMost() {
        val many = (1..8).map { "U$it" }
        val p = QuickSettings.presets(many.take(5), many.takeLast(3), many + library, ready)
        assertEquals(QuickSettings.PRESET_MAX, p.size)
        assertEquals(listOf("Action", "Moon", "Planets", "Stars", "Night scene"), pnames(p).takeLast(5))
        val pinnedOnly = QuickSettings.presets(many, emptyList(), many, emptyMap())
        assertEquals(QuickSettings.COUNT, pinnedOnly.count { it.source == QuickSettings.PresetSource.PINNED })
    }

    @Test fun modelPresetListFollowsLoadsAndPins() {
        val m = model().loaded("Birds").pin("Moon", true)!!
        assertEquals(listOf("Moon", "Birds"), pnames(m.presetList(CameraMode.SCOPE)))
        assertEquals("readyMade", QuickSettings.PresetSource.READY_MADE.logName)
    }
}
