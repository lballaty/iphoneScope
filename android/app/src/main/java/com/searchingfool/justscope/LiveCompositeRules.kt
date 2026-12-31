// File: android/app/src/main/java/com/searchingfool/justscope/LiveCompositeRules.kt
// Description: Watch a long exposure build up (J18, research R9; Design/Live-Long-Exposure.md), the pure rules,
//              the same numbers as the iPhone's DigiScope/LiveCompositeRules.swift: at most one preview render a
//              second (1.0 s, 20 ms tolerance) and only when a new frame was combined since the last one; the
//              preview at most 960 px on its long side (never enlarged); the blend per run (mean for Long exposure,
//              Stack and long stack, lighten for star trails); the label's time text ("m:ss", "h:mm:ss" from one
//              hour); the refresh tracker behind the self-check (no two refreshes closer than 0.98 s) and the end
//              line; and the preview sampled out of an ARGB picture (every k-th pixel, nearest). The previews of the
//              accumulators themselves are RunningMean.preview / RunningMax.preview (StarStack.kt). Unit-tested in
//              LiveCompositeRulesTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object LiveCompositeRules {
    const val REFRESH_SECONDS = 1.0
    const val TOLERANCE_SECONDS = 0.02
    /** The self-check: no two refreshes closer than this. */
    const val MIN_GAP_SECONDS = 0.98
    const val PREVIEW_LONG_SIDE = 960
    /** The preview JPEG sent to the remote. */
    const val JPEG_QUALITY = 50
    /** The preview's mean may differ from the saved result's by this much (0..1 linear luma) for mean runs. */
    const val MEAN_TOLERANCE = 0.03

    enum class Blend(val key: String) { MEAN("mean"), LIGHTEN("lighten") }

    /** [key]: the remote state's name (same on the iPhone); [english]: the log's name. */
    enum class Kind(val key: String, val blend: Blend, val english: String) {
        LONG_EXPOSURE("longExposure", Blend.MEAN, "Long exposure"),
        STACK("stack", Blend.MEAN, "Stack"),
        LONG_STACK("longStack", Blend.MEAN, "Long stack"),
        STAR_TRAILS("starTrails", Blend.LIGHTEN, "Star trails");

        companion object {
            fun ofKey(key: String?): Kind? = entries.firstOrNull { it.key == key }
        }
    }

    /** Render now? [lastSec] null: nothing rendered yet; [newFrames]: frames combined since the last render. */
    fun shouldRefresh(nowSec: Double, lastSec: Double?, newFrames: Int): Boolean =
        newFrames > 0 && (lastSec == null || nowSec - lastSec >= REFRESH_SECONDS - TOLERANCE_SECONDS)

    /** The preview's size for a [w] x [h] picture: long side at most 960 px, never enlarged, at least 1 x 1. */
    fun previewSize(w: Int, h: Int): Pair<Int, Int> {
        if (w <= 0 || h <= 0) return 1 to 1
        val s = min(1.0, PREVIEW_LONG_SIDE.toDouble() / max(w, h))
        return max(1, (w * s).roundToInt()) to max(1, (h * s).roundToInt())
    }

    /** "0:08", "12:05", "1:02:03" (from one hour). */
    fun elapsedText(seconds: Double): String {
        val t = max(0, seconds.toInt())
        val h = t / 3600; val m = (t % 3600) / 60; val s = t % 60
        return if (h > 0) String.format(Locale.US, "%d:%02d:%02d", h, m, s) else String.format(Locale.US, "%d:%02d", m, s)
    }

    /** Nearest sampling of an ARGB picture ([w] x [h]) into [pw] x [ph]: pixel centres mapped across. */
    fun sample(argb: IntArray, w: Int, h: Int, pw: Int, ph: Int): IntArray {
        val out = IntArray(pw * ph)
        for (y in 0 until ph) {
            val sy = min(h - 1, ((y + 0.5) * h / ph).toInt())
            for (x in 0 until pw) {
                val sx = min(w - 1, ((x + 0.5) * w / pw).toInt())
                out[y * pw + x] = argb[sy * w + sx]
            }
        }
        return out
    }

    /** Mean linear luma (0..1) of an ARGB picture, every pixel (previews are small). */
    fun meanLuma(argb: IntArray): Double {
        if (argb.isEmpty()) return 0.0
        var s = 0.0
        for (p in argb) s += AstroPixels.linearLuma(p)
        return s / argb.size
    }

    /** The log's lines (the formats in Design/Live-Long-Exposure.md). */
    fun startLine(kind: Kind) = "[LIVE_COMPOSITE] start: ${kind.english}, blend ${kind.blend.key}, preview up to $PREVIEW_LONG_SIDE px, refresh every 1.0 s"

    fun refreshLine(k: Int, frames: Int, elapsedS: Double, pw: Int, ph: Int, renderMs: Double, mean: Double, gapS: Double?) =
        String.format(Locale.US, "[LIVE_COMPOSITE] refresh %d: frames %d, elapsed %.1f s, preview %dx%d, render %.1f ms, mean %.4f, gap %s",
            k, frames, elapsedS, pw, ph, renderMs, mean, gapS?.let { String.format(Locale.US, "%.2f s", it) } ?: "first")

    fun stopLine(kind: Kind, frames: Int, from: String) = "[LIVE_COMPOSITE] stop and keep asked (${kind.english}, frames $frames, from $from)"

    /** Refreshes of one run: gaps, render times, the self-check and the end line. */
    class Tracker(val kind: Kind) {
        var refreshes = 0; private set
        private var lastSec: Double? = null
        private var renderMsSum = 0.0
        var shortestGap: Double? = null; private set
        /** Frames combined so far (the label's count) and at the last render. */
        var frames = 0; private set
        private var framesAtRender = 0

        /** A frame was combined: the running count. */
        fun combined(total: Int) { frames = total }

        fun due(nowSec: Double) = shouldRefresh(nowSec, lastSec, frames - framesAtRender)

        /** A render was made at [nowSec] taking [renderMs]; returns the gap since the previous one (null: first). */
        fun rendered(nowSec: Double, renderMs: Double): Double? {
            val gap = lastSec?.let { nowSec - it }
            if (gap != null) shortestGap = shortestGap?.let { min(it, gap) } ?: gap
            lastSec = nowSec
            framesAtRender = frames
            refreshes++
            renderMsSum += renderMs
            return gap
        }

        val averageRenderMs get() = if (refreshes == 0) 0.0 else renderMsSum / refreshes
        /** No two refreshes closer than 0.98 s (true with fewer than two). */
        val cadencePass get() = (shortestGap ?: Double.MAX_VALUE) >= MIN_GAP_SECONDS

        fun endLine(elapsedS: Double) = String.format(Locale.US,
            "[LIVE_COMPOSITE] end: %s, %d refreshes in %.1f s, frames %d, average render %.1f ms, shortest gap %s",
            kind.english, refreshes, elapsedS, frames, averageRenderMs, shortestGap?.let { String.format(Locale.US, "%.2f s", it) } ?: "none")

        fun cadenceLine() = String.format(Locale.US, "[LIVE_COMPOSITE] SELF-CHECK %s: no two refreshes closer than 0.98 s (shortest %s)",
            if (cadencePass) "PASS" else "FAIL", shortestGap?.let { String.format(Locale.US, "%.2f s", it) } ?: "none")
    }

    /** The mean self-check (mean runs): the preview shows what is saved. */
    fun meanPass(preview: Double, result: Double) = kotlin.math.abs(preview - result) <= MEAN_TOLERANCE

    fun meanLine(preview: Double, result: Double) = String.format(Locale.US,
        "[LIVE_COMPOSITE] SELF-CHECK %s: preview mean %.4f within 0.03 of the result's mean %.4f",
        if (meanPass(preview, result)) "PASS" else "FAIL", preview, result)
}
