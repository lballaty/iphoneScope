// File: android/app/src/test/java/com/searchingfool/justscope/StringsTest.kt
// Description: Checks the English and Czech string files match: every English text has a Czech one (and no
//              stray Czech ones), with the same placeholders, so no screen falls back to English or crashes on a
//              format mismatch. Also checks the zoom-method choice (camera ratio, sensor crop, or in-app).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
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

    @Test fun czechCoversEveryEnglishString() {
        val en = load("src/main/res/values/strings.xml") - "app_name"
        val cs = load("src/main/res/values-cs/strings.xml")
        assertEquals("names differ", en.keys.sorted(), cs.keys.sorted())
        en.forEach { (k, v) -> assertEquals("placeholders in $k", placeholders(v), placeholders(cs.getValue(k))) }
    }

    @Test fun zoomMethodChoice() {
        assertEquals(ZoomKind.RATIO, CameraMath.zoomKind(30f, 1f))      // Pixel 8 Pro and other Android 11+ phones
        assertEquals(ZoomKind.CROP, CameraMath.zoomKind(null, 8f))      // older camera drivers
        assertEquals(ZoomKind.CROP, CameraMath.zoomKind(1f, 4f))
        assertEquals(ZoomKind.SOFTWARE, CameraMath.zoomKind(1f, 1f))    // Android emulator
        assertEquals(ZoomKind.SOFTWARE, CameraMath.zoomKind(null, 1f))
    }
}
