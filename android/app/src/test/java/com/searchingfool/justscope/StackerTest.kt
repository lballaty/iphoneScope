// File: android/app/src/test/java/com/searchingfool/justscope/StackerTest.kt
// Description: Unit tests for Stack: alignment recovers a known shift (sub-pixel), the blurriest frames are
//              dropped, far-moved frames are recognised, and stacking shifted noisy copies gives a picture much
//              closer to the clean one than any single frame (grain down by about the square root of the count).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import kotlin.math.sin
import kotlin.random.Random

class StackerTest {
    private val w = 64; private val h = 48
    private fun scene(x: Int, y: Int) = (128 + 50 * sin(x / 3.1) + 40 * sin(y / 4.3) + 20 * sin((x + y) / 7.7)).toInt()

    @Test fun alignFindsShift() {
        val ref = IntArray(w * h) { scene(it % w, it / w) }
        val img = IntArray(w * h) { scene(it % w + 3, it / w - 2) }   // img(x,y) = ref(x+3, y-2) → img(x-3, y+2) = ref(x,y)
        val (dx, dy) = Stacker.align(ref, img, w, h, 5)
        assertEquals(-3f, dx, 0.3f); assertEquals(2f, dy, 0.3f)
    }

    @Test fun dropsBlurriest() {
        assertEquals(listOf(0, 2, 3, 5, 6, 7, 8, 9, 11), Stacker.keep(listOf(9.0, 1.0, 8.0, 7.0, 2.0, 6.0, 5.0, 4.0, 3.5, 3.4, 0.5, 3.3)))
        assertEquals(listOf(0, 1), Stacker.keep(listOf(1.0, 2.0)))
    }

    @Test fun tooFar() {
        assertTrue(Stacker.tooFar(40f, 0f, 640)); assertTrue(!Stacker.tooFar(10f, 5f, 640))
    }

    @Test fun stackingReducesGrain() {
        val rnd = Random(7)
        val clean = IntArray(w * h) { scene(it % w, it / w).coerceIn(0, 255) }
        fun argb(v: Int) = (0xFF shl 24) or (v shl 16) or (v shl 8) or v
        val acc = StackAccumulator(w, h)
        var singleErr = 0.0
        for (f in 0 until 9) {
            val sx = f % 3 - 1; val sy = f / 3 - 1      // each frame shifted by up to 1 px
            val noisy = IntArray(w * h) { i ->
                val x = i % w + sx; val y = i / w + sy
                argb((scene(x, y) + (rnd.nextDouble() * 40 - 20)).toInt().coerceIn(0, 255))
            }
            if (f == 0) singleErr = noisy.indices.filter { inner(it) }.map { i -> kotlin.math.abs(((noisy[i] shr 8) and 255) - clean[i]) }.average()
            // Frame pixel (x, y) shows the scene at (x+sx, y+sy): it belongs at reference (x+sx, y+sy), so dx = -sx.
            acc.addBand(noisy, 0, h, -sx, -sy); acc.frameDone()
        }
        val out = IntArray(w * h); acc.averageBand(out, 0, h)
        val stackErr = out.indices.filter { inner(it) }.map { i -> kotlin.math.abs(((out[i] shr 8) and 255) - clean[i]) }.average()
        assertTrue("stack error $stackErr should be well under single $singleErr", stackErr < singleErr * 0.5)
    }

    private fun inner(i: Int) = i % w in 2 until w - 2 && i / w in 2 until h - 2
}
