// File: android/app/src/main/java/com/searchingfool/justscope/BatteryPolicy.kt
// Description: The battery package's rules (operator 2026-12-27; research RESEARCH-camera-link-display-power.md,
//              recommendations 1, 2, 4, 5, 6 and 7), pure and JVM-tested (BatteryPolicyTest):
//              - PreviewPower: while the camera phone's screen is dark (Screen off, or the power saver with the browser
//                remote watching) the preview surface is left out of the camera's repeating request, so the camera
//                stops drawing a picture nobody sees; capture, analysis and the remote stream carry on. A recording
//                keeps it. The window's brightness also drops to its lowest while dark.
//              - LocationMode / LocationPlan: "When I move" (default: balanced power, updates only after about 30 m of
//                movement, a check every 5 min so a fix never goes stale, and a precise fix asked for at each shutter
//                press when the last one is over a minute old), "Once per session" (precise until 20 m or 60 s, then
//                off, the fix kept for the session), "Always precise" (the old behaviour: high accuracy every 2 s).
//                The operator's rule, verbatim: "GPS once per session doesn't seem good unless the user chooses that.
//                so would say fine but make it configurable since the user may be walking around".
//              - StreamPolicy: the browser asks for the live-picture rate it needs (active 12/s, idle 4/s, resting
//                1/s; a hidden tab stops asking). The phone caps it by the power saver (6/s) and the heat (6/s when
//                warm) and pauses it during Lucky and long stacks. Size and JPEG quality drop with the rate.
//              - StillScene: with the saver on, nothing being taken and the picture still for 10 s, the camera runs at
//                10 frames a second instead of 15.
//              - CoolDown: a Lucky or long-stack run asked for while the phone is warm, within 30 s of the last run's
//                end, waits out the rest of those 30 s first (a countdown on screen).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, batterypackageandroid)
// Created: 2026-12-27

package com.searchingfool.justscope

object PreviewPower {
    /** Whether the preview surface is in the repeating request: always, except while the screen is dark (a recording keeps it). */
    fun rendered(screenDark: Boolean, recording: Boolean): Boolean = !screenDark || recording

    /** The window brightness while dark (the lowest the system allows without turning the display off). */
    const val DARK_BRIGHTNESS = 0.01f
}

enum class LocationMode(val key: String) {
    WHEN_MOVING("moving"), ONCE("once"), ALWAYS_PRECISE("precise");

    companion object {
        val DEFAULT = WHEN_MOVING
        fun fromKey(k: String?): LocationMode = entries.firstOrNull { it.key == k } ?: DEFAULT
    }
}

object LocationPlan {
    /** The location request for a mode. [quality] uses android.location.LocationRequest's numbers (100 high, 102 balanced). */
    data class Request(val quality: Int, val intervalMs: Long, val minDistanceM: Float) {
        val qualityName get() = if (quality == QUALITY_HIGH) "high accuracy" else "balanced power"
    }

    const val QUALITY_HIGH = 100      // LocationRequest.QUALITY_HIGH_ACCURACY
    const val QUALITY_BALANCED = 102  // LocationRequest.QUALITY_BALANCED_POWER_ACCURACY
    const val MOVE_DISTANCE_M = 30f
    /** "When I move": a single balanced check this often, so a fix stays inside CaptureGeo's 10-minute limit. */
    const val REFRESH_MS = 5 * 60_000L
    /** "When I move": a precise fix is asked for at a shutter press when the last fix is older than this. */
    const val PHOTO_REFIX_AGE_MS = 60_000L
    /** "Once per session": precise updates stop at this accuracy or after this long. */
    const val ONCE_GOOD_M = 20.0
    const val ONCE_MAX_MS = 60_000L
    /** "Once per session": the session fix is recorded for this long (a session on a tripod). */
    const val ONCE_FIX_VALID_MS = 6 * 3_600_000L

    /** The continuous request while the camera runs; null: no continuous updates ("Once per session" after its fix). */
    fun request(mode: LocationMode, onceDone: Boolean): Request? = when (mode) {
        LocationMode.ALWAYS_PRECISE -> Request(QUALITY_HIGH, 2_000L, 0f)
        LocationMode.WHEN_MOVING -> Request(QUALITY_BALANCED, 30_000L, MOVE_DISTANCE_M)
        LocationMode.ONCE -> if (onceDone) null else Request(QUALITY_HIGH, 2_000L, 0f)
    }

    /** "Once per session": the first fix is good enough, or the time is up. */
    fun onceDone(accuracyM: Double?, sinceStartMs: Long): Boolean =
        (accuracyM != null && accuracyM >= 0 && accuracyM <= ONCE_GOOD_M) || sinceStartMs >= ONCE_MAX_MS

    /** The oldest fix still recorded in a photo for this mode. */
    fun maxFixAgeMs(mode: LocationMode): Long =
        if (mode == LocationMode.ONCE) ONCE_FIX_VALID_MS else CaptureGeo.MAX_POSITION_AGE_MS

    /** "When I move": a periodic single check is due (nothing arrived for [REFRESH_MS] because the phone is still). */
    fun refreshDue(mode: LocationMode, fixAgeMs: Long?): Boolean =
        mode == LocationMode.WHEN_MOVING && (fixAgeMs == null || fixAgeMs >= REFRESH_MS)

    /** At a shutter press: ask for a fresh precise fix ("When I move" only, when the last is over a minute old). */
    fun refixAtPhoto(mode: LocationMode, fixAgeMs: Long?): Boolean =
        mode == LocationMode.WHEN_MOVING && (fixAgeMs == null || fixAgeMs > PHOTO_REFIX_AGE_MS)
}

/** What the browser says it needs (index.html sends ?rate=active|idle|rest). */
enum class StreamDemand(val key: String, val fps: Int) {
    ACTIVE("active", 12), IDLE("idle", 4), REST("rest", 1);

    companion object {
        /** An older page sends nothing: it keeps today's ~10 frames a second. */
        fun fromKey(k: String?): StreamDemand? = entries.firstOrNull { it.key == k }
    }
}

object StreamPolicy {
    /** The rate when the page asks for nothing (older pages), as before the battery package. */
    const val LEGACY_FPS = 10
    /** Cap while the phone is warm (research: stream 6 fps at "fair"). */
    const val WARM_FPS = 6

    data class Plan(val paused: Boolean, val fps: Int, val maxLong: Int, val quality: Int, val reason: String) {
        val intervalMs: Long get() = if (fps <= 0) Long.MAX_VALUE else 1000L / fps
    }

    /**
     * The stream for what the browser asked ([demand], null: an older page), the power saver, the heat and whether a
     * Lucky or long-stack run is in progress (then paused: those runs use every frame).
     */
    fun plan(demand: StreamDemand?, saverOn: Boolean, warm: Boolean, runActive: Boolean): Plan {
        if (runActive) return Plan(true, 0, 0, 0, "paused: Lucky or long stack running")
        var fps = demand?.fps ?: LEGACY_FPS
        val why = mutableListOf(demand?.let { "browser ${it.key}" } ?: "browser (no rate asked)")
        if (saverOn && fps > FieldPowerRules.REMOTE_MAX_FPS) { fps = FieldPowerRules.REMOTE_MAX_FPS; why += "power saver" }
        if (warm && fps > WARM_FPS) { fps = WARM_FPS; why += "phone warm" }
        val (maxLong, quality) = when {
            demand == StreamDemand.REST -> 480 to 60
            demand == StreamDemand.IDLE || warm -> 720 to 65
            else -> RemoteFrames.WHOLE_MAX_LONG to RemoteFrames.JPEG_QUALITY
        }
        return Plan(false, fps, maxLong, quality, why.joinToString(", "))
    }
}

/** Tracks how long the picture has been still (analysis thread). */
class StillScene {
    companion object {
        /** Still for this long → the 10 fps cap. */
        const val STILL_MS = 10_000L
        /** Grid change (mean absolute difference of the motion grid, 0–255) under this counts as still. */
        const val GRID_STILL = 2.0
        /** Picture shift (motion-grid cells between checks) under this counts as still. */
        const val SHIFT_STILL = 0.1f
        /** Phone rotation (rad/s) under this counts as still. */
        const val ROTATION_STILL = 0.02f

        fun meanAbsDiff(a: IntArray, b: IntArray): Double {
            if (a.size != b.size || a.isEmpty()) return Double.MAX_VALUE
            var s = 0L
            for (i in a.indices) s += kotlin.math.abs(a[i] - b[i])
            return s.toDouble() / a.size
        }

        fun stillSample(gridChange: Double, shiftCells: Float, rotation: Float): Boolean =
            gridChange < GRID_STILL && shiftCells < SHIFT_STILL && rotation < ROTATION_STILL
    }

    private var stillSinceMs: Long? = null

    /** One check; a moving sample (or a reset after a settings change) restarts the clock. True when still for [STILL_MS]. */
    fun update(nowMs: Long, still: Boolean): Boolean {
        if (!still) { stillSinceMs = null; return false }
        val since = stillSinceMs ?: nowMs.also { stillSinceMs = it }
        return nowMs - since >= STILL_MS
    }

    fun reset() { stillSinceMs = null }
}

object CoolDown {
    /** A warm phone waits this long after a Lucky or long-stack run before the next starts. */
    const val AFTER_RUN_MS = 30_000L

    /** How long to wait before starting a run now (0: start at once). */
    fun waitMs(warm: Boolean, lastRunEndMs: Long?, nowMs: Long): Long {
        if (!warm || lastRunEndMs == null) return 0L
        return (AFTER_RUN_MS - (nowMs - lastRunEndMs)).coerceAtLeast(0L)
    }
}
