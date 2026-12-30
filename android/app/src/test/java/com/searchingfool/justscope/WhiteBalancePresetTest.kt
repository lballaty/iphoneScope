// File: android/app/src/test/java/com/searchingfool/justscope/WhiteBalancePresetTest.kt
// Description: White-balance presets (plan J7, WbPreset in WhiteBalance.kt): the kelvin table matches the iPhone's
//              (Tools/WhiteBalance/WhiteBalancePresetCheck); choosing a preset and reading it back; Temp or Tint moved
//              is Custom; Lock is no preset; the camera's own AWB mode is used where listed, the gains otherwise, auto
//              without either; offered presets per camera; settings saved before presets read correctly; Scope and No
//              scope keep their own preset; the browser remote's wbPreset command; the log fields.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J7)
// Created: 2026-12-30

package com.searchingfool.justscope

import android.hardware.camera2.CameraMetadata
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test

class WhiteBalancePresetTest {
    private val base = CameraSettings()
    private val allModes = setOf(CameraMetadata.CONTROL_AWB_MODE_OFF, CameraMetadata.CONTROL_AWB_MODE_AUTO,
        CameraMetadata.CONTROL_AWB_MODE_DAYLIGHT, CameraMetadata.CONTROL_AWB_MODE_CLOUDY_DAYLIGHT,
        CameraMetadata.CONTROL_AWB_MODE_SHADE, CameraMetadata.CONTROL_AWB_MODE_INCANDESCENT,
        CameraMetadata.CONTROL_AWB_MODE_FLUORESCENT)

    @Test fun kelvinTableMatchesTheIphone() {
        assertEquals(listOf("auto" to null, "daylight" to 5500, "cloudy" to 6500, "shade" to 7500, "tungsten" to 2850,
            "fluorescent" to 3800), WbPreset.entries.map { it.key to it.kelvin })
        WbPreset.entries.mapNotNull { it.kelvin }.forEach {
            assertTrue("$it on the 50 K grid and the slider", it % 50 == 0 && it in WhiteBalance.KELVIN_MIN..WhiteBalance.KELVIN_MAX)
        }
    }

    @Test fun choosingAPresetReadsBack() {
        for (p in WbPreset.entries) assertEquals(p, WbPreset.matching(WbPreset.apply(base.copy(wbTint = 7, wbLocked = true), p)))
        val d = WbPreset.apply(base, WbPreset.TUNGSTEN)
        assertTrue(d.wbManual); assertEquals(2850, d.wbKelvin); assertEquals(0, d.wbTint)
        val a = WbPreset.apply(d, WbPreset.AUTO)
        assertTrue(!a.wbManual && !a.wbLocked); assertEquals(2850, a.wbKelvin)
    }

    @Test fun slidersMovedAreCustomAndLockIsNoPreset() {
        val day = WbPreset.apply(base, WbPreset.DAYLIGHT)
        assertNull(WbPreset.matching(day.copy(wbKelvin = 5550)))
        assertNull(WbPreset.matching(day.copy(wbTint = 2)))
        assertNull(WbPreset.matching(base.copy(wbLocked = true)))
    }

    @Test fun pathUsesTheCamerasOwnModeThenGainsThenAuto() {
        val shade = WbPreset.apply(base, WbPreset.SHADE)
        assertEquals(WbPreset.Path.PRESET_MODE to WbPreset.SHADE, WbPreset.path(shade, allModes, manualWb = true))
        assertEquals(WbPreset.Path.GAINS to WbPreset.SHADE, WbPreset.path(shade, setOf(CameraMetadata.CONTROL_AWB_MODE_OFF), true))
        assertEquals(WbPreset.Path.AUTO, WbPreset.path(shade, emptySet(), false).first)
        assertEquals(WbPreset.Path.GAINS to null, WbPreset.path(shade.copy(wbKelvin = 4450), allModes, true))
        assertEquals(WbPreset.Path.AUTO to WbPreset.AUTO, WbPreset.path(base, allModes, true))
    }

    @Test fun offeredPerCamera() {
        assertEquals(WbPreset.entries, WbPreset.offered(emptySet(), manualWb = true))
        assertEquals(listOf(WbPreset.AUTO, WbPreset.DAYLIGHT, WbPreset.TUNGSTEN),
            WbPreset.offered(setOf(CameraMetadata.CONTROL_AWB_MODE_DAYLIGHT, CameraMetadata.CONTROL_AWB_MODE_INCANDESCENT), false))
        assertEquals(listOf(WbPreset.AUTO), WbPreset.offered(emptySet(), false))
    }

    @Test fun settingsSavedBeforePresetsReadCorrectly() {
        // Stored maps from before J7 have only wbManual / wbLocked / wbKelvin / wbTint.
        assertEquals(WbPreset.DAYLIGHT, WbPreset.matching(CameraSettings.fromMap(mapOf("wbManual" to true, "wbKelvin" to 5500, "wbTint" to 0))))
        assertNull(WbPreset.matching(CameraSettings.fromMap(mapOf("wbManual" to true, "wbKelvin" to 4450, "wbTint" to 0))))
        assertEquals(WbPreset.AUTO, WbPreset.matching(CameraSettings.fromMap(emptyMap<String, Any>())))
    }

    @Test fun eachModeKeepsItsOwnPreset() {
        val scope = WbPreset.apply(base, WbPreset.TUNGSTEN)
        val keptScope = ScopeModeSettings.decode(ScopeModeSettings.encode(ScopeModeSettings.cameraSubset(scope)))!!
        val noScope = ScopeModeSettings.onEntry(CameraMode.NO_SCOPE, scope.copy(cameraMode = CameraMode.NO_SCOPE), null).first
        assertEquals("No scope starts from the Photo default (auto)", WbPreset.AUTO, WbPreset.matching(noScope))
        val back = ScopeModeSettings.onEntry(CameraMode.SCOPE, noScope.copy(cameraMode = CameraMode.SCOPE), keptScope).first
        assertEquals(WbPreset.TUNGSTEN, WbPreset.matching(back))
    }

    @Test fun browserRemoteCommand() {
        assertEquals(RemoteCommand.WbPresetChoice(WbPreset.CLOUDY), RemoteCommand.parse("""{"cmd":"wbPreset","value":"cloudy"}"""))
        try { RemoteCommand.parse("""{"cmd":"wbPreset","value":"sunset"}"""); fail("unknown preset accepted") } catch (e: CommandError) {
            assertEquals("BAD_VALUE", e.code)
        }
    }

    @Test fun logFieldsCarryTheValues() {
        val s = WbPreset.apply(base, WbPreset.FLUORESCENT)
        val f = WbPreset.logFields(s, WbPreset.Path.GAINS, WbPreset.FLUORESCENT, floatArrayOf(1f, 1.1f, 1.62f))
        assertEquals("fluorescent", f["preset"]); assertEquals(3800, f["kelvin"]); assertEquals(0, f["tint"])
        assertEquals("gains", f["path"]); assertNull(f["awbMode"]); assertEquals("1.000/1.100/1.620", f["gains"])
        val m = WbPreset.logFields(s, WbPreset.Path.PRESET_MODE, WbPreset.FLUORESCENT, null)
        assertEquals(CameraMetadata.CONTROL_AWB_MODE_FLUORESCENT, m["awbMode"])
        assertEquals("lock", WbPreset.logFields(base.copy(wbLocked = true), WbPreset.Path.AUTO, null, null)["preset"])
    }
}
