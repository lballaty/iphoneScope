// File: android/app/src/test/java/com/searchingfool/justscope/QuickSettingsTest.kt
// Description: The Settings button's quick choice (QuickSettings.kt), the iPhone's QuickSettingsCheck ported: pinned
//              first in pin order, then most recent, then the library's order, five at most, missing names left out,
//              a sixth pin refused; and in SetupsModel: loading moves a name to the front of the recent list, renaming
//              and deleting follow, and pins and recents survive the JSON file (older files without them still read).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-screens)
// Created: 2026-12-25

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
        assertEquals(listOf("Day", "Birds", "Moon"), names(m.quickList))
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
}
