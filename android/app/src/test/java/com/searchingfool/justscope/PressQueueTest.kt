// File: android/app/src/test/java/com/searchingfool/justscope/PressQueueTest.kt
// Description: The press queue (PressQueue.kt): each timer-off press carries the picture adjustments read at the press,
//              presses are taken in order, and the queue is bounded by the iPhone's save limit (12 units, a photo with RAW
//              counting 2). Reproduces the iPhone's R12 sequence (shutter, haze High, shutter within 4 ms: both photos were
//              taken with High) on Android's model: the first photo keeps haze Off, the second gets High. Also the
//              pre-capture ring's press window (PreCaptureRing.takeBefore).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, b13 Android press queue)
// Created: 2026-12-31
package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PressQueueTest {
    private val off = Adjustments()
    private val high = Adjustments(haze = 2)

    /** The camera thread's side: what CameraController.takePhoto saves the shot with, and the line it logs. */
    private fun shot(q: PressQueue, liveNow: Adjustments, nowNs: Long): Pair<Adjustments, String?> {
        val p = q.poll()!!
        return p.picture to PressQueue.changedLine(p.picture, liveNow, (nowNs - p.ns) / 1_000_000L)
    }

    @Test
    fun shutterHazeHighShutterBackToBackKeepsEachPressesPicture() {
        // R12: the remote's shutter, haze High and shutter arrive within 4 ms, before the camera thread takes the first.
        val q = PressQueue()
        var live = off
        assertNotNull(q.offer("remote", 1_000_000_000L, live, raw = false, savingPhotos = 0, savingRaw = 0).press)
        live = high   // the browser remote's picture command updates the settings at once, on its own thread
        assertNotNull(q.offer("remote", 1_004_000_000L, live, raw = false, savingPhotos = 0, savingRaw = 0).press)
        // The camera thread now takes the first press, 122 ms after it, with High already in force.
        val (first, firstLine) = shot(q, live, 1_122_000_000L)
        assertEquals("first photo keeps the press's haze Off", off, first)
        assertEquals("picture changed between the press and the shot's start (122 ms; now haze High, detail 0, contrast 0, " +
            "shadows 0, highlights 0): this shot keeps the press's haze Off, detail 0, contrast 0, shadows 0, highlights 0", firstLine)
        val (second, secondLine) = shot(q, live, 1_300_000_000L)
        assertEquals("second photo gets High", high, second)
        assertNull("nothing changed after the second press", secondLine)
        assertNull(q.poll())
    }

    @Test
    fun pressesAreTakenInOrder() {
        val q = PressQueue()
        val sources = listOf("screen", "remote", "key:VOLUME_UP", "clicker")
        sources.forEachIndexed { i, s -> q.offer(s, i * 1_000_000L, Adjustments(detail = i), false, 0, 0) }
        assertEquals(4, q.size)
        val taken = generateSequence { q.poll() }.toList()
        assertEquals(sources, taken.map { it.source })
        assertEquals(listOf(0, 1, 2, 3), taken.map { it.picture.detail })
        assertTrue("sequence numbers rise", taken.zipWithNext().all { (a, b) -> b.seq > a.seq })
    }

    @Test
    fun twelveProcessedPhotosMayWaitTheThirteenthIsRefused() {
        val q = PressQueue()
        repeat(12) { assertNotNull("press ${it + 1}", q.offer("remote", it.toLong(), off, false, 0, 0).press) }
        val refused = q.offer("remote", 99L, off, false, 0, 0)
        assertNull(refused.press)
        assertEquals("12 photos still being saved (load 12 of 12)", refused.refused)
        assertEquals(12, q.size)
        q.poll()
        assertNotNull("a press is taken once one leaves the queue", q.offer("remote", 100L, off, false, 0, 0).press)
    }

    @Test
    fun rawCountsTwoSoSixRawPhotosMayWait() {
        val q = PressQueue()
        repeat(6) { assertNotNull(q.offer("screen", it.toLong(), off, raw = true, savingPhotos = 0, savingRaw = 0).press) }
        assertEquals(12, q.load)
        assertNull(q.offer("screen", 7L, off, raw = true, savingPhotos = 0, savingRaw = 0).press)
        assertNull("a processed photo is refused too at the limit", q.offer("screen", 8L, off, raw = false, savingPhotos = 0, savingRaw = 0).press)
    }

    @Test
    fun photosStillBeingSavedCountTowardTheLimit() {
        val q = PressQueue()
        // 8 photos being saved, 2 of them with RAW: load 10; two processed presses fit, the third does not.
        assertEquals(10, PressQueue.saveLoad(8, 2))
        assertNotNull(q.offer("remote", 1L, off, false, savingPhotos = 8, savingRaw = 2).press)
        assertNotNull(q.offer("remote", 2L, off, false, savingPhotos = 8, savingRaw = 2).press)
        val r = q.offer("remote", 3L, off, false, savingPhotos = 8, savingRaw = 2)
        assertNull(r.press)
        assertEquals("10 photos still being saved (load 12 of 12)", r.refused)
        // A RAW count above the photos being saved (a stale counter) is clamped, never more than every photo.
        assertEquals(6, PressQueue.saveLoad(3, 9))
        assertEquals(0, PressQueue.saveLoad(-1, 1))
    }

    @Test
    fun theLimitMatchesTheIPhone() {
        assertEquals(12, PressQueue.MAX_LOAD)
        assertEquals(2, PressQueue.RAW_WEIGHT)
        assertEquals(1, PressQueue.pressLoad(false))
        assertEquals(2, PressQueue.pressLoad(true))
    }

    @Test
    fun clearDropsEveryWaitingPress() {
        val q = PressQueue()
        repeat(3) { q.offer("screen", it.toLong(), off, false, 0, 0) }
        assertEquals(3, q.clear())
        assertEquals(0, q.size)
        assertNull(q.peek())
    }

    @Test
    fun pictureTextIsTheIPhonesLogText() {
        assertEquals("haze Off, detail 0, contrast 0, shadows 0, highlights 0", PressQueue.pictureText(off))
        assertEquals("haze Low, detail 3, contrast -2, shadows 4, highlights 5, edge protection 6",
            PressQueue.pictureText(Adjustments(haze = 1, detail = 3, contrast = -2, shadows = 4, highlights = 5, edge = 6)))
        assertEquals("shot 3 (single) taken with picture haze High, detail 0, contrast 0, shadows 0, highlights 0 (read at the press)",
            PressQueue.shotLine(3, "single", high, atPress = true))
        assertTrue(PressQueue.shotLine(4, "single", off, atPress = false).endsWith("(read at the shot)"))
    }

    @Test
    fun aPressesPreCaptureFramesEndAtThePress() {
        val ring = PreCaptureRing()
        fun frame(ms: Long) = LiveFrame(ByteArray(1), 1, 1, ms, 0f, 0L)
        listOf(1000L, 1100L, 1200L, 1300L, 1400L, 1500L).forEach { ring.add(frame(it), 2f) }
        // Press 1 at 1250 ms, its capture ran at 1500 ms (behind an earlier shot): only frames before the press.
        val first = ring.takeBefore(1250L, 1f)
        assertEquals(listOf(1000L, 1100L, 1200L), first.map { it.atMs })
        // Press 2 at 1450 ms: the frames between the presses, none saved twice, none from after the press.
        val second = ring.takeBefore(1450L, 1f)
        assertEquals(listOf(1300L, 1400L), second.map { it.atMs })
        assertEquals(listOf(1500L), ring.peek().map { it.atMs })
    }
}
