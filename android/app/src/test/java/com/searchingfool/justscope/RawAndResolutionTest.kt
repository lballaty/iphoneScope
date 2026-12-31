// File: android/app/src/test/java/com/searchingfool/justscope/RawAndResolutionTest.kt
// Description: JVM tests for the RAW and high-resolution rules (RawAndResolution.kt), porting the iPhone's Mac check
//              Tools/RawCapture/RawRulesCheck: kinds, the plan per mode and zoom, the storage guard, the sizes offered
//              (Pixel 8 Pro-like 50 MP maximum-resolution mode, Galaxy S21 FE-like 12 MP), and the log lines' codes; plus
//              the Stack TIFF sample mapping (StackTiff.sample).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30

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
}
