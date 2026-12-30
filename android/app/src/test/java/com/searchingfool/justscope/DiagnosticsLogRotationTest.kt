// File: android/app/src/test/java/com/searchingfool/justscope/DiagnosticsLogRotationTest.kt
// Description: The always-on log's three-part rotation (LogRotation.kt, feat/loglonger; two files of 2 MB held only 43
//              minutes of a windy field session): app-log.jsonl → .1 → .2 on real files in a temporary folder, the oldest
//              dropped, nothing lost between the parts read oldest first, never over the cap; the "filling fast" warning;
//              and Send diagnostics' zip (LogZip) holding the parts oldest first and the kept problem logs.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.util.zip.ZipFile

class DiagnosticsLogRotationTest {
    @get:Rule val tmp = TemporaryFolder()

    @Test fun namesAndSizes() {
        assertEquals(listOf("app-log.2.jsonl", "app-log.1.jsonl", "app-log.jsonl"), LogRotation.namesOldestFirst())
        assertEquals(3, LogRotation.FILE_COUNT)
        assertEquals(3_000_000L, LogRotation.FILE_BYTES)
    }

    @Test fun chainDropsTheOldest() {
        val d = tmp.newFolder()
        fun put(t: String) = File(d, "app-log.jsonl").writeText(t)
        fun read(n: String) = File(d, n).takeIf { it.exists() }?.readText()
        put("A"); LogRotation.rotate(d)
        assertEquals("A", read("app-log.1.jsonl")); assertNull(read("app-log.jsonl"))
        put("B"); LogRotation.rotate(d)
        assertEquals("A", read("app-log.2.jsonl")); assertEquals("B", read("app-log.1.jsonl"))
        put("C"); assertTrue(LogRotation.rotate(d))
        assertEquals("B", read("app-log.2.jsonl")); assertEquals("C", read("app-log.1.jsonl")); assertNull(read("app-log.jsonl"))
    }

    @Test fun writerNeverOverTheCapAndLosesNothing() {
        val d = tmp.newFolder()
        val cap = 3000L
        val f = File(d, LogRotation.FILE_NAME)
        var biggest = 0L
        for (seq in 1..400) {
            val line = "{\"seq\":$seq,\"ev\":\"line ${"x".repeat(seq % 40)}\"}\n"
            if (f.exists() && f.length() + line.length > cap) LogRotation.rotate(d)
            f.appendText(line)
            biggest = maxOf(biggest, f.length())
        }
        assertEquals(listOf("app-log.1.jsonl", "app-log.2.jsonl", "app-log.jsonl"), d.list()!!.sorted())
        assertTrue("$biggest", biggest <= cap)
        val seqs = LogRotation.namesOldestFirst().flatMap { File(d, it).readLines() }
            .map { Regex("\"seq\":(\\d+)").find(it)!!.groupValues[1].toInt() }
        assertEquals(400, seqs.last())
        assertTrue(seqs.size > 150)
        assertTrue("continuous", seqs.zipWithNext().all { (a, b) -> b == a + 1 })
    }

    @Test fun fillingFastWarning() {
        // 3 MB in 52 min: 3 parts hold 2.6 h, under the 4 h wanted.
        val w = LogRotation.fillWarning(52 * 60.0, 3_000_000)
        assertTrue(w, w!!.startsWith("log: filling fast: the last part took 3.0 MB in 52 min, so the 3 parts hold about 2.6 h"))
        assertNull(LogRotation.fillWarning(90 * 60.0, 3_000_000))
        assertNull(LogRotation.fillWarning(0.0, 3_000_000))
    }

    @Test fun zipHoldsPartsOldestFirstAndKeptLogs() {
        val d = tmp.newFolder()
        File(d, "app-log.2.jsonl").writeText("two\n"); File(d, "app-log.1.jsonl").writeText("one\n"); File(d, "app-log.jsonl").writeText("now\n")
        val snap = File(d, "kept/20261229T141032Z-error").apply { mkdirs() }
        File(snap, "reasons.txt").writeText("why\n")
        val zip = File(d, "justscope-logs.zip")
        LogZip.write(zip, LogRotation.namesOldestFirst().map { File(d, it) }, listOf(snap), d)
        val names = ZipFile(zip).use { z -> z.entries().toList().map { it.name } }
        assertEquals(listOf("app-log.2.jsonl", "app-log.1.jsonl", "app-log.jsonl", "kept/20261229T141032Z-error/reasons.txt"), names)
    }
}
