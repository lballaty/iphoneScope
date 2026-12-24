// File: android/app/src/test/java/com/searchingfool/justscope/ManualTest.kt
// Description: The manual stays usable from the app: every section the app's "?" buttons open (Manual.ALL) exists
//              in both the Czech and the English manual, both manuals have the same section ids (so a link works in
//              either language), every link inside a manual points at a section that exists, and neither manual
//              loads anything from the internet (it must work offline, in the app and on a computer).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class ManualTest {
    private fun page(lang: String) = File("src/main/assets/manual/manual-$lang.html").readText(Charsets.UTF_8)
    private fun ids(html: String) = Regex("""\sid="([^"]+)"""").findAll(html).map { it.groupValues[1] }.toSet()

    @Test fun appLinksExistInBothLanguages() {
        for (lang in listOf("cs", "en")) {
            val have = ids(page(lang))
            val missing = Manual.ALL.filter { it !in have }
            assertTrue("manual-$lang.html is missing sections the app links to: $missing", missing.isEmpty())
        }
    }

    @Test fun bothLanguagesHaveTheSameSections() {
        val cs = ids(page("cs")); val en = ids(page("en"))
        assertEquals("sections only in Czech: ${cs - en}; only in English: ${en - cs}", cs, en)
    }

    @Test fun inPageLinksPointAtRealSections() {
        for (lang in listOf("cs", "en")) {
            val html = page(lang)
            val have = ids(html)
            val broken = Regex("""href="#([^"]+)"""").findAll(html).map { it.groupValues[1] }.filter { it !in have }.toList()
            assertTrue("manual-$lang.html has links to missing sections: $broken", broken.isEmpty())
        }
    }

    @Test fun nothingIsLoadedFromTheInternet() {
        for (lang in listOf("cs", "en")) {
            val html = page(lang)
            val loads = Regex("""<(script|link|img|iframe)[^>]+(src|href)="https?:""").findAll(html).map { it.value }.toList()
            assertTrue("manual-$lang.html loads from the internet: $loads", loads.isEmpty())
        }
    }
}
