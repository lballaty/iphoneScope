// File: android/app/src/main/java/com/searchingfool/justscope/LogRotation.kt
// Description: The always-on log's files and their rotation chain (the iPhone's LogRotation.swift): app-log.jsonl (being
//              written) → app-log.1.jsonl → app-log.2.jsonl (oldest), each up to 3 MB, about 9 MB in all. Two files of
//              2 MB held only 43 minutes of a windy field session on the iPhone 13 (2026-12-29). fillWarning gives the
//              "log: filling fast" line when a part filled in under 80 min (the parts then hold under 4 h). LogZip packs
//              the parts and the kept problem logs into Send diagnostics' one zip. Pure Kotlin (java.io.File, java.util.zip),
//              JVM-tested by DiagnosticsLogRotationTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.io.File
import java.util.Locale
import java.util.zip.ZipEntry
import java.util.zip.ZipOutputStream

object LogRotation {
    /** Files kept, the one being written included. */
    const val FILE_COUNT = 3
    /** One file is rotated out at this size. */
    const val FILE_BYTES = 3_000_000L
    const val FILE_NAME = "app-log.jsonl"
    /** Hours of field use the parts should hold. */
    const val WANTED_HOURS = 4.0

    /** "app-log.jsonl" for 0, "app-log.N.jsonl" for the older parts. */
    fun name(part: Int): String = if (part == 0) FILE_NAME else "app-log.$part.jsonl"

    /** Every part's name, oldest first (the order to read or send them in). */
    fun namesOldestFirst(count: Int = FILE_COUNT): List<String> = (count - 1 downTo 0).map(::name)

    /**
     * Moves each part one place older (the oldest is removed) and leaves no current file; the next append creates it.
     * A missing part is skipped. Returns false when a move failed (logged by the caller).
     */
    fun rotate(dir: File, count: Int = FILE_COUNT): Boolean {
        var ok = true
        val oldest = File(dir, name(count - 1))
        if (oldest.exists() && !oldest.delete()) ok = false
        for (part in count - 2 downTo 0) {
            val from = File(dir, name(part))
            if (!from.exists()) continue
            if (!from.renameTo(File(dir, name(part + 1)))) ok = false
        }
        return ok
    }

    /** The warning when a part of [bytes] filled in [seconds] so fast that all parts hold under WANTED_HOURS; else null. */
    fun fillWarning(seconds: Double, bytes: Long, count: Int = FILE_COUNT): String? {
        if (seconds <= 0 || bytes <= 0) return null
        val holds = seconds * count / 3600
        if (holds >= WANTED_HOURS) return null
        return String.format(Locale.US, "log: filling fast: the last part took %.1f MB in %.0f min, so the %d parts hold about %.1f h at this rate (%.0f h wanted)",
            bytes / 1e6, seconds / 60, count, holds, WANTED_HOURS)
    }
}

/** The zip Send diagnostics shares (DiagnosticsSend.LOG_ZIP): the log parts oldest first, then kept/<snapshot>/<file>. */
object LogZip {
    fun write(zip: File, parts: List<File>, keptDirs: List<File>, diagnostics: File) {
        val tmp = File(zip.parentFile, zip.name + ".part")
        ZipOutputStream(tmp.outputStream().buffered()).use { out ->
            for (p in parts) {
                out.putNextEntry(ZipEntry(p.name))
                p.inputStream().use { it.copyTo(out) }
                out.closeEntry()
            }
            for (dir in keptDirs) for (f in dir.walkTopDown().filter { it.isFile }.sortedBy { it.path }) {
                out.putNextEntry(ZipEntry(f.relativeTo(diagnostics).invariantSeparatorsPath))
                f.inputStream().use { it.copyTo(out) }
                out.closeEntry()
            }
        }
        if (!tmp.renameTo(zip)) { tmp.copyTo(zip, overwrite = true); tmp.delete() }
    }
}
