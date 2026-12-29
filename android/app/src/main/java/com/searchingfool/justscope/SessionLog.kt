// File: android/app/src/main/java/com/searchingfool/justscope/SessionLog.kt
// Description: Review's session log (plan E18, as the iPhone's DigiScope/Review/SessionLog.swift): for the chosen
//              photos, a CSV (time UTC, file, session, framing, configuration, mode, marked, latitude, longitude,
//              elevation angle, bearing; oldest first; RFC 4180 quoting; numbers always with a point) and a plain-text
//              summary in the app's language. Only what is in each photo (no place unless it has one). Pure Kotlin, so
//              SessionLogTest checks it on the JVM; ReviewRoot writes the two files and shares them.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E18)
// Created: 2026-12-27

package com.searchingfool.justscope

import java.text.SimpleDateFormat
import java.util.Locale
import java.util.TimeZone

data class SessionLogRow(
    /** When taken, epoch ms; null = unknown (listed last). */
    val takenMs: Long? = null,
    val fileName: String? = null,
    val session: String? = null,
    val framing: String? = null,
    val configuration: String? = null,
    val mode: String? = null,
    val flagged: Boolean = false,
    val rejected: Boolean = false,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val elevationDeg: Double? = null,
    val headingDeg: Double? = null,
    /** E23: "Scope" / "No scope" (empty for photos from before the modes). */
    val scopeMode: String? = null,
) {
    val hasLocation get() = latitude != null && longitude != null
}

object SessionLog {
    fun failureCounts(photos: Int): Map<String, Any> =
        mapOf("code" to "SESSION_LOG_NOT_WRITTEN", "photos" to photos)

    fun exportDirectory(cache: java.io.File): java.io.File {
        val root = java.io.File(cache, "session-log/exports")
        val dir = java.io.File(root, java.util.UUID.randomUUID().toString())
        check(dir.mkdirs()) { "SESSION_LOG_NOT_WRITTEN" }
        return dir
    }

    val HEADER = listOf("Time (UTC)", "File", "Session", "Framing", "Configuration", "Mode", "Marked",
        "Latitude", "Longitude", "Elevation angle (deg)", "Bearing (deg)",
        // E23: last, as on the iPhone (Design/Scope-Modes.md section 6).
        "Scope mode")

    private fun utc(pattern: String) = SimpleDateFormat(pattern, Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }

    fun time(ms: Long?): String = ms?.let { utc("yyyy-MM-dd'T'HH:mm:ss'Z'").format(java.util.Date(it)) } ?: ""

    fun field(s: String): String =
        if (s.any { it == ',' || it == '"' || it == '\n' || it == '\r' }) "\"" + s.replace("\"", "\"\"") + "\"" else s

    fun number(v: Double?, digits: Int): String {
        if (v == null || !v.isFinite()) return ""
        var s = String.format(Locale.US, "%.${digits}f", v)
        if (s.contains('.')) s = s.trimEnd('0').trimEnd('.')
        return s
    }

    fun marked(r: SessionLogRow) = if (r.flagged) "flagged" else if (r.rejected) "rejected" else ""

    /** Oldest first; photos without a date last, in their order. */
    fun ordered(rows: List<SessionLogRow>): List<SessionLogRow> =
        rows.withIndex().sortedWith(compareBy({ it.value.takenMs == null }, { it.value.takenMs ?: 0L }, { it.index })).map { it.value }

    fun csv(rows: List<SessionLogRow>): String {
        val lines = mutableListOf(HEADER.joinToString(",") { field(it) })
        for (r in ordered(rows)) {
            lines += listOf(time(r.takenMs), r.fileName ?: "", r.session ?: "", r.framing ?: "", r.configuration ?: "", r.mode ?: "",
                marked(r), number(r.latitude, 6), number(r.longitude, 6), number(r.elevationDeg, 1), number(r.headingDeg, 1), r.scopeMode ?: "")
                .joinToString(",") { field(it) }
        }
        return lines.joinToString("\r\n") + "\r\n"
    }

    /** The summary's words (the app passes them in its language; the test uses English). */
    data class Words(
        val title: String = "justScope session log",
        val photos: (Int) -> String = { "$it photos" },
        val from: String = "From",
        val to: String = "to",
        val flagged: (Int) -> String = { "Flagged: $it" },
        val places: (Int) -> String = { "Estimated places (0.001° grid): $it" },
        val noPlace: String = "Photos with a place: none (the place is only in photos taken with Record location and direction on)",
        val bearing: String = "bearing",
        val elevation: String = "elevation",
    )

    /** Count occupied grid cells. Nearby photos may straddle a boundary. */
    fun placeCount(rows: List<SessionLogRow>): Int =
        rows.mapNotNull { r -> if (r.latitude != null && r.longitude != null) number(r.latitude, 3) + "," + number(r.longitude, 3) else null }
            .toSet().size

    fun summary(rows: List<SessionLogRow>, words: Words = Words(), timeText: (Long) -> String = { time(it) }): String {
        val list = ordered(rows)
        val out = mutableListOf(words.title, words.photos(list.size))
        val dates = list.mapNotNull { it.takenMs }
        if (dates.isNotEmpty()) out += "${words.from} ${timeText(dates.first())} ${words.to} ${timeText(dates.last())}"
        out += words.flagged(list.count { it.flagged })
        val places = placeCount(list)
        out += if (places > 0) words.places(places) else words.noPlace
        out += ""
        for (r in list) {
            val parts = mutableListOf(r.takenMs?.let(timeText) ?: "", r.fileName ?: "")
            listOf(r.session, r.framing, r.configuration, r.mode).forEach { if (!it.isNullOrEmpty()) parts += it }
            if (r.flagged) parts += "⚑"
            if (r.hasLocation) parts += number(r.latitude, 5) + ", " + number(r.longitude, 5)
            r.headingDeg?.let { parts += "${words.bearing} ${number(it, 0)}°" }
            r.elevationDeg?.let { parts += "${words.elevation} ${number(it, 0)}°" }
            out += parts.filter { it.isNotEmpty() }.joinToString(" · ")
        }
        return out.joinToString("\n") + "\n"
    }

    fun baseName(rows: List<SessionLogRow>, nowMs: Long): String =
        "justScope-log-" + utc("yyyyMMdd-HHmm").format(java.util.Date(ordered(rows).firstOrNull()?.takenMs ?: nowMs))
}
