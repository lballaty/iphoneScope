// File: android/app/src/main/java/com/searchingfool/justscope/RemoteSeenFrame.kt
// Description: "Also save the frame seen on the remote" (Remote sheet switch, off by default; Android only, the iPhone
//              remote has no counterpart). The browser shows live frame N; its shutter click sends N (seenSeq). The
//              phone remembers, for the last frames it sent, when the camera took each one (SeenFrameIndex), keeps
//              the live frames of the last SeenFrame.KEEP_S seconds while a browser watches (the pre-capture ring,
//              FrameRing.kt), and on the click saves the one the browser showed as an extra photo next to the normal
//              shot, so the shutter delay cannot cost the moment that was seen. SeenFrame.pick chooses it: the very
//              same camera frame when the ring holds it, else the nearest within TOLERANCE_MS. Pure, unit-tested
//              (RemoteSeenFrameTest). Nothing new is served to the browser: the photo is saved on the phone only.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-play)
// Created: 2026-12-25

package com.searchingfool.justscope

/** For the last [keep] frames sent to the browser: their number and when the camera took them. Thread-safe. */
class SeenFrameIndex(private val keep: Int = 64) {
    class Entry(val seq: Long, val sensorNs: Long, val capturedMs: Long)

    private val entries = ArrayDeque<Entry>()

    @Synchronized fun record(seq: Long, sensorNs: Long, capturedMs: Long) {
        entries.addLast(Entry(seq, sensorNs, capturedMs))
        while (entries.size > keep) entries.removeFirst()
    }

    @Synchronized fun find(seq: Long): Entry? = entries.lastOrNull { it.seq == seq }

    @Synchronized fun clear() = entries.clear()
}

object SeenFrame {
    /** Live frames kept while a browser watches and the switch is on: covers the network, the page and a slow click. */
    const val KEEP_S = 2f
    /** A ring frame this close in time stands in for the seen one when the very same frame was not kept (~10 a second). */
    const val TOLERANCE_MS = 60L

    /** Seconds the pre-capture ring keeps: pre-capture's own length, or KEEP_S when the seen frame is wanted. */
    fun ringSeconds(preCaptureS: Float, seenWanted: Boolean): Float = maxOf(preCaptureS, if (seenWanted) KEEP_S else 0f)

    /** [index] into the ring's frames; [exact]: the same camera frame; [offsetMs]: ring frame time − seen frame time. */
    data class Pick(val index: Int, val exact: Boolean, val offsetMs: Long)

    /** The ring frame that shows what the browser showed (camera time [sensorNs], phone time [capturedMs]), or null. */
    fun pick(frames: List<LiveFrame>, sensorNs: Long, capturedMs: Long): Pick? {
        if (sensorNs != 0L) {
            val i = frames.indexOfFirst { it.sensorNs == sensorNs }
            if (i >= 0) return Pick(i, true, frames[i].atMs - capturedMs)
        }
        val best = frames.indices.minByOrNull { kotlin.math.abs(frames[it].atMs - capturedMs) } ?: return null
        val off = frames[best].atMs - capturedMs
        return if (kotlin.math.abs(off) <= TOLERANCE_MS) Pick(best, false, off) else null
    }
}
