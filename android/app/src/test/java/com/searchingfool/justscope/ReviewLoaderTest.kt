// File: android/app/src/test/java/com/searchingfool/justscope/ReviewLoaderTest.kt
// Description: Regression test for the sideways timelapse (2026-12-24): photos saved at 1x without adjustments
//              carry an EXIF rotation tag instead of upright pixels, and the loader that feeds the timelapse and
//              the last-photo thumbnail must turn them upright. Checks the tag-to-turn mapping and the upright size
//              (a 4000 x 3000 sensor-orientation photo tagged 90 degrees becomes a 3000 x 4000 portrait frame).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-integration)
// Created: 2026-12-25

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Test

class ReviewLoaderTest {
    @Test fun rotationTagsTurnThePictureUpright() {
        assertEquals(0, ReviewLoader.degreesFor(1))
        assertEquals(0, ReviewLoader.degreesFor(0))   // undefined: as stored
        assertEquals(90, ReviewLoader.degreesFor(6))  // the back camera's usual tag in portrait
        assertEquals(180, ReviewLoader.degreesFor(3))
        assertEquals(270, ReviewLoader.degreesFor(8))
    }

    @Test fun sensorOrientationPhotoBecomesPortrait() {
        assertEquals(Pair(3000, 4000), ReviewLoader.uprightSize(4000, 3000, 6))
        assertEquals(Pair(3000, 4000), ReviewLoader.uprightSize(4000, 3000, 8))
        assertEquals(Pair(4000, 3000), ReviewLoader.uprightSize(4000, 3000, 3))
        assertEquals(Pair(3000, 4000), ReviewLoader.uprightSize(3000, 4000, 1))
        // The timelapse is sized from the upright first photo: portrait in, portrait out.
        val (w, h) = ReviewLoader.uprightSize(4000, 3000, 6)
        val out = TimelapseWriter.outputSize(w, h)
        assertEquals("timelapse frame is portrait", true, out.second > out.first)
    }
}
