// File: android/app/src/test/java/com/searchingfool/justscope/RawAndResolutionTest.kt
// Description: JVM tests for the RAW and high-resolution rules (RawAndResolution.kt), porting the iPhone's Mac check
//              Tools/RawCapture/RawRulesCheck: kinds, the plan per mode and zoom, the storage guard, the sizes offered
//              (Pixel 8 Pro-like 50 MP maximum-resolution mode, Galaxy S21 FE-like 12 MP), and the log lines' codes; plus
//              the Stack TIFF sample mapping (StackTiff.sample).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): Burst RAW count limits, reader memory, storage refusal and pairing; long-stack TIFF;
//               Full resolution gating, decision, memory rule and lines

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RawAndResolutionTest {
    private fun plan(shot: RawShot, wanted: Boolean = true, bayer: Boolean = true, zoomed: Boolean = false,
                     lensSwitching: Boolean = false, burst: Int = 10) =
        RawPlanRule.plan(shot, wanted, RawKind.BAYER, bayer, false, zoomed, lensSwitching, burst)

    @Test fun kinds() {
        assertEquals(RawKind.BAYER, RawPlanRule.kind(RawKind.PRO_RAW, bayer = true, proRaw = false))
        assertNull(RawPlanRule.kind(RawKind.BAYER, bayer = false, proRaw = false))
        assertFalse(RawPlanRule.offersKindChoice(bayer = true, proRaw = false))
        assertEquals(RawKind.BAYER, RawKind.of("nonsense"))
    }

    @Test fun planPerModeAndZoom() {
        assertEquals(RawPlanRule.Skip.OFF, plan(RawShot.SINGLE, wanted = false).skipped)
        assertEquals(RawKind.BAYER, plan(RawShot.SINGLE).inCapture)
        assertEquals(RawKind.BAYER, plan(RawShot.REPEAT_SINGLE).inCapture)
        assertTrue(plan(RawShot.SINGLE, zoomed = true).sensorFrameAfter)
        assertEquals(RawKind.BAYER, plan(RawShot.SINGLE, zoomed = true).kind)
        assertEquals(RawPlanRule.Skip.ZOOMED_LENS, plan(RawShot.SINGLE, zoomed = true, lensSwitching = true).skipped)
        assertEquals(RawKind.BAYER, plan(RawShot.BURST, burst = 10).inCapture)
        assertEquals(RawPlanRule.Skip.BURST_TOO_LONG, plan(RawShot.BURST, burst = 11).skipped)
        assertEquals(RawPlanRule.Skip.ZOOMED_BURST, plan(RawShot.BURST, zoomed = true).skipped)
        assertTrue(plan(RawShot.STACK).stackTiff)
        assertTrue(plan(RawShot.LONG_STACK, bayer = false).stackTiff)
        assertEquals(RawPlanRule.Skip.MODE, plan(RawShot.LUCKY).skipped)
        assertEquals(RawPlanRule.Skip.MODE, plan(RawShot.VIDEO).skipped)
        assertEquals(RawPlanRule.Skip.UNSUPPORTED, plan(RawShot.SINGLE, bayer = false).skipped)
    }

    @Test fun storageGuard() {
        val bayer12 = LargeFileGuard.estimate(RawKind.BAYER, 4032 * 3024)
        assertTrue(bayer12 in 20_000_000..30_000_000)
        assertTrue(LargeFileGuard.allows(5_000_000_000, bayer12 * 10))
        assertFalse(LargeFileGuard.allows(1_020_000_000, bayer12))
        assertTrue(LargeFileGuard.allows(1_000_000_000 + bayer12, bayer12))
        assertTrue(LargeFileGuard.allows(null, bayer12))
        val tiff = LargeFileGuard.estimate(null, 0, tiffPixels = 4000 * 3000)
        assertTrue(tiff in 60_000_000..90_000_000)
    }

    @Test fun sizes() {
        val pixel50 = listOf(PixelSize(4080, 3072), PixelSize(8160, 6144))
        val s21fe = listOf(PixelSize(1920, 1080), PixelSize(4000, 3000))
        assertEquals(PixelSize(4080, 3072), ResolutionRule.standard(pixel50))
        assertEquals(PixelSize(8160, 6144), ResolutionRule.full(pixel50))
        assertEquals(50, ResolutionRule.full(pixel50)!!.megapixels)
        assertFalse(ResolutionRule.offersFull(s21fe))
        assertEquals(PixelSize(8160, 6144), ResolutionRule.size(RawShot.SINGLE, PhotoResolution.FULL, pixel50))
        assertEquals(PixelSize(4080, 3072), ResolutionRule.size(RawShot.BURST, PhotoResolution.FULL, pixel50))
        assertEquals(PixelSize(4000, 3000), ResolutionRule.size(RawShot.SINGLE, PhotoResolution.FULL, s21fe))
        assertEquals(PhotoResolution.STANDARD, PhotoResolution.of("x"))
        assertTrue(PhotoResolution.settingsKey(CameraMode.SCOPE) != PhotoResolution.settingsKey(CameraMode.NO_SCOPE))
    }

    @Test fun logLines() {
        val p = RawPlanRule.planLine(RawShot.SINGLE, plan(RawShot.SINGLE, zoomed = true), 2.0)
        assertTrue(p, p.contains("[RAW_PLAN]") && p.contains("shot=single zoom=2.00") && p.contains("whole sensor at 1x"))
        assertTrue(RawPlanRule.planLine(RawShot.BURST, plan(RawShot.BURST, burst = 20), 1.0).contains("no RAW: burst of more than 10 frames"))
        val saved = SavedPhotoLine.text("justScope_x", SavedPhotoLine.Part("JPEG", PixelSize(4000, 3000), 3_200_000),
            SavedPhotoLine.Part("DNG", PixelSize(4000, 3000), 24_100_000), RawKind.BAYER, "whole sensor")
        assertEquals("photo saved [PHOTO_SAVED] name=justScope_x photo=JPEG 4000x3000 3.2 MB raw=Bayer DNG 4000x3000 24.1 MB (whole sensor)", saved)
        val res = ResolutionRule.line("noScope", PhotoResolution.FULL, listOf(PixelSize(4080, 3072), PixelSize(8160, 6144)), "at open")
        assertTrue(res, res.contains("[PHOTO_RESOLUTION] at open: mode=noScope choice=full standard=4080x3072 full=8160x6144"))
    }

    @Test fun stackTiffSamples() {
        // A pixel averaged from linear sums: sRGB-encoded 16-bit, black 0, white 65535, mid-grey above linear (gamma).
        assertEquals(0, StackTiff.encode16(0.0))
        assertEquals(65535, StackTiff.encode16(1.0))
        assertEquals(65535, StackTiff.encode16(1.7))
        val mid = StackTiff.encode16(0.18)
        assertTrue("18 % grey encodes near 46 % ($mid)", mid in 29_000..31_500)
        // Two values one 8-bit step apart stay apart by many 16-bit steps.
        assertTrue(StackTiff.encode16(0.0101) - StackTiff.encode16(0.0100) >= 3)
    }

    // ---- build 13: Burst RAW, long-stack TIFF, Full resolution -----------------------------------------------------------

    @Test fun burstRawCountLimits() {
        // Up to 10 frames carry RAW; 11 and more go without, with the "up to 10 photos" notice.
        for (n in 2..10) assertEquals("burst of $n", RawKind.BAYER, plan(RawShot.BURST, burst = n).inCapture)
        for (n in listOf(11, 15, 20, 30)) {
            val p = plan(RawShot.BURST, burst = n)
            assertFalse(p.takesRaw)
            assertEquals(BurstRawRule.Notice.TOO_LONG, BurstRawRule.notice(p.skipped))
        }
        assertEquals(BurstRawRule.Notice.ZOOMED, BurstRawRule.notice(plan(RawShot.BURST, zoomed = true).skipped))
        assertEquals(BurstRawRule.Notice.STORAGE, BurstRawRule.notice(RawPlanRule.Skip.LOW_STORAGE))
        assertNull("RAW off says nothing", BurstRawRule.notice(plan(RawShot.BURST, wanted = false).skipped))
        assertNull("no RAW on this camera says nothing", BurstRawRule.notice(plan(RawShot.BURST, bayer = false).skipped))
    }

    @Test fun burstRawReaderMemory() {
        // 12 MP RAW (24 MB a frame): 8 frames in flight within the 200 MB budget; 50 MP (100 MB): the minimum 2; tiny: 10.
        assertEquals(8, BurstRawRule.readerImages(4032, 3024))
        assertEquals(2, BurstRawRule.readerImages(8160, 6144))
        assertEquals(10, BurstRawRule.readerImages(640, 480))
        assertEquals(2, BurstRawRule.readerImages(0, 0))
        for (w in listOf(1000, 4000, 8000)) {
            val k = BurstRawRule.readerImages(w, w * 3 / 4)
            assertTrue(k in 2..10)
            assertTrue("budget kept unless at the minimum", k == 2 || k * w.toLong() * (w * 3 / 4) * 2 <= BurstRawRule.READER_BUDGET_BYTES)
        }
    }

    @Test fun burstRawStorageRefusal() {
        val px = 4032 * 3024
        val ten = BurstRawRule.storageNeeded(10, px)
        assertEquals(LargeFileGuard.estimate(RawKind.BAYER, px) * 10, ten)
        assertTrue(ten in 200_000_000..300_000_000)
        // 1.2 GB free: one RAW would fit, ten would not (1 GB must stay free).
        assertTrue(LargeFileGuard.allows(1_200_000_000, LargeFileGuard.estimate(RawKind.BAYER, px)))
        assertFalse(LargeFileGuard.allows(1_200_000_000, ten))
        assertTrue(LargeFileGuard.allows(2_000_000_000, ten))
        assertTrue("free space unknown: allowed", LargeFileGuard.allows(null, ten))
        // A long-stack TIFF of a 12 MP frame is ~73 MB: refused at 1.05 GB free.
        val tiff = LargeFileGuard.estimate(null, 0, tiffPixels = px)
        assertFalse(LargeFileGuard.allows(1_050_000_000, tiff))
    }

    @Test fun burstRawPairing() {
        // By sensor timestamp, whatever order the RAWs were written in.
        assertEquals(mapOf(0 to 2, 1 to 0, 2 to 1), BurstRawRule.pair(listOf(100L, 200L, 300L), listOf(200L, 300L, 100L)))
        // A lost RAW: that photo goes without, the others keep theirs (never shifted onto a neighbour).
        assertEquals(mapOf(0 to 0, 2 to 1), BurstRawRule.pair(listOf(100L, 200L, 300L), listOf(100L, 300L)))
        // No timestamp matches at all, every RAW present: in order. Counts differ: nothing (never a wrong pairing).
        assertEquals(mapOf(0 to 0, 1 to 1), BurstRawRule.pair(listOf(0L, 0L), listOf(5L, 6L)))
        assertTrue(BurstRawRule.pair(listOf(1L, 2L, 3L), listOf(7L, 8L)).isEmpty())
        val line = BurstRawRule.savedLine("justScope_b", 3, 2, 1, 7)
        assertTrue(line, line.contains("[RAW_PLAN]") && line.contains("3 kept, 2 with RAW, 1 without") && line.contains("7 unkept RAW removed"))
    }

    @Test fun longStackTiffPlan() {
        assertTrue(plan(RawShot.LONG_STACK).stackTiff)
        assertFalse(plan(RawShot.LONG_STACK, wanted = false).stackTiff)
        val line = RawPlanRule.planLine(RawShot.LONG_STACK, plan(RawShot.LONG_STACK), 1.0)
        assertTrue(line, line.contains("shot=longStack") && line.contains("16-bit TIFF"))
        // The running mean's samples feed the TIFF in linear light, clamped.
        val m = RunningMean(2, 1)
        m.add(intArrayOf(0xFFFFFFFF.toInt(), 0xFF000000.toInt()))
        assertEquals(1.0, m.linearSample(0), 1e-6)
        assertEquals(0.0, m.linearSample(3), 1e-6)
        assertEquals(65535, StackTiff.encode16(m.linearSample(1)))
    }

    @Test fun fullResolutionGating() {
        val std = PixelSize(4080, 3072)
        val max50 = PixelSize(8160, 6144)
        assertEquals(max50, FullResolutionRule.offered(31, true, std, max50))
        assertNull("Android 11", FullResolutionRule.offered(30, true, std, max50))
        assertNull("no ULTRA_HIGH_RESOLUTION_SENSOR", FullResolutionRule.offered(34, false, std, max50))
        assertNull("no maximum-resolution JPEG", FullResolutionRule.offered(34, true, std, null))
        assertNull("not 1.5 x Standard", FullResolutionRule.offered(34, true, PixelSize(4000, 3000), PixelSize(4608, 3456)))
        fun d(choice: PhotoResolution = PhotoResolution.FULL, shot: RawShot = RawShot.SINGLE, zoomed: Boolean = false,
              bracket: Boolean = false, long: Boolean = false, inSession: Boolean = true, storage: Boolean = true, offered: Boolean = true) =
            FullResolutionRule.decide(offered, choice, shot, zoomed, bracket, long, inSession, storage)
        assertEquals(FullResolutionRule.Why.FULL, d())
        assertEquals(FullResolutionRule.Why.FULL, d(shot = RawShot.REPEAT_SINGLE))
        assertEquals(FullResolutionRule.Why.NOT_OFFERED, d(offered = false))
        assertEquals(FullResolutionRule.Why.NOT_CHOSEN, d(choice = PhotoResolution.STANDARD))
        assertEquals(FullResolutionRule.Why.MODE, d(shot = RawShot.BURST))
        assertEquals(FullResolutionRule.Why.MODE, d(shot = RawShot.STACK))
        assertEquals(FullResolutionRule.Why.ZOOMED, d(zoomed = true))
        assertEquals(FullResolutionRule.Why.BRACKET, d(bracket = true))
        assertEquals(FullResolutionRule.Why.LONG_EXPOSURE, d(long = true))
        assertEquals(FullResolutionRule.Why.NOT_IN_SESSION, d(inSession = false))
        assertEquals(FullResolutionRule.Why.LOW_STORAGE, d(storage = false))
        // The stream is in the session only in Single with Full chosen and offered, never while recording.
        assertTrue(FullResolutionRule.wantsStream(true, PhotoResolution.FULL, ShootMode.SINGLE, false))
        assertFalse(FullResolutionRule.wantsStream(true, PhotoResolution.FULL, ShootMode.BURST, false))
        assertFalse(FullResolutionRule.wantsStream(true, PhotoResolution.STANDARD, ShootMode.SINGLE, false))
        assertFalse(FullResolutionRule.wantsStream(false, PhotoResolution.FULL, ShootMode.SINGLE, false))
        assertFalse(FullResolutionRule.wantsStream(true, PhotoResolution.FULL, ShootMode.SINGLE, true))
    }

    @Test fun fullResolutionMemoryAndLines() {
        // 50 MP: 600 MB to adjust in the app; a 512 MB heap saves it as made, a 1 GB heap adjusts it. 12 MP fits 256 MB.
        val p50 = 8160L * 6144
        assertFalse(FullResolutionRule.processInApp(p50, 512L shl 20))
        assertTrue(FullResolutionRule.processInApp(p50, 1L shl 30))
        assertTrue(FullResolutionRule.processInApp(4032L * 3024, 256L shl 20))
        val full = FullResolutionRule.captureLine(FullResolutionRule.Why.FULL, PixelSize(8160, 6144), PixelSize(4080, 3072), 1.0)
        assertTrue(full, full.contains("[PHOTO_RESOLUTION]") && full.contains("Full 8160x6144") && full.contains("no RAW"))
        val std = FullResolutionRule.captureLine(FullResolutionRule.Why.ZOOMED, null, PixelSize(4080, 3072), 2.5)
        assertTrue(std, std.contains("zoom=2.50") && std.contains("Standard 4080x3072 (zoomed (Full needs 1x))"))
        // The storage guard for a Full photo (0.5 byte a pixel estimate).
        assertEquals(25_067_520L, LargeFileGuard.estimate(null, 0, fullPhotoPixels = (8160 * 6144)))
    }
}
