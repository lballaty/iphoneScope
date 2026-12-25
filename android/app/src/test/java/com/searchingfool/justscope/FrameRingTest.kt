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

    /** Lucky's kept frames are turned into colour with this (full-range BT.601, as YuvImage and the camera use). */
    @Test fun nv21ToArgbColours() {
        val w = 4; val h = 2
        // Left 2x2 block: grey (U = V = 128); right block: Y 76, V 255, U 85 = pure red in full-range BT.601.
        val nv21 = byteArrayOf(100, 100, 76, 76, 100, 100, 76, 76, 128.toByte(), 128.toByte(), 255.toByte(), 85)
        val argb = Yuv.nv21ToArgb(nv21, w, h)
        fun rgb(p: Int) = Triple((p shr 16) and 255, (p shr 8) and 255, p and 255)
        assertEquals(Triple(100, 100, 100), rgb(argb[0]))
        assertEquals(Triple(100, 100, 100), rgb(argb[5]))
        val (r, g, b) = rgb(argb[3])
        assertTrue("red: $r $g $b", r >= 250 && g <= 5 && b <= 5)
        assertEquals(0xFF, (argb[7] ushr 24))
        // The luma the stacker measures equals the Y plane (within rounding) for any colour.
        assertEquals(76 / 255f, AstroPixels.luma(argb[2]), 0.01f)
    }

    @Test fun nv21ToArgbRefusesShortBuffer() {
        assertTrue(runCatching { Yuv.nv21ToArgb(ByteArray(10), 4, 4) }.isFailure)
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
