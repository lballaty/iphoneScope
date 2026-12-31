// File: android/app/src/test/java/com/searchingfool/justscope/ScopeModeTest.kt
// Description: JVM tests for Scope / No scope (plan E23): the mode's storage and migration (existing users get Scope,
//              configurations and framings marked once with counts), the mode rules (zoom range, scope aids, drift
//              default, shake scale, lens lock, switch refusals, self-check), preset filtering per mode, the scenes per
//              mode (lens, mode, offered once, never over a user's name), the lens choice from a phone's lenses
//              (three-lens Pixel-like, ultra wide not exposed, one lens: buttons hidden), the level, the remote command,
//              mounting refusing a mode switch, the level tip and the camera profile's lens buttons.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, scopemodeandroid)
// Created: 2026-12-29
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopeui): the level's front/back tilt (LevelMath.pitchDegrees upright, flat, sideways; its steps,
//               isPitchLevel), its ⋯ row only while the level is on, its strings in both languages, and the mode switch's
//               green outline and "selected"
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               b13 layout fixes): a tap in Scope at infinity says on screen what it did (both languages)

package com.searchingfool.justscope

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScopeModeTest {
    private val base = CameraSettings()

    // ---- the mode in the settings -------------------------------------------------------------------------------

    @Test fun existingUsersStartInScope() {
        // Settings saved before E23 have no "cameraMode": Scope, so nothing changes for them.
        val old = base.toMap() - CameraMode.SETTINGS_KEY
        assertEquals(CameraMode.SCOPE, CameraSettings.fromMap(old).cameraMode)
        assertEquals(CameraMode.SCOPE, CameraSettings.fromMap(old + (CameraMode.SETTINGS_KEY to "telescope")).cameraMode)
        assertEquals(CameraMode.SCOPE, CameraMode.of(null))
    }

    @Test fun modeIsRemembered() {
        val s = base.copy(cameraMode = CameraMode.NO_SCOPE, zoom = 0.6f)
        val back = CameraSettings.fromMap(s.toMap())
        assertEquals(CameraMode.NO_SCOPE, back.cameraMode)
        assertEquals(0.6f, back.zoom, 1e-6f)   // the ultra wide survives a restart (the camera clamps it per mode)
        assertEquals("noScope", s.toMap()[CameraMode.SETTINGS_KEY])
        assertEquals(CameraMode.SCOPE, CameraMode.NO_SCOPE.other)
    }

    // ---- rules ----------------------------------------------------------------------------------------------------

    @Test fun zoomRangePerMode() {
        // A Pixel-like logical camera: ratio 0.6..30, main lens limit 4.9 (5x telephoto).
        val scope = ScopeModeRules.zoomBounds(CameraMode.SCOPE, ZoomKind.RATIO, 4.9f, 0.6f, 30f)
        assertEquals(ZoomBounds(1f, 4.9f), scope)
        val no = ScopeModeRules.zoomBounds(CameraMode.NO_SCOPE, ZoomKind.RATIO, 4.9f, 0.6f, 30f)
        assertEquals(ZoomBounds(0.6f, 30f), no)
        assertEquals(1f, scope.clamp(0.6f), 0f)      // back in Scope the ultra wide becomes 1x (main lens)
        assertEquals(4.9f, scope.clamp(10f), 0f)
        // Cameras without a zoom ratio keep the Scope range in both modes.
        assertEquals(ZoomBounds(1f, 4f), ScopeModeRules.zoomBounds(CameraMode.NO_SCOPE, ZoomKind.SOFTWARE, 4f, 1f, 4f))
        assertEquals(ZoomBounds(1f, 8f), ScopeModeRules.zoomBounds(CameraMode.NO_SCOPE, ZoomKind.CROP, 8f, 1f, 8f))
    }

    @Test fun scopeAidsOnlyInScope() {
        assertTrue(ScopeModeRules.showsFitToEyepiece(CameraMode.SCOPE)); assertFalse(ScopeModeRules.showsFitToEyepiece(CameraMode.NO_SCOPE))
        assertTrue(ScopeModeRules.showsScopeFocus(CameraMode.SCOPE)); assertFalse(ScopeModeRules.showsScopeFocus(CameraMode.NO_SCOPE))
        assertTrue(ScopeModeRules.readsEyepieceRing(CameraMode.SCOPE)); assertFalse(ScopeModeRules.readsEyepieceRing(CameraMode.NO_SCOPE))
        assertTrue(ScopeModeRules.showsAimCalibration(CameraMode.SCOPE)); assertFalse(ScopeModeRules.showsAimCalibration(CameraMode.NO_SCOPE))
        // The level and its tilt in both modes (operator 2026-12-30).
        assertTrue(ScopeModeRules.showsLevel(CameraMode.NO_SCOPE)); assertTrue(ScopeModeRules.showsLevel(CameraMode.SCOPE))
        // Q3: the drift arrow is off by default in No scope.
        assertTrue(ScopeModeRules.driftArrowDefault(CameraMode.SCOPE)); assertFalse(ScopeModeRules.driftArrowDefault(CameraMode.NO_SCOPE))
        assertEquals(1f, ScopeModeRules.shakeScale(CameraMode.SCOPE), 0f)
        assertTrue(ScopeModeRules.shakeScale(CameraMode.NO_SCOPE) > 1f)
    }

    @Test fun shakeIsLooserInNoScope() {
        // 3 px of smear is "settling" on a scope but "still" by hand.
        val blur = 2.5f
        assertEquals(Shake.SETTLING, ShakeJudge.level(blur / ScopeModeRules.shakeScale(CameraMode.SCOPE)))
        assertEquals(Shake.STILL, ShakeJudge.level(blur / ScopeModeRules.shakeScale(CameraMode.NO_SCOPE)))
    }

    @Test fun lensLockedDuringRunsInNoScopeOnly() {
        assertTrue(ScopeModeRules.lensLocked(CameraMode.NO_SCOPE, running = true))
        assertFalse(ScopeModeRules.lensLocked(CameraMode.NO_SCOPE, running = false))
        assertFalse(ScopeModeRules.lensLocked(CameraMode.SCOPE, running = true))
    }

    @Test fun switchRefusedWhileTaking() {
        // (mounting, capturing, recording, repeating, astro, countdown): the shared reason words (Design/Scope-Modes.md 5).
        assertNull(ScopeModeRules.switchRefusal(false, false, false, false, false, false))
        assertEquals("mounting", ScopeModeRules.switchRefusal(true, true, true, false, false, false))
        assertEquals("recording", ScopeModeRules.switchRefusal(false, false, true, false, false, false))
        assertEquals("repeating", ScopeModeRules.switchRefusal(false, false, false, true, false, false))
        assertEquals("long stack", ScopeModeRules.switchRefusal(false, false, false, false, true, false))
        assertEquals("capturing", ScopeModeRules.switchRefusal(false, true, false, false, false, false))
        assertEquals("timer", ScopeModeRules.switchRefusal(false, false, false, false, false, true))
        // Review 2026-12-29: photos still being saved, and an armed motion trigger, refuse it too (as iOS).
        assertEquals("saving", ScopeModeRules.switchRefusal(false, false, false, false, false, false, savesPending = true))
        assertEquals("armed", ScopeModeRules.switchRefusal(false, false, false, false, false, false, armed = true))
        assertEquals("saving", ScopeModeRules.switchRefusal(false, false, false, false, false, true, savesPending = true, armed = true))
    }

    @Test fun rawOnlyOnTheMainLens() {
        assertTrue(RawRule.allowed(1f)); assertTrue(RawRule.allowed(1.005f))
        assertFalse(RawRule.allowed(0.6f))   // No scope's ultra wide: the DNG would carry the main lens's calibration
        assertFalse(RawRule.allowed(2f))
    }

    @Test fun userPresetsNamedLikeScenesAreNotTaggedByName() {
        // A list from before the ids with the user's own "Portrait" and "Landscape" and the old "Moon".
        val old = SetupsModel().saveNew("Portrait", base).saveNew("Landscape", base).saveNew("Moon", base)
            .copy(readyMade = emptyMap(), readyMadeIds = false)
        val (m, ids) = old.withReadyMadeIds()!!
        assertEquals(listOf("moon"), ids)
        assertNull(m.readyMade["Portrait"]); assertNull(m.readyMade["Landscape"])
    }

    @Test fun selfCheck() {
        assertTrue(ScopeModeRules.selfCheck(CameraMode.NO_SCOPE, false, false, false, false, 0.6f, 4.9f).isEmpty())
        assertEquals(4, ScopeModeRules.selfCheck(CameraMode.NO_SCOPE, true, true, true, true, 1f, 4.9f).size)
        assertTrue(ScopeModeRules.selfCheck(CameraMode.SCOPE, true, true, false, true, 2f, 4.9f).isEmpty())
        assertEquals(listOf("zoom 0.60 is below 1x (not the main lens) in Scope"),
            ScopeModeRules.selfCheck(CameraMode.SCOPE, true, true, false, false, 0.6f, 4.9f))
        assertEquals(1, ScopeModeRules.selfCheck(CameraMode.SCOPE, true, true, false, false, 5.5f, 4.9f).size)
    }

    @Test fun logLinesAreTheSharedOnes() {
        // The words and codes of Design/Scope-Modes.md section 6 (iOS writes the same).
        assertEquals("scope mode: at launch [SCOPE_MODE_LAUNCH] mode=scope (saved: none)", ScopeModeLog.launch(CameraMode.SCOPE, null))
        assertEquals("scope mode: switched [SCOPE_MODE_SWITCH] scope -> noScope by=remote lens=wide zoom=1.00",
            ScopeModeLog.switched(CameraMode.SCOPE, CameraMode.NO_SCOPE, "remote", LensKind.WIDE, 1f))
        assertEquals("scope mode: refused [SCOPE_MODE_REFUSED] to=noScope by=camera phone reason=recording",
            ScopeModeLog.refused(CameraMode.NO_SCOPE, "camera phone", "recording"))
        assertEquals("scope mode: lens [SCOPE_MODE_LENS] wide -> telephoto zoom=3.00 took=0.28s mode=noScope",
            ScopeModeLog.lens(LensKind.WIDE, LensKind.TELE, 3f, 280, CameraMode.NO_SCOPE))
        assertEquals("scope mode: lens switching [SCOPE_MODE_LENS_LOCK] locked (run) lens=wide mode=noScope",
            ScopeModeLog.lensLock(true, "run", LensKind.WIDE, CameraMode.NO_SCOPE))
        assertEquals("scope mode: migration [SCOPE_MODE_MIGRATION] v1 – configurations: 6 marked scope, 0 kept; framings: 2 marked scope, 0 kept",
            ScopeModeLog.migration(6, 0, 2, 0))
        assertEquals("scope mode: preset [SCOPE_MODE_PRESET] “‹text 3›” is noScope: switching from scope",
            ScopeModeLog.preset(3, CameraMode.NO_SCOPE, CameraMode.SCOPE))
        assertEquals("scope mode: presets after mounting [SCOPE_MODE_PRESETS_AFTER_MOUNTING] mode=noScope phone=camera phone rows=6",
            ScopeModeLog.presetsAfterMounting(CameraMode.NO_SCOPE, "camera phone", 6))
        assertEquals("scope mode: SELF-CHECK PASS [SCOPE_MODE_SELF_CHECK] mode=noScope fit=hidden focusHelper=hidden ring=off camera=virtual",
            ScopeModeLog.selfCheck(true, CameraMode.NO_SCOPE, false, false, false, "virtual"))
        assertEquals("scope mode: camera [SCOPE_MODE_CAMERA] mode=noScope device=logical camera 0 lenses=[ultraWide, wide, telephoto] " +
            "buttons=[0.6, 1, 5] wideFactor=1.00 raw=no took=0.41s", ScopeModeLog.camera(CameraMode.NO_SCOPE, "logical camera 0",
                listOf(LensKind.ULTRA_WIDE, LensKind.WIDE, LensKind.TELE),
                listOf(LensButton(LensKind.ULTRA_WIDE, 0.6f), LensButton(LensKind.WIDE, 1f), LensButton(LensKind.TELE, 5f)), false, 410))
        assertEquals("telephoto", LensKind.TELE.key); assertEquals("ultra wide", LensKind.ULTRA_WIDE.recordName)
    }

    // ---- lens choice ----------------------------------------------------------------------------------------------

    @Test fun threeLensPhone() {
        // Pixel-like: ultra wide ~13 mm, main ~24 mm, 5x telephoto ~113 mm; ratio range 0.6..30.
        val eqs = listOf(24f, 13f, 113f)
        val b = LensChoice.buttons(eqs, CameraMath.mainLensIndex(eqs), 0.6f, 30f)
        assertEquals(listOf(LensKind.ULTRA_WIDE, LensKind.WIDE, LensKind.TELE), b.map { it.kind })
        // The telephoto at its focal ratio rounded up to the next half (113/24 = 4.7 → 5×: the camera is on it there).
        assertEquals(listOf("0.6×", "1×", "5×"), b.map { it.label })
        assertEquals(LensKind.ULTRA_WIDE, LensChoice.lensAt(0.7f, b))
        assertEquals(LensKind.WIDE, LensChoice.lensAt(2f, b))
        assertEquals(LensKind.TELE, LensChoice.lensAt(10f, b))
        assertEquals(b[2], LensChoice.litButton(5f, b))
        assertNull(LensChoice.litButton(2f, b))
        assertEquals(0.6f, LensChoice.ratioFor(LensKind.ULTRA_WIDE, b), 0f)
        assertEquals(5f, LensChoice.ratioFor(LensKind.TELE, b), 0f)
    }

    @Test fun ultraWideNotExposedThroughZoom() {
        // A phone whose logical camera starts at 1x (the ultra wide is not reachable by zoom): no 0.5x button; a 3x tele.
        val eqs = listOf(26f, 13f, 76f)
        val b = LensChoice.buttons(eqs, CameraMath.mainLensIndex(eqs), 1f, 30f)
        assertEquals(listOf("1×", "3×"), b.map { it.label })
        assertEquals(1f, LensChoice.ratioFor(LensKind.ULTRA_WIDE, b), 0f)   // scenes fall back to 1x
    }

    @Test fun oneLensPhoneHidesTheButtons() {
        assertTrue(LensChoice.buttons(listOf(26f), 0, 1f, 8f).isEmpty())
        assertTrue(LensChoice.buttons(emptyList(), -1, 1f, 8f).isEmpty())
        // Two lenses that are neither ultra wide nor tele (e.g. a depth or mono sensor): only 1x, so hidden.
        assertTrue(LensChoice.buttons(listOf(26f, 28f), 0, 1f, 8f).isEmpty())
        assertEquals(LensKind.WIDE, LensChoice.lensAt(3f, emptyList()))
        assertEquals(1f, LensChoice.ratioFor(LensKind.TELE, emptyList()), 0f)
    }

    @Test fun teleBeyondRangeAndAtMostTwo() {
        val eqs = listOf(24f, 13f, 72f, 230f, 500f)
        val b = LensChoice.buttons(eqs, 0, 0.6f, 12f)
        assertEquals(listOf("0.6×", "1×", "3×", "10×"), b.map { it.label })   // 500 mm (21x) is beyond the range
        assertEquals(listOf("1×", "3×", "10×"), LensChoice.buttons(eqs, 0, 1f, 100f).map { it.label })  // two teles at most
    }

    @Test fun cameraCapsLensButtonsOnlyInNoScope() {
        val caps = CameraCaps("0", 90, 4000, 3000, ZoomKind.RATIO, 4.9f, true, 10f, true, 50, 3200, 100_000L, 1_000_000_000L,
            -12, 12, 0.166f, true, true, android.util.Size(4, 3), android.util.Size(4, 3), android.util.Size(4, 3), 3000f,
            zoomMin = 0.6f, zoomMaxAll = 30f, lenses = listOf(LensButton(LensKind.ULTRA_WIDE, 0.6f), LensButton(LensKind.WIDE, 1f)))
        assertTrue(caps.lensButtons(CameraMode.SCOPE).isEmpty())
        assertEquals(2, caps.lensButtons(CameraMode.NO_SCOPE).size)
        assertEquals(ZoomBounds(0.6f, 30f), caps.bounds(CameraMode.NO_SCOPE))
        assertEquals(ZoomBounds(1f, 4.9f), caps.bounds(CameraMode.SCOPE))
    }

    // ---- migration and presets per mode ---------------------------------------------------------------------------

    private fun oldModel(): SetupsModel {
        // A list saved before E23: configurations without "cameraMode", one framing.
        val m = SetupsModel().saveNew("Day", base).saveNew("Moon", base)
        val stripped = m.configs.mapValues { (_, c) -> c - CameraMode.SETTINGS_KEY }
        return m.copy(configs = LinkedHashMap(stripped)).addFraming(Framing("Railing", listOf("", "", "", "", ""), "Day"))
    }

    @Test fun migrationMarksEverythingScopeOnceWithCounts() {
        val (next, counts) = oldModel().withModes()!!
        assertEquals(mapOf("configsMarked" to 2, "framings" to 1, "configsWithMode" to 0), counts)
        assertTrue(next.configs.values.all { it[CameraMode.SETTINGS_KEY] == "scope" })
        assertTrue(next.framings.all { it.mode == CameraMode.SCOPE })
        assertTrue(next.modesTagged)
        assertNull(next.withModes())   // once only
        // Survives saving: the flag and the marks are in the file.
        val back = SetupsStore.parse(next.toJson())
        assertTrue(back.modesTagged)
        assertEquals("scope", back.configs["Day"]!![CameraMode.SETTINGS_KEY])
    }

    @Test fun oldFileParsesAsScope() {
        val json = JSONObject("""{"configs":{"Day":{"zoom":2.0}},"framings":[{"name":"Railing","details":[],"config":"Day"}]}""")
        val m = SetupsStore.parse(json)
        assertFalse(m.modesTagged); assertFalse(m.scenesAdded)
        assertEquals(CameraMode.SCOPE, m.framings.single().mode)
        assertEquals(CameraMode.SCOPE, m.modeOf("Day"))
    }

    @Test fun framingRemembersItsMode() {
        val m = SetupsModel().addFraming(Framing("Tripod", emptyList(), "Landscape", CameraMode.NO_SCOPE))
        val back = SetupsStore.parse(m.toJson())
        assertEquals(CameraMode.NO_SCOPE, back.framings.single().mode)
    }

    @Test fun presetsAndQuickChoiceFilteredByMode() {
        val m = SetupsModel().saveNew("Day", base).saveNew("Street", base.copy(cameraMode = CameraMode.NO_SCOPE))
            .saveNew("Moon", base).loaded("Street").loaded("Day").pin("Street", true)!!
        // The hold lists pinned, ready-made and recent ones (Moon was never loaded); the quick choice fills up with the rest.
        assertEquals(listOf("Day"), m.presetList(CameraMode.SCOPE).map { it.name })
        assertEquals(listOf("Street"), m.presetList(CameraMode.NO_SCOPE).map { it.name })
        assertEquals(QuickSettings.PresetSource.PINNED, m.presetList(CameraMode.NO_SCOPE).single().source)
        assertEquals(listOf("Day", "Moon"), m.quickList(CameraMode.SCOPE).map { it.name })
        assertEquals(listOf("Street"), m.quickList(CameraMode.NO_SCOPE).map { it.name })
        assertEquals(listOf("Street"), m.configsOf(CameraMode.NO_SCOPE))
        // A preset made in a mode records it (loading it switches mode: SetupsModel.apply carries "cameraMode").
        assertEquals(CameraMode.NO_SCOPE, SetupsModel.apply(m.configs["Street"]!!, base).cameraMode)
        assertEquals(CameraMode.SCOPE, SetupsModel.apply(m.configs["Day"]!!, base.copy(cameraMode = CameraMode.NO_SCOPE)).cameraMode)
    }

    // ---- scenes per mode ------------------------------------------------------------------------------------------

    private val pixelLenses = listOf(LensButton(LensKind.ULTRA_WIDE, 0.6f), LensButton(LensKind.WIDE, 1f), LensButton(LensKind.TELE, 4.7f))

    @Test fun scenesHaveTheirModeAndLens() {
        val (m, outcome) = SetupsModel().withScenesOnce(base.copy(cameraMode = CameraMode.NO_SCOPE), pixelLenses)
        assertEquals(10, outcome.size); assertTrue(outcome.all { it.second })
        fun s(name: String) = SetupsModel.apply(m.configs.getValue(name), base)
        assertEquals(CameraMode.SCOPE, s("Birds and wildlife").cameraMode)
        assertEquals(CameraSettings.STEADY, s("Birds and wildlife").timerSeconds)
        // Scope focus at infinity (2026-12-30): Birds is focus ∞, tap = exposure (was a tap focusing and metering).
        assertEquals(FocusMode.MANUAL, s("Birds and wildlife").focusMode); assertEquals(0f, s("Birds and wildlife").focusDiopters, 0f)
        assertEquals(TapMode.EXPOSURE, s("Birds and wildlife").tapMode); assertEquals(TapMode.EXPOSURE, s("Landscape").tapMode)
        // No scope scenes keep their own focus and tap.
        assertEquals(FocusMode.AUTO, s("Portrait").focusMode); assertEquals(TapMode.FOCUS_EXPOSURE, s("Portrait").tapMode)
        assertEquals(CameraMode.SCOPE, s("Landscape").cameraMode)
        assertEquals(FocusMode.MANUAL, s("Landscape").focusMode); assertEquals(0f, s("Landscape").focusDiopters, 0f)
        for (n in listOf("Night (no scope)", "Action (no scope)", "Landscape (no scope)", "Portrait", "Close-up", "Backlit",
                "Meteors (no scope)", "Aurora (no scope)")) assertEquals(n, CameraMode.NO_SCOPE, s(n).cameraMode)
        assertEquals(4.7f, s("Action (no scope)").zoom, 1e-6f)     // telephoto
        assertEquals(4.7f, s("Portrait").zoom, 1e-6f)
        assertEquals(0.6f, s("Landscape (no scope)").zoom, 1e-6f)  // ultra wide
        assertEquals(0.6f, s("Meteors (no scope)").zoom, 1e-6f)
        assertEquals(ShootMode.BURST, s("Action (no scope)").shootMode)
        assertEquals(ShootMode.STACK, s("Night (no scope)").shootMode)
        assertEquals(0, s("Portrait").detail)
        assertTrue(s("Backlit").shadows > 0 && s("Backlit").highlights > 0)
        assertEquals(4, s("Backlit").evIndex)   // +0.7 EV at 1/6 EV steps
        // Each No scope scene names its lens (the shared "lensChoice"); the Scope ones do not.
        assertEquals("telephoto", m.configs.getValue("Portrait")[SetupsModel.LENS_CHOICE])
        assertEquals("ultraWide", m.configs.getValue("Meteors (no scope)")[SetupsModel.LENS_CHOICE])
        assertEquals("wide", m.configs.getValue("Close-up")[SetupsModel.LENS_CHOICE])
        assertNull(m.configs.getValue("Birds and wildlife")[SetupsModel.LENS_CHOICE])
        // ... and it never counts as a changed setting.
        assertTrue(SetupsModel.changes(s("Portrait"), m.configs.getValue("Portrait")).isEmpty())
        // No Sun scene in either mode (design: until a solar filter warning is reviewed).
        assertTrue(m.configs.keys.none { it.contains("Sun", ignoreCase = true) })
        // Each is a ready-made entry (shown in the viewing language) and offered once.
        assertEquals("nsPortrait", m.readyMade["Portrait"]); assertEquals("nsAction", m.readyMade["Action (no scope)"])
        assertEquals("nsMacro", m.readyMade["Close-up"]); assertEquals("nsBacklit", m.readyMade["Backlit"])
        assertTrue(m.scenesAdded)
        assertTrue(m.withScenesOnce(base, pixelLenses).second.isEmpty())
    }

    @Test fun scenesOnAOneLensPhoneUse1x() {
        val (m, _) = SetupsModel().withScenesOnce(base, emptyList())
        assertEquals(1f, SetupsModel.apply(m.configs.getValue("Portrait"), base).zoom, 0f)
        assertEquals(1f, SetupsModel.apply(m.configs.getValue("Landscape (no scope)"), base).zoom, 0f)
    }

    @Test fun scenesNeverReplaceAUsersConfiguration() {
        val mine = SetupsModel().saveNew("portrait", base.copy(iso = 3200))
        val (m, outcome) = mine.withScenesOnce(base, pixelLenses)
        assertFalse(outcome.first { it.first == "Portrait" }.second)
        assertEquals(3200, m.configs["portrait"]!!["iso"])
        assertNull(m.configs["Portrait"])
    }

    @Test fun oldReadyMadeOnesStayScope() {
        // Built while the user happens to be in No scope: the night, sky and Action configurations stay Scope ones.
        val ns = base.copy(cameraMode = CameraMode.NO_SCOPE)
        assertTrue(SetupsModel.nightConfigs(ns).all { it.second[CameraMode.SETTINGS_KEY] == "scope" })
        assertTrue(SetupsModel.skyConfigs(ns).all { it.second[CameraMode.SETTINGS_KEY] == "scope" })
        assertEquals("scope", SetupsModel.actionConfig(ns)[CameraMode.SETTINGS_KEY])
    }

    @Test fun scenePresetsInTheHoldListPerMode() {
        val (m, _) = SetupsModel().withScenesOnce(base, pixelLenses)
        val no = m.presetList(CameraMode.NO_SCOPE).map { it.name }
        assertTrue("Portrait" in no && "Night (no scope)" in no)
        assertTrue(no.none { it == "Birds and wildlife" })
        val scope = m.presetList(CameraMode.SCOPE).map { it.name }
        assertEquals(listOf("Birds and wildlife", "Landscape"), scope)
        assertTrue(ReadyMade.NO_SCOPE_SCENE_IDS.all { ReadyMade.STORED.containsKey(it) })
        assertTrue(ReadyMade.SCOPE_SCENE_IDS.all { ReadyMade.STORED.containsKey(it) })
    }

    // ---- level ---------------------------------------------------------------------------------------------------

    @Test fun level() {
        // Roll, clockwise positive as the person sees the screen (Android's x points right: a clockwise turn gives -x).
        assertEquals(0.0, LevelMath.rollDegrees(0f, 9.81f, 0f)!!, 1e-9)
        assertEquals(90.0, LevelMath.rollDegrees(-9.81f, 0f, 0f)!!, 1e-9)    // turned a quarter clockwise: held sideways
        assertEquals(-90.0, LevelMath.rollDegrees(9.81f, 0f, 0f)!!, 1e-9)
        assertNull(LevelMath.rollDegrees(0.1f, 0.2f, 9.8f))               // lying flat: no horizon
        assertNull(LevelMath.rollDegrees(0f, 0f, 0f))
        // The number shown: the tilt from the nearest level orientation; level within 1°, upright or sideways.
        assertEquals(2.0, LevelMath.tilt(92.0), 1e-9)
        assertEquals(-3.0, LevelMath.tilt(-93.0), 1e-9)
        assertTrue(LevelMath.isLevel(0.8)); assertFalse(LevelMath.isLevel(1.5)); assertTrue(LevelMath.isLevel(90.5))
    }

    @Test fun levelLineIsDrawnAlongTheRealHorizon() {
        // Review 2026-12-29: the portrait-only screen turns with the phone, so the line is drawn turned by minus the
        // whole roll. A unit vector along the drawn line, in screen axes (x right, y down; rotationZ clockwise), seen in
        // the world (rotate back by the roll) must be horizontal: its vertical part 0, upright and sideways.
        for (roll in listOf(0.0, 4.5, -12.0, 90.0, 87.5, -90.0, 180.0)) {
            val drawn = Math.toRadians(LevelMath.lineRotation(roll))
            val world = drawn + Math.toRadians(roll)   // the screen is turned clockwise by the roll in the world
            assertEquals("roll $roll", 0.0, kotlin.math.sin(world), 1e-9)
        }
        // Sideways (roll 90) the line runs up the screen (a quarter turn), not across it.
        assertEquals(-90.0, LevelMath.lineRotation(90.0), 1e-9)
    }

    @Test fun levelStepsWithHysteresis() {
        assertEquals(1.5, LevelMath.shown(1.62), 1e-9)
        assertEquals(-0.5, LevelMath.shown(-0.4), 1e-9)
        // From 1.5 shown: 1.9 stays (under the half step 0.25 + band 0.2), 2.0 moves to 2.0.
        assertEquals(1.5, LevelMath.updated(1.5, 1.9), 1e-9)
        assertEquals(2.0, LevelMath.updated(1.5, 1.96), 1e-9)
        assertEquals(1.5, LevelMath.updated(1.5, 1.06), 1e-9)
        assertEquals(1.0, LevelMath.updated(1.5, 1.04), 1e-9)
        assertEquals(3.0, LevelMath.updated(null, 3.1), 1e-9)
        // Across ±180 the difference is the short way round.
        assertEquals(180.0, LevelMath.updated(180.0, -179.8), 1e-9)
    }

    /**
     * Front/back tilt (operator 2026-12-30): the back camera's elevation from gravity, positive pointing up, the same
     * held upright or sideways. Android's accelerometer reads the reaction to gravity (flat screen up: z = +9.81).
     */
    @Test fun pitchFromGravity() {
        val g = 9.81f
        assertEquals(0.0, LevelMath.pitchDegrees(0f, g, 0f)!!, 1e-6)        // upright, camera facing forward
        assertEquals(-90.0, LevelMath.pitchDegrees(0f, 0f, g)!!, 1e-6)      // flat, screen up: camera points down
        assertEquals(90.0, LevelMath.pitchDegrees(0f, 0f, -g)!!, 1e-6)      // flat, screen down: camera points up
        val c10 = (g * Math.cos(Math.toRadians(10.0))).toFloat(); val s10 = (g * Math.sin(Math.toRadians(10.0))).toFloat()
        assertEquals(10.0, LevelMath.pitchDegrees(0f, c10, -s10)!!, 1e-4)   // upright, camera tilted 10° up
        assertEquals(10.0, LevelMath.pitchDegrees(c10, 0f, -s10)!!, 1e-4)   // held sideways, the same 10° up
        assertNull(LevelMath.pitchDegrees(0f, 0f, 0f))
        assertTrue(LevelMath.isPitchLevel(0.9)); assertFalse(LevelMath.isPitchLevel(1.0)); assertTrue(LevelMath.isPitchLevel(-0.5))
    }

    /** The same 0.5° steps and 0.2° band as the roll (LevelMath.updated: a new step once 0.45° from the one shown). */
    @Test fun pitchStepsWithHysteresis() {
        assertEquals(0.0, LevelMath.updatedPitch(0.0, 0.4), 1e-9)     // within the step's half plus the band: unchanged
        assertEquals(0.5, LevelMath.updatedPitch(0.0, 0.5), 1e-9)
        assertEquals(1.0, LevelMath.updatedPitch(0.0, 0.8), 1e-9)
        assertEquals(2.0, LevelMath.updatedPitch(2.0, 1.6), 1e-9)
        assertEquals(1.5, LevelMath.updatedPitch(2.0, 1.5), 1e-9)
        assertEquals(-4.5, LevelMath.updatedPitch(null, -4.4), 1e-9)
        assertEquals(90.0, LevelMath.updatedPitch(89.5, 95.0), 1e-9)  // clamped, no wrap-around
        assertEquals(0.0, LevelMath.updatedPitch(null, Double.NaN), 1e-9)
    }

    @Test fun pitchSwitchFollowsTheLevelAndHasBothLanguages() {
        val langs = listOf("en", "cs")
        val on = MenuGroups.rows(MenuPage.SCREEN_POWER, false, true, langs, showsLevel = true)
        assertEquals("right after Level", on.indexOf("menu-level") + 1, on.indexOf("menu-level-pitch"))
        assertTrue(on.size + 1 <= MenuGroups.MAX_ROWS)   // with its back row, still no scrolling at 320 dp
        assertTrue("menu-level-pitch" !in MenuGroups.rows(MenuPage.SCREEN_POWER, false, true, langs, showsLevel = true, levelOn = false))
        assertTrue("menu-level-pitch" !in MenuGroups.rows(MenuPage.SCREEN_POWER, false, true, langs))
        val names = listOf("menu_level_pitch", "level_pitch_up", "level_pitch_down", "level_pitch_level", "level_pitch_a11y_level",
            "level_pitch_a11y_up", "level_pitch_a11y_down")
        val en = java.io.File("src/main/res/values/strings_scope_mode.xml").readText()
        val cs = java.io.File("src/main/res/values-cs/strings_scope_mode.xml").readText()
        names.forEach { n -> assertTrue("$n in English", "name=\"$n\"" in en); assertTrue("$n in Czech", "name=\"$n\"" in cs) }
        assertTrue(">Náklon vpřed a vzad<" in cs && ">Front/back tilt<" in en)
        val screen = java.io.File("src/main/java/com/searchingfool/justscope/CameraScreen.kt").readText()
        assertTrue("the screen draws the row", "tag == \"menu-level-pitch\"" in screen && "c.setLevelPitch(!levelPitchOn, \"menu\")" in screen)
        // The level line and the tilt readout agree: both "good" when level.
        assertTrue("if (level) th.good else th.text" in screen && "if (pitchLevel) th.good else th.text" in screen)
        // The mode switch: the part that is on has the green outline (operator 2026-12-30), and TalkBack says selected.
        assertTrue("Modifier.border(2.dp, th.good, RoundedCornerShape(8.dp))" in screen)
        assertEquals("the wide part that is on and both one-button forms: green outline", 3,
            screen.split("border(2.dp, th.good, RoundedCornerShape(8.dp))").size - 1)
        assertEquals("both one-button forms say selected", 2, screen.split("contentDescription = a11y; selected = true").size - 1)
    }

    @Test fun levelTipOnlyInNoScope() {
        val tilted = TipInputs(singleMode = false, noScope = true, levelTilt = 6.0)
        assertEquals(Tip.LEVEL, Tips.applicable(tilted, true, emptySet()))
        assertNull(Tips.applicable(tilted.copy(levelTilt = 2.0), true, emptySet()))
        assertNull(Tips.applicable(tilted.copy(noScope = false), true, emptySet()))
        assertNull(Tips.applicable(tilted, true, setOf(Tip.LEVEL)))
        // Shake is more urgent.
        assertEquals(Tip.SHAKE, Tips.applicable(tilted.copy(shaking = true), true, emptySet()))
    }

    // ---- remote and mounting -------------------------------------------------------------------------------------

    @Test fun remoteCommand() {
        // The shared command name (Design/Scope-Modes.md): setScopeMode with a raw mode value.
        assertEquals(RemoteCommand.SetCameraMode(CameraMode.NO_SCOPE), RemoteCommand.parse("""{"cmd":"setScopeMode","value":"noScope"}"""))
        assertEquals(RemoteCommand.SetCameraMode(CameraMode.SCOPE), RemoteCommand.parse("""{"cmd":"setScopeMode","value":"scope"}"""))
        assertEquals("setScopeMode", RemoteCommand.SetCameraMode(CameraMode.SCOPE).logName())
        for (bad in listOf("""{"cmd":"setScopeMode","value":"Scope"}""", """{"cmd":"setScopeMode"}""", """{"cmd":"setScopeMode","value":1}""")) {
            val e = runCatching { RemoteCommand.parse(bad) }.exceptionOrNull()
            assertTrue(bad, e is CommandError && e.code == "BAD_VALUE")
        }
        assertEquals(RemoteCommand.Zoom(0.6f), RemoteCommand.parse("""{"cmd":"zoom","value":0.6}"""))
    }

    @Test fun presetsAfterMountingOnTestLaunchesOnlyWhenAsked() {
        assertTrue(ScopeModeRules.presetsAfterMounting(testLaunch = false, askedByTest = false))   // every normal launch
        assertFalse(ScopeModeRules.presetsAfterMounting(testLaunch = true, askedByTest = false))   // device suites
        assertTrue(ScopeModeRules.presetsAfterMounting(testLaunch = true, askedByTest = true))     // the layout matrix
    }

    @Test fun mountingNeverSwitchesMode() {
        assertEquals(MountingDecision.REFUSE, MountingRules.decide(RemoteCommand.SetCameraMode(CameraMode.NO_SCOPE)))
    }

    @Test fun levelSwitchInScreenAndPowerInNoScopeOnly() {
        val langs = listOf("en", "cs")
        val no = MenuGroups.rows(MenuPage.SCREEN_POWER, false, true, langs, showsLevel = true)
        assertTrue("menu-level" in no)
        assertTrue(no.size + 1 <= MenuGroups.MAX_ROWS)   // with its back row, still no scrolling at 320 dp
        assertTrue("menu-level" !in MenuGroups.rows(MenuPage.SCREEN_POWER, false, true, langs))
    }

    @Test fun captionNamesNoScope() {
        val c = SetupCaption.caption(ShootMode.SINGLE, null, null, false, null, null, 0.6f, noScope = "No scope")
        assertTrue(c, c.startsWith("justScope · No scope · Single"))
        assertTrue(SetupCaption.caption(ShootMode.SINGLE, null, null, false, null, null, 1f).startsWith("justScope · Single"))
    }

    // ---- camera profile (emulator testing) -----------------------------------------------------------------------

    @Test fun profileLensButtons() {
        val p = CameraProfile.parse("""{"format":"justscope-camera-profile-1","name":"t","zoomMax":4.9,"zoomRatioRange":[0.6,30],"lensRatios":[0.6,1,5]}""")
        assertEquals(0.6f, p.zoomMin!!, 1e-6f); assertEquals(30f, p.zoomMaxAll!!, 1e-6f)
        assertEquals(listOf(LensKind.ULTRA_WIDE, LensKind.WIDE, LensKind.TELE), p.lenses!!.map { it.kind })
        assertTrue(CameraProfile.lensButtons(listOf(1f)).isEmpty())
        assertNotNull(p.fieldsSet().firstOrNull { it == "lenses" })
    }

    // ---- a tap in Scope at infinity says what it did (build 13 regression: nothing was shown) ------------------------

    @Test fun scopeTapAtInfinityShowsAMessage() {
        val src = java.io.File("src/main/java/com/searchingfool/justscope/CameraController.kt").readText()
        val at = src.indexOf("if (scopeTap) {")
        assertTrue("the scope tap block", at > 0)
        val block = src.substring(at, src.indexOf("val mode = ", at))
        assertTrue(block.contains("R.string.scope_tap_exposure") && block.contains("R.string.scope_tap_manual_exposure"))
        assertTrue(block.contains("message = text"))
        for ((file, words) in listOf("src/main/res/values/strings.xml" to "focus stays at infinity",
                                      "src/main/res/values-cs/strings.xml" to "zůstává na nekonečnu")) {
            val xml = java.io.File(file).readText()
            assertTrue("$file scope_tap_exposure", Regex("(?i)name=\"scope_tap_exposure\">[^<]*$words").containsMatchIn(xml))
            assertTrue("$file scope_tap_manual_exposure", Regex("(?i)name=\"scope_tap_manual_exposure\">[^<]*$words").containsMatchIn(xml))
        }
    }
}
