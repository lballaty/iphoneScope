// File: android/app/src/main/java/com/searchingfool/justscope/PressQueue.kt
// Description: Shutter presses waiting for the camera thread, each carrying the picture adjustments read at the press
//              (parity with the iPhone's pictureAtPress, CameraModel.shutter(delay:), commit 88c768c). Android held a press
//              in one pending slot and read the adjustments when the capture ran (and again when the JPEG arrived), so a
//              shutter, haze High and shutter arriving within milliseconds (browser remote, fast taps) could take the first
//              photo with High (the iPhone's R12 defect, read in the Android code, Design/Build13-Regression-Layout-Fixes.md
//              section 8.4). The queue is bounded by the iPhone's save limit (ShutterRules.maxLoad 12 units, a photo with RAW
//              counting 2): the presses waiting plus the photos still being saved. Timer, Steady and Repeat presses are not
//              queued here: they read the adjustments when the photo is taken (as the iPhone). Android-free for JVM tests.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 Android press queue)
// Created: 2026-12-31
package com.searchingfool.justscope

/**
 * A shutter press with the timer off: who pressed ([source]), when ([ns], elapsedRealtimeNanos), the picture adjustments
 * at that moment ([picture]) and its load toward the save limit ([load]: 1, or [PressQueue.RAW_WEIGHT] when it takes RAW).
 */
data class QueuedPress(val source: String, val ns: Long, val picture: Adjustments, val load: Int, val seq: Long)

/** Thread-safe: presses arrive on the UI and remote server threads, the camera thread takes them in order. */
class PressQueue(val maxLoad: Int = MAX_LOAD) {
    private val presses = ArrayDeque<QueuedPress>()
    private var nextSeq = 1L

    /** The press is in the queue ([press]), or refused with the reason ([refused], the iPhone's words). */
    data class Offer(val press: QueuedPress?, val refused: String?, val waiting: Int, val load: Int)

    /**
     * Queues a press unless the presses waiting and the photos still being saved reach [maxLoad] (iPhone
     * ShutterRules.busyReason: refused at the limit, before this press is added). [savingPhotos]: photos handed to the save
     * thread and not yet saved; [savingRaw]: how many of those carry a RAW (each counts [RAW_WEIGHT]).
     */
    @Synchronized
    fun offer(source: String, ns: Long, picture: Adjustments, raw: Boolean, savingPhotos: Int, savingRaw: Int): Offer {
        val queuedLoad = presses.sumOf { it.load }
        val load = queuedLoad + saveLoad(savingPhotos, savingRaw)
        val reason = busyReason(presses.size, savingPhotos, load, maxLoad)
        if (reason != null) return Offer(null, reason, presses.size, load)
        val p = QueuedPress(source, ns, picture, pressLoad(raw), nextSeq++)
        presses.addLast(p)
        return Offer(p, null, presses.size, load + p.load)
    }

    /** The oldest press, or null. */
    @Synchronized fun poll(): QueuedPress? = presses.removeFirstOrNull()

    /** The oldest press without taking it, or null. */
    @Synchronized fun peek(): QueuedPress? = presses.firstOrNull()

    /** Drops every waiting press (camera closed); returns how many were dropped. */
    @Synchronized fun clear(): Int = presses.size.also { presses.clear() }

    @get:Synchronized val size: Int get() = presses.size
    @get:Synchronized val load: Int get() = presses.sumOf { it.load }

    companion object {
        /** iPhone ShutterRules.maxLoad / rawWeight (build 13: 12 processed photos or 6 with RAW may wait). */
        const val MAX_LOAD = 12
        const val RAW_WEIGHT = 2
        /** A press still waiting after this long (the camera never came free) is dropped and logged. */
        const val STALE_MS = 10_000L

        fun pressLoad(raw: Boolean) = if (raw) RAW_WEIGHT else 1

        /** The photos being saved as load units: each 1, one with RAW [RAW_WEIGHT]. */
        fun saveLoad(savingPhotos: Int, savingRaw: Int) =
            savingPhotos.coerceAtLeast(0) + savingRaw.coerceIn(0, savingPhotos.coerceAtLeast(0)) * (RAW_WEIGHT - 1)

        /** Why a press is not queued (the iPhone's "N photos still being saved"), or null. */
        fun busyReason(waitingPresses: Int, savingPhotos: Int, load: Int, limit: Int = MAX_LOAD): String? =
            if (load >= limit) "${waitingPresses + savingPhotos.coerceAtLeast(0)} photos still being saved (load $load of $limit)" else null

        /** The iPhone's PictureSettings.logText: "haze Off, detail 0, contrast 0, shadows 0, highlights 0[, edge protection N]". */
        fun pictureText(a: Adjustments): String {
            val haze = when (a.haze) { 1 -> "Low"; 2 -> "High"; else -> "Off" }
            val tone = "haze $haze, detail ${a.detail}, contrast ${a.contrast}, shadows ${a.shadows}, highlights ${a.highlights}"
            return if (a.edge == 0) tone else "$tone, edge protection ${a.edge}"
        }

        /**
         * The iPhone's line when the adjustments changed between the press and the shot's start, or null when they did not:
         * "picture changed between the press and the shot's start (122 ms; now …): this shot keeps the press's …".
         */
        fun changedLine(atPress: Adjustments, now: Adjustments, msSincePress: Long): String? =
            if (atPress == now) null
            else "picture changed between the press and the shot's start ($msSincePress ms; now ${pictureText(now)}): " +
                "this shot keeps the press's ${pictureText(atPress)}"

        /** The per-shot line (iPhone "shot N (mode) taken with picture …"), saying where the adjustments were read. */
        fun shotLine(shot: Long, mode: String, picture: Adjustments, atPress: Boolean): String =
            "shot $shot ($mode) taken with picture ${pictureText(picture)} (read ${if (atPress) "at the press" else "at the shot"})"
    }
}
