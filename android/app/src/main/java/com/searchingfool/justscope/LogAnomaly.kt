// File: android/app/src/main/java/com/searchingfool/justscope/LogAnomaly.kt
// Description: What counts as an anomaly in the always-on log, in one table (the iPhone's LogAnomaly.swift; operator
//              2026-12-30: "if anomalies are detected then the logs don't get overwritten till they're sent or user says
//              go ahead and delete them"; "anomalies can be anything that is functioning out of ordinary expectations").
//              Each expectation names its signal (an event Android already logs), what is expected, how long or how
//              often before it counts, and the reason text; a new one is one entry in TABLE. The detector reads each
//              line as DiagnosticsLog writes it (its writer thread): a few checks per line, never per frame.
//              Kinds as the iPhone's, as far as Android has signals: LINE (the event counts at once), COUNT (n within a
//              time), FALL (a value falls by so much within a time). An expectation that fired stays quiet for its
//              cooldown (30 min unless set), so a lasting condition gives one snapshot (KeptLogs.kt).
//              Android has no signal (yet) for the iPhone's: crash found at the next launch, MetricKit reports, memory
//              warnings, the remote's asked rate with an aid on, delivered vs asked rate, slow saves, location with no
//              fix for a shot, the focus aid far from its best, the lens not following, picture detail collapsed
//              (android/PARITY.md). Pure Kotlin, JVM-tested by LogAnomalyTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale

/** One always-on log line as the detector sees it: [timeS] seconds, [level] "INFO"/"WARN"/"ERROR". */
data class AnomalyLine(val timeS: Double, val level: String, val event: String, val details: Map<String, Any?> = emptyMap())

data class Expectation(
    val id: String,
    val reason: String,
    val kind: Kind,
    val matches: (AnomalyLine) -> Boolean,
    /** FALL: the value from a matching line. */
    val value: ((AnomalyLine) -> Double?)? = null,
    val n: Int = 0,
    val withinS: Double = 0.0,
    val by: Double = 0.0,
    val cooldownS: Double = 1800.0,
) {
    enum class Kind { LINE, COUNT, FALL }
}

data class AnomalyHit(val id: String, val reason: String, val evidence: String, val timeS: Double)

object LogAnomaly {
    private fun d(l: AnomalyLine, key: String): String = l.details[key]?.toString() ?: ""
    private fun num(l: AnomalyLine, key: String): Double? = l.details[key]?.toString()?.toDoubleOrNull()
    private fun selfCheckFailed(l: AnomalyLine) = "self_check" in l.event && d(l, "result").startsWith("FAIL")

    /** Thermal status at or above PowerManager.THERMAL_STATUS_SEVERE (3). */
    const val THERMAL_SEVERE = 3

    val TABLE: List<Expectation> = listOf(
        // Error lines other than failed self-checks (their own entry) and the keeper's own lines.
        Expectation("error", "an error line", Expectation.Kind.LINE,
            { it.level == "ERROR" && "self_check" !in it.event && !it.event.startsWith("logs.") }, cooldownS = 600.0),
        Expectation("save-failed", "a photo or video was not saved", Expectation.Kind.LINE,
            { (it.event == "error" && d(it, "code").let { c -> "NOT_SAVED" in c || c == "VIDEO_START_FAILED" })
                || it.event == "video.record_failed" || it.event == "timelapse.record_failed" }, cooldownS = 0.0),
        Expectation("thermal", "the phone got hot (thermal severe or critical)", Expectation.Kind.LINE,
            { (it.event == "battery.heat" && (num(it, "thermalStatus") ?: 0.0) >= THERMAL_SEVERE)
                || (it.event == "device.battery" && (num(it, "thermal") ?: 0.0) >= THERMAL_SEVERE) }),
        Expectation("camera-failed", "the camera was disconnected", Expectation.Kind.LINE, { it.event == "camera.disconnected" }),
        Expectation("self-check", "a self-check failed", Expectation.Kind.LINE, ::selfCheckFailed, cooldownS = 600.0),
        Expectation("user-report", "the user started Send diagnostics or Send feedback", Expectation.Kind.LINE,
            { (it.event == "diagnostics.note_screen" || it.event == "feedback.screen") && d(it, "action") == "shown" }, cooldownS = 0.0),
        Expectation("live-picture-slow", "the live picture ran slow", Expectation.Kind.LINE, { it.event == "picture.slow" }),
        // A browser remote's connection broken by an error (not a page closed on purpose: remote.disconnect).
        Expectation("link-drops", "the remote's connection broke 3 times within 10 minutes", Expectation.Kind.COUNT,
            { it.event == "remote.connection_ended" }, n = 3, withinS = 600.0),
        // 10 % within 15 min is 40 % an hour or more (the iPhone 13 fell about 60 % an hour in the cold, 29 Dec).
        Expectation("battery-fast", "the battery fell faster than expected (10 % within 15 minutes)", Expectation.Kind.FALL,
            { it.event == "device.battery" && d(it, "charging") != "true" }, value = { num(it, "percent") }, by = 10.0, withinS = 900.0),
    )
}

/** Runs the table over the lines in order (DiagnosticsLog's writer thread only). */
class AnomalyDetector(private val table: List<Expectation> = LogAnomaly.TABLE) {
    private val lastFired = HashMap<String, Double>()
    private val counts = HashMap<String, MutableList<Double>>()
    private val readings = HashMap<String, MutableList<Pair<Double, Double>>>()

    /** The anomalies this line completes (usually none). */
    fun observe(line: AnomalyLine): List<AnomalyHit> {
        val hits = ArrayList<AnomalyHit>()
        for (e in table) {
            if (!e.matches(line)) continue
            val evidence: String = when (e.kind) {
                Expectation.Kind.LINE -> (line.event + " " + line.details.entries.joinToString(", ") { "${it.key}=${it.value}" }).take(160)
                Expectation.Kind.COUNT -> {
                    val times = counts.getOrPut(e.id) { ArrayList() }
                    times.removeAll { line.timeS - it >= e.withinS }
                    times += line.timeS
                    if (times.size < e.n) continue
                    val text = "${times.size} in ${(e.withinS / 60).toInt()} min"
                    times.clear()
                    text
                }
                Expectation.Kind.FALL -> {
                    val v = e.value?.invoke(line) ?: continue
                    val r = readings.getOrPut(e.id) { ArrayList() }
                    r.removeAll { line.timeS - it.first > e.withinS }
                    r += line.timeS to v
                    val top = r.maxByOrNull { it.second }!!
                    if (top.second - v < e.by) continue
                    val minutes = maxOf(line.timeS - top.first, 1.0) / 60
                    r.clear()
                    String.format(Locale.US, "%.0f %% to %.0f %% in %.0f min (%.0f %% an hour)", top.second, v, minutes, (top.second - v) / minutes * 60)
                }
            }
            val last = lastFired[e.id]
            if (last != null && line.timeS - last < e.cooldownS) continue
            lastFired[e.id] = line.timeS
            hits += AnomalyHit(e.id, e.reason, evidence, line.timeS)
        }
        return hits
    }
}
