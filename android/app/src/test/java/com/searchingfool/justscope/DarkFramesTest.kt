// File: android/app/src/test/java/com/searchingfool/justscope/DarkFramesTest.kt
// Description: Unit tests for dark frames: the master averages its frames and counts hot pixels, a master
//              brighter than 0.08 in linear light is refused (and a dim one that reads brighter as 8-bit values is
//              not), the shutter (5 %) and ISO (10 %) tolerances at their edges, the subtraction stops at black,
//              the master survives master.tiff (II, linear samples) + master.json with the iPhone's keys, a damaged
//              or mis-sized TIFF is refused and logged, and an old master.raw16 migrates once (TIFF written, mean
//              measured again, raw removed, "dark.migrated" logged). Files live in a throwaway temporary folder
//              that the test removes.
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
        // Red alternates 6 and 7, averaged in linear light (both in sRGB's straight segment): 6.5 x 257 = 1670.5.
        assertTrue(m.sample(0) in 1670..1671)
        assertEquals(1, m.info.hotPixels)
        assertTrue(m.info.mean < DarkFrames.MAX_MEAN)
        assertNull(DarkFrames.problem(m.info.mean))
        assertNull(DarkFrames.average(emptyList(), w, h))
        assertNull(DarkFrames.average(listOf(IntArray(3)), w, h))
    }

    @Test fun tooBrightMasterIsRefused() {
        // Measured in linear light, as the iPhone: level 90 is about 0.10 of the light, over the 0.08 limit.
        val m = DarkFrames.make(darkFrames(90), w, h, 0.25, 800f, 0)!!
        val why = DarkFrames.problem(m.info.mean)
        assertNotNull(why)
        assertTrue(why!!, why.startsWith("too bright for a dark frame (average 0.10"))
        assertNull(DarkFrames.problem(0.08)); assertNotNull(DarkFrames.problem(0.0801))
        // Level 40 reads 0.157 as an 8-bit fraction but is only about 0.021 of the light: a usable dark frame.
        val dim = DarkFrames.make(darkFrames(40), w, h, 0.25, 800f, 0)!!
        assertEquals(0.0241, dim.info.mean, 0.0005)   // 199 pixels at 0.0214, the hot one at 0.578
        assertNull(DarkFrames.problem(dim.info.mean))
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

    /** The iPhone subtracts in linear light: a level-10 dark from a level-100 pixel gives 99, not 90. */
    @Test fun subtractIsInLinearLightAsTheIphone() {
        val frames = List(DarkFrames.FRAME_COUNT) { IntArray(w * h) { px(10, 10, 10) } }
        val m = DarkFrames.make(frames, w, h, 0.25, 800f, 0)!!
        val p = DarkFrames.subtract(m, IntArray(w * h) { px(100, 10, 255) })[0]
        assertEquals(99, (p shr 16) and 255)
        assertEquals(0, (p shr 8) and 255)
        assertEquals(255, p and 255)
        // Averaging is in linear light too: black and white average to linear 0.5, sRGB level 188 (not 128).
        val avg = DarkFrames.average(listOf(IntArray(1) { px(0, 0, 0) }, IntArray(1) { px(255, 255, 255) }), 1, 1)!!
        assertEquals(188, Math.round((avg[0].toInt() and 0xFFFF) / 257.0).toInt())
    }

    @Test fun subtractStopsAtBlack() {
        val m = DarkFrames.make(darkFrames(6), w, h, 0.25, 800f, 0)!!
        val frame = IntArray(w * h) { px(100, 3, 6) }
        val out = DarkFrames.subtract(m, frame)
        val p = out[0]
        assertEquals(99, (p shr 16) and 255)      // linear light: a dark of about level 6.5 takes level 100 to 99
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

    private class Events : DarkFrames.Log {
        val list = ArrayList<Pair<String, Map<String, Any?>>>()
        override fun event(warning: Boolean, event: String, details: Map<String, Any?>) { list.add(Pair(event, details)) }
    }

    private fun withDir(block: (File) -> Unit) {
        val dir = Files.createTempDirectory("test-dark-frames").toFile()
        try { block(dir) } finally {
            for (name in listOf(DarkFrames.TIFF_FILE, DarkFrames.JSON_FILE, DarkFrames.OLD_RAW_FILE,
                DarkFrames.TIFF_FILE + ".tmp", DarkFrames.JSON_FILE + ".tmp")) File(dir, name).delete()
            dir.delete()
        }
    }

    /** Within 7 of 65535 (a 40th of an 8-bit level): 16-bit linear storage rounds the darkest values a little. */
    private fun assertClose(a: ShortArray, b: ShortArray) {
        assertEquals(a.size, b.size)
        for (i in a.indices) assertTrue("sample $i: ${a[i].toInt() and 0xFFFF} vs ${b[i].toInt() and 0xFFFF}",
            kotlin.math.abs((a[i].toInt() and 0xFFFF) - (b[i].toInt() and 0xFFFF)) <= 7)
    }

    @Test fun saveAndLoadRoundTrip() = withDir { dir ->
        val m = DarkFrames.make(darkFrames(6), w, h, 0.25, 800f, 1_766_570_400_000)!!
        DarkFrames.save(m, dir)
        val tiff = File(dir, DarkFrames.TIFF_FILE).readBytes()
        assertArrayEquals(byteArrayOf(0x49, 0x49, 0x2A, 0x00), tiff.copyOfRange(0, 4))
        // The file holds linear light, as the iPhone's: pixel 0's red (6.5 / 255 encoded) as a linear sample.
        val stored = Tiff16.read(tiff)
        assertEquals(w, stored.w); assertEquals(h, stored.h)
        assertEquals(LinearLight.encoded16ToLinear16(m.sample(0)), stored.rgb16[0].toInt() and 0xFFFF)
        assertEquals(Math.round(LinearLight.toLinear(6.5 / 255) * 65535).toInt(), stored.rgb16[0].toInt() and 0xFFFF)
        // The JSON has the iPhone's keys.
        val json = JSONObject(File(dir, DarkFrames.JSON_FILE).readText())
        assertEquals(setOf("exposureSeconds", "iso", "width", "height", "frames", "mean", "hotPixels", "taken"), json.keySet())
        val events = Events()
        val back = DarkFrames.load(dir, events)!!
        assertEquals(m.info, back.info)
        assertClose(m.rgb16, back.rgb16)
        assertEquals(m.info, DarkFrames.loadInfo(dir))
        assertTrue("nothing to log: ${events.list}", events.list.isEmpty())
        // The subtraction from the loaded master gives the same 8-bit frame, within one level (rounding at .5).
        val frame = IntArray(w * h) { px(100, 3, 6) }
        val a = DarkFrames.subtract(m, frame); val b = DarkFrames.subtract(back, frame)
        for (i in a.indices) for (s in listOf(16, 8, 0))
            assertTrue("pixel $i", kotlin.math.abs(((a[i] shr s) and 255) - ((b[i] shr s) and 255)) <= 1)
        // A damaged TIFF is refused and logged with its reason.
        File(dir, DarkFrames.TIFF_FILE).writeBytes(ByteArray(10))
        assertNull(DarkFrames.load(dir, events))
        assertEquals("dark.unreadable", events.list.single().first)
        assertEquals("DARK_TIFF_UNREADABLE", events.list.single().second["code"])
        DarkFrames.remove(dir)
        assertNull(DarkFrames.loadInfo(dir))
        assertFalse(File(dir, DarkFrames.TIFF_FILE).exists())
        // Little-endian 16-bit samples in the old raw format.
        assertArrayEquals(byteArrayOf(0x34, 0x12, 0xFF.toByte(), 0xFF.toByte()), DarkFrames.encodeRaw(shortArrayOf(0x1234, -1)))
    }

    /** A master kept by an older build (master.raw16 + master.json with the mean of the 8-bit values) migrates. */
    @Test fun oldRawMasterMigratesOnLoad() = withDir { dir ->
        val m = DarkFrames.make(darkFrames(30), w, h, 0.5, 400f, 1_766_570_400_000)!!
        val oldMean = 0.1185   // what an older build measured on the 8-bit values
        val oldInfo = m.info.copy(mean = oldMean, hotPixels = 3)
        File(dir, DarkFrames.OLD_RAW_FILE).writeBytes(DarkFrames.encodeRaw(m.rgb16))
        File(dir, DarkFrames.JSON_FILE).writeText(DarkFrames.infoToJson(oldInfo).toString(2))
        assertEquals(oldInfo, DarkFrames.loadInfo(dir))

        val events = Events()
        val migrated = DarkFrames.load(dir, events)!!
        assertArrayEquals("the samples are the old file's", m.rgb16, migrated.rgb16)
        assertEquals("mean measured again in linear light", m.info.mean, migrated.info.mean, 1e-12)
        assertEquals(m.info.hotPixels, migrated.info.hotPixels)
        assertNull(DarkFrames.problem(migrated.info.mean))
        assertFalse("raw file removed", File(dir, DarkFrames.OLD_RAW_FILE).exists())
        assertTrue(File(dir, DarkFrames.TIFF_FILE).isFile)
        assertEquals(migrated.info, DarkFrames.loadInfo(dir))
        val (event, details) = events.list.single()
        assertEquals("dark.migrated", event)
        assertEquals(oldMean, details["meanBefore"])
        assertEquals(m.info.mean, details["meanLinear"])

        // Next time it is an ordinary TIFF master: nothing migrated or logged again.
        val again = DarkFrames.load(dir, events)!!
        assertEquals(1, events.list.size)
        assertEquals(migrated.info, again.info)
        assertClose(m.rgb16, again.rgb16)
    }

    @Test fun oldRawMasterOfTheWrongLengthIsRefused() = withDir { dir ->
        val m = DarkFrames.make(darkFrames(6), w, h, 0.25, 800f, 0)!!
        File(dir, DarkFrames.OLD_RAW_FILE).writeBytes(ByteArray(10))
        File(dir, DarkFrames.JSON_FILE).writeText(DarkFrames.infoToJson(m.info).toString())
        val events = Events()
        assertNull(DarkFrames.load(dir, events))
        assertEquals("DARK_RAW_WRONG_SIZE", events.list.single().second["code"])
        assertTrue("the raw file is left for a later look", File(dir, DarkFrames.OLD_RAW_FILE).exists())
    }

    @Test fun tiffOfAnotherSizeIsRefused() = withDir { dir ->
        val m = DarkFrames.make(darkFrames(6), w, h, 0.25, 800f, 0)!!
        DarkFrames.save(m, dir)
        File(dir, DarkFrames.JSON_FILE).writeText(DarkFrames.infoToJson(m.info.copy(width = w + 1)).toString())
        val events = Events()
        assertNull(DarkFrames.load(dir, events))
        assertEquals("DARK_SIZE_MISMATCH", events.list.single().second["code"])
    }
}
