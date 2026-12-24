// File: android/app/src/test/java/com/searchingfool/justscope/SetupsTest.kt
// Description: Unit tests for Setups: a configuration leaves out per-phone choices, loading it keeps them, changes
//              are listed, renaming updates framings, deleting keeps framings, Action is added once and never
//              replaces a user's, and the store round-trips through JSON.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SetupsTest {
    private val base = CameraSettings(zoom = 2.5f, grid = false, loupe = true, haze = 1)

    @Test fun configLeavesOutPerPhone() {
        val c = SetupsModel.configOf(base)
        assertFalse(c.containsKey("grid")); assertFalse(c.containsKey("loupe"))
        assertEquals(2.5f, c["zoom"])
    }

    @Test fun loadKeepsPerPhoneChoices() {
        val c = SetupsModel.configOf(CameraSettings(zoom = 4f, grid = true, loupe = false))
        val after = SetupsModel.apply(c, base)
        assertEquals(4f, after.zoom, 0f)
        assertFalse("grid stays this phone's", after.grid)
        assertTrue("loupe stays this phone's", after.loupe)
    }

    @Test fun changesListed() {
        val c = SetupsModel.configOf(base)
        assertEquals(emptyList<String>(), SetupsModel.changes(base, c))
        assertEquals(listOf("haze", "zoom"), SetupsModel.changes(base.copy(zoom = 3f, haze = 2, grid = true), c))
    }

    @Test fun noFalseChangeAfterSavingAndReading() {
        // Found on the emulator: a saved focus distance of 0 read back as the whole number 0 was reported as
        // changed against the live 0.0.
        val saved = SetupsStore.parse(SetupsModel().saveNew("A", CameraSettings()).toJson())
        assertEquals(emptyList<String>(), SetupsModel.changes(CameraSettings(), saved.configs["A"]!!))
    }

    @Test fun renameAndDelete() {
        var m = SetupsModel().saveNew("Day", base).addFraming(Framing("Railing", listOf("S", "E", "30x", "A", ""), "Day"))
        m = m.renameConfig("Day", "Daylight")
        assertEquals("Daylight", m.framings[0].config); assertEquals("Daylight", m.configInUse)
        m = m.deleteConfig("Daylight")
        assertEquals(1, m.framings.size)   // framing kept, its configuration now missing
        assertFalse(m.configs.containsKey("Daylight"))
    }

    @Test fun actionAddedOnceNeverReplaces() {
        val m = SetupsModel().withActionOnce(base)
        assertEquals(ShootMode.BURST.name, m.configs["Action"]!!["shootMode"])
        assertEquals(15, m.configs["Action"]!!["burstShots"])
        // The iPhone's Action values (FastShooting.swift): Fast shutter, Slowest 1/1000 s, high-speed burst, 1 s pre-capture.
        val action = SetupsModel.apply(m.configs["Action"]!!, CameraSettings())
        assertTrue(action.fastShutter); assertEquals(1_000_000L, action.slowestNs)
        assertTrue(action.highSpeedBurst); assertEquals(1f, action.preCaptureS, 0f)
        assertEquals(TapMode.FOCUS, action.tapMode); assertEquals(0, action.timerSeconds); assertFalse(action.aeLocked)
        // Built from the user's current settings: their zoom stays.
        assertEquals(2.5f, SetupsModel.apply(SetupsModel().withActionOnce(base.copy(zoom = 2.5f)).configs["Action"]!!, CameraSettings()).zoom, 0f)
        // Peaking and screen off belong to the phone, not to a configuration (as on the iPhone).
        assertFalse(SetupsModel.configOf(base.copy(peaking = true)).containsKey("peaking"))
        assertFalse(SetupsModel.configOf(base).containsKey("screenOff"))
        val mine = SetupsModel().saveNew("Action", base).withActionOnce(base)
        assertEquals(ShootMode.SINGLE.name, mine.configs["Action"]!!["shootMode"])
        val deleted = m.deleteConfig("Action").withActionOnce(base)
        assertFalse("not added again after delete", deleted.configs.containsKey("Action"))
    }

    /** The iPhone's night configurations (NightSetups.swift): values, offered once, never replacing or re-adding. */
    @Test fun nightConfigurationsOfferedOnce() {
        val start = base.copy(zoom = 3f, focusMode = FocusMode.MANUAL, focusDiopters = 0.1f, raw = true, repeatOn = true,
            trigger = TriggerSensitivity.HIGH, armed = true, evIndex = 2, wbLocked = true, detail = 5)
        val (m, outcome) = SetupsModel().withNightOnce(start)
        assertEquals(listOf("Moon" to true, "Planets" to true, "Stars" to true, "Night scene" to true), outcome)
        assertTrue(m.nightAdded)
        fun cfg(name: String) = SetupsModel.apply(m.configs[name]!!, CameraSettings())
        val moon = cfg("Moon"); val planets = cfg("Planets"); val stars = cfg("Stars"); val scene = cfg("Night scene")
        assertEquals(ShootMode.LUCKY, moon.shootMode); assertEquals(LuckyImaging.Target.MOON, moon.luckyTarget)
        assertEquals(4_000_000L, moon.exposureNs); assertEquals(200, moon.iso); assertEquals(2, moon.detail); assertFalse(moon.nightMode)
        assertEquals(ShootMode.LUCKY, planets.shootMode); assertEquals(LuckyImaging.Target.PLANET, planets.luckyTarget)
        assertEquals(8_000_000L, planets.exposureNs); assertEquals(800, planets.iso); assertEquals(2, planets.detail)
        assertEquals(ShootMode.STACK, stars.shootMode); assertEquals(100, stars.stackFrames)
        assertEquals(1_000_000_000L, stars.exposureNs); assertEquals(1250, stars.iso); assertTrue(stars.nightMode); assertEquals(5, stars.detail)
        assertEquals(ShootMode.STACK, scene.shootMode); assertEquals(50, scene.stackFrames)
        assertEquals(250_000_000L, scene.exposureNs); assertEquals(800, scene.iso); assertTrue(scene.nightMode)
        for (c in listOf(moon, planets, stars, scene)) {
            assertEquals(ExposureMode.MANUAL, c.exposureMode); assertFalse(c.raw); assertFalse(c.repeatOn)
            assertEquals(TriggerSensitivity.OFF, c.trigger); assertFalse(c.armed); assertEquals(0, c.evIndex)
            assertFalse(c.wbLocked); assertFalse(c.wbManual)
            // Zoom and focus stay the user's.
            assertEquals(3f, c.zoom, 0f); assertEquals(FocusMode.MANUAL, c.focusMode); assertEquals(0.1f, c.focusDiopters, 0f)
        }
        // A configuration of the user's under one of the names (any case) is kept as it is.
        val (mine, mineOutcome) = SetupsModel().saveNew("moon", base).withNightOnce(start)
        assertEquals(ShootMode.SINGLE.name, mine.configs["moon"]!!["shootMode"])
        assertFalse(mine.configs.containsKey("Moon"))
        assertEquals("Moon" to false, mineOutcome[0])
        // Offered once: deleted ones do not come back, and nothing is offered again (also after a restart).
        val again = SetupsStore.parse(m.deleteConfig("Stars").toJson()).withNightOnce(start)
        assertFalse(again.first.configs.containsKey("Stars")); assertTrue(again.second.isEmpty())
    }

    @Test fun jsonRoundTrip() {
        val m = SetupsModel(fieldNames = listOf("Scope", "Eyepiece", "Power", "Adapter", "Notes")).saveNew("Day", base)
            .addFraming(Framing("Railing", listOf("Swaro", "25-60", "40x", "PhoneSkope", "windy"), "Day"))
            .copy(framingInUse = "Railing", recordInPhotos = false, recordLocation = true)
        val back = SetupsStore.parse(m.toJson())
        assertEquals(m.framings, back.framings); assertEquals(m.fieldNames, back.fieldNames)
        assertEquals("Railing", back.framingInUse); assertFalse(back.recordInPhotos)
        // "Record location and direction" is kept, and is off for a store written before it existed.
        assertTrue(back.recordLocation)
        assertFalse(SetupsStore.parse(org.json.JSONObject(m.toJson().toString()).apply { remove("recordLocation") }).recordLocation)
        assertEquals(SetupsModel.apply(m.configs["Day"]!!, CameraSettings()), SetupsModel.apply(back.configs["Day"]!!, CameraSettings()))
    }

    @Test fun captionEncodings() {
        assertEquals("justScope | Framing \"Zabradli vychod\" | zoom 2.0x", Captions.ascii("justScope · Framing \"Zábradlí východ\" · zoom 2.0×"))
        assertEquals("{\"n\":\"Z\\u00e1bradl\\u00ed\"}", Captions.asciiJson("{\"n\":\"Zábradlí\"}"))
        val x = Captions.xmp("a <b> & \"Zábradlí\"", "{\"k\":1}")
        assertTrue(x.contains("a &lt;b&gt; &amp; &quot;Zábradlí&quot;")); assertTrue(x.contains("{&quot;k&quot;:1}"))
    }

    @Test fun xmpSegmentInsertedAndReplaced() {
        // SOI, APP1 (Exif, 6 bytes payload), DQT stub, EOI.
        val jpeg = byteArrayOf(0xFF.toByte(), 0xD8.toByte(), 0xFF.toByte(), 0xE1.toByte(), 0, 8, 'E'.code.toByte(), 'x'.code.toByte(),
            'i'.code.toByte(), 'f'.code.toByte(), 0, 0, 0xFF.toByte(), 0xDB.toByte(), 0, 2, 0xFF.toByte(), 0xD9.toByte())
        val once = Captions.insertXmp(jpeg, "<x>Zábradlí · 1×</x>")
        val text = String(once, Charsets.UTF_8)
        assertTrue("UTF-8 kept", text.contains("Zábradlí · 1×"))
        assertTrue("after the Exif segment", text.indexOf("Exif") < text.indexOf("http://ns.adobe.com/xap/1.0/"))
        val twice = Captions.insertXmp(once, "<x>new</x>")
        val t2 = String(twice, Charsets.UTF_8)
        assertTrue(t2.contains("<x>new</x>")); assertFalse("old XMP replaced", t2.contains("Zábradlí"))
        assertEquals(jpeg.size + (twice.size - jpeg.size), twice.size)
        assertTrue("image data intact", twice.copyOfRange(twice.size - 6, twice.size).contentEquals(jpeg.copyOfRange(12, 18)))
    }

    @Test fun caption() {
        assertEquals("justScope · Stack · Framing \"Railing\" · Config \"Day\" (changed) · 1/250 s ISO 100 · zoom 2.0×",
            SetupCaption.caption(ShootMode.STACK, "Railing", "Day", true, 4_000_000, 100, 2f))
    }
}
