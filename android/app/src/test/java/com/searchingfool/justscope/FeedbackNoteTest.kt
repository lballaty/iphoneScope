// File: android/app/src/test/java/com/searchingfool/justscope/FeedbackNoteTest.kt
// Description: Send feedback's message (FeedbackNote in FeedbackSend.kt; same texts as the iPhone's
//              Tools/Feedback/FeedbackMailCheck): the three subjects, the body (note first, trimmed, or "(no note)";
//              then the kind, App and Device lines), the log details (kind and length, never the words), and in the
//              source that no log call passes the note itself and nothing is attached.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, send-feedback)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class FeedbackNoteTest {
    @Test fun subjects() {
        assertEquals("justScope idea", FeedbackNote.subject(FeedbackKind.IDEA))
        assertEquals("justScope problem", FeedbackNote.subject(FeedbackKind.PROBLEM))
        assertEquals("justScope feedback", FeedbackNote.subject(FeedbackKind.PRAISE))
        assertEquals(listOf("idea", "problem", "praise"), FeedbackKind.entries.map { it.key })
    }

    @Test fun body() {
        val app = "0.3.0 (12) (Android), revision abc1234"
        assertEquals("Please add a dew heater timer.\n\n---\njustScope feedback: Idea\nApp: $app\nDevice: Google Pixel 7, Android 15 (SDK 35)",
            FeedbackNote.body(FeedbackKind.IDEA, "  Please add a dew heater timer.\n\n", app, "Google Pixel 7, Android 15 (SDK 35)"))
        assertEquals("(no note)\n\n---\njustScope feedback: Problem\nApp: $app\nDevice: X",
            FeedbackNote.body(FeedbackKind.PROBLEM, " \n ", app, "X"))
        assertTrue(FeedbackNote.body(FeedbackKind.PRAISE, "Řádek jedna\nřádek dvě", app, "X")
            .startsWith("Řádek jedna\nřádek dvě\n\n---\njustScope feedback: Praise\n"))
    }

    @Test fun logDetailsGiveTheLengthOnly() {
        val secret = "my secret observing site at 49.1N"
        val d = FeedbackNote.logDetails(FeedbackKind.PROBLEM, "  $secret ")
        assertEquals(mapOf("kind" to "problem", "noteCharacters" to secret.length), d)
        assertFalse(d.values.any { it.toString().contains("secret") })
    }

    @Test fun noteWordsNeverLoggedAndNothingAttached() {
        val src = File("src/main/java/com/searchingfool/justscope/FeedbackSend.kt").readText()
        val logLines = src.lines().filter { "DiagnosticsLog." in it }
        assertTrue("expected log calls", logLines.size >= 6)
        // The note reaches the log only through FeedbackNote.logDetails (its length).
        logLines.forEach { line -> assertFalse(line, Regex("""to (note|body|subject)\b""").containsMatchIn(line)) }
        assertFalse("feedback must attach nothing", "EXTRA_STREAM" in src)
        assertTrue("addressed to support", "DiagnosticsNote.SUPPORT_ADDRESS" in src)
    }
}
