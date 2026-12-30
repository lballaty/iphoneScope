// File: android/app/src/main/java/com/searchingfool/justscope/DiagnosticsLog.kt
// Description: Always-on diagnostics log for justScope Android, the counterpart of the iPhone app's
//              DiagnosticsLog.swift. JSON lines in <files>/diagnostics/app-log.jsonl, rotated at 3 MB into
//              app-log.1.jsonl and app-log.2.jsonl (three files, about 9 MB; LogRotation.kt). Every line carries time
//              (UTC, ms), level, event, session ID, sequence number, app version, device model and Android version,
//              plus event details. Written on one background thread so it never blocks the camera; a write failure
//              goes to Logcat and is counted, never thrown. Every line is mirrored to Logcat under the tag "justScope"
//              so `adb logcat -s justScope` shows the same record during a test. errorRef() gives the short reference
//              shown to the user with an error, so a report can be matched to its log line.
//              Problem logs (feat/loglonger): every line written is read by the anomaly table (LogAnomaly.kt); an
//              anomaly logs "logs.anomaly" and keeps a snapshot of the log around it (KeptLogs.kt: logs.kept,
//              logs.kept_joined, logs.kept_closed, logs.kept_at_cap), never overwritten until sent or deleted with the
//              user's yes (logs.kept_deleted). No snapshots in test launches (LaunchFlags.testLaunch), so device and
//              emulator tests leave nothing behind; the hits are still logged. The battery is logged from start
//              (BatteryLog.kt).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/loglonger): three files of 3 MB, "log: filling fast" warning, anomaly table and kept problem logs,
//               battery logging

package com.searchingfool.justscope

import android.content.Context
import android.os.Build
import android.util.Log
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import org.json.JSONObject
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicLong

object DiagnosticsLog {
    private const val TAG = "justScope"

    val sessionId: String = UUID.randomUUID().toString().substring(0, 8)
    private val seq = AtomicLong(0)
    private val writeFailures = AtomicLong(0)
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-log") }
    @Volatile private var dir: File? = null
    private val timeFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("UTC")
    }

    // Writer thread only.
    private val detector = AnomalyDetector()
    private var kept: KeptLogs? = null
    /** When the current part was started by this launch (null: started before it, so its fill time is unknown). */
    private var partStartedMs: Long? = null

    private val keptCountFlow = MutableStateFlow(0)
    /** Kept problem-log snapshots on the phone (the ⋯ menu's "Problem logs kept (N)" row). */
    val keptCount: StateFlow<Int> = keptCountFlow

    fun start(context: Context) {
        val d = File(context.filesDir, "diagnostics").apply { mkdirs() }
        dir = d
        executor.execute {
            kept = KeptLogs(d)
            keptCountFlow.value = KeptLogs.snapshots(d).size
        }
        info("app.start", mapOf("sdk" to Build.VERSION.SDK_INT, "manufacturer" to Build.MANUFACTURER,
            "revision" to BuildConfig.GIT_REVISION))
        // A build without its revision (built outside Git) says so once, so a report is never matched to a guess.
        if (ReleaseNotes.revision() == null) warn("app.revision_unknown", mapOf("code" to "BUILD_REVISION_UNKNOWN"))
        if (KeptLogs.snapshots(d).isNotEmpty()) {
            info("logs.kept_waiting", mapOf("count" to KeptLogs.snapshots(d).size, "bytes" to KeptLogs.totalBytes(d)))
        }
        BatteryLog.start(context)
    }

    fun info(event: String, details: Map<String, Any?> = emptyMap()) = write("INFO", event, details)
    fun warn(event: String, details: Map<String, Any?> = emptyMap()) = write("WARN", event, details)

    /** Logs an error and returns the reference to show the user (session-sequence, e.g. "3f2a9c1d-42"). */
    fun error(event: String, details: Map<String, Any?> = emptyMap(), t: Throwable? = null): String {
        val all = if (t == null) details else details + mapOf(
            "exception" to t.javaClass.simpleName, "message" to (t.message ?: "")
        )
        val n = write("ERROR", event, all)
        return errorRef(n)
    }

    fun errorRef(sequence: Long): String = "$sessionId-$sequence"

    fun logFile(): File? = dir?.let { File(it, LogRotation.FILE_NAME) }

    /** The log parts that exist, oldest first. */
    fun logParts(diagnostics: File): List<File> = LogRotation.namesOldestFirst().map { File(diagnostics, it) }.filter { it.isFile }

    /** Deletes every kept snapshot (only with the user's yes, from a confirmation dialog); [from] names the dialog. */
    fun deleteKept(confirmation: KeptLogs.Confirmation, from: String) {
        executor.execute {
            val k = kept ?: return@execute
            val (count, bytes) = k.deleteAll(confirmation)
            dir?.let { keptCountFlow.value = KeptLogs.snapshots(it).size }
            info("logs.kept_deleted", mapOf("count" to count, "bytes" to bytes, "from" to from,
                "line" to "problem logs deleted: $count kept snapshot(s), ${"%.1f".format(Locale.US, bytes / 1e6)} MB (the user said delete, $from)"))
        }
    }

    private fun write(level: String, event: String, details: Map<String, Any?>): Long {
        val n = seq.incrementAndGet()
        val nowMs = System.currentTimeMillis()
        val line = JSONObject().apply {
            put("time", synchronized(timeFormat) { timeFormat.format(Date(nowMs)) })
            put("level", level)
            put("event", event)
            put("session", sessionId)
            put("seq", n)
            put("app", BuildConfig.VERSION_NAME)
            put("device", Build.MODEL)
            put("android", Build.VERSION.RELEASE)
            val d = JSONObject()
            details.forEach { (k, v) -> d.put(k, v ?: JSONObject.NULL) }
            put("details", d)
        }.toString()
        when (level) {
            "ERROR" -> Log.e(TAG, line)
            "WARN" -> Log.w(TAG, line)
            else -> Log.i(TAG, line)
        }
        val target = dir ?: return n
        executor.execute {
            try {
                append(target, line, nowMs)
            } catch (e: Exception) {
                Log.e(TAG, "log write failed (#${writeFailures.incrementAndGet()}): ${e.message}")
                return@execute
            }
            afterWrite(target, level, event, details, line, nowMs)
        }
        return n
    }

    /** Writer thread. Appends, rotating first when the line would take the current part past the cap. */
    private fun append(target: File, line: String, nowMs: Long) {
        val f = File(target, LogRotation.FILE_NAME)
        val bytes = line.toByteArray(Charsets.UTF_8).size + 1
        if (f.exists() && f.length() + bytes > LogRotation.FILE_BYTES) {
            val size = f.length()
            val warning = partStartedMs?.let { LogRotation.fillWarning((nowMs - it) / 1000.0, size) }
            if (!LogRotation.rotate(target)) Log.e(TAG, "log rotation: a part could not be moved")
            partStartedMs = nowMs
            f.appendText(line + "\n")
            if (warning != null) warn("log.filling_fast", mapOf("line" to warning))
            return
        }
        if (!f.exists()) partStartedMs = nowMs
        f.appendText(line + "\n")
    }

    /** Writer thread: the kept snapshot gets the line; the anomaly table reads it (never the keeper's own lines). */
    private fun afterWrite(target: File, level: String, event: String, details: Map<String, Any?>, line: String, nowMs: Long) {
        val k = kept ?: return
        k.lineWritten(line, nowMs)?.let { (name, bytes) ->
            info("logs.kept_closed", mapOf("name" to name, "bytes" to bytes))
        }
        if (event.startsWith("logs.") || event == "log.filling_fast") return
        val hits = detector.observe(AnomalyLine(nowMs / 1000.0, level, event, details))
        for (hit in hits) {
            info("logs.anomaly", mapOf("id" to hit.id, "reason" to hit.reason, "evidence" to hit.evidence))
            if (LaunchFlags.testLaunch) continue
            val outcome = try {
                k.anomaly(hit.id, hit.reason, hit.evidence, nowMs)
            } catch (e: Exception) {
                error("logs.kept_failed", mapOf("code" to "LOGS_KEPT_FAILED", "id" to hit.id), e)
                continue
            }
            when (outcome) {
                is KeptLogs.Outcome.Created -> {
                    keptCountFlow.value = KeptLogs.snapshots(target).size
                    info("logs.kept", mapOf("name" to outcome.name, "reason" to hit.reason, "bytes" to outcome.bytes))
                }
                is KeptLogs.Outcome.Joined -> info("logs.kept_joined", mapOf("name" to outcome.name, "reason" to hit.reason))
                is KeptLogs.Outcome.AtCap -> if (outcome.firstTime) warn("logs.kept_at_cap", mapOf("bytes" to outcome.bytes,
                    "line" to "problem logs not kept: the kept problem logs reached ${KeptLogs.CAP_BYTES / 1_000_000} MB; send or delete them (nothing old is deleted)"))
            }
        }
    }
}
