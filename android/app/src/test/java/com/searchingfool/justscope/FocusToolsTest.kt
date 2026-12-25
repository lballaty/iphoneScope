// File: android/app/src/test/java/com/searchingfool/justscope/FocusToolsTest.kt
// Description: Unit tests for the loupe area → analysis-frame pixels mapping used by the focus number and the scope
//              focus helper (upright picture → sensor layout for each sensor orientation).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertArrayEquals
import org.junit.Test

class FocusToolsTest {
    @Test fun wholePictureIsTheWholeFrame() {
        for (o in listOf(0, 90, 180, 270)) assertArrayEquals(intArrayOf(0, 0, 1280, 960), FocusArea.sensorRect(floatArrayOf(0f, 0f, 1f, 1f), o, 1280, 960))
    }

    /** A Pixel's back camera (90°): the upright picture's top-left quarter is the sensor's bottom-left quarter. */
    @Test fun loupeQuarterOnARotatedSensor() {
        assertArrayEquals(intArrayOf(0, 480, 640, 480), FocusArea.sensorRect(floatArrayOf(0f, 0f, 0.5f, 0.5f), 90, 1280, 960))
        assertArrayEquals(intArrayOf(0, 0, 640, 480), FocusArea.sensorRect(floatArrayOf(0f, 0f, 0.5f, 0.5f), 0, 1280, 960))
    }

    @Test fun tinyAreaStillMeasurable() {
        val r = FocusArea.sensorRect(floatArrayOf(0.999f, 0.999f, 1f, 1f), 0, 1280, 960)
        assertArrayEquals(intArrayOf(1264, 944, 16, 16), r)
    }
}
