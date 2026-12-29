// File: android/app/src/main/java/com/searchingfool/justscope/Tips.kt
// Description: The "!" tips' rules (plan E16, the iPhone's DigiScope/Tips.swift; Design/Tips.md): which tip applies,
//              most urgent first (shake, highlights over 2 % blown, dark scene in Single with auto exposure at ISO
//              1600+ or a picture darker than 12 %), never in mounting mode, with the screen off, while shooting or in
//              Video; turned-off tips give way to the next; a tip shows once it has applied for 3 s. Pure Kotlin
//              (TipsTest); TipBadge.kt draws it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, E16)
// Created: 2026-12-27
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               scopemodeandroid): E23 No scope: "hold the phone level" (tilted more than 3° for 3 s, last in urgency),
//               and the shake tip worded for a hand (TipBadge)

package com.searchingfool.justscope

enum class Tip(val key: String) { SHAKE("shake"), HIGHLIGHTS("highlights"), DARK("dark"), LEVEL("level") }

data class TipInputs(
    val singleMode: Boolean,
    val videoMode: Boolean = false,
    val mounting: Boolean = false,
    val screenDark: Boolean = false,
    val busy: Boolean = false,
    val autoExposure: Boolean = true,
    val iso: Int = 100,
    /** Average brightness 0..1; null = not measured. */
    val meanBrightness: Double? = null,
    /** Share of blown-out pixels 0..1; null = not measured. */
    val clippedFraction: Double? = null,
    val shaking: Boolean = false,
    /** E23: No scope is on (the level tip, the shake tip's wording). */
    val noScope: Boolean = false,
    /** E23 No scope: the tilt from level in degrees (null: Scope, flat, or no sensor). */
    val levelTilt: Double? = null,
)

object Tips {
    const val HOLD_MS = 3_000L
    const val DARK_ISO = 1600
    const val DARK_MEAN = 0.12
    /** No scope: the level tip applies past this tilt (degrees). */
    const val LEVEL_TIP_DEG = 3.0
    const val CLIPPED_SHARE = 0.02

    fun applicable(s: TipInputs, enabled: Boolean, off: Set<Tip>): Tip? {
        if (!enabled || s.mounting || s.screenDark || s.busy || s.videoMode) return null
        val list = buildList {
            if (s.shaking) add(Tip.SHAKE)
            if ((s.clippedFraction ?: 0.0) > CLIPPED_SHARE) add(Tip.HIGHLIGHTS)
            if (s.singleMode && s.autoExposure && (s.iso >= DARK_ISO || (s.meanBrightness ?: 1.0) < DARK_MEAN)) add(Tip.DARK)
            if (s.noScope && kotlin.math.abs(s.levelTilt ?: 0.0) > LEVEL_TIP_DEG) add(Tip.LEVEL)
        }
        return list.firstOrNull { it !in off }
    }

    /** Average brightness from a histogram (bins dark → bright); null for an empty one. */
    fun meanBrightness(h: IntArray): Double? {
        val total = h.sum().toDouble()
        if (total <= 0 || h.size < 2) return null
        return h.withIndex().sumOf { (i, n) -> n.toDouble() * i / (h.size - 1) } / total
    }

    fun off(stored: String): Set<Tip> = stored.split(',').mapNotNull { k -> Tip.entries.firstOrNull { it.key == k } }.toSet()
    fun stored(off: Set<Tip>): String = off.map { it.key }.sorted().joinToString(",")

    data class Settle(val shown: Tip?, val candidate: Tip?, val sinceMs: Long?)

    fun settle(nowMs: Long, applies: Tip?, candidate: Tip?, sinceMs: Long?): Settle {
        if (applies == null) return Settle(null, null, null)
        if (applies == candidate && sinceMs != null) return Settle(if (nowMs - sinceMs >= HOLD_MS) applies else null, applies, sinceMs)
        return Settle(null, applies, nowMs)
    }
}
