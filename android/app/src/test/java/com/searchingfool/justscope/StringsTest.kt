// File: android/app/src/test/java/com/searchingfool/justscope/StringsTest.kt
// Description: Checks the English and Czech string files match: every values/strings*.xml file has a
//              values-cs twin with the same names (no stray Czech ones) and the same placeholders, so no screen
//              falls back to English or crashes on a format mismatch; no name is in two files. Also checks the
//              zoom-method choice (camera ratio, sensor crop, or in-app).
// Last Updated: 2026-12-24 by Claude Opus 5.5 (iphonescope review worker): every strings*.xml pair (strings_review.xml)
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

class StringsTest {
    private fun load(path: String): Map<String, String> {
        val doc = DocumentBuilderFactory.newInstance().newDocumentBuilder().parse(File(path))
        val nodes = doc.getElementsByTagName("string")
        return (0 until nodes.length).associate {
            val n = nodes.item(it)
            n.attributes.getNamedItem("name").nodeValue to n.textContent
        }
    }

    private fun placeholders(s: String) = Regex("%\\d+\\$[sd]").findAll(s).map { it.value }.sorted().toList()

    /** Every English string file (values/strings*.xml), e.g. strings.xml and strings_review.xml. */
    private fun englishFiles() = File("src/main/res/values").listFiles { f -> f.name.startsWith("strings") && f.name.endsWith(".xml") }
        .orEmpty().sortedBy { it.name }

    @Test fun czechCoversEveryEnglishString() {
        val files = englishFiles()
        assertTrue("no string files found", files.any { it.name == "strings.xml" })
        for (f in files) {
            val csFile = File("src/main/res/values-cs/${f.name}")
            assertTrue("no Czech file for ${f.name}", csFile.isFile)
            val en = load(f.path) - "app_name"
            val cs = load(csFile.path)
            assertEquals("names differ in ${f.name}", en.keys.sorted(), cs.keys.sorted())
            en.forEach { (k, v) -> assertEquals("placeholders in $k (${f.name})", placeholders(v), placeholders(cs.getValue(k))) }
        }
    }

    /** The same name in two files would make the build fail or one text hide the other. */
    @Test fun noStringNameInTwoFiles() {
        val seen = HashMap<String, String>()
        for (f in englishFiles()) load(f.path).keys.forEach { k ->
            val before = seen.put(k, f.name)
            assertTrue("$k is in ${f.name} and $before", before == null)
        }
    }

    /** Czech files exist only beside an English one (a stray Czech file would never be checked). */
    @Test fun noCzechFileWithoutEnglish() {
        val en = englishFiles().map { it.name }.toSet()
        File("src/main/res/values-cs").listFiles { f -> f.name.startsWith("strings") && f.name.endsWith(".xml") }.orEmpty().forEach {
            assertTrue("${it.name} has no English file", it.name in en)
        }
    }

    @Test fun zoomMethodChoice() {
        assertEquals(ZoomKind.RATIO, CameraMath.zoomKind(30f, 1f))      // Pixel 8 Pro and other Android 11+ phones
        assertEquals(ZoomKind.CROP, CameraMath.zoomKind(null, 8f))      // older camera drivers
        assertEquals(ZoomKind.CROP, CameraMath.zoomKind(1f, 4f))
        assertEquals(ZoomKind.SOFTWARE, CameraMath.zoomKind(1f, 1f))    // Android emulator
        assertEquals(ZoomKind.SOFTWARE, CameraMath.zoomKind(null, 1f))
    }
}
