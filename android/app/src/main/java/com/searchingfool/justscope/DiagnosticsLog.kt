// File: android/app/src/main/java/com/searchingfool/justscope/DiagnosticsLog.kt
// Description: Always-on diagnostics log for justScope Android, the counterpart of the iPhone app's
//              DiagnosticsLog.swift. JSON lines in <files>/diagnostics/app-log.jsonl, rotated at 2 MB into
//              app-log.1.jsonl. Every line carries time (UTC, ms), level, event, session ID, sequence number,
//              app version, device model and Android version, plus event details. Written on one background
//              thread so it never blocks the camera; a write failure goes to Logcat and is counted, never
//              thrown. Every line is mirrored to Logcat under the tag "justScope" so `adb logcat -s justScope`
//              shows the same record during a test. errorRef() gives the short reference shown to the user
//              with an error, so a report can be matched to its log line.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.os.Build
import android.util.Log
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
    private const val MAX_BYTES = 2L * 1024 * 1024

    val sessionId: String = UUID.randomUUID().toString().substring(0, 8)
    private val seq = AtomicLong(0)
    private val writeFailures = AtomicLong(0)
    private val executor = Executors.newSingleThreadExecutor { r -> Thread(r, "justScope-log") }
    @Volatile private var dir: File? = null
    private val timeFormat = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", Locale.US).apply {
        timeZone = TimeZone.getTimeZone("UTC")
    }

    fun start(context: Context) {
        dir = File(context.filesDir, "diagnostics").apply { mkdirs() }
        info("app.start", mapOf("sdk" to Build.VERSION.SDK_INT, "manufacturer" to Build.MANUFACTURER,
            "revision" to BuildConfig.GIT_REVISION))
        // A build without its revision (built outside Git) says so once, so a report is never matched to a guess.
        if (ReleaseNotes.revision() == null) warn("app.revision_unknown", mapOf("code" to "BUILD_REVISION_UNKNOWN"))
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

    fun logFile(): File? = dir?.let { File(it, "app-log.jsonl") }

    private fun write(level: String, event: String, details: Map<String, Any?>): Long {
        val n = seq.incrementAndGet()
        val line = JSONObject().apply {
            put("time", synchronized(timeFormat) { timeFormat.format(Date()) })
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
                val f = File(target, "app-log.jsonl")
                if (f.length() > MAX_BYTES) {
                    f.renameTo(File(target, "app-log.1.jsonl"))
                }
                f.appendText(line + "\n")
            } catch (e: Exception) {
                Log.e(TAG, "log write failed (#${writeFailures.incrementAndGet()}): ${e.message}")
            }
        }
        return n
    }
}
