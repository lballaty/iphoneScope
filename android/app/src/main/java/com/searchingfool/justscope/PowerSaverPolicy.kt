// File: android/app/src/main/java/com/searchingfool/justscope/PowerSaverPolicy.kt
// Description: What Field power saver turns down beyond the Original preview and the slower remote stream (port of the
//              iPhone's DigiScope/PowerSaverPolicy.swift, branch feat/powersaver; operator 2026-12-26: the iPhone 13 went
//              80 → 20 % in 90 min outdoors with the screen at full brightness):
//              - the camera runs at 15 frames a second while nothing is being taken; a shot, a recording, Lucky, a long
//                stack, high-speed burst and pre-capture get the full rate (they use the live frames);
//              - the motion sensor is read at half its normal rate;
//              - the screen is dimmed to 60 % of the person's brightness (never below 25 %, never brighter), put back
//                when the saver goes off or the app leaves.
//              Pure Kotlin, JVM-tested (PowerSaverPolicyTest); CameraController, MotionMonitor and CameraScreen apply it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26
// Last Updated: 2026-12-27 (batterypackageandroid): 10 frames a second while the picture is still (research recommendation 5)

package com.searchingfool.justscope

object PowerSaverPolicy {
    /** The camera's frame rate while the saver is on and nothing is being taken. */
    const val IDLE_CAMERA_FPS = 15
    /** Gyroscope reads per second: normally (Android's SENSOR_DELAY_GAME, 20 ms) and with the saver (half). */
    const val MOTION_HZ = 50
    const val SAVER_MOTION_HZ = 25
    const val DIM_SHARE = 0.6f
    const val DIM_FLOOR = 0.25f

    /** Whether the camera may run slower now. */
    fun idleCap(saver: Boolean, busy: Boolean): Boolean = saver && !busy

    /** The camera's frame rate while the saver is on, nothing is being taken and the picture has been still 10 s (BatteryPolicy.kt StillScene). */
    const val STILL_CAMERA_FPS = 10

    /**
     * The AE target frame-rate range to ask for while capped (null: the camera's own rate, or no range at or under
     * the cap offered). The fastest range whose top is at most 15 (10 while the picture is [still]); of those, the
     * one reaching lowest (darker scenes keep their longer exposures). No range at or under 10 offered: the 15 rule.
     */
    fun cameraFpsRange(ranges: List<Pair<Int, Int>>, capped: Boolean, still: Boolean = false): Pair<Int, Int>? {
        if (!capped) return null
        fun under(cap: Int): Pair<Int, Int>? {
            val fit = ranges.filter { it.second in 1..cap && it.first <= it.second }
            val top = fit.maxOfOrNull { it.second } ?: return null
            return fit.filter { it.second == top }.minBy { it.first }
        }
        return (if (still) under(STILL_CAMERA_FPS) else null) ?: under(IDLE_CAMERA_FPS)
    }

    /** Manual exposure: the frame duration while capped (at least 1/15 s, 1/10 s while still), else what it was. */
    fun frameDurationNs(exposureNs: Long, normalNs: Long, capped: Boolean, still: Boolean = false): Long =
        if (capped) maxOf(normalNs, exposureNs, 1_000_000_000L / (if (still) STILL_CAMERA_FPS else IDLE_CAMERA_FPS)) else normalNs

    fun motionHz(saver: Boolean): Int = if (saver) SAVER_MOTION_HZ else MOTION_HZ

    /** The rotation speed's decay per reading, so a reading rate keeps the same fade over time (0.85 at 50 Hz). */
    fun motionDecay(hz: Int): Float = Math.pow(0.85, MOTION_HZ.toDouble() / hz.coerceAtLeast(1)).toFloat()

    /** The dimmed brightness (0..1) for the person's brightness (0..1); never brighter than it was. */
    fun dimmedBrightness(user: Float): Float {
        val u = user.coerceIn(0f, 1f)
        return minOf(u, maxOf(DIM_FLOOR, u * DIM_SHARE))
    }

    /** The person's brightness as a share, from Android's setting (0..[max], usually 255). */
    fun userBrightness(setting: Int, max: Int = 255): Float = (setting.toFloat() / max.coerceAtLeast(1)).coerceIn(0f, 1f)

    /** What the saver does, in plain words, for the log. */
    fun summary(on: Boolean): String =
        if (on) "on (Original preview, Bright view off, remote up to ${FieldPowerRules.REMOTE_MAX_FPS} fps, camera $IDLE_CAMERA_FPS fps while idle, " +
            "motion $SAVER_MOTION_HZ Hz, screen dimmed to ${(DIM_SHARE * 100).toInt()} %)"
        else "off"
}
