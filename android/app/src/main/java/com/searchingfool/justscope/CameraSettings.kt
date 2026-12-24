// File: android/app/src/main/java/com/searchingfool/justscope/CameraSettings.kt
// Description: The settings a user sets in justScope Android and that survive closing the app, as on the
//              iPhone: zoom, focus (auto or a manual distance), exposure (auto with EV, or manual ISO and
//              shutter), white-balance lock, timer, grid and the open tab. toMap()/fromMap() are pure so they
//              can be unit-tested; SettingsStore writes them to SharedPreferences. Values read back are clamped
//              to the current camera's limits by CameraController, not here.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context

enum class FocusMode { AUTO, MANUAL }
enum class ExposureMode { AUTO, MANUAL }

data class CameraSettings(
    val zoom: Float = 1f,
    val focusMode: FocusMode = FocusMode.AUTO,
    /** Manual focus distance in diopters (0 = infinity). */
    val focusDiopters: Float = 0f,
    val exposureMode: ExposureMode = ExposureMode.AUTO,
    /** Exposure compensation in camera steps (see CONTROL_AE_COMPENSATION_STEP). */
    val evIndex: Int = 0,
    val iso: Int = 100,
    val exposureNs: Long = 10_000_000L,
    val wbLocked: Boolean = false,
    val timerSeconds: Int = 2,
    val grid: Boolean = true,
    val tab: Int = 0,
) {
    fun toMap(): Map<String, Any> = mapOf(
        "zoom" to zoom,
        "focusMode" to focusMode.name,
        "focusDiopters" to focusDiopters,
        "exposureMode" to exposureMode.name,
        "evIndex" to evIndex,
        "iso" to iso,
        "exposureNs" to exposureNs,
        "wbLocked" to wbLocked,
        "timerSeconds" to timerSeconds,
        "grid" to grid,
        "tab" to tab,
    )

    companion object {
        val TIMER_CHOICES = listOf(0, 2, 5, 10)
        val TABS = listOf("Zoom", "Focus", "Exposure", "Colour", "Shoot")

        /** Rebuilds settings from stored values; anything missing or of the wrong type falls back to the default. */
        fun fromMap(m: Map<String, *>): CameraSettings {
            val d = CameraSettings()
            fun <T> get(key: String, def: T, conv: (Any) -> T?): T = m[key]?.let { runCatching { conv(it) }.getOrNull() } ?: def
            return CameraSettings(
                zoom = get("zoom", d.zoom) { (it as Number).toFloat() }.coerceAtLeast(1f),
                focusMode = get("focusMode", d.focusMode) { FocusMode.valueOf(it as String) },
                focusDiopters = get("focusDiopters", d.focusDiopters) { (it as Number).toFloat() }.coerceAtLeast(0f),
                exposureMode = get("exposureMode", d.exposureMode) { ExposureMode.valueOf(it as String) },
                evIndex = get("evIndex", d.evIndex) { (it as Number).toInt() },
                iso = get("iso", d.iso) { (it as Number).toInt() }.coerceAtLeast(1),
                exposureNs = get("exposureNs", d.exposureNs) { (it as Number).toLong() }.coerceAtLeast(1L),
                wbLocked = get("wbLocked", d.wbLocked) { it as Boolean },
                timerSeconds = get("timerSeconds", d.timerSeconds) { (it as Number).toInt() }
                    .let { if (it in TIMER_CHOICES) it else d.timerSeconds },
                grid = get("grid", d.grid) { it as Boolean },
                tab = get("tab", d.tab) { (it as Number).toInt() }.coerceIn(0, TABS.size - 1),
            )
        }
    }
}

object SettingsStore {
    private const val PREFS = "camera-settings"

    fun load(context: Context): CameraSettings =
        CameraSettings.fromMap(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).all)

    fun save(context: Context, s: CameraSettings) {
        val e = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        s.toMap().forEach { (k, v) ->
            when (v) {
                is Float -> e.putFloat(k, v)
                is Int -> e.putInt(k, v)
                is Long -> e.putLong(k, v)
                is Boolean -> e.putBoolean(k, v)
                is String -> e.putString(k, v)
            }
        }
        e.apply()
    }
}
