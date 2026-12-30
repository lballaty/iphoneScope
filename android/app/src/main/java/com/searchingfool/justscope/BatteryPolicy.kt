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
//              - StreamDemandRule / PictureActivity (feat/focusstreamrate, the iPhone's StreamRate.decide and
//                PictureActivity with the same limits): the page reports how long since a touch, whether a focus aid
//                (peaking, the loupe, the scope focus assistant) is shown and whether its "Save battery: slower live
//                picture when idle" switch is on; the phone adds whether the picture it sends is changing (the scope's
//                knob turned, the view moved) and decides active / idle / rest: active while an aid is shown, with the
//                switch off, within 20 s of a touch, or within 20 s of a change (up to 10 min after a touch).
//              - StillScene: with the saver on, nothing being taken and the picture still for 10 s, the camera runs at
//                10 frames a second instead of 15.
//              - CoolDown: a Lucky or long-stack run asked for while the phone is warm, within 30 s of the last run's
//                end, waits out the rest of those 30 s first (a countdown on screen).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, batterypackageandroid)
// Created: 2026-12-27
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb
//               worker, geofix): photo accuracy rule (50 m preferred, best up to 100 m on timeout, worse left out:
//               decideShotFix), SEED_MAX_AGE_MS for the start fix (startNeedsFreshFix), usableNow for the status, and
//               "Once per session" keeps only its own session's fix for 6 h
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb
//               worker, feat/focusstreamrate): StreamDemandRule and PictureActivity (field report 2026-12-29: focusing
//               the scope by hand sends no touch, so the picture fell to 4 then 1 a second; operator 2026-12-30: aids on
//               never slow it, and a switch turns the slowdown off); StreamPolicy.plan names why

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

    /**
     * "Once per session": a fix older than this never completes the session (review 2026-12-27: a two-hour-old
     * last-known fix ended the session before updates were even registered).
     */
    const val ONCE_SEED_MAX_AGE_MS = 120_000L

    /** "Once per session": the fix is good enough and fresh ([fixAgeMs] ≤ 2 min), or the time is up. */
    fun onceDone(accuracyM: Double?, sinceStartMs: Long, fixAgeMs: Long = 0L): Boolean =
        (accuracyM != null && accuracyM >= 0 && accuracyM <= ONCE_GOOD_M && fixAgeMs <= ONCE_SEED_MAX_AGE_MS) ||
            sinceStartMs >= ONCE_MAX_MS

    // ---- A photo's position ("When I move"; review 2026-12-27) ----
    /** A fix is good for a photo when it is at most this old at the press … */
    const val SHOT_FIX_MAX_AGE_MS = 60_000L
    /** … and at least this accurate. */
    const val SHOT_FIX_MAX_ACCURACY_M = 50.0
    /** Without a good fix at the press, the photo's position waits this long for the requested precise fix. */
    const val SHOT_WAIT_MS = 1_500L

    /** A fix [ageMs] old with [accuracyM] is good enough to go into a photo as it is. */
    fun shotFixGood(ageMs: Long?, accuracyM: Double?): Boolean =
        ageMs != null && ageMs in -60_000L..SHOT_FIX_MAX_AGE_MS &&
            accuracyM != null && accuracyM >= 0 && accuracyM <= SHOT_FIX_MAX_ACCURACY_M

    /**
     * "When I move" also keeps a fix the phone has not moved away from (parity with the iPhone, feat/batterypackage
     * f2d74b2 LocationPlan.stationaryFixGood). The fix was made while the 30 m movement-filtered updates were registered
     * without a gap ([trackingSinceMs], set when they were registered, cleared when they stop), so no newer update
     * means the phone moved less than the filter, and it is accurate enough. However old, it is not dropped at the
     * shutter. A last-known fix from before the registration never qualifies.
     */
    fun stationaryFixGood(fixTimeMs: Long, trackingSinceMs: Long?, accuracyM: Double?): Boolean =
        trackingSinceMs != null && fixTimeMs >= trackingSinceMs - 1_000L &&
            accuracyM != null && accuracyM >= 0 && accuracyM <= SHOT_FIX_MAX_ACCURACY_M

    /** A fix made at [fixTimeMs] that arrived after a press at [pressMs] may replace the photo's position. */
    fun lateFixForShot(pressMs: Long, fixTimeMs: Long, accuracyM: Double?): Boolean =
        lateFixInWindow(pressMs, fixTimeMs) && accuracyM != null && accuracyM >= 0 && accuracyM <= SHOT_FIX_MAX_ACCURACY_M

    /** A fix made at [fixTimeMs] is close enough in time to a press at [pressMs] to be the photo's (any accuracy). */
    fun lateFixInWindow(pressMs: Long, fixTimeMs: Long): Boolean =
        fixTimeMs >= pressMs - SHOT_FIX_MAX_AGE_MS && fixTimeMs <= pressMs + SHOT_WAIT_MS

    // ---- Photo accuracy rule (lead decision 2026-12-29, the same on the iPhone) ----
    // Prefer a fix of 50 m or better. When none arrives within the photo's wait (1.5 s after the press), the best fix
    // made within a minute of the press is written if it is 100 m or better, with its accuracy in the photo (EXIF
    // GPSHPositioningError). Worse than 100 m is left out in every mode: an iPhone field log showed a ±349 m fix written.
    /** The best fix written when no 50 m one came in time. */
    const val SHOT_FALLBACK_MAX_ACCURACY_M = 100.0
    /** No photo or video carries a position worse than this (CaptureGeo.MAX_HORIZONTAL_ACCURACY_M is the same). */
    const val PHOTO_MAX_ACCURACY_M = SHOT_FALLBACK_MAX_ACCURACY_M

    /** Where a photo's position comes from, decided when its metadata is written. */
    enum class ShotSource { LATE, PRESS, NONE }

    /**
     * What a photo's position is, and the log line saying exactly that. [log] starts "location recorded" when a
     * position is written and "location not recorded" when it is not; [omitted] is the reason kept with the photo's
     * left-out parts (null when written).
     */
    data class ShotDecision(val source: ShotSource, val accuracyM: Double?, val log: String, val omitted: String?)

    private fun m(a: Double) = String.format(java.util.Locale.US, "%.0f", a)

    /**
     * The photo's position at the end of its wait ("When I move"). The press fix ([pressFixTimeMs], [pressFixAccuracyM];
     * [pressFixStationary]: one the phone has not moved away from) and [lateFixTimeMs]/[lateFixAccuracyM], the best fix
     * seen since the press (a different one from the press fix, any accuracy). Order: a 50 m fix made in the window,
     * then the press fix if good for a photo, then the better of the two if 100 m or better, else nothing, with why.
     */
    fun decideShotFix(pressMs: Long, pressFixTimeMs: Long?, pressFixAccuracyM: Double?, pressFixStationary: Boolean,
                      lateFixTimeMs: Long?, lateFixAccuracyM: Double?): ShotDecision {
        val late = if (lateFixTimeMs != null && lateFixAccuracyM != null && lateFixAccuracyM >= 0 &&
            lateFixInWindow(pressMs, lateFixTimeMs)) lateFixAccuracyM else null
        val pressAge = pressFixTimeMs?.let { pressMs - it }
        if (late != null && late <= SHOT_FIX_MAX_ACCURACY_M)
            return ShotDecision(ShotSource.LATE, late, "location recorded: fresh fix ±${m(late)} m", null)
        val pressGood = shotFixGood(pressAge, pressFixAccuracyM)
        if (pressFixAccuracyM != null && (pressGood || pressFixStationary))
            return ShotDecision(ShotSource.PRESS, pressFixAccuracyM,
                "location recorded: press fix ±${m(pressFixAccuracyM)} m${if (!pressGood) " (no movement since it was made)" else ""}", null)
        val press = if (pressAge != null && pressAge in -60_000L..SHOT_FIX_MAX_AGE_MS && pressFixAccuracyM != null &&
            pressFixAccuracyM >= 0) pressFixAccuracyM else null
        // The better of the two (the late one on a tie: it is newer).
        val best = listOfNotNull(late?.let { ShotSource.LATE to it }, press?.let { ShotSource.PRESS to it }).minByOrNull { it.second }
        if (best != null && best.second <= SHOT_FALLBACK_MAX_ACCURACY_M)
            return ShotDecision(best.first, best.second,
                "location recorded: best available fix ±${m(best.second)} m (${if (best.first == ShotSource.LATE) "fresh" else "press"} fix; " +
                    "none within ${m(SHOT_FIX_MAX_ACCURACY_M)} m in ${SHOT_WAIT_MS / 1000.0} s; accuracy written into the photo)", null)
        val why = when {
            best != null -> "best fix ±${m(best.second)} m worse than the ${m(SHOT_FALLBACK_MAX_ACCURACY_M)} m limit"
            pressAge != null -> "last fix ${pressAge / 1000} s old, none within ${SHOT_FIX_MAX_AGE_MS / 1000} s of the photo"
            else -> "no fix"
        }
        return ShotDecision(ShotSource.NONE, null, "location not recorded: $why", "location: $why")
    }

    /**
     * A fix older than this does not count as current: it never completes "Once per session", a last-known one is not
     * kept in "When I move" or "Once per session", and at start it does not stand in for a fresh fix (the iPhone's
     * LocationPlan.seedMaxAge, 120 s). Found 2026-12-29: a two-hour-old cached fix stopped "When I move" asking for one
     * at start, so the first photo lost its position.
     */
    const val SEED_MAX_AGE_MS = 120_000L

    /** "When I move" at start: a fresh precise fix is asked for unless the cached one is at most 2 min old and 50 m. */
    fun startNeedsFreshFix(cachedAgeMs: Long?, cachedAccuracyM: Double?): Boolean =
        cachedAgeMs == null || cachedAgeMs > SEED_MAX_AGE_MS || cachedAgeMs < -60_000L ||
            cachedAccuracyM == null || cachedAccuracyM < 0 || cachedAccuracyM > SHOT_FIX_MAX_ACCURACY_M

    /**
     * The status says "recording" only when a photo taken now would carry the cached fix: at most 100 m, and young
     * enough for the mode (When I move: a minute, or one the phone has not moved away from; Once per session: the
     * session's own fix for 6 h, any other 10 min; Always precise: 10 min).
     */
    fun usableNow(mode: LocationMode, ageMs: Long?, accuracyM: Double?, stationary: Boolean, sessionFix: Boolean): Boolean {
        if (ageMs == null || ageMs < -60_000L || accuracyM == null || !(accuracyM > 0) || accuracyM > PHOTO_MAX_ACCURACY_M) return false
        return when (mode) {
            LocationMode.WHEN_MOVING -> stationary || ageMs <= SHOT_FIX_MAX_AGE_MS
            else -> ageMs <= maxFixAgeMs(mode, sessionFix)
        }
    }

    /**
     * The oldest fix still recorded in a photo for this mode. "Once per session" keeps only its session's fix
     * ([sessionFix]: made after the session started) for 6 h; any other (a last-known one) for the usual 10 min, as
     * on the iPhone.
     */
    fun maxFixAgeMs(mode: LocationMode, sessionFix: Boolean = true): Long =
        if (mode == LocationMode.ONCE && sessionFix) ONCE_FIX_VALID_MS else CaptureGeo.MAX_POSITION_AGE_MS

    /** "When I move": a periodic single check is due (nothing arrived for [REFRESH_MS] because the phone is still). */
    fun refreshDue(mode: LocationMode, fixAgeMs: Long?): Boolean =
        mode == LocationMode.WHEN_MOVING && (fixAgeMs == null || fixAgeMs >= REFRESH_MS)

    /**
     * At a photo: ask for a fresh precise fix ("When I move" only) unless the last one is good for a photo, recent
     * AND accurate. A 30 s old coarse fix no longer skips the request (review 2026-12-27).
     */
    fun refixAtPhoto(mode: LocationMode, fixAgeMs: Long?, accuracyM: Double? = 0.0): Boolean =
        mode == LocationMode.WHEN_MOVING && !shotFixGood(fixAgeMs, accuracyM)

    /**
     * The provider for "When I move"'s continuous updates: fused when the phone has it (Android 12+), else the network
     * provider only (Wi-Fi and cell towers), so satellites are not kept on in a "balanced" mode on Android 11 or a
     * phone without fused location (review 2026-12-27). The other modes keep GPS + network there.
     */
    fun continuousProviders(mode: LocationMode, fused: Boolean): List<String> = when {
        fused -> listOf("fused")
        mode == LocationMode.WHEN_MOVING -> listOf("network")
        else -> listOf("gps", "network")
    }
}

/**
 * Which session a location callback belongs to (review 2026-12-27): each start, stop, mode change or opt-out moves the
 * generation on, and a callback from an earlier one is dropped, so a late fix can neither refill the cache after the
 * switch was turned off nor complete a different mode's session.
 */
class LocationGeneration {
    private var value = 0L
    @Synchronized fun next(): Long = ++value
    @Synchronized fun current(): Long = value
    @Synchronized fun isCurrent(g: Long): Boolean = g == value
}

/**
 * The browser remote's two meanings of "watching" (review 2026-12-27): connected (paired, its 5 s state polls keep
 * that alive even from a hidden tab) and actually showing the picture (it asked for a frame in the last 3 s). The
 * power saver darkens the phone only while the picture is shown; a Screen off the user set is woken only when the
 * browser really disconnects, not when its tab is hidden. A Lucky or long-stack run keeps the page asking for frames
 * (answered "paused"), so a capture pause counts as watching.
 */
object RemoteWatch {
    fun showingPicture(connected: Boolean, askedForFrameRecently: Boolean): Boolean = connected && askedForFrameRecently
    fun wakeScreenOff(wasConnected: Boolean, connected: Boolean, screenOff: Boolean): Boolean = wasConnected && !connected && screenOff
}

/** What the browser says it needs (index.html sends ?rate=active|idle|rest). */
enum class StreamDemand(val key: String, val fps: Int) {
    ACTIVE("active", 12), IDLE("idle", 4), REST("rest", 1);

    companion object {
        /** An older page sends nothing: it keeps today's ~10 frames a second. */
        fun fromKey(k: String?): StreamDemand? = entries.firstOrNull { it.key == k }
    }
}

/**
 * Which rate the page needs (feat/focusstreamrate; the iPhone's StreamRate.decide, same limits). Field report
 * 2026-12-29: focusing a scope means turning the scope's knob while watching the remote, which is no touch, so the
 * battery package's "12 a second for 5 s after a touch" fell to 4, then 1 a second exactly while focusing. Now:
 *  1. a focus aid shown on the page (peaking, the loupe, the scope focus assistant): active, always (operator
 *     2026-12-30: "if peaking is on or if the assistant is on or if the loupe is on this should not trigger");
 *  2. the page's switch "Save battery: slower live picture when idle" off: active, always;
 *  3. a touch in the last 20 s (was 5 s), or the picture changed in the last 20 s (PictureActivity), the latter only
 *     up to 10 min after a touch so a page left open next to a scope shaking in the wind still rests;
 *  4. otherwise idle, and rest after 2 min with no touch and no change. A hidden tab asks for nothing (index.html).
 */
object StreamDemandRule {
    const val TOUCH_HOLD_MS = 20_000L
    const val PICTURE_HOLD_MS = 20_000L
    const val PICTURE_WATCH_LIMIT_MS = 600_000L
    const val REST_AFTER_MS = 120_000L

    data class Decision(val demand: StreamDemand, val why: String)

    /** [sincePictureChangeMs]: Long.MAX_VALUE when the picture has not changed since the stream started. */
    fun decide(sinceTouchMs: Long, sincePictureChangeMs: Long, aidShown: Boolean, slowWhenIdle: Boolean): Decision {
        val picture = if (sinceTouchMs < PICTURE_WATCH_LIMIT_MS) sincePictureChangeMs else Long.MAX_VALUE
        return when {
            aidShown -> Decision(StreamDemand.ACTIVE, "focus aid, peaking, loupe or focus assistant shown")
            !slowWhenIdle -> Decision(StreamDemand.ACTIVE, "slower live picture when idle is off")
            sinceTouchMs < TOUCH_HOLD_MS -> Decision(StreamDemand.ACTIVE, "the page was used")
            picture < PICTURE_HOLD_MS -> Decision(StreamDemand.ACTIVE, "the picture is changing: focusing or aiming")
            minOf(sinceTouchMs, picture) >= REST_AFTER_MS -> Decision(StreamDemand.REST, "no touch and a still picture for 2 min")
            else -> Decision(StreamDemand.IDLE, "idle")
        }
    }

    /**
     * The demand for one frame request. A page from this version sends [touch] (ms since its last touch), [aid] ("1"
     * while peaking, the loupe or the focus assistant is shown) and [slow] ("0" with the slowdown switched off); the phone
     * adds its own view of the loupe and the assistant, so an aid on is never slowed even if the page has not caught up.
     * An older page (a tab open since before the update) sends only [rate]: that is honoured as before, with no reason.
     */
    fun fromQuery(rate: String?, touch: String?, aid: String?, slow: String?, sincePictureChangeMs: Long,
                  loupeOn: Boolean, scopeFocusOn: Boolean): Pair<StreamDemand?, String?> {
        val touchMs = touch?.toLongOrNull()?.coerceAtLeast(0L) ?: return StreamDemand.fromKey(rate) to null
        val d = decide(touchMs, sincePictureChangeMs, aidShown = aid == "1" || loupeOn || scopeFocusOn, slowWhenIdle = slow != "0")
        return d.demand to d.why
    }
}

/**
 * Is the picture sent to the page changing (the scope's focus knob turned, the view moved or shaken)? The iPhone's
 * PictureActivity with the same limits: a 48 x 64 grey copy (box-averaged from the frame's Y plane, so JPEG and sensor
 * noise mostly cancel) is compared with the last copy that counted as a change, so a slow turn adds up while noise never
 * does. Either is enough: mean grey difference over 2 levels (movement, shake), or the edge energy (mean |dx| + |dy|,
 * the gradient focus measure; Pertuz et al. 2013) changed by over 4 % (sharpness). A new frame size starts afresh.
 * Encoder thread.
 */
class PictureActivity {
    companion object {
        const val WIDTH = 48
        const val HEIGHT = 64
        const val MEAN_CHANGE_LIMIT = 2.0f
        const val SHARPNESS_CHANGE_LIMIT = 0.04f
        const val ENERGY_FLOOR = 1.0f

        /** The 48 x 64 box-averaged grey copy of a [w] x [h] luma plane (the first w * h bytes of NV21). */
        fun thumbnail(y: ByteArray, w: Int, h: Int): ByteArray {
            require(w >= WIDTH && h >= HEIGHT && y.size >= w * h) { "frame too small" }
            val out = ByteArray(WIDTH * HEIGHT)
            for (ty in 0 until HEIGHT) {
                val y0 = ty * h / HEIGHT; val y1 = maxOf(y0 + 1, (ty + 1) * h / HEIGHT)
                for (tx in 0 until WIDTH) {
                    val x0 = tx * w / WIDTH; val x1 = maxOf(x0 + 1, (tx + 1) * w / WIDTH)
                    // Every second pixel each way: the average barely changes and it costs a quarter.
                    var sum = 0L; var n = 0
                    var yy = y0
                    while (yy < y1) {
                        var xx = x0; val row = yy * w
                        while (xx < x1) { sum += y[row + xx].toInt() and 0xFF; n++; xx += 2 }
                        yy += 2
                    }
                    out[ty * WIDTH + tx] = (sum / maxOf(1, n)).toInt().toByte()
                }
            }
            return out
        }

        fun edgeEnergy(g: ByteArray, w: Int = WIDTH, h: Int = HEIGHT): Float {
            if (w < 2 || h < 2 || g.size != w * h) return 0f
            var sum = 0L
            for (yy in 0 until h - 1) {
                val row = yy * w
                for (xx in 0 until w - 1) {
                    val p = g[row + xx].toInt() and 0xFF
                    sum += kotlin.math.abs((g[row + xx + 1].toInt() and 0xFF) - p) + kotlin.math.abs((g[row + w + xx].toInt() and 0xFF) - p)
                }
            }
            return sum.toFloat() / ((w - 1) * (h - 1))
        }

        /** Mean grey difference and relative edge-energy change between two copies. */
        fun difference(a: ByteArray, aEnergy: Float, b: ByteArray, bEnergy: Float): Pair<Float, Float> {
            if (a.size != b.size || a.isEmpty()) return 0f to 0f
            var sum = 0L
            for (i in a.indices) sum += kotlin.math.abs((a[i].toInt() and 0xFF) - (b[i].toInt() and 0xFF))
            return sum.toFloat() / a.size to kotlin.math.abs(bEnergy - aEnergy) / maxOf(aEnergy, ENERGY_FLOOR)
        }
    }

    private var reference: ByteArray? = null
    private var referenceEnergy = 0f
    private var referenceSize = 0L
    @Volatile var lastChangeMs: Long? = null
        private set

    /** One sent frame's grey copy (of a [sourceW] x [sourceH] frame); true when it counts as a change. */
    fun feed(grey: ByteArray, sourceW: Int, sourceH: Int, nowMs: Long): Boolean {
        val size = sourceW.toLong() shl 32 or sourceH.toLong()
        val energy = edgeEnergy(grey)
        val ref = reference
        if (ref == null || size != referenceSize) {
            reference = grey; referenceEnergy = energy; referenceSize = size
            return false
        }
        val (mean, sharpness) = difference(ref, referenceEnergy, grey, energy)
        if (mean <= MEAN_CHANGE_LIMIT && sharpness <= SHARPNESS_CHANGE_LIMIT) return false
        reference = grey; referenceEnergy = energy
        lastChangeMs = nowMs
        return true
    }

    fun sinceChangeMs(nowMs: Long): Long = lastChangeMs?.let { nowMs - it } ?: Long.MAX_VALUE

    fun reset() { reference = null; lastChangeMs = null }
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
    fun plan(demand: StreamDemand?, saverOn: Boolean, warm: Boolean, runActive: Boolean, demandWhy: String? = null): Plan {
        if (runActive) return Plan(true, 0, 0, 0, "paused: Lucky or long stack running")
        var fps = demand?.fps ?: LEGACY_FPS
        val why = mutableListOf(demand?.let { "browser ${it.key}" + (demandWhy?.let { w -> ": $w" } ?: "") } ?: "browser (no rate asked)")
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

    /**
     * Checked again when the run actually starts (review 2026-12-27: the Steady timer, Repeat and the motion trigger
     * reach the run without the shutter's countdown). [deferred]: a start is already waiting; a second request is
     * dropped rather than queued twice.
     */
    sealed class Start { object Now : Start(); data class Wait(val ms: Long) : Start(); object AlreadyWaiting : Start() }
    fun atRunStart(warm: Boolean, lastRunEndMs: Long?, nowMs: Long, deferred: Boolean): Start {
        if (deferred) return Start.AlreadyWaiting
        val w = waitMs(warm, lastRunEndMs, nowMs)
        return if (w > 0) Start.Wait(w) else Start.Now
    }
}
