// File: android/app/src/main/java/com/searchingfool/justscope/ShootModes.kt
// Description: Shooting modes of justScope Android (Shoot tab → Mode), as on the iPhone: Single, Burst, Stack,
//              Video. Pure parts, unit-tested:
//              - BurstSettings: shots 5–30 (default 10), keep 1–10 sharpest or all (default 3);
//              - sharpness of a frame (variance of the Laplacian on a small grey copy: higher = sharper);
//              - ranking a burst by sharpness, lowered for frames taken while the phone moved;
//              - "Moved during the shot" verdict for Single.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

/** In the iPhone's order (CaptureMode): Lucky (Moon and planets, from the live frames) is the fifth. */
enum class ShootMode { SINGLE, BURST, STACK, VIDEO, LUCKY }

data class BurstSettings(val shots: Int = 10, val keep: Int = 3) {
    val keepsAll get() = keep == KEEP_ALL || keep >= shots
    val saved get() = if (keepsAll) shots else keep

    fun clamped(): BurstSettings {
        val s = shots.coerceIn(SHOTS.first, SHOTS.last)
        return if (keep == KEEP_ALL) BurstSettings(s, KEEP_ALL) else BurstSettings(s, minOf(s, keep.coerceIn(KEEP.first, KEEP.last)))
    }

    companion object {
        val SHOTS = 5..30
        val KEEP = 1..10
        const val KEEP_ALL = 0
    }
}

object Sharpness {
    /** Variance of the 4-neighbour Laplacian over a grey image (values 0..255). */
    fun laplacianVariance(g: IntArray, w: Int, h: Int): Double {
        var sum = 0.0; var sum2 = 0.0; var n = 0
        for (y in 1 until h - 1) for (x in 1 until w - 1) {
            val i = y * w + x
            val l = (4 * g[i] - g[i - 1] - g[i + 1] - g[i - w] - g[i + w]).toDouble()
            sum += l; sum2 += l * l; n++
        }
        if (n == 0) return 0.0
        val mean = sum / n
        return sum2 / n - mean * mean
    }
}

/** One burst frame: its sharpness and how fast the phone was turning when it was taken (rad/s). */
data class BurstFrame(val index: Int, val sharpness: Double, val rotation: Float)

object BurstRanking {
    /**
     * Score: sharpness, lowered for movement (a frame taken while turning at 0.05 rad/s counts half).
     * Returns the indices to keep, best first.
     */
    fun keep(frames: List<BurstFrame>, settings: BurstSettings): List<Int> {
        val ranked = frames.sortedByDescending { score(it) }.map { it.index }
        return if (settings.keepsAll) ranked else ranked.take(settings.keep)
    }

    fun score(f: BurstFrame) = f.sharpness / (1.0 + f.rotation / 0.05)
}

object MovedDuringShot {
    /** True when the phone turned enough during the exposure to blur the photo (same rule as the shake dot's red). */
    fun moved(rotationRadPerS: Float, focalPx: Float, exposureS: Float) =
        ShakeJudge.level(ShakeJudge.blurPx(rotationRadPerS, focalPx, null, exposureS)) == Shake.SHAKING
}
