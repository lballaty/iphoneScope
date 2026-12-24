// File: android/app/src/test/java/com/searchingfool/justscope/CameraProfileTest.kt
// Description: Unit tests for camera profiles: a full camera report (logical back camera with a main and a 5x
//              telephoto lens) gives the real phone's limits, including the main-lens zoom limit; a short
//              profile sets only its fields; unknown formats are refused; the emulator's own outputs and zoom
//              method are kept when a profile is applied.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.util.Size
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CameraProfileTest {
    private val report = """
        {"format":"justscope-camera-report-1","manufacturer":"Google","model":"Test Phone","android":"17",
         "cameras":{
           "0":{"android.lens.facing":1,"android.request.availableCapabilities":[0,1,2,3,11],
                "android.control.zoomRatioRange":"[0.5, 30.0]","android.sensor.info.sensitivityRange":"[50, 6400]",
                "android.sensor.info.exposureTimeRange":"[10000, 5000000000]","android.control.aeCompensationRange":"[-12, 12]",
                "android.control.aeCompensationStep":0.16666,"android.lens.info.minimumFocusDistance":10.0,
                "android.control.aeLockAvailable":true,"android.control.awbLockAvailable":true,
                "android.control.awbAvailableModes":[0,1,2],"android.info.supportedHardwareLevel":3,
                "physicalCameraIds":["2","3"]},
           "2":{"android.lens.facing":1,"android.lens.info.availableFocalLengths":[6.9],"android.sensor.info.physicalSize":"9.8x7.4"},
           "3":{"android.lens.facing":1,"android.lens.info.availableFocalLengths":[18.0],"android.sensor.info.physicalSize":"5.1x3.8"},
           "1":{"android.lens.facing":0}}}
    """.trimIndent()

    @Test fun fullReport() {
        val p = CameraProfile.parse(report)
        assertEquals(50, p.isoMin); assertEquals(6400, p.isoMax)
        assertEquals(10_000L, p.exposureMinNs)
        assertEquals(-12, p.evMin); assertEquals(0.16666f, p.evStep!!, 1e-4f)
        assertEquals(true, p.manualFocus); assertEquals(true, p.manualWb); assertEquals(true, p.raw)
        // Main 6.9 mm on 9.8x7.4 = 24.3 mm equiv; tele 18 mm on 5.1x3.8 = 122.5 mm: ratio 5.04, limit 2 % below.
        assertEquals(5.04f * 0.98f, p.zoomMax!!, 0.03f)
    }

    @Test fun shortProfileSetsOnlyItsFields() {
        val p = CameraProfile.parse("""{"format":"justscope-camera-profile-1","name":"x","source":"estimate","zoomMax":4.9,"manualFocus":true}""")
        assertEquals(4.9f, p.zoomMax!!, 1e-6f); assertEquals(true, p.manualFocus); assertNull(p.isoMin)
    }

    @Test(expected = IllegalArgumentException::class)
    fun unknownFormatRefused() { CameraProfile.parse("""{"format":"something"}""") }

    @Test fun applyKeepsEmulatorOutputs() {
        val hw = CameraCaps("10", 90, 2560, 1920, ZoomKind.SOFTWARE, 4f, false, 0f, false, 25, 1600, 50_000, 500_000_000,
            -6, 6, 0.5f, false, false, Size(1280, 960), Size(1280, 960), Size(1280, 960), 1000f)
        val c = CameraProfile.parse(report).applyTo(hw)
        assertEquals(ZoomKind.SOFTWARE, c.zoomKind); assertEquals("10", c.cameraId)
        assertTrue(c.manualFocus); assertEquals(6400, c.isoMax)
        assertEquals(1_000_000_000L, c.exposureMaxNs)   // long exposures capped at 1 s, as for real cameras
    }

    @Test fun textParsers() {
        assertEquals(1.0 to 30.0, CameraProfile.range("[1.0, 30.0]"))
        assertEquals(9.8f to 7.4f, CameraProfile.sizeF("9.8x7.4"))
        assertNull(CameraProfile.range("nonsense"))
    }
}
