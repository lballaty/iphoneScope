// File: android/app/src/test/java/com/searchingfool/justscope/FrameRingTest.kt
// Description: Unit tests for live-frame shooting: YUV_420_888 planes (with padding strides, as cameras give them)
//              become correct NV21, and the pre-capture ring keeps only the last seconds at 10 frames a second and
//              hands back only frames from before the press.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FrameRingTest {
    @Test fun yuvToNv21WithStrides() {
        val w = 4; val h = 2
        // Y with row stride 6 (2 bytes padding), U/V semi-planar (pixel stride 2, row stride 4).
        val y = byteArrayOf(1, 2, 3, 4, 0, 0, 5, 6, 7, 8, 0, 0)
        val u = byteArrayOf(10, 0, 11, 0)
        val v = byteArrayOf(20, 0, 21, 0)
        val nv21 = Yuv.yuvToNv21(y, u, v, w, h, 6, 4, 2)
        assertArrayEquals(byteArrayOf(1, 2, 3, 4, 5, 6, 7, 8, 20, 10, 21, 11), nv21)
    }

    @Test fun ringKeepsLastSecondsAndOnlyBeforePress() {
        val ring = PreCaptureRing()
        for (t in 0L..3000L step 100) {
            if (ring.wants(t, 1f)) ring.add(LiveFrame(ByteArray(1), 1, 1, t, 0f), 1f)
        }
        assertFalse(ring.wants(3050, 1f))
        val got = ring.take(beforeMs = 2950)
        assertTrue("about 1 s kept: ${got.size}", got.size in 9..11)
        assertTrue(got.all { it.atMs < 2950 && it.atMs >= 1900 })
        assertEquals(0, ring.take(5000).size)
    }
}
