// File: android/app/src/test/java/com/searchingfool/justscope/ScopeModeSettingsTest.kt
// Description: JVM tests for each mode's own camera settings and No scope's photo quality (ScopeModeSettings.kt; operator
//              2026-12-30: Scope's Action settings carried into No scope, photos much worse than the phone's camera):
//              store and restore per mode, the Photo default on the first entry to No scope, Scope unchanged for existing
//              users, the screen options shared, a configuration being loaded wins, the selected configuration per mode,
//              launch in No scope with Scope's values carried in, the stored JSON round trip, the log line texts (the
//              iPhone's words), and the per-shot quality rule (No scope Single without fast shutter => quality).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/noscopequality)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               android-rawgaps): Scope Single HIGH_QUALITY with zero shutter lag, Burst FAST, Stack template

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ScopeModeSettingsTest {
    /** Scope's Action as the operator's phone had it (Burst 15 keep 3, fast shutter, 1/1000 s, pre-capture, ...). */
    private val scopeAction = CameraSettings(cameraMode = CameraMode.SCOPE, zoom = 2f, shootMode = ShootMode.BURST, burstShots = 15,
        burstKeep = 3, fastShutter = true, slowestNs = 1_000_000L, preCaptureS = 1f, highSpeedBurst = true, wbManual = true,
        shadows = 1, highlights = 4, aeLocked = true, tapMode = TapMode.FOCUS, evIndex = 3,
        // screen options the person chose (shared by both modes)
        grid = false, tab = 3, nightMode = true, loupe = true, timerSeconds = 5, peaking = true, brightView = 2, screenOff = true)

    // ---- keys ----------------------------------------------------------------------------------------------------

    @Test fun storageKeysMirrorIos() {
        assertEquals("cameraSettings.noScope", ScopeModeSettings.cameraKey(CameraMode.NO_SCOPE))
        assertEquals("cameraSettings.scope", ScopeModeSettings.cameraKey(CameraMode.SCOPE))
        assertEquals("scopeMode.selected.noScope", ScopeModeSettings.selectedKey(CameraMode.NO_SCOPE))
        assertEquals("scopeMode.selected.scope", ScopeModeSettings.selectedKey(CameraMode.SCOPE))
    }

    @Test fun cameraSubsetLeavesOutScreenOptionsAndMode() {
        val keys = ScopeModeSettings.cameraSubset(scopeAction).keys
        listOf(CameraMode.SETTINGS_KEY, "grid", "tab", "nightMode", "themeId", "loupe", "loupeX", "loupeY", "timerSeconds", "peaking",
            "exposureWarnings", "fullScreen", "colourView", "brightView", "screenOff", "videoStabilization").forEach {
            assertFalse("$it is a screen option", it in keys)
        }
        listOf("zoom", "focusMode", "exposureMode", "evIndex", "aeLocked", "slowestNs", "wbLocked", "wbManual", "tapMode", "shootMode",
            "burstShots", "fastShutter", "highSpeedBurst", "preCaptureS", "raw", "trigger", "armed", "haze", "detail", "contrast",
            "shadows", "highlights", "edgeProtection", "luckyTarget", "stackFrames").forEach { assertTrue("$it is a camera setting", it in keys) }
    }

    // ---- the Photo default -----------------------------------------------------------------------------------------

    @Test fun photoDefaultIsThePlainCamera() {
        val p = ScopeModeSettings.photoDefault(scopeAction)
        assertEquals(CameraMode.NO_SCOPE, p.cameraMode)
        assertEquals(1f, p.zoom, 0f)
        assertEquals(FocusMode.AUTO, p.focusMode)
        assertEquals(ExposureMode.AUTO, p.exposureMode)
        assertEquals(0, p.evIndex)
        assertFalse(p.aeLocked)
        assertEquals(0L, p.slowestNs)
        assertFalse(p.wbLocked); assertFalse(p.wbManual)
        assertEquals(TapMode.FOCUS_EXPOSURE, p.tapMode)
        assertEquals(ShootMode.SINGLE, p.shootMode)
        assertEquals(CameraSettings().burst, p.burst)
        assertFalse(p.fastShutter); assertFalse(p.highSpeedBurst); assertEquals(0f, p.preCaptureS, 0f)
        assertFalse(p.raw)
        assertEquals(TriggerSensitivity.OFF, p.trigger); assertFalse(p.armed)
        assertTrue(p.adjustments.isNeutral); assertEquals(0, p.edgeProtection)
        assertEquals(CameraSettings().luckyTarget, p.luckyTarget); assertEquals(CameraSettings().stackFrames, p.stackFrames)
        assertTrue(ScopeModeSettings.differencesFromPhoto(p).isEmpty())
    }

    @Test fun photoDefaultKeepsTheScreenOptions() {
        val p = ScopeModeSettings.photoDefault(scopeAction)
        assertFalse(p.grid); assertEquals(3, p.tab); assertTrue(p.nightMode); assertTrue(p.loupe)
        assertEquals(5, p.timerSeconds); assertTrue(p.peaking); assertEquals(2, p.brightView); assertTrue(p.screenOff)
    }

    // ---- switching ---------------------------------------------------------------------------------------------------

    @Test fun firstEntryToNoScopeIsThePhotoDefault() {
        val (s, src) = ScopeModeSettings.onEntry(CameraMode.NO_SCOPE, scopeAction.copy(cameraMode = CameraMode.NO_SCOPE), null)
        assertEquals(ScopeModeSettings.Source.PHOTO_DEFAULT, src)
        assertEquals(ScopeModeSettings.photoDefault(scopeAction), s)
        assertEquals(ShootMode.SINGLE, s.shootMode); assertFalse(s.fastShutter); assertEquals(1f, s.zoom, 0f)
    }

    @Test fun scopeWithoutKeptSettingsKeepsItsValuesForExistingUsers() {
        // A phone that never left Scope with this build: everything it has counts as Scope's, nothing lost.
        val (s, src) = ScopeModeSettings.onEntry(CameraMode.SCOPE, scopeAction, null)
        assertEquals(ScopeModeSettings.Source.APP_DEFAULT, src)
        assertEquals(scopeAction, s)
    }

    @Test fun eachModeGetsItsOwnBack() {
        // Scope (Action) -> No scope: Scope's kept, No scope gets the Photo default; the person zooms to 3x in No scope.
        val keptScope = ScopeModeSettings.decode(ScopeModeSettings.encode(ScopeModeSettings.cameraSubset(scopeAction)))!!
        val noScope = ScopeModeSettings.onEntry(CameraMode.NO_SCOPE, scopeAction.copy(cameraMode = CameraMode.NO_SCOPE), null).first
            .copy(zoom = 3f)
        val keptNoScope = ScopeModeSettings.decode(ScopeModeSettings.encode(ScopeModeSettings.cameraSubset(noScope)))!!
        // Back to Scope: its Action settings return exactly.
        val (back, src) = ScopeModeSettings.onEntry(CameraMode.SCOPE, noScope.copy(cameraMode = CameraMode.SCOPE), keptScope)
        assertEquals(ScopeModeSettings.Source.SAVED, src)
        assertEquals(scopeAction, back)
        // And into No scope again: its own 3x single, not Scope's Action.
        val (again, src2) = ScopeModeSettings.onEntry(CameraMode.NO_SCOPE, back.copy(cameraMode = CameraMode.NO_SCOPE), keptNoScope)
        assertEquals(ScopeModeSettings.Source.SAVED, src2)
        assertEquals(3f, again.zoom, 0f)
        assertEquals(ShootMode.SINGLE, again.shootMode)
        assertFalse(again.fastShutter)
        assertEquals(listOf("zoom 3.00"), ScopeModeSettings.differencesFromPhoto(again))
    }

    @Test fun screenOptionsChangedInOneModeStayInTheOther() {
        val kept = ScopeModeSettings.cameraSubset(scopeAction.copy(grid = true, nightMode = false))
        val now = scopeAction.copy(cameraMode = CameraMode.NO_SCOPE, grid = false, nightMode = true)
        val s = ScopeModeSettings.restore(now, kept, CameraMode.SCOPE)
        assertFalse(s.grid); assertTrue(s.nightMode)
    }

    @Test fun aConfigurationBeingLoadedWins() {
        assertEquals(ScopeModeSettings.Source.CONFIGURATION,
            ScopeModeSettings.source(CameraMode.NO_SCOPE, hasSaved = false, loadingConfiguration = true))
        assertEquals(ScopeModeSettings.Source.CONFIGURATION,
            ScopeModeSettings.source(CameraMode.SCOPE, hasSaved = true, loadingConfiguration = true))
        // The controller's order: the target mode's own settings first, then the preset over them.
        val noScopeAction = SetupsModel.actionConfig(CameraSettings()) + mapOf(CameraMode.SETTINGS_KEY to CameraMode.NO_SCOPE.key, "zoom" to 2.5f)
        val base = ScopeModeSettings.onEntry(CameraMode.NO_SCOPE, scopeAction, null).first
        val loaded = SetupsModel.apply(noScopeAction, base)
        assertEquals(CameraMode.NO_SCOPE, loaded.cameraMode)
        assertEquals(ShootMode.BURST, loaded.shootMode)
        assertEquals(2.5f, loaded.zoom, 0f)
    }

    // ---- launch ------------------------------------------------------------------------------------------------------

    @Test fun launchInNoScopeWithScopeValuesCarriedInStartsFromPhotoDefaultOnce() {
        val carried = scopeAction.copy(cameraMode = CameraMode.NO_SCOPE)
        val (s, src) = ScopeModeSettings.atLaunch(carried, keptForMode = false, hasStoredSettings = true)
        assertEquals(ScopeModeSettings.Source.PHOTO_DEFAULT, src)
        assertTrue(ScopeModeSettings.differencesFromPhoto(s).isEmpty())
        // Once No scope has kept settings, its live values are its own.
        val mine = s.copy(zoom = 0.6f)
        assertEquals(mine to ScopeModeSettings.Source.SAVED, ScopeModeSettings.atLaunch(mine, keptForMode = true, hasStoredSettings = true))
    }

    @Test fun launchInScopeChangesNothing() {
        assertEquals(scopeAction to ScopeModeSettings.Source.SAVED, ScopeModeSettings.atLaunch(scopeAction, keptForMode = false, hasStoredSettings = true))
        assertEquals(CameraSettings() to ScopeModeSettings.Source.APP_DEFAULT,
            ScopeModeSettings.atLaunch(CameraSettings(), keptForMode = false, hasStoredSettings = false))
    }

    // ---- selected configuration per mode ----------------------------------------------------------------------------

    @Test fun selectedConfigurationIsPerMode() {
        val existing = listOf("Action" to CameraMode.SCOPE, "Portrait" to CameraMode.NO_SCOPE)
        assertNull("never the other mode's", ScopeModeSettings.selectedOnEntry("Action", existing, CameraMode.NO_SCOPE))
        assertEquals("Portrait", ScopeModeSettings.selectedOnEntry("Portrait", existing, CameraMode.NO_SCOPE))
        assertEquals("Action", ScopeModeSettings.selectedOnEntry("Action", existing, CameraMode.SCOPE))
        assertNull("deleted since", ScopeModeSettings.selectedOnEntry("Gone", existing, CameraMode.SCOPE))
        assertNull(ScopeModeSettings.selectedOnEntry(null, existing, CameraMode.SCOPE))
    }

    // ---- storage -----------------------------------------------------------------------------------------------------

    @Test fun keptSettingsRoundTripAndBadTextIsNothingKept() {
        val kept = ScopeModeSettings.decode(ScopeModeSettings.encode(ScopeModeSettings.cameraSubset(scopeAction)))!!
        assertEquals(scopeAction, ScopeModeSettings.restore(scopeAction.copy(zoom = 1f, shootMode = ShootMode.SINGLE), kept, CameraMode.SCOPE))
        assertNull(ScopeModeSettings.decode(null))
        assertNull(ScopeModeSettings.decode(""))
        assertNull(ScopeModeSettings.decode("not json"))
    }

    // ---- log lines (the iPhone's words) -------------------------------------------------------------------------------

    @Test fun logLines() {
        val p = ScopeModeSettings.photoDefault(scopeAction)
        assertEquals("scope mode: settings [SCOPE_MODE_SETTINGS] mode=noScope from=Photo default at=launch: S (= Photo default)",
            ScopeModeSettingsLog.entered(CameraMode.NO_SCOPE, ScopeModeSettings.Source.PHOTO_DEFAULT, "launch", "S",
                ScopeModeSettings.differencesFromPhoto(p)))
        assertEquals("scope mode: settings [SCOPE_MODE_SETTINGS] mode=noScope from=its last settings at=switch: S " +
            "(differs from Photo default: zoom 2.00, fast shutter)",
            ScopeModeSettingsLog.entered(CameraMode.NO_SCOPE, ScopeModeSettings.Source.SAVED, "switch", "S",
                ScopeModeSettings.differencesFromPhoto(p.copy(zoom = 2f, fastShutter = true))))
        assertEquals("scope mode: settings [SCOPE_MODE_SETTINGS] mode=scope from=the configuration being loaded at=switch: S",
            ScopeModeSettingsLog.entered(CameraMode.SCOPE, ScopeModeSettings.Source.CONFIGURATION, "switch", "S", null))
        assertEquals("scope mode: settings [SCOPE_MODE_SETTINGS] mode=scope from=defaults at=launch: S",
            ScopeModeSettingsLog.entered(CameraMode.SCOPE, ScopeModeSettings.Source.APP_DEFAULT, "launch", "S", listOf("ignored in Scope")))
        assertEquals("scope mode: settings kept [SCOPE_MODE_SETTINGS] mode=scope: S", ScopeModeSettingsLog.kept(CameraMode.SCOPE, "S"))
        assertEquals("scope mode: selected configuration [SCOPE_MODE_SETTINGS] mode=noScope now=none was=action",
            ScopeModeSettingsLog.selected(CameraMode.NO_SCOPE, null, "action"))
        assertEquals("scope mode: selected configuration [SCOPE_MODE_SETTINGS] mode=scope now=‹text 2› was=none",
            ScopeModeSettingsLog.selected(CameraMode.SCOPE, "‹text 2›", null))
    }

    @Test fun differencesNameTheActionCarryOver() {
        val d = ScopeModeSettings.differencesFromPhoto(scopeAction.copy(cameraMode = CameraMode.NO_SCOPE), evStep = 1f / 3)
        assertEquals(listOf("zoom 2.00", "exposure locked", "bias 1.0", "shutter limit", "white balance not auto", "tap", "mode Burst",
            "fast shutter", "pre-capture", "high-speed burst", "picture adjusted"), d)
    }

    @Test fun summaryNamesNoTypedText() {
        val s = ScopeModeSettings.summary(scopeAction)
        assertTrue(s, s.startsWith("zoom 2.00, focus auto, exposure auto EV 3 locked, slowest 1/1000, white balance manual 5500 K"))
        assertTrue(s, "Burst 15 keep 3" in s && "fast shutter" in s && "pre-capture 1.0 s" in s)
        assertTrue(ScopeModeSettings.summary(ScopeModeSettings.photoDefault(scopeAction)).endsWith("Single, picture neutral"))
    }

    // ---- photo quality per shot -----------------------------------------------------------------------------------------

    @Test fun noScopeSingleWithoutFastShutterIsFullQuality() {
        val q = PhotoQuality.plan(CameraMode.NO_SCOPE, ShootMode.SINGLE, fastShutter = false)
        assertEquals(PhotoQuality.Prioritization.QUALITY, q.prioritization)
        assertEquals("HIGH_QUALITY", q.processing)
        assertFalse("no frame the camera already took", q.zslAllowed)
        assertEquals(100, q.jpegQuality)
    }

    @Test fun fastShutterIsSpeedInBothModes() {
        for (m in CameraMode.entries) {
            val q = PhotoQuality.plan(m, ShootMode.SINGLE, fastShutter = true)
            assertEquals(PhotoQuality.Prioritization.SPEED, q.prioritization)
            assertEquals("FAST", q.processing)
            assertTrue(q.zslAllowed)
            assertEquals(95, q.jpegQuality)
        }
    }

    @Test fun scopeSingleIsHighQualityWithZeroShutterLag() {
        // Build 13 still-quality check: explicit HIGH_QUALITY (not the template's default), zero shutter lag kept, JPEG 95.
        val q = PhotoQuality.plan(CameraMode.SCOPE, ShootMode.SINGLE, fastShutter = false)
        assertEquals(PhotoQuality.Prioritization.QUALITY, q.prioritization)
        assertEquals("HIGH_QUALITY", q.processing)
        assertTrue(q.zslAllowed)
        assertEquals(95, q.jpegQuality)
    }

    @Test fun burstFramesAreSpeedInBothModes() {
        // As the iPhone's Burst frames (.speed): FAST noise reduction and sharpening so the frames follow sooner.
        for (m in CameraMode.entries) {
            val q = PhotoQuality.plan(m, ShootMode.BURST, fastShutter = false)
            assertEquals(PhotoQuality.Prioritization.SPEED, q.prioritization)
            assertEquals("FAST", q.processing)
            assertTrue(q.zslAllowed)
            assertEquals(95, q.jpegQuality)
        }
    }

    @Test fun stackFramesKeepTheTemplate() {
        for (m in CameraMode.entries) {
            val q = PhotoQuality.plan(m, ShootMode.STACK, fastShutter = false)
            assertNull("template's own processing", q.processing)
            assertTrue(q.zslAllowed)
            assertEquals(95, q.jpegQuality)
        }
        assertEquals(PhotoQuality.Prioritization.SPEED, PhotoQuality.liveFrames().prioritization)
    }

    @Test fun photoQualityLine() {
        val q = PhotoQuality.plan(CameraMode.NO_SCOPE, ShootMode.SINGLE, fastShutter = false)
        assertEquals("photo quality [PHOTO_QUALITY] capture=7 mode=noScope kind=single prioritization=quality (full processing) " +
            "template=STILL_CAPTURE nr=HIGH_QUALITY edge=HIGH_QUALITY zsl=no (No scope full quality) jpeg=100 size=4000x3000 lens=wide " +
            "zoom=1.00 zoomKind=ratio exposure=auto EV 0 raw=no picture=as the camera made it",
            PhotoQuality.line(7, CameraMode.NO_SCOPE, "single", q, "STILL_CAPTURE", "HIGH_QUALITY", "HIGH_QUALITY",
                "no (No scope full quality)", 4000, 3000, "wide", 1f, "ratio", "auto EV 0", false, pictureNeutral = true, softwareZoom = false))
        val adjusted = PhotoQuality.line(8, CameraMode.SCOPE, "stack", PhotoQuality.plan(CameraMode.SCOPE, ShootMode.STACK, false),
            "STILL_CAPTURE", "template", "template", "no (stack)", 4000, 3000, "wide", 2f, "ratio", "auto EV 0", false, false, false)
        val burst = PhotoQuality.line(9, CameraMode.SCOPE, "burst", PhotoQuality.plan(CameraMode.SCOPE, ShootMode.BURST, false),
            "STILL_CAPTURE", "FAST", "FAST", "yes", 4000, 3000, "wide", 1f, "ratio", "auto EV 0", true, true, false)
        assertTrue(burst, "prioritization=speed (burst frame)" in burst && "nr=FAST edge=FAST" in burst && "raw=yes" in burst)
        assertTrue(adjusted, adjusted.endsWith("picture=adjusted by the app") && "prioritization=quality (still-capture template)" in adjusted)
    }
}
