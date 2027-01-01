// File: android/app/src/test/java/com/searchingfool/justscope/LogArchiveTest.kt
// Description: The always-on log's archive (LogArchive.kt, the iPhone's LogArchive.swift) on real files in a temporary
//              folder: rotation plus compression keeps every line in order; the cap removes the oldest part first and only
//              the app's own parts; a pin keeps its window's parts until sent; the session index (missing start, missing
//              lines, the 24 h warning once); low storage (said once, pinned parts still kept); Send diagnostics' zip holds
//              archive/ and log-index.json. Android lines (time, session) are what the writer below produces.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)
// Created: 2027-01-01

package com.searchingfool.justscope

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File
import java.util.zip.ZipFile

class LogArchiveTest {
    @get:Rule val tmp = TemporaryFolder()

    private val base = 1_798_700_000_000L

    private inner class Writer(val dir: File, val cap: Long, limits: LogArchive.Limits = LogArchive.Limits()) {
        val archive = LogArchive(dir, limits, base)
        val seq = HashMap<String, Long>()
        val written = StringBuilder()
        val notes = ArrayList<LogArchive.Note>()
        var free: Long? = null

        fun line(session: String, t: Long, seqOverride: Long? = null) {
            val n = seqOverride ?: ((seq[session] ?: 0L) + 1)
            seq[session] = n
            val line = "{\"time\":\"${LogArchive.iso(t)}\",\"level\":\"INFO\",\"event\":\"e\",\"session\":\"$session\",\"seq\":$n,\"app\":\"1.1.0\",\"details\":{}}\n"
            val f = File(dir, LogRotation.FILE_NAME)
            if (f.exists() && f.length() + line.length > cap) {
                LogRotation.rotate(dir, archive = archive.folder, nowMs = t)
                notes.addAll(archive.processPending(t, free))
            }
            f.appendText(line)
            written.append(line)
        }
    }

    private fun joined(dir: File): String {
        val arch = File(dir, LogArchive.FOLDER)
        val sb = StringBuilder()
        for (n in (arch.list() ?: emptyArray()).filter(LogArchive::isPart).sorted()) sb.append(String(Gzip.decompress(File(arch, n).readBytes())))
        for (n in LogRotation.namesOldestFirst()) File(dir, n).takeIf { it.exists() }?.let { sb.append(it.readText()) }
        return sb.toString()
    }

    @Test fun rotationAndCompressionKeepEveryLineInOrder() {
        val d = tmp.newFolder()
        val w = Writer(d, 2000)
        var t = base
        repeat(600) { i -> w.line(if (i < 300) "aaaa1111" else "bbbb2222", t); t += 7000 }
        val names = (w.archive.folder.list() ?: emptyArray()).filter(LogArchive::isPart).sorted()
        assertTrue("parts archived: ${names.size}", names.size > 10)
        assertTrue((w.archive.folder.list() ?: emptyArray()).none { it.startsWith("pending-") })
        assertEquals(w.written.toString(), joined(d))
        assertEquals(names, w.archive.archived.map { it.name })
    }

    /** iPhone device check 2027-01-01: parts within one second were named alike and joined out of order. */
    @Test fun partsAtTheSameTimeStayInOrder() {
        val d = tmp.newFolder()
        val w = Writer(d, 600)
        repeat(400) { w.line("same0001", base) }
        assertTrue(w.archive.archived.size > 20)
        assertEquals(w.written.toString(), joined(d))
        val d2 = tmp.newFolder()
        val w2 = Writer(d2, 600)
        repeat(400) { i -> w2.line("sec00001", base + i) }
        assertEquals(w2.written.toString(), joined(d2))
    }

    @Test fun capRemovesOldestAppPartsOnly() {
        val d = tmp.newFolder()
        val w = Writer(d, 4000, LogArchive.Limits(capBytes = 3000))
        File(w.archive.folder, "notes.txt").writeText("keep")
        var t = base
        repeat(2000) { w.line("dddd4444", t); t += 60_000 }
        assertTrue(w.archive.archived.sumOf { it.bytes } <= 3000)
        assertTrue(w.archive.dropped.isNotEmpty())
        val droppedLast = w.archive.dropped.mapNotNull { LogArchive.parse(it.last) }.max()
        val keptFirst = w.archive.archived.mapNotNull { LogArchive.parse(it.first) }.min()
        assertTrue(droppedLast < keptFirst)
        assertTrue(File(w.archive.folder, "notes.txt").exists())
        assertTrue(w.written.toString().endsWith(joined(d)))
    }

    @Test fun pinKeepsItsPartsUntilSent() {
        val d = tmp.newFolder()
        val w = Writer(d, 3000, LogArchive.Limits(capBytes = 2500))
        var t = base
        repeat(60) { w.line("eeee5555", t); t += 60_000 }
        val from = base + 20 * 60_000L; val to = base + 22 * 60_000L
        val n = w.archive.pin("test report", from, to, t)
        assertTrue(n.first().text.startsWith("log pinned:"))
        repeat(3000) { w.line("eeee5555", t); t += 60_000 }
        fun covered() = w.archive.archived.filter { (LogArchive.parse(it.first) ?: 0) <= to && (LogArchive.parse(it.last) ?: 0) >= from - 600_000 }
        assertTrue(covered().isNotEmpty())
        val sending = w.archive.partsForSending(t).map { it.name }
        assertTrue(covered().all { it.name in sending })
        assertTrue(w.archive.markSent(t).first().text.startsWith("log pins sent: 1"))
        repeat(200) { w.line("eeee5555", t); t += 60_000 }
        assertTrue(covered().isEmpty())
    }

    @Test fun indexSaysWhatIsMissing() {
        val d = tmp.newFolder()
        val w = Writer(d, 2000, LogArchive.Limits(capBytes = 600))
        var t = base
        repeat(60) { w.line("sess0001", t); t += 20_000 }
        repeat(20) { w.line("sess0002", t); t += 20_000 }
        w.line("sess0002", t, 26); t += 20_000
        repeat(20) { w.line("sess0002", t); t += 20_000 }
        w.archive.rebuildIndex(t)
        val idx = JSONObject(File(d, LogArchive.INDEX_NAME).readText())
        val sessions = idx.getJSONArray("sessions")
        val byId = (0 until sessions.length()).associate { sessions.getJSONObject(it).let { s -> s.getString("id") to s } }
        assertEquals(5L, byId.getValue("sess0002").getLong("missingLines"))
        assertTrue(byId.getValue("sess0001").getBoolean("startMissing"))
        assertEquals(1, w.notes.count { it.text.contains("LOG_SESSION_INCOMPLETE") && it.text.contains("sess0001") })
    }

    @Test fun lowStorageStopsNewPartsButKeepsPinned() {
        val d = tmp.newFolder()
        val w = Writer(d, 2000)
        w.free = 100_000_000
        var t = base
        repeat(300) { w.line("low00001", t); t += 10_000 }
        assertTrue(w.archive.archived.isEmpty())
        assertEquals(1, w.notes.count { it.text.contains("storage low") && it.text.contains("no new compressed parts") })
        assertTrue(w.notes.any { it.text.contains("LOG_SESSION_PART_DROPPED") })
        assertTrue(w.archive.dropped.all { it.reason == "storage low" })
        assertTrue(JSONObject(File(d, LogArchive.INDEX_NAME).readText()).has("storageLowSince"))
        assertEquals("8 kB", LogArchive.sizeText(8000)); assertEquals("50 MB", LogArchive.sizeText(50_000_000))
        w.archive.pin("test", t, t + 3_600_000, t)
        repeat(300) { w.line("low00001", t); t += 10_000 }
        assertFalse(w.archive.archived.isEmpty())
    }

    @Test fun zipHoldsArchiveAndIndex() {
        val d = tmp.newFolder()
        val w = Writer(d, 2000)
        var t = base
        repeat(200) { w.line("zip00001", t); t += 5000 }
        val files = w.archive.partsForSending(t) + listOf(w.archive.indexFile) + LogRotation.namesOldestFirst().map { File(d, it) }.filter { it.isFile }
        val zip = File(d, "out.zip")
        LogZip.write(zip, files, emptyList(), d)
        val entries = ZipFile(zip).use { z -> z.entries().toList().map { it.name } }
        assertTrue(entries.any { it.startsWith("archive/app-log-") && it.endsWith(".jsonl.gz") })
        assertTrue("log-index.json" in entries)
        assertTrue("app-log.jsonl" in entries)
    }
}
