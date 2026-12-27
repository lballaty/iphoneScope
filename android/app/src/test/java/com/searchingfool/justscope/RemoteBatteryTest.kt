// File: android/app/src/test/java/com/searchingfool/justscope/RemoteBatteryTest.kt
// Description: The scope phone's battery on the browser remote (E5, RemoteBattery.kt and assets/remote/index.html):
//              the percentage from the battery broadcast (unknown as −1), the gap that the page would have shown as
//              unavailable, the log fields with the actual values, and the page's ring: captioned and read aloud as
//              the scope phone in English and Czech, a dash once its state is older than the same limit as the app's,
//              refreshed on every state loop, and no attempt to show the computer's own battery.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, remotebatteryandroid, E5)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class RemoteBatteryTest {
    private val page = File("src/main/assets/remote/index.html").readText()

    @Test fun percentFromTheBroadcast() {
        assertEquals(82, RemoteBattery.percent(82, 100))
        assertEquals(50, RemoteBattery.percent(1, 2))
        assertEquals(-1, RemoteBattery.percent(-1, 100))
        assertEquals(-1, RemoteBattery.percent(50, 0))
        assertEquals(100, RemoteBattery.percent(120, 100))
    }

    @Test fun gapLongEnoughToShowUnavailable() {
        assertNull("first request", RemoteBattery.gapSeconds(null, 5_000))
        assertNull("half-second polls", RemoteBattery.gapSeconds(1_000, 1_500))
        assertNull("exactly the limit", RemoteBattery.gapSeconds(0, RemoteBattery.STALE_AFTER_MS))
        assertEquals(12L, RemoteBattery.gapSeconds(0, 12_400))
    }

    @Test fun logFieldsCarryTheValues() {
        assertEquals(mapOf("percent" to 82, "previous" to 85), RemoteBattery.logFields(82, 85))
        assertEquals(mapOf("percent" to "unknown (page shows unavailable)", "previous" to "none (first state)"), RemoteBattery.logFields(-1, null))
        assertEquals("unknown", RemoteBattery.logFields(40, -1)["previous"])
    }

    @Test fun pageStaleLimitMatchesTheApp() {
        val ms = Regex("""const BATT_STALE_MS = (\d+);""").find(page)?.groupValues?.get(1)?.toLong()
        assertEquals(RemoteBattery.STALE_AFTER_MS, ms)
        // The ring is unavailable (dash, no fill) when the reading is unknown or older than the limit.
        assertTrue(page.contains("""pct >= 0 && ageMs <= BATT_STALE_MS"""))
        assertTrue(page.contains("""text: ok ? String(p) : "–""""))
        assertTrue(page.contains(""".batt.none .fill { display:none; }"""))
    }

    @Test fun pageRingIsLabelledInBothLanguages() {
        assertTrue(page.contains("""<span id="battScope" class="batt none" role="img" aria-label="">"""))
        assertTrue(page.contains("""data-t="battScope""""))
        for (s in listOf("""battScope: "Scope phone"""", """battAria: n => `Scope phone battery: ${'$'}{n} %`""",
                         """battNone: "Scope phone battery: unavailable"""",
                         """battScope: "Kamera"""", """battAria: n => `Baterie telefonu s kamerou: ${'$'}{n} %`""",
                         """battNone: "Baterie telefonu s kamerou: údaj není k dispozici"""")) {
            assertTrue("page has $s", page.contains(s))
        }
        assertTrue("aria label set from the reading", page.contains("""el.setAttribute("aria-label", v.spoken)"""))
    }

    @Test fun pageRefreshesFromEveryStateAndEveryLoop() {
        assertTrue(page.contains("""battVal = typeof s.battery === "number" ? s.battery : -1; battAt = Date.now(); showBattery();"""))
        assertTrue(page.contains("""showBattery();   // a state that stops arriving turns the battery into a dash"""))
        assertFalse("the computer's own battery is not shown", page.contains("getBattery"))
    }
}
