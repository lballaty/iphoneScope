// File: android/app/src/test/java/com/searchingfool/justscope/SetupsTest.kt
// Description: Unit tests for Setups: a configuration leaves out per-phone choices, loading it keeps them, changes
//              are listed, renaming updates framings, deleting keeps framings, Action is added once and never
//              replaces a user's, and the store round-trips through JSON.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code):
//              ready-made configurations: ids as the iPhone's, one-time migration (exact names only, nothing else
//              changed, runs once), offers record ids, shown names per language and order, rename/delete, names
//              taken, JSON round trip, names in strings.xml and on the browser remote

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
        // Scope focus at infinity (2026-12-30): every Scope ready-made is focus ∞ and a tap sets exposure only.
        assertEquals(TapMode.EXPOSURE, action.tapMode); assertEquals(0, action.timerSeconds); assertFalse(action.aeLocked)
        assertEquals(FocusMode.MANUAL, action.focusMode); assertEquals(0f, action.focusDiopters, 0f)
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
            // Zoom stays the user's; focus is at infinity and a tap sets exposure only (Scope ready-made, 2026-12-30).
            assertEquals(3f, c.zoom, 0f); assertEquals(FocusMode.MANUAL, c.focusMode); assertEquals(0f, c.focusDiopters, 0f)
            assertEquals(TapMode.EXPOSURE, c.tapMode)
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

    /** Meteors and Aurora (plan E10, iPhone NightSetups.swift): values, offered once by their own flag. */
    @Test fun skyConfigurationsOfferedOnce() {
        val start = base.copy(zoom = 3f, raw = true, trigger = TriggerSensitivity.HIGH, armed = true, evIndex = 2,
            wbLocked = true, repeatBattery = 0)
        // A phone that already had the night ones still gets these two.
        val night = SetupsModel().withNightOnce(start).first
        val (m, outcome) = night.withSkyOnce(start)
        assertEquals(listOf("Meteors" to true, "Aurora" to true), outcome)
        assertTrue(m.skyAdded)
        fun cfg(name: String) = SetupsModel.apply(m.configs[name]!!, CameraSettings())
        val meteors = cfg("Meteors"); val aurora = cfg("Aurora")
        assertEquals(1_000_000_000L, meteors.exposureNs); assertEquals(1250, meteors.iso)
        assertEquals(1, meteors.repeatEvery); assertEquals(60, meteors.repeatMinutes); assertEquals(0, meteors.repeatShots)
        assertFalse(meteors.repeatTimelapse)
        assertEquals(500_000_000L, aurora.exposureNs); assertEquals(1600, aurora.iso)
        assertEquals(2, aurora.repeatEvery); assertEquals(30, aurora.repeatMinutes); assertTrue(aurora.repeatTimelapse)
        assertEquals(15, aurora.repeatFps)
        for (c in listOf(meteors, aurora)) {
            assertEquals(ShootMode.SINGLE, c.shootMode); assertEquals(ExposureMode.MANUAL, c.exposureMode)
            assertTrue(c.repeatOn); assertTrue(c.nightMode); assertEquals(1f, c.zoom, 0f); assertFalse(c.raw)
            assertEquals(TriggerSensitivity.OFF, c.trigger); assertFalse(c.armed); assertEquals(0, c.evIndex)
            assertFalse(c.repeatTrails); assertEquals(20, c.repeatBattery)
            // The plan keeps a time limit and no count limit.
            assertEquals(0, c.repeatPlan.stopAfterShots)
        }
        assertEquals("meteors", m.readyMade["Meteors"]); assertEquals("aurora", m.readyMade["Aurora"])
        // Never over the user's own name; offered once, also after a restart.
        val (mine, mineOutcome) = SetupsModel().saveNew("aurora", base).withSkyOnce(start)
        assertEquals("Aurora" to false, mineOutcome[1]); assertFalse(mine.configs.containsKey("Aurora"))
        val again = SetupsStore.parse(m.deleteConfig("Meteors").toJson()).withSkyOnce(start)
        assertFalse(again.first.configs.containsKey("Meteors")); assertTrue(again.second.isEmpty())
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

    // ---- Ready-made configurations: stable ids, shown names, one-time migration (operator 2026-12-25) ----------------

    private val en = ReadyMade.STORED
    private val cs = mapOf("action" to "Akce", "moon" to "Měsíc", "planets" to "Planety", "stars" to "Hvězdy", "nightScene" to "Noční scéna",
        "meteors" to "Meteory", "aurora" to "Polární záře")
    private val labels: (String) -> List<String> = { id -> listOf(en[id]!!, cs[id]!!) }

    /** A list saved before the ids: the ready-made ones under their exact names, a user's look-alike, a user's own. */
    private fun oldList(): SetupsModel = SetupsModel().saveNew("Moon", base.copy(iso = 400)).saveNew("Action", base)
        .saveNew("stars", base).saveNew("Day", base)
        .addFraming(Framing("Railing", listOf("", "", "", "", ""), "Moon"))
        .copy(configInUse = "Moon", pinned = listOf("Moon", "Day"), recent = listOf("Action"), actionAdded = true, nightAdded = true)

    @Test fun readyMadeIdsMatchTheIphone() {
        // E23 added the scenes per mode after the original seven (ScopeModeTest checks them).
        assertEquals(listOf("action", "moon", "planets", "stars", "nightScene", "meteors", "aurora") +
            ReadyMade.SCOPE_SCENE_IDS + ReadyMade.NO_SCOPE_SCENE_IDS, en.keys.toList())
        assertEquals("Night scene", en["nightScene"]); assertEquals("moon", ReadyMade.idOf("Moon"))
        assertEquals(null, ReadyMade.idOf("moon")); assertEquals(null, ReadyMade.idOf("Day"))
        for (id in en.keys) assertTrue(id, ReadyMade.res(id) != null)
    }

    @Test fun migrationTagsOnlyExactNamesAndChangesNothingElse() {
        val old = SetupsStore.parse(oldList().toJson().apply { remove("readyMade"); remove("readyMadeIds") })
        assertFalse(old.readyMadeIds); assertTrue(old.readyMade.isEmpty())
        val (m, ids) = old.withReadyMadeIds()!!
        assertEquals(mapOf("Moon" to "moon", "Action" to "action"), m.readyMade)   // "stars" (other case) and "Day" stay the user's
        assertEquals(setOf("moon", "action"), ids.toSet())
        assertTrue(m.readyMadeIds)
        // Settings, framings, in use, pins and recent are untouched.
        assertEquals(old.configs, m.configs); assertEquals(old.framings, m.framings); assertEquals("Moon", m.configInUse)
        assertEquals(old.pinned, m.pinned); assertEquals(old.recent, m.recent)
        assertEquals(400, SetupsModel.apply(m.configs["Moon"]!!, CameraSettings()).iso)
        // Runs once: the flag stops it, also after a save and a restart, and a later user "Planets" is not tagged.
        val later = SetupsStore.parse(m.toJson()).saveNew("Planets", base)
        assertEquals(null, later.withReadyMadeIds())
        assertEquals(null, later.readyMade["Planets"])
    }

    @Test fun offersRecordTheirIds() {
        val m = SetupsModel().withReadyMadeIds()!!.first.withActionOnce(base).withNightOnce(base).first
        assertEquals(mapOf("Action" to "action", "Moon" to "moon", "Planets" to "planets", "Stars" to "stars", "Night scene" to "nightScene"), m.readyMade)
        // A user's own under the name (other case) is kept and gets no id.
        val mine = SetupsModel().saveNew("moon", base).withNightOnce(base).first
        assertEquals(null, mine.readyMade["moon"]); assertEquals(null, mine.readyMade["Moon"])
    }

    @Test fun shownNamesFollowTheLanguage() {
        val m = oldList().withReadyMadeIds()!!.first
        val czech: (String) -> String = { cs[it]!! }
        val english: (String) -> String = { en[it]!! }
        assertEquals("Měsíc", m.shownName("Moon", czech)); assertEquals("Moon", m.shownName("Moon", english))
        assertEquals("Day", m.shownName("Day", czech)); assertEquals("stars", m.shownName("stars", czech))
        // Listed by shown name: Akce, Day, Měsíc, stars (Czech); Action, Day, Moon, stars (English).
        assertEquals(listOf("Action", "Day", "Moon", "stars"), m.configsByShownName(czech))
        assertEquals(listOf("Action", "Day", "Moon", "stars"), m.configsByShownName(english))
        assertEquals(listOf("Měsíc", "Noční scéna"), SetupsModel().withNightOnce(base).first.let { n ->
            n.configsByShownName(czech).map { n.shownName(it, czech) }.filter { it.startsWith("M") || it.startsWith("N") } })
    }

    @Test fun renameAndDeleteOfReadyMade() {
        val m = oldList().withReadyMadeIds()!!.first
        // Renamed: the user's name, id dropped; links follow the stored name as before.
        val renamed = m.renameConfig("Moon", "My moon", labels)
        assertEquals(null, renamed.readyMade["Moon"]); assertEquals(null, renamed.readyMade["My moon"])
        assertEquals("My moon", renamed.configInUse); assertEquals("My moon", renamed.framings[0].config)
        assertEquals(listOf("My moon", "Day"), renamed.pinned)
        // Renamed to its own shown name (Czech or English) or stored name: nothing changes.
        assertEquals(m, m.renameConfig("Moon", "Měsíc", labels))
        assertEquals(m, m.renameConfig("Moon", " Moon ", labels))
        assertEquals("letter case ignored, as on the iPhone", m, m.renameConfig("Moon", "měsíc", labels))
        // Deleted: id gone too.
        assertEquals(null, m.deleteConfig("Action").readyMade["Action"])
    }

    @Test fun readyMadeNamesAreTaken() {
        val m = oldList().withReadyMadeIds()!!.first
        assertTrue(m.takenByReadyMade("měsíc", labels)); assertTrue(m.takenByReadyMade("MOON", labels))
        assertTrue(m.takenByReadyMade(" Akce ", labels))
        assertFalse(m.takenByReadyMade("Planety", labels))   // no ready-made Planets in this list
        assertFalse(m.takenByReadyMade("Day", labels))       // a user's name: not the ready-made check's business
        assertFalse("its own names are not taken when renaming it", m.takenByReadyMade("Měsíc", labels, self = "Moon"))
    }

    @Test fun readyMadeJsonRoundTrip() {
        val m = oldList().withReadyMadeIds()!!.first
        val back = SetupsStore.parse(m.toJson())
        assertEquals(m.readyMade, back.readyMade); assertTrue(back.readyMadeIds)
    }

    /** The shown names in strings.xml (en, cs) and on the browser remote (T.en, T.cs) are the ones the tests use. */
    @Test fun readyMadeNamesInBothLanguages() {
        fun strings(dir: String) = listOf("strings.xml", "strings_scope_mode.xml").flatMap { f ->
            Regex("""<string name="ready_made_(\w+)">([^<]*)</string>""").findAll(java.io.File("src/main/res/$dir/$f").readText()).toList()
        }.associate { it.groupValues[1] to it.groupValues[2] }
        // What each ready-made id shows (E23: Action is shown as "Birds in flight" in Scope; the No scope scenes are
        // stored with "(no scope)" and shown without it), and its string resource.
        val shownEn = mapOf("action" to "Birds in flight", "moon" to "Moon", "planets" to "Planets", "stars" to "Stars",
            "nightScene" to "Night scene", "meteors" to "Meteors", "aurora" to "Aurora", "birds" to "Birds and wildlife",
            "landscape" to "Landscape", "nsNight" to "Night", "nsAction" to "Action", "nsLandscape" to "Landscape",
            "nsPortrait" to "Portrait", "nsMacro" to "Close-up", "nsBacklit" to "Backlit", "nsMeteors" to "Meteors", "nsAurora" to "Aurora")
        val shownCs = mapOf("action" to "Ptáci v letu", "moon" to "Měsíc", "planets" to "Planety", "stars" to "Hvězdy",
            "nightScene" to "Noční scéna", "meteors" to "Meteory", "aurora" to "Polární záře", "birds" to "Ptáci a zvířata",
            "landscape" to "Krajina", "nsNight" to "Noc", "nsAction" to "Akce", "nsLandscape" to "Krajina", "nsPortrait" to "Portrét",
            "nsMacro" to "Zblízka", "nsBacklit" to "Protisvětlo", "nsMeteors" to "Meteory", "nsAurora" to "Polární záře")
        val keys = mapOf("action" to "action", "moon" to "moon", "planets" to "planets", "stars" to "stars", "nightScene" to "night_scene",
            "meteors" to "meteors", "aurora" to "aurora", "birds" to "birds", "landscape" to "landscape", "nsNight" to "night",
            "nsAction" to "ns_action", "nsLandscape" to "landscape", "nsPortrait" to "portrait", "nsMacro" to "macro", "nsBacklit" to "backlit",
            "nsMeteors" to "meteors", "nsAurora" to "aurora")
        assertEquals(en.keys, keys.keys)
        val enRes = strings("values"); val csRes = strings("values-cs")
        for ((id, key) in keys) { assertEquals(id, shownEn[id], enRes[key]); assertEquals(id, shownCs[id], csRes[key]) }
        // The browser remote shows the same names (its T.readyMade in English and Czech).
        val page = java.io.File("src/main/assets/remote/index.html").readText()
        for (id in keys.keys) {
            assertTrue("en $id", page.contains("$id: \"${shownEn[id]}\""))
            assertTrue("cs $id", page.contains("$id: \"${shownCs[id]}\""))
        }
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
