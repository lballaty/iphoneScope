// File: android/app/src/main/java/com/searchingfool/justscope/KeptLogs.kt
// Description: Problem logs kept until they are sent or the user deletes them (the iPhone's KeptLogs.swift; operator
//              2026-12-30). On an anomaly (LogAnomaly.kt) logging goes on, and a snapshot is taken in
//              <files>/diagnostics/kept/<yyyyMMdd'T'HHmmss'Z'>-<first reason>/: the previous part (app-log.1.jsonl) and
//              the live part up to now are copied, the reasons go to reasons.txt, and for the next 10 minutes every line
//              also goes to app-log.after.jsonl there. Anomalies inside that window join the same snapshot (the window
//              grows to at most 30 min from its start). Rotation never touches kept/. The total is capped at 30 MB: at
//              the cap no new snapshot is made and nothing old is deleted. deleteAll acts only on a Confirmation, which
//              only the confirmation dialogs make. Pure Kotlin (java.io.File), JVM-tested by KeptLogsTest. Not
//              thread-safe: DiagnosticsLog's writer thread only (the screens read counts through snapshots()).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone

class KeptLogs(private val diagnostics: File, private val cap: Long = CAP_BYTES) {
    /** The user's yes to deleting kept problem logs: made only by the Delete buttons of the confirmation dialogs. */
    class Confirmation private constructor() {
        companion object { fun userSaidDelete() = Confirmation() }
    }

    sealed class Outcome {
        data class Created(val name: String, val bytes: Long) : Outcome()
        data class Joined(val name: String) : Outcome()
        /** At the cap: nothing new kept, nothing deleted. [firstTime]: the first refusal since launch or the last deletion. */
        data class AtCap(val firstTime: Boolean, val bytes: Long) : Outcome()
    }

    private data class Open(val name: String, val startedMs: Long, val untilMs: Long)

    private var open: Open? = null
    private var capNoted = false
    val folder: File get() = File(diagnostics, FOLDER)

    /** An anomaly at [nowMs]: a new snapshot, joined to the open one, or refused at the cap (deleting nothing). */
    fun anomaly(id: String, reason: String, evidence: String, nowMs: Long): Outcome {
        val line = "${iso(nowMs)} $id: $reason – $evidence\n"
        open?.let { o ->
            if (nowMs < o.untilMs) {
                File(File(folder, o.name), REASONS).appendText(line)
                open = o.copy(untilMs = minOf(o.startedMs + MAX_WINDOW_MS, maxOf(o.untilMs, nowMs + WINDOW_MS)))
                return Outcome.Joined(o.name)
            }
        }
        open = null
        val total = totalBytes(diagnostics)
        if (total >= cap) {
            val first = !capNoted
            capNoted = true
            return Outcome.AtCap(first, total)
        }
        val slug = id.lowercase(Locale.US).map { if (it.isLetterOrDigit()) it else '-' }.joinToString("").take(40)
        val name = "${stamp(nowMs)}-$slug"
        val dir = File(folder, name).apply { mkdirs() }
        var bytes = 0L
        for (part in listOf(LogRotation.name(1), LogRotation.FILE_NAME)) {
            val from = File(diagnostics, part)
            if (!from.isFile) continue
            val to = File(dir, part)
            from.copyTo(to, overwrite = true)
            bytes += to.length()
        }
        File(dir, REASONS).writeText(line)
        open = Open(name, nowMs, nowMs + WINDOW_MS)
        return Outcome.Created(name, bytes)
    }

    /** Every line written while a snapshot is open also goes into it; returns (name, bytes) when this call closed it. */
    fun lineWritten(line: String, nowMs: Long): Pair<String, Long>? {
        val o = open ?: return null
        val dir = File(folder, o.name)
        if (nowMs >= o.untilMs) {
            open = null
            return o.name to sizeOf(dir)
        }
        try { File(dir, AFTER).appendText(line + "\n") } catch (_: Exception) { }
        return null
    }

    /** Deletes every snapshot, only with a [confirmation]; returns (count, bytes) deleted. */
    fun deleteAll(confirmation: Confirmation?): Pair<Int, Long> {
        if (confirmation == null) return 0 to 0L
        var count = 0
        var bytes = 0L
        for (s in snapshots(diagnostics)) {
            val size = sizeOf(s)
            if (s.deleteRecursively()) { count++; bytes += size }
        }
        open = null
        capNoted = false
        return count to bytes
    }

    companion object {
        const val FOLDER = "kept"
        const val AFTER = "app-log.after.jsonl"
        const val REASONS = "reasons.txt"
        const val CAP_BYTES = 30_000_000L
        const val WINDOW_MS = 600_000L
        const val MAX_WINDOW_MS = 1_800_000L

        /** Snapshot folders, oldest first. */
        fun snapshots(diagnostics: File): List<File> =
            File(diagnostics, FOLDER).listFiles()?.filter { it.isDirectory }?.sortedBy { it.name } ?: emptyList()

        fun sizeOf(f: File): Long = f.walkTopDown().filter { it.isFile }.sumOf { it.length() }

        fun totalBytes(diagnostics: File): Long = snapshots(diagnostics).sumOf { sizeOf(it) }

        fun stamp(ms: Long): String = SimpleDateFormat("yyyyMMdd'T'HHmmss'Z'", Locale.US)
            .apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(ms))

        fun iso(ms: Long): String = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            .apply { timeZone = TimeZone.getTimeZone("UTC") }.format(Date(ms))
    }
}
