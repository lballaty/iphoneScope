// File: android/app/src/test/java/com/searchingfool/justscope/SessionLogTest.kt
// Description: Review's session log (SessionLog.kt, plan E18): the same cases as the iPhone's
//              Tools/ReviewMeasurements/SessionLogCheck (columns, quoting, numbers with a point, oldest first, no place
//              when the photo has none, summary counts, file name).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E18)
// Created: 2026-12-27

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class SessionLogTest {
    private val t0 = 1_767_000_000_000L   // 2025-12-29 09:20:00 UTC
    private val a = SessionLogRow(takenMs = t0 + 120_000, fileName = "justScope_b.jpg", session = "Dawn", framing = "Railing, east",
        configuration = "Birds", mode = "Single", flagged = true, latitude = 38.690831, longitude = -9.216671, elevationDeg = 12.34, headingDeg = 271.0,
        scopeMode = "No scope")
    private val b = SessionLogRow(takenMs = t0, fileName = "justScope_a.jpg", session = "Dawn", configuration = "He said \"hi\"",
        mode = "Burst", rejected = true)
    private val c = SessionLogRow(fileName = "no-date.jpg")

    @Test fun csvRows() {
        val lines = SessionLog.csv(listOf(a, c, b)).split("\r\n").filter { it.isNotEmpty() }
        // E23 added "Scope mode" last (as the iPhone).
        assertEquals("Time (UTC),File,Session,Framing,Configuration,Mode,Marked,Latitude,Longitude,Elevation angle (deg),Bearing (deg),Scope mode", lines[0])
        assertEquals(4, lines.size)
        assertTrue(lines[1].contains("justScope_a") && lines[2].contains("justScope_b") && lines[3].contains("no-date"))
        assertTrue(lines[1], lines[1].startsWith("2025-12-29T09:20:00Z,"))
        assertTrue(lines[2].contains("\"Railing, east\""))
        assertTrue(lines[1].contains("\"He said \"\"hi\"\"\""))
        assertTrue(lines[2].contains(",flagged,") && lines[1].contains(",rejected,"))
        assertTrue(lines[2], lines[2].endsWith(",38.690831,-9.216671,12.3,271,No scope"))
        assertTrue("no place (nor mode) when the photo has none", lines[1].endsWith(",,,,,"))
        assertEquals("1234.5", SessionLog.number(1234.5, 1))
        assertEquals(SessionLog.HEADER.joinToString(",") + "\r\n", SessionLog.csv(emptyList()))
    }

    @Test fun exportPrivacyAndLineBreaks() {
        for (sep in listOf("\r", "\n", "\r\n")) {
            val pasted = "first" + sep + "second"
            assertEquals("\"$pasted\"", SessionLog.field(pasted))
        }
        assertEquals(mapOf("code" to "SESSION_LOG_NOT_WRITTEN", "photos" to 3), SessionLog.failureCounts(3))
        assertEquals(2, SessionLog.placeCount(listOf(a.copy(latitude = 49.00049), a.copy(latitude = 49.00051))))
    }

    @Test fun aSecondExportCannotReplaceAnAlreadySharedFile() {
        val cache = java.nio.file.Files.createTempDirectory("session-log-test").toFile()
        try {
            val first = SessionLog.exportDirectory(cache).resolve("same.csv")
            first.writeText("first")
            val second = SessionLog.exportDirectory(cache).resolve("same.csv")
            second.writeText("second")
            assertEquals("first", first.readText())
            assertEquals(cache.resolve("session-log/exports"), second.parentFile.parentFile)
        } finally {
            cache.deleteRecursively()
        }
    }

    @Test fun summaryAndName() {
        val tl = SessionLog.summary(listOf(a, b, c)).split("\n")
        assertEquals("justScope session log", tl[0]); assertEquals("3 photos", tl[1])
        assertEquals("From 2025-12-29T09:20:00Z to 2025-12-29T09:22:00Z", tl[2])
        assertEquals("Flagged: 1", tl[3]); assertEquals("Estimated places (0.001° grid): 1", tl[4])
        assertTrue(tl.any { it.contains("38.69083, -9.21667 · bearing 271° · elevation 12°") })
        assertTrue(SessionLog.summary(listOf(b)).contains("Photos with a place: none"))
        assertEquals(1, SessionLog.placeCount(listOf(a.copy(latitude = 38.6902), SessionLogRow(latitude = 38.6903, longitude = -9.2168))))
        assertEquals("justScope-log-20251229-0920", SessionLog.baseName(listOf(a, b), 0))
    }
}
