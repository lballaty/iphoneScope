// File: android/app/src/main/java/com/searchingfool/justscope/ShutterTiming.kt
// Description: Shutter delay, measured and reduced. ShutterTiming turns the press time, the sensor timestamp of the
//              frame actually used and the save time into the `shot.timing` log event (pure arithmetic, JVM-tested);
//              ZslDecision decides per shot whether the still request may use zero shutter lag (a frame the camera
//              already captured from the live stream), and says why not when it may not.
//              Clocks: the press and save times come from SystemClock.elapsedRealtimeNanos(). The sensor timestamp
//              shares that clock only when the camera reports SENSOR_INFO_TIMESTAMP_SOURCE = REALTIME; with UNKNOWN
//              its base is unrelated, so the time onCaptureStarted arrived (same clock as the press) is used
//              instead and the event says so (sensorBasis "callback").
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-shutter)
// Created: 2026-12-25
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a7ae900e54c0ea5b5): pressToAskedMs (the app's own wait, as the iPhone's SHUTTER_TIMING) and
//               pressToPreviewMs (the quick preview, QuickPreview.kt)

package com.searchingfool.justscope

import kotlin.math.roundToLong

object ShutterTiming {
    /** CameraCharacteristics.SENSOR_INFO_TIMESTAMP_SOURCE values (kept here so this object stays pure JVM). */
    const val SOURCE_UNKNOWN = 0
    const val SOURCE_REALTIME = 1

    fun sourceName(source: Int?): String = when (source) {
        SOURCE_REALTIME -> "REALTIME"
        SOURCE_UNKNOWN -> "UNKNOWN"
        null -> "not reported"
        else -> "other($source)"
    }

    /** Milliseconds from [fromNs] to [toNs], one decimal place. */
    fun ms(fromNs: Long, toNs: Long): Double = ((toNs - fromNs) / 1e5).roundToLong() / 10.0

    /**
     * Press to the start of the frame's exposure, in ms (negative: the frame was exposed before the press, as with
     * zero shutter lag), and the basis used: "sensor" (sensor timestamp on the same clock as the press) or
     * "callback" (the time onCaptureStarted arrived; the sensor clock is not comparable). Null when neither is known.
     */
    fun pressToSensor(pressNs: Long, sensorNs: Long?, sensorRealtime: Boolean, startedCallbackNs: Long?): Pair<Double, String>? = when {
        sensorRealtime && sensorNs != null && sensorNs > 0 -> ms(pressNs, sensorNs) to "sensor"
        startedCallbackNs != null && startedCallbackNs > 0 -> ms(pressNs, startedCallbackNs) to "callback"
        else -> null
    }

    /** The `shot.timing` event's details. [reference]: "press", or "shot start" after a timer, Steady, Repeat or trigger. */
    fun event(
        source: String, mode: String, reference: String, pressNs: Long, sensorNs: Long?, timestampSource: Int?,
        startedCallbackNs: Long?, savedNs: Long?, zsl: Boolean, zslOff: String?, zslResult: Boolean?, exposureMode: String,
        askedNs: Long? = null, previewNs: Long? = null,
    ): Map<String, Any?> {
        val realtime = timestampSource == SOURCE_REALTIME
        val toSensor = pressToSensor(pressNs, sensorNs, realtime, startedCallbackNs)
        return linkedMapOf(
            "source" to source, "mode" to mode, "reference" to reference,
            // The app's own wait before the camera was asked (CameraCaptureSession.capture), as the iPhone's press→asked.
            "pressToAskedMs" to askedNs?.let { ms(pressNs, it) },
            "pressToSensorMs" to toSensor?.first, "sensorBasis" to (toSensor?.second ?: "none"),
            // The quick preview on the thumbnail (QuickPreview.kt), before the photo is adjusted and saved.
            "pressToPreviewMs" to previewNs?.let { ms(pressNs, it) },
            "pressToSavedMs" to savedNs?.let { ms(pressNs, it) },
            "zsl" to zsl, "zslOff" to zslOff, "zslResult" to zslResult,
            "timestampSource" to sourceName(timestampSource), "exposureMode" to exposureMode,
        )
    }

    /** The latest shot's numbers, for the camera report sent with Send diagnostics. */
    @Volatile var last: Map<String, Any?>? = null
}

/**
 * Shutter sound (release plan R4): Camera2 makes no sound of its own and justScope plays none, so photos are silent, as
 * the iPhone's "Shutter sound: Off". Where the region requires a shutter sound (Android 13+:
 * MediaActionSound.mustPlayShutterSound(), as the iPhone hides its switch in Japan and Korea) the app plays the system's
 * shutter click for every photo; there is no switch on Android.
 */
object RegionShutterSound {
    const val FIRST_SDK = 33
    fun plays(sdk: Int, mustPlay: Boolean): Boolean = sdk >= FIRST_SDK && mustPlay
}

object ZslDecision {
    /** [on]: set CONTROL_ENABLE_ZSL on the still request. [reason]: why not, in plain words for the log (null when on). */
    data class Decision(val on: Boolean, val reason: String?)

    /**
     * Zero shutter lag hands back a frame the camera already took with the live picture's settings, so it is used
     * only when the photo needs nothing the live picture does not have:
     * - the camera must offer it ([available]: CONTROL_ENABLE_ZSL among the camera's capture request keys);
     * - Single only: Burst and Stack want fresh, consecutive frames (Stack also locks exposure for them);
     * - no RAW: the RAW frame must be the same exposure as the JPEG, taken now;
     * - not manual exposure: a frame from the ring may still carry the previous ISO/shutter after a change, and the
     *   person chose those numbers exactly;
     * - not when Slowest changes this photo's exposure (the live picture keeps normal auto exposure).
     */
    fun decide(available: Boolean, mode: ShootMode, withRaw: Boolean, manualExposure: Boolean, slowestApplied: Boolean): Decision = when {
        !available -> Decision(false, "not offered by this camera")
        mode == ShootMode.BURST -> Decision(false, "burst")
        mode == ShootMode.STACK -> Decision(false, "stack")
        mode != ShootMode.SINGLE -> Decision(false, mode.name.lowercase())
        withRaw -> Decision(false, "RAW")
        manualExposure -> Decision(false, "manual exposure")
        slowestApplied -> Decision(false, "Slowest")
        else -> Decision(true, null)
    }
}
