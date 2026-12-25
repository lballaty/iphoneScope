// File: android/app/src/test/java/com/searchingfool/justscope/RemoteSeenFrameTest.kt
// Description: The remote's "frame seen" photo (RemoteSeenFrame.kt): the frame-number index, choosing the ring frame
//              the browser showed (same camera frame, else nearest within the tolerance, else none), how long the
//              ring keeps frames, and that pre-capture still saves only its own length when the ring keeps longer.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-play)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RemoteSeenFrameTest {
    private fun frame(atMs: Long, sensorNs: Long = 0L) = LiveFrame(ByteArray(1), 1, 1, atMs, 0f, sensorNs)

    @Test fun indexFindsRecentFramesAndForgetsOldOnes() {
        val idx = SeenFrameIndex(keep = 3)
        for (seq in 1L..5L) idx.record(seq, seq * 1_000_000, seq * 100)
        assertNull(idx.find(1)); assertNull(idx.find(2))
        assertEquals(400L, idx.find(4)?.capturedMs)
        assertEquals(5_000_000L, idx.find(5)?.sensorNs)
        idx.clear()
        assertNull(idx.find(5))
    }

    @Test fun picksTheSameCameraFrameWhenKept() {
        // Ring frames 100 ms apart; the seen frame is the one at 1200 ms (camera time 1_200_000_000 ns).
        val ring = (10L..20L).map { frame(it * 100, it * 100_000_000) }
        val p = SeenFrame.pick(ring, sensorNs = 1_200_000_000, capturedMs = 1203)
        assertEquals(2, p?.index)
        assertTrue(p!!.exact)
        assertEquals(-3L, p.offsetMs)   // the analysis clock read a little earlier than the remote's
    }

    @Test fun otherwiseNearestWithinTolerance() {
        val ring = listOf(frame(1000, 11), frame(1100, 12), frame(1200, 13))
        val p = SeenFrame.pick(ring, sensorNs = 999, capturedMs = 1140)
        assertEquals(1, p?.index)
        assertFalse(p!!.exact)
        assertEquals(-40L, p.offsetMs)
        // Without camera times (0) the nearest is used too.
        assertEquals(2, SeenFrame.pick(ring, sensorNs = 0, capturedMs = 1190)?.index)
    }

    @Test fun noFrameWhenTheMomentIsGone() {
        val ring = listOf(frame(5000), frame(5100))
        assertNull("older than the ring", SeenFrame.pick(ring, 0, 4000))
        assertNull("just outside tolerance", SeenFrame.pick(ring, 0, 5100 + SeenFrame.TOLERANCE_MS + 1))
        assertEquals(1, SeenFrame.pick(ring, 0, 5100 + SeenFrame.TOLERANCE_MS)?.index)
        assertNull("empty ring", SeenFrame.pick(emptyList(), 123, 5000))
    }

    @Test fun ringKeepsLongEnoughForTheRemote() {
        assertEquals(0f, SeenFrame.ringSeconds(0f, false), 0f)
        assertEquals(1.5f, SeenFrame.ringSeconds(1.5f, false), 0f)
        assertEquals(SeenFrame.KEEP_S, SeenFrame.ringSeconds(0.5f, true), 0f)
        assertEquals(SeenFrame.KEEP_S, SeenFrame.ringSeconds(0f, true), 0f)
    }

    @Test fun preCaptureTakesOnlyItsOwnLengthAndPeekLeavesTheRing() {
        val ring = PreCaptureRing()
        for (t in 0L..3000L step 100) ring.add(frame(t, t), SeenFrame.ringSeconds(0.5f, true))
        val all = ring.peek()
        assertTrue("about 2 s kept: ${all.size}", all.size in 20..21)
        assertEquals(all.size, ring.peek().size)
        val pre = ring.take(beforeMs = 3050, seconds = 0.5f)
        assertTrue("0.5 s: ${pre.map { it.atMs }}", pre.size == 5 && pre.all { it.atMs in 2600..3000 })
        assertEquals(0, ring.peek().size)
    }
}
