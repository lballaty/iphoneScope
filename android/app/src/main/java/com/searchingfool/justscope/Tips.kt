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
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 tip badge vs level line): TipBadgePlace, the iPhone's Tips.badgePlace (419966f) for the Android
//               layout: with the level line on, the "!" takes the first of top right, top left, middle right, bottom
//               right that is clear of it (TipBadgePlaceTest)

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

/**
 * Where the "!" goes on the live picture (dp, from the picture's top left): the iPhone's Tips.badgePlace (commit 419966f)
 * for the Android layout (CameraScreen.Picture). Pure, so TipBadgePlaceTest sweeps every phone layout.
 *
 * Without the level line the "!" stays where it was: top right, beside the histogram when that shows. With it, the first
 * of top right, top left, middle right and bottom right whose 44 dp square is inside the picture and clear of
 *  - the level line (LevelIndicator): 140 dp, turned by the phone's roll about the middle of its 24 dp canvas, which sits
 *    12 dp above the picture's middle, so at every roll it lies within [LEVEL_CLEAR_RADIUS] of that point; and the level
 *    node with the tilt readings (at most 220 x 48 dp, centred on the picture);
 *  - the histogram (top right, 6 dp in), the shake dot (top left, 8 dp in, 14 dp) and the yellow lock label (top middle,
 *    6 dp down), by their measured sizes.
 * Layout matrix on the 320 dp emulator (exposure warnings on): picture 192 x 256 dp, the "!" beside the histogram at
 * [34,4 44x44]. Its corner is 70.3 dp from the line's turning point, inside the 70 dp half-line plus stroke, so the line
 * crosses it with the phone rolled about 75 degrees; a shorter picture (a 320 dp phone with a less tall screen) brings it
 * onto the line at smaller rolls, and below 158 dp wide the "!" beside the histogram no longer fits in the picture.
 * place null: nowhere is clear (a picture too small for both); top right is used and the caller logs an error.
 */
object TipBadgePlace {
    const val SIZE = 44f
    /** Half the level line (140 dp) plus its 3 px stroke and shadow, rounded up. */
    const val LEVEL_CLEAR_RADIUS = 72f
    /** The line turns about its canvas's middle: 12 dp above the picture's middle (48 dp node, 24 dp canvas at its top). */
    const val LEVEL_PIVOT_ABOVE_MIDDLE = 12f
    /** The level node with the front/back tilt shown (the widest it gets), and its height. */
    const val LEVEL_NODE_WIDTH = 220f
    const val LEVEL_NODE_HEIGHT = 48f
    /** The histogram and the lock label are drawn this far in from the picture's edge. */
    const val HISTOGRAM_INSET = 6f
    const val LOCK_LABEL_TOP = 6f

    data class Box(val left: Float, val top: Float, val right: Float, val bottom: Float) {
        fun intersects(o: Box) = left < o.right && o.left < right && top < o.bottom && o.top < bottom
        fun inside(w: Float, h: Float) = left >= 0f && top >= 0f && right <= w && bottom <= h
        override fun toString() = "[${left.toInt()},${top.toInt()} ${(right - left).toInt()}x${(bottom - top).toInt()}]"
    }

    /** The shake dot (top left of the badge column, 8 dp in, 14 dp), with 4 dp round it. */
    val SHAKE_DOT = Box(4f, 4f, 26f, 26f)

    data class Placement(val box: Box, val place: String?)

    private fun badge(left: Float, top: Float) = Box(left, top, left + SIZE, top + SIZE)

    /** The place used before: top right, 4 dp in, or 10 dp left of the histogram when it shows. */
    fun topRight(w: Float, histogramWidth: Float): Box =
        badge(w - (if (histogramWidth > 0f) histogramWidth + 10f else 4f) - SIZE, 4f)

    /** Whether a badge square stays clear of the level line (at any roll) and its readings. */
    fun clearOfLevel(b: Box, w: Float, h: Float): Boolean {
        val cx = w / 2
        val cy = h / 2 - LEVEL_PIVOT_ABOVE_MIDDLE
        val dx = maxOf(b.left - cx, 0f, cx - b.right)
        val dy = maxOf(b.top - cy, 0f, cy - b.bottom)
        return dx * dx + dy * dy >= LEVEL_CLEAR_RADIUS * LEVEL_CLEAR_RADIUS && !b.intersects(levelNode(w, h))
    }

    fun levelNode(w: Float, h: Float) =
        Box(w / 2 - LEVEL_NODE_WIDTH / 2, h / 2 - LEVEL_NODE_HEIGHT / 2, w / 2 + LEVEL_NODE_WIDTH / 2, h / 2 + LEVEL_NODE_HEIGHT / 2)

    fun histogramBox(w: Float, histogramWidth: Float, histogramHeight: Float) =
        Box(w - HISTOGRAM_INSET - histogramWidth, HISTOGRAM_INSET, w - HISTOGRAM_INSET, HISTOGRAM_INSET + histogramHeight)

    fun lockLabelBox(w: Float, labelWidth: Float, labelHeight: Float) =
        Box(w / 2 - labelWidth / 2, LOCK_LABEL_TOP, w / 2 + labelWidth / 2, LOCK_LABEL_TOP + labelHeight)

    /**
     * [w] x [h]: the picture; [histogramWidth] / [histogramHeight]: 0 when it is not shown; [lockLabelWidth] /
     * [lockLabelHeight]: 0 when there is no lock label; [bottomInset]: what covers the picture's bottom edge (the scope
     * focus strip), kept clear.
     */
    fun place(w: Float, h: Float, histogramWidth: Float, histogramHeight: Float, levelShown: Boolean,
              lockLabelWidth: Float = 0f, lockLabelHeight: Float = 0f, bottomInset: Float = 0f): Placement {
        val topRight = topRight(w, histogramWidth)
        if (!levelShown) return Placement(topRight, "top right")
        val keepOut = buildList {
            add(SHAKE_DOT)
            if (histogramWidth > 0f) add(histogramBox(w, histogramWidth, histogramHeight))
            if (lockLabelWidth > 0f) add(lockLabelBox(w, lockLabelWidth, lockLabelHeight))
        }
        val candidates = listOf(
            topRight to "top right",
            badge(SHAKE_DOT.right, 4f) to "top left",
            badge(w - 4f - SIZE, h / 2 - SIZE / 2) to "middle right",
            badge(w - 4f - SIZE, h - bottomInset - 4f - SIZE) to "bottom right",
        )
        for ((b, name) in candidates) {
            if (b.inside(w, h) && clearOfLevel(b, w, h) && keepOut.none { it.intersects(b) }) return Placement(b, name)
        }
        return Placement(topRight, null)
    }
}
