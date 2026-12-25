// File: android/app/src/test/java/com/searchingfool/justscope/FixedColoursTest.kt
// Description: Every screen takes its colours from the theme in use (Design/Themes.md; ThemeUi.kt `th`). This scans
//              the app's Kotlin sources for fixed colour literals (Color(0x…), Color.White / Black / Red / …, Color(r, g,
//              b) with numbers, parseColor("#…")) and fails on any that is not on the allowlist. A line is allowlisted
//              by a comment on it, "// fixed colour: <reason>", saying why that colour must stay the same in every
//              theme (the night filter, screen off, the QR code, marks on the picture). A new hard-coded colour fails
//              here with the file and line; use a role (th.text, th.action, th.on, …) or add the comment with a reason.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-themes)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class FixedColoursTest {
    private val sources = File("src/main/java/com/searchingfool/justscope")

    companion object {
        /** Fixed colour literals as Compose and Android spell them. ThemeColor(…) (the theme data) is not one. */
        val LITERAL = Regex(
            """(?<![A-Za-z_])Color\(\s*0x|(?<![A-Za-z_])Color\.(White|Black|Red|Green|Blue|Yellow|Gray|LightGray|DarkGray|Cyan|Magenta)\b""" +
                """|(?<![A-Za-z_])Color\(\s*[0-9.]+f?\s*,\s*[0-9.]+f?\s*,|parseColor\(\s*"#|\bScopeYellow\b""")
        const val MARK = "// fixed colour:"

        /** The literals in [text], as "line: code" for those without the allowlist comment and its reason. */
        fun unlisted(text: String): List<Int> = text.lines().mapIndexedNotNull { i, line ->
            if (!LITERAL.containsMatchIn(line)) return@mapIndexedNotNull null
            val reason = line.substringAfter(MARK, "").trim()
            if (MARK in line && reason.length >= 10) null else i + 1
        }
    }

    @Test fun noFixedColoursOutsideTheAllowlist() {
        val files = sources.listFiles { f -> f.name.endsWith(".kt") }!!.sortedBy { it.name }
        assertTrue("no sources found", files.size > 50)
        val found = files.flatMap { f ->
            val lines = f.readLines()
            unlisted(f.readText()).map { n -> "${f.name}:$n  ${lines[n - 1].trim()}" }
        }
        assertEquals("Fixed colours outside the allowlist: use a theme role (th.…) or add \"$MARK <reason>\"",
            emptyList<String>(), found)
    }

    /** The allowlist stays short: each entry is a deliberate exception, listed here so growth is a visible decision. */
    @Test fun allowlistIsSmallAndReasoned() {
        val listed = sources.listFiles { f -> f.name.endsWith(".kt") }!!.flatMap { f ->
            f.readLines().filter { LITERAL.containsMatchIn(it) && MARK in it }.map { f.name }
        }.groupingBy { it }.eachCount()
        assertEquals(mapOf("CameraScreen.kt" to 3, "Overlays.kt" to 3, "RemoteSheet.kt" to 2, "ManualScreen.kt" to 1), listed.toSortedMap().toMap())
    }

    /** The scanner itself: it must catch each spelling and pass the allowed ones. */
    @Test fun scannerCatchesEachSpelling() {
        val bad = listOf("Text(x, color = Color.White)", "Modifier.background(Color(0xFF1C1C1E))", "tint = Color.Gray",
            "drawRect(Color(0.5f, 0.5f, 0.5f))", "setBackgroundColor(android.graphics.Color.parseColor(\"#111113\"))",
            "color = ScopeYellow", "Color.Black.copy(alpha = 0.4f)", "Color(0xFF000000) // fixed colour: x")
        bad.forEach { assertEquals(it, listOf(1), unlisted(it)) }
        val good = listOf("Text(x, color = th.text)", "ThemeColor(0xFF000000L)", "Color(argb)", "Color.Transparent",
            "Color(g, g, g)", "Color.hsv(h, 1f, 1f)", "Color(0xFF000000) // fixed colour: the screen-off black, as the display")
        good.forEach { assertEquals(it, emptyList<Int>(), unlisted(it)) }
    }
}
