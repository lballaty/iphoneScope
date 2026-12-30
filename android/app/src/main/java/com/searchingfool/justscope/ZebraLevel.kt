// File: android/app/src/main/java/com/searchingfool/justscope/ZebraLevel.kt
// Description: Zebras at a chosen level (release plan J8, research R8; Design/Zebras-And-Blinkies.md), the port of the
//              iPhone's ZebraLevel (DigiScope/ExposureAnalysis.swift): 90 %, 95 %, 98 % or 100 % of full scale. 98 % is
//              the blown test's 250 of 255, the marking every build up to 12 drew, so it is the default. Pixels at or
//              over the level are marked: solid where blown (≥ 250, or ≥ 255 at 100 %), stripes ((x + y) / 3 even)
//              between the level and blown. The blown share stays ≥ 250 at every level. Android measures the analysis
//              stream's brightness plane (the iPhone tests the brightest colour channel; PARITY.md). Also the
//              blinking blown areas of Review's single-photo view (BlownBlink). Pure Kotlin, JVM-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30

package com.searchingfool.justscope

object ZebraLevel {
    const val KEY = "zebraLevel"
    val CHOICES = listOf(100, 98, 95, 90)
    const val STANDARD = 98
    const val BLOWN = 250

    fun from(stored: Any?): Int = (stored as? Number)?.toInt()?.takeIf { it in CHOICES } ?: STANDARD

    fun threshold(level: Int): Int = when (level) {
        90 -> 230
        95 -> 242
        100 -> 255
        else -> BLOWN
    }

    fun solid(level: Int): Int = maxOf(BLOWN, threshold(level))

    fun stripe(x: Int, y: Int): Boolean = ((x + y) / 3) % 2 == 0

    /** 0 none, 1 stripe (only on a stripe), 2 solid, for a pixel whose brightness (or brightest channel) is [m]. */
    fun mark(m: Int, level: Int, x: Int, y: Int): Int = when {
        m >= solid(level) -> 2
        m >= threshold(level) -> if (stripe(x, y)) 1 else 0
        else -> 0
    }
}

/**
 * Review's blinking blown areas: a mask of a photo's pixels whose brightest channel is at or over the zebra level
 * ([ZebraLevel.threshold]), from a small copy of the photo ([argb]: w × h ARGB pixels).
 */
object BlownBlink {
    const val BLINK_MS = 500L

    class Mask(val w: Int, val h: Int, val marked: BooleanArray, val share: Double)

    fun mask(argb: IntArray, w: Int, h: Int, level: Int): Mask {
        val t = ZebraLevel.threshold(level)
        val marked = BooleanArray(w * h)
        var n = 0
        for (i in 0 until minOf(argb.size, w * h)) {
            val p = argb[i]
            val m = maxOf((p shr 16) and 0xFF, (p shr 8) and 0xFF, p and 0xFF)
            if (m >= t) { marked[i] = true; n++ }
        }
        return Mask(w, h, marked, if (w * h == 0) 0.0 else n.toDouble() / (w * h))
    }
}
