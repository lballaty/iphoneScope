// File: android/app/src/test/java/com/searchingfool/justscope/DiagnosticsNoteTest.kt
// Description: Send diagnostics' optional note (DiagnosticsNote in DiagnosticsSend.kt, iPhone 97876a4): the message
//              text carries the note under its question (or "no note"), the summary line gives only its length, and
//              the note's words are never written to the always-on log (checked in the source).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Test
import java.io.File

class DiagnosticsNoteTest {
    @Test fun messageText() {
        assertEquals("What happened, and roughly when:\nFocus jumped at 21:40\n\n---\njustScope 0.2.1\n",
            DiagnosticsNote.mailText("What happened, and roughly when:", "  Focus jumped at 21:40 \n", "(no note)", "justScope 0.2.1\n"))
        assertEquals("Co se stalo a přibližně kdy:\n(bez poznámky)\n\n---\nX",
            DiagnosticsNote.mailText("Co se stalo a přibližně kdy:", "   ", "(bez poznámky)", "X"))
    }

    @Test fun summaryGivesTheLengthOnly() {
        assertEquals("User's note: none", DiagnosticsNote.summaryLine(" \n"))
        assertEquals("User's note: in note.txt (5 characters)", DiagnosticsNote.summaryLine(" hello "))
    }

    @Test fun noteWordsNeverLogged() {
        val src = File("src/main/java/com/searchingfool/justscope/DiagnosticsSend.kt").readText()
        // Every log call in the file mentions the note only through its length.
        val logLines = src.lines().filter { "DiagnosticsLog." in it && "note" in it.lowercase() }
        logLines.forEach { line -> assertFalse(line, Regex("""to (note|text)\b(?!\.length)""").containsMatchIn(line)) }
    }
}
