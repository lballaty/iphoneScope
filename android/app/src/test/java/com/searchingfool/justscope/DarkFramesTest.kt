// File: android/app/src/test/java/com/searchingfool/justscope/DarkFramesTest.kt
// Description: Unit tests for dark frames: the master averages its frames and counts hot pixels, a master
//              brighter than 0.08 is refused, the shutter (5 %) and ISO (10 %) tolerances at their edges, the
//              subtraction stops at black, and the master survives the raw16 + JSON files (in a throwaway
//              temporary folder that the test removes).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.json.JSONObject
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import java.nio.file.Files

class DarkFramesTest {
    private fun px(r: Int, g: Int, b: Int) = (0xFF shl 24) or (r shl 16) or (g shl 8) or b
    private val w = 20; private val h = 10

    private fun darkFrames(level: Int): List<IntArray> = List(DarkFrames.FRAME_COUNT) { k ->
        IntArray(w * h) { i -> if (i == 37) px(200, 200, 200) else px(level + k % 2, level, level) }
    }

    @Test fun masterAveragesAndCountsHotPixels() {
        val m = DarkFrames.make(darkFrames(6), w, h, 0.25, 800f, 0)!!
        assertEquals(DarkFrames.FRAME_COUNT, m.info.frames)
        assertEquals(1671, m.sample(0))          // red alternates 6 and 7: 6.5 x 257 = 1670.5, rounded
        assertEquals(1, m.info.hotPixels)
        assertTrue(m.info.mean < DarkFrames.MAX_MEAN)
        assertNull(DarkFrames.problem(m.info.mean))
        assertNull(DarkFrames.average(emptyList(), w, h))
        assertNull(DarkFrames.average(listOf(IntArray(3)), w, h))
    }

    @Test fun tooBrightMasterIsRefused() {
        val m = DarkFrames.make(darkFrames(40), w, h, 0.25, 800f, 0)!!
        val why = DarkFrames.problem(m.info.mean)
        assertNotNull(why)
        assertTrue(why!!, why.startsWith("too bright for a dark frame (average 0.1"))
        assertNull(DarkFrames.problem(0.08)); assertNotNull(DarkFrames.problem(0.0801))
    }

    @Test fun matchingToleranceEdges() {
        val info = DarkFrames.Info(0.25, 800f, w, h, 8, 0.02, 0, 0)
        assertTrue(DarkFrames.matches(info, 0.25, 800f, w, h))
        // info / shutter - 1 within 5 %
        assertTrue(DarkFrames.matches(info, 0.25 / 1.05, 800f, w, h))
        assertTrue(DarkFrames.matches(info, 0.25 / 0.95, 800f, w, h))
        assertFalse(DarkFrames.matches(info, 0.25 / 1.051, 800f, w, h))
        assertFalse(DarkFrames.matches(info, 0.25 / 0.949, 800f, w, h))
        // info / ISO - 1 within 10 %
        assertTrue(DarkFrames.matches(info, 0.25, 800f / 1.1f, w, h))
        assertTrue(DarkFrames.matches(info, 0.25, 800f / 0.9f, w, h))
        assertFalse(DarkFrames.matches(info, 0.25, 727f, w, h))
        assertFalse(DarkFrames.matches(info, 0.25, 890f, w, h))
        // size must be the same
        assertFalse(DarkFrames.matches(info, 0.25, 800f, w + 1, h))
        assertFalse(DarkFrames.matches(info, 0.25, 800f, w, h - 1))
    }

    @Test fun subtractStopsAtBlack() {
        val m = DarkFrames.make(darkFrames(6), w, h, 0.25, 800f, 0)!!
        val frame = IntArray(w * h) { px(100, 3, 6) }
        val out = DarkFrames.subtract(m, frame)
        val p = out[0]
        assertEquals(93, (p shr 16) and 255)      // 100 - 6.5 (stored as 1671 / 257 = 6.502) = 93.498
        assertEquals(0, (p shr 8) and 255)        // 3 - 6 clamps at black
        assertEquals(0, p and 255)                // 6 - 6
        assertEquals(0, (out[37] shr 16) and 255) // hot pixel removed, never negative
        assertEquals(0xFF, (p ushr 24) and 255)
    }

    @Test fun infoSummaryAndJson() {
        val info = DarkFrames.Info(0.25, 800f, w, h, 8, 0.0123, 37, 1_766_570_400_000)
        assertEquals("1/4 s ISO 800, 8 frames, 37 hot pixels", info.summary)
        assertEquals("2 s ISO 100, 8 frames, 0 hot pixels", info.copy(exposureSeconds = 2.0, iso = 100f, hotPixels = 0).summary)
        val json = DarkFrames.infoToJson(info)
        assertEquals("2025-12-24T10:00:00Z", json.getString("taken"))
        assertEquals(info, DarkFrames.infoFromJson(JSONObject(json.toString())))
        assertNull(DarkFrames.infoFromJson(JSONObject("{\"iso\": 800}")))
    }

    @Test fun saveAndLoadRoundTrip() {
        val dir = Files.createTempDirectory("test-dark-frames").toFile()
        try {
            val m = DarkFrames.make(darkFrames(6), w, h, 0.25, 800f, 1_766_570_400_000)!!
            DarkFrames.save(m, dir)
            assertEquals(w * h * 6L, File(dir, DarkFrames.RAW_FILE).length())
            val back = DarkFrames.load(dir)!!
            assertEquals(m.info, back.info)
            assertArrayEquals(m.rgb16, back.rgb16)
            assertEquals(m.info, DarkFrames.loadInfo(dir))
            // A raw file of the wrong length is refused.
            File(dir, DarkFrames.RAW_FILE).writeBytes(ByteArray(10))
            assertNull(DarkFrames.load(dir))
            DarkFrames.remove(dir)
            assertNull(DarkFrames.loadInfo(dir))
            // Little-endian 16-bit samples.
            assertArrayEquals(byteArrayOf(0x34, 0x12, 0xFF.toByte(), 0xFF.toByte()), DarkFrames.encodeRaw(shortArrayOf(0x1234, -1)))
        } finally {
            File(dir, DarkFrames.RAW_FILE).delete(); File(dir, DarkFrames.JSON_FILE).delete(); dir.delete()
        }
    }
}
