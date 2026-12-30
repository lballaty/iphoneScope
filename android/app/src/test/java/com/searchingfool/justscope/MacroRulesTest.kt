// File: android/app/src/test/java/com/searchingfool/justscope/MacroRulesTest.kt
// Description: Macro (J16) and the autofocus range limit (J17), MacroRules.kt (the iPhone's Tools/Macro/MacroCheck):
//              the capability from the lenses (macro ultra wide, fixed-focus ultra wide, no ultra wide, an ultra wide no
//              closer than the main lens, too far, not reported) and Android's plan from CameraCharacteristics values
//              (a standalone or logical-zoom ultra wide, a hidden one, an UNCALIBRATED one, a fixed-focus maker macro
//              module); allowed per mode; the crop zoom; the zoom rule while Macro holds the lens; the range in effect
//              (Scope none, Macro forces Near); the app-side clamp (inside leave, outside clamp to the edge, not settled
//              leave, uncalibrated leave, the third clamp in 20 s holds manual focus); the log lines; and the plumbing
//              rules: settings missing = off / Full, configurations store them only when set, the remote commands and
//              their refusal while mounting.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a81a86168092629cb)
// Created: 2026-12-30

package com.searchingfool.justscope

import com.searchingfool.justscope.FocusRangeClamp.Decision
import com.searchingfool.justscope.MacroRules.Access
import com.searchingfool.justscope.MacroRules.AndroidCamera
import com.searchingfool.justscope.MacroRules.Lens
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class MacroRulesTest {
    private val calibrated = 2
    private val uncalibrated = 0

    private fun cam(id: String, eq: Double, minD: Double, af: Boolean = minD > 0, hyper: Double = 0.0, cal: Int = calibrated,
                    access: Access = Access.STANDALONE) = AndroidCamera(id, eq, minD, hyper, af, cal, access)

    /** A typical main lens: 26 mm equivalent, closest 10 cm (10 D). */
    private val main = cam("0", 26.0, 10.0)

    // ---- capability (same as iOS) ----

    @Test fun macroUltraWideIsUsed() {
        val c = MacroRules.capability(listOf(Lens(LensKind.WIDE, 120.0, true), Lens(LensKind.ULTRA_WIDE, 20.0, true)))
        assertEquals(MacroPlan.ULTRA_WIDE, c.plan)
        assertEquals(20.0, c.ultraWideMinMM!!, 1e-9)
        assertNull(c.whyNotUltraWide)
    }

    @Test fun fixedFocusUltraWideIsNot() {
        val c = MacroRules.capability(listOf(Lens(LensKind.WIDE, 120.0, true), Lens(LensKind.ULTRA_WIDE, 20.0, false)))
        assertEquals(MacroPlan.MAIN_CLOSEST, c.plan)
        assertEquals("ultra wide is fixed focus", c.whyNotUltraWide)
    }

    @Test fun noUltraWide() {
        val c = MacroRules.capability(listOf(Lens(LensKind.WIDE, 120.0, true)))
        assertEquals(MacroPlan.MAIN_CLOSEST, c.plan)
        assertEquals("no ultra wide", c.whyNotUltraWide)
        assertEquals(120.0, c.mainMinMM!!, 1e-9)
    }

    @Test fun ultraWideNotCloserThanMain() {
        val c = MacroRules.capability(listOf(Lens(LensKind.WIDE, 40.0, true), Lens(LensKind.ULTRA_WIDE, 45.0, true)))
        assertEquals(MacroPlan.MAIN_CLOSEST, c.plan)
        assertEquals("ultra wide (45 mm) no closer than the main lens (40 mm)", c.whyNotUltraWide)
    }

    @Test fun ultraWideTooFarAndNotReported() {
        assertEquals("ultra wide focuses only to 120 mm",
            MacroRules.capability(listOf(Lens(LensKind.WIDE, 150.0, true), Lens(LensKind.ULTRA_WIDE, 120.0, true))).whyNotUltraWide)
        assertEquals("ultra wide closest focus not reported",
            MacroRules.capability(listOf(Lens(LensKind.WIDE, 150.0, true), Lens(LensKind.ULTRA_WIDE, -1.0, true))).whyNotUltraWide)
        // Exactly the threshold counts (<= 50 mm).
        assertEquals(MacroPlan.ULTRA_WIDE,
            MacroRules.capability(listOf(Lens(LensKind.WIDE, 150.0, true), Lens(LensKind.ULTRA_WIDE, 50.0, true))).plan)
    }

    // ---- Android's plan from the characteristics ----

    @Test fun androidStandaloneMacroUltraWide() {
        val p = MacroRules.androidPlan(main, listOf(cam("2", 13.0, 40.0), cam("3", 77.0, 2.0)))
        assertEquals(MacroPlan.ULTRA_WIDE, p.plan)
        assertEquals("2", p.cameraId)
        assertEquals(Access.STANDALONE, p.access)
        assertFalse(p.fixedFocus)
        assertEquals(2.0, p.wideFactor, 1e-9)
        assertEquals(25.0, p.capability.ultraWideMinMM!!, 1e-9)
        assertEquals(100.0, p.capability.mainMinMM!!, 1e-9)
    }

    @Test fun androidLogicalZoomUltraWide() {
        val p = MacroRules.androidPlan(main, listOf(cam("5", 13.0, 33.0, access = Access.LOGICAL_ZOOM)))
        assertEquals(MacroPlan.ULTRA_WIDE, p.plan)
        assertEquals(Access.LOGICAL_ZOOM, p.access)
        assertEquals("5", p.cameraId)
    }

    @Test fun androidHiddenUltraWideFallsBack() {
        val p = MacroRules.androidPlan(main, listOf(cam("5", 13.0, 33.0, access = Access.NONE)))
        assertEquals(MacroPlan.MAIN_CLOSEST, p.plan)
        assertEquals("ultra wide not reachable by apps", p.capability.whyNotUltraWide)
        assertNull(p.cameraId)
    }

    @Test fun androidFixedFocusUltraWideFallsBack() {
        // Fixed focus: LENS_INFO_MINIMUM_FOCUS_DISTANCE 0, hyperfocal far (0.5 D): not a macro module either.
        val p = MacroRules.androidPlan(main, listOf(cam("2", 13.0, 0.0, hyper = 0.5)))
        assertEquals(MacroPlan.MAIN_CLOSEST, p.plan)
        assertEquals("ultra wide is fixed focus", p.capability.whyNotUltraWide)
    }

    @Test fun androidNoUltraWide() {
        val p = MacroRules.androidPlan(main, emptyList())
        assertEquals(MacroPlan.MAIN_CLOSEST, p.plan)
        assertEquals("no ultra wide", p.capability.whyNotUltraWide)
        assertEquals(Access.NONE, p.access)
    }

    @Test fun androidUltraWideNoCloserThanMain() {
        // A main lens that focuses to 4 cm (25 D) and an ultra wide to 5 cm (20 D): nothing gained.
        val p = MacroRules.androidPlan(cam("0", 26.0, 25.0), listOf(cam("2", 13.0, 20.0)))
        assertEquals(MacroPlan.MAIN_CLOSEST, p.plan)
        assertEquals("ultra wide (50 mm) no closer than the main lens (40 mm)", p.capability.whyNotUltraWide)
    }

    @Test fun androidUncalibratedUltraWideIsNotUsed() {
        val p = MacroRules.androidPlan(main, listOf(cam("2", 13.0, 40.0, cal = uncalibrated)))
        assertEquals(MacroPlan.MAIN_CLOSEST, p.plan)
        assertEquals("ultra wide focus distances uncalibrated", p.capability.whyNotUltraWide)
    }

    @Test fun androidFixedFocusMacroModule() {
        // A 2 MP maker macro module: fixed focus at 4 cm (hyperfocal 25 D), its own camera id, about the main's framing.
        val p = MacroRules.androidPlan(main, listOf(cam("4", 24.0, 0.0, hyper = 25.0)))
        assertEquals(MacroPlan.ULTRA_WIDE, p.plan)
        assertTrue(p.fixedFocus)
        assertEquals("4", p.cameraId)
        assertEquals(40.0, p.moduleHyperfocalMM!!, 1e-9)
        // A module hidden behind the logical camera cannot be reached.
        assertEquals(MacroPlan.MAIN_CLOSEST, MacroRules.androidPlan(main, listOf(cam("4", 24.0, 0.0, hyper = 25.0, access = Access.NONE))).plan)
    }

    @Test fun androidNothingKnown() {
        val p = MacroRules.androidPlan(null, emptyList())
        assertEquals(MacroPlan.MAIN_CLOSEST, p.plan)
        assertNull(p.capability.mainMinMM)
    }

    // ---- mode, crop, zoom rule ----

    @Test fun allowedInNoScopeOnly() {
        assertTrue(MacroRules.allowed(CameraMode.NO_SCOPE))
        assertFalse(MacroRules.allowed(CameraMode.SCOPE))
        assertTrue(FocusRange.offered(CameraMode.NO_SCOPE))
        assertFalse(FocusRange.offered(CameraMode.SCOPE))
    }

    @Test fun cropZoom() {
        assertEquals(2.0, MacroRules.ultraWideZoom(1.0, 2.0, 10.0), 1e-9)
        assertEquals(4.0, MacroRules.ultraWideZoom(2.0, 2.0, 10.0), 1e-9)
        assertEquals(2.0, MacroRules.ultraWideZoom(0.5, 2.0, 10.0), 1e-9)   // never below the main framing
        assertEquals(3.0, MacroRules.ultraWideZoom(2.0, 2.0, 3.0), 1e-9)    // clamped to the camera's maximum
        assertEquals(1.0, MacroRules.ultraWideZoom(1.0, 0.9, 10.0), 1e-9)   // a module narrower than the main: no crop
        assertEquals(1.0, MacroRules.ultraWideZoom(1.0, 2.0, 0.5), 1e-9)
    }

    @Test fun zoomWhileMacroHoldsTheLens() {
        val own = MacroRules.androidPlan(main, listOf(cam("2", 13.0, 40.0)))
        val logical = MacroRules.androidPlan(main, listOf(cam("5", 13.0, 33.0, access = Access.LOGICAL_ZOOM)))
        val closest = MacroRules.androidPlan(main, emptyList())
        assertTrue(MacroRules.zoomAllowed(own, LensKind.TELE))          // a crop on its own camera
        assertFalse(MacroRules.zoomAllowed(logical, LensKind.ULTRA_WIDE))
        assertTrue(MacroRules.zoomAllowed(closest, LensKind.WIDE))
        assertFalse(MacroRules.zoomAllowed(closest, LensKind.ULTRA_WIDE))
    }

    // ---- focus range ----

    @Test fun effectiveRange() {
        assertEquals(FocusRange.FULL, FocusRange.effective(FocusRange.FAR, CameraMode.SCOPE, false))
        assertEquals(FocusRange.FULL, FocusRange.effective(FocusRange.FAR, CameraMode.SCOPE, true))
        assertEquals(FocusRange.FAR, FocusRange.effective(FocusRange.FAR, CameraMode.NO_SCOPE, false))
        assertEquals(FocusRange.NEAR, FocusRange.effective(FocusRange.FAR, CameraMode.NO_SCOPE, true))
        assertEquals(FocusRange.NEAR, FocusRange.effective(FocusRange.FULL, CameraMode.NO_SCOPE, true))
        assertEquals(FocusRange.FULL, FocusRange.from(null))
        assertEquals(FocusRange.FULL, FocusRange.from("sideways"))
        assertEquals(FocusRange.FAR, FocusRange.from("far"))
        assertEquals("none", FocusRange.FULL.iosRestriction)
        assertEquals(1.0 / 3.0, FocusRange.FAR_NEAREST_DIOPTERS, 1e-12)
        assertEquals(1.0, FocusRange.NEAR_FURTHEST_DIOPTERS, 1e-12)
    }

    @Test fun clampInsideRangeLeaves() {
        assertEquals(Decision.Leave, FocusRangeClamp.decide(FocusRange.FAR, true, 0.1, true, 10.0, emptyList(), 0))    // 10 m
        assertEquals(Decision.Leave, FocusRangeClamp.decide(FocusRange.FAR, true, 0.35, true, 10.0, emptyList(), 0))   // the edge, read back
        assertEquals(Decision.Leave, FocusRangeClamp.decide(FocusRange.NEAR, true, 5.0, true, 10.0, emptyList(), 0))   // 20 cm
        assertEquals(Decision.Leave, FocusRangeClamp.decide(FocusRange.FULL, true, 8.0, true, 10.0, emptyList(), 0))
    }

    @Test fun clampOutsideRangeGoesToTheEdge() {
        assertEquals(Decision.Clamp(1.0 / 3.0), FocusRangeClamp.decide(FocusRange.FAR, true, 2.0, true, 10.0, emptyList(), 0))  // 50 cm
        assertEquals(Decision.Clamp(1.0), FocusRangeClamp.decide(FocusRange.NEAR, true, 0.0, true, 10.0, emptyList(), 0))       // infinity
        // A lens that cannot focus nearer than 2 m (0.5 D): Near's edge is its closest.
        assertEquals(Decision.Clamp(0.5), FocusRangeClamp.decide(FocusRange.NEAR, true, 0.1, true, 0.5, emptyList(), 0))
    }

    @Test fun notSettledOrUncalibratedLeaves() {
        assertEquals(Decision.Leave, FocusRangeClamp.decide(FocusRange.FAR, false, 2.0, true, 10.0, emptyList(), 0))
        assertEquals(Decision.Leave, FocusRangeClamp.decide(FocusRange.FAR, true, 2.0, false, 10.0, emptyList(), 0))
        assertEquals(Decision.Leave, FocusRangeClamp.decide(FocusRange.FAR, true, null, true, 10.0, emptyList(), 0))
        assertTrue(FocusRangeClamp.settled(FocusRangeClamp.AF_PASSIVE_FOCUSED))
        assertTrue(FocusRangeClamp.settled(FocusRangeClamp.AF_FOCUSED_LOCKED))
        assertFalse(FocusRangeClamp.settled(1))   // PASSIVE_SCAN
        assertFalse(FocusRangeClamp.settled(null))
    }

    @Test fun thirdClampInTwentySecondsHoldsManual() {
        val now = 100_000L
        assertEquals(Decision.Clamp(1.0 / 3.0), FocusRangeClamp.decide(FocusRange.FAR, true, 2.0, true, 10.0, listOf(now - 5_000), now))
        assertEquals(Decision.HoldManual(1.0 / 3.0),
            FocusRangeClamp.decide(FocusRange.FAR, true, 2.0, true, 10.0, listOf(now - 15_000, now - 5_000), now))
        // Older than 20 s does not count.
        assertEquals(Decision.Clamp(1.0 / 3.0),
            FocusRangeClamp.decide(FocusRange.FAR, true, 2.0, true, 10.0, listOf(now - 25_000, now - 5_000), now))
    }

    @Test fun rangeSupport() {
        assertTrue(FocusRangeClamp.supported(2, true))
        assertTrue(FocusRangeClamp.supported(1, true))    // APPROXIMATE is diopters too
        assertFalse(FocusRangeClamp.supported(0, true))   // UNCALIBRATED: not offered
        assertFalse(FocusRangeClamp.supported(null, true))
        assertFalse(FocusRangeClamp.supported(2, false))  // no manual focus: nothing to clamp with
    }

    // ---- log lines (the same words as DigiScope/MacroRules.swift) ----

    @Test fun macroLogLines() {
        val c = MacroRules.capability(listOf(Lens(LensKind.WIDE, 120.0, true), Lens(LensKind.ULTRA_WIDE, 20.0, false)))
        assertEquals("[MACRO] capability on camera 0: mainClosest (ultra wide closest 20 mm, main closest 120 mm; ultra wide is fixed focus)",
            MacroLog.capability(c, "camera 0"))
        assertEquals("[MACRO] on: ultra wide at close focus (closest 20 mm), crop 2.00x (user zoom 1.00), lens now ultraWide, lens locked, autofocus continuous, range near",
            MacroLog.onUltraWide(20.0, 2.0, 1.0, "ultraWide", "near"))
        assertEquals("[MACRO] on: closest focus of the main lens (closest 120 mm; this phone has no macro lens: ultra wide is fixed focus), lens 0.000 locked, peaking turned on",
            MacroLog.onMainClosest(120.0, "ultra wide is fixed focus", 0f, true))
        assertEquals("[MACRO] on: closest focus of the main lens (closest not reported; this phone has no macro lens), lens 10.000 locked, peaking already on",
            MacroLog.onMainClosest(null, null, 10f, false))
        assertEquals("[MACRO] off (Scope): was ultraWide, focus back to auto, lens switching back to the usual rule",
            MacroLog.off(MacroPlan.ULTRA_WIDE, "Scope", "auto"))
        assertEquals("[MACRO] refused (Scope), asked by remote", MacroLog.refused("Scope", "remote"))
        assertEquals("[MACRO] self-check PASS: plan mainClosest, lens main, camera zoom 1.00, lens position 10.000",
            MacroLog.selfCheck(MacroPlan.MAIN_CLOSEST, "main", 1.0, 10f, true))
        assertEquals("[MACRO] on: macro module camera 4 (fixed focus at 40 mm), crop 1.00x (user zoom 1.00), lens locked",
            MacroLog.onMacroModule("4", 40.0, 1.0, 1.0))
    }

    @Test fun focusRangeLogLines() {
        assertEquals("[FOCUS_RANGE] changed: chosen far, applied far in noScope, camera restriction now far (a hint to autofocus)",
            FocusRangeLog.applied(FocusRange.FAR, FocusRange.FAR, CameraMode.NO_SCOPE, false, true, "far", "changed"))
        assertEquals("[FOCUS_RANGE] changed: chosen far, applied near in noScope (Macro on), app clamp: autofocus settling further than 1.0 m is brought back to it",
            FocusRangeLog.appliedAndroid(FocusRange.FAR, FocusRange.NEAR, CameraMode.NO_SCOPE, true, true, "changed", 10.0))
        assertEquals("[FOCUS_RANGE] camera start: chosen far, applied far in noScope, app clamp: autofocus settling nearer than 3.0 m is brought back to it",
            FocusRangeLog.appliedAndroid(FocusRange.FAR, FocusRange.FAR, CameraMode.NO_SCOPE, false, true, "camera start", 10.0))
        assertTrue(FocusRangeLog.appliedAndroid(FocusRange.FAR, FocusRange.FAR, CameraMode.NO_SCOPE, false, false, "x", 10.0)
            .endsWith("not supported by this camera (focus distances uncalibrated or no manual focus; autofocus searches the full range)"))
        assertEquals("[FOCUS_RANGE] set to near in noScope, asked by screen", FocusRangeLog.chosen(FocusRange.NEAR, CameraMode.NO_SCOPE, "screen"))
        assertEquals("[FOCUS_RANGE] far refused (Scope), asked by remote", FocusRangeLog.refused(FocusRange.FAR, "Scope", "remote"))
        assertEquals("[FOCUS_RANGE] far: autofocus settled at 0.5 m (2.00 D), clamped to 3.0 m for 2 s (clamp 1 of 3 in 20 s)",
            FocusRangeLog.clamped(FocusRange.FAR, 2.0, 1.0 / 3.0, 1))
        assertEquals("[FOCUS_RANGE] far: autofocus kept returning outside the range (3 clamps in 20 s), holding manual focus at 3.0 m",
            FocusRangeLog.holding(FocusRange.FAR, 1.0 / 3.0))
        assertEquals("[FOCUS_RANGE] not offered on camera 0: focus distance calibration uncalibrated, manual focus yes",
            FocusRangeLog.unsupported("0", 0, true))
    }

    // ---- plumbing: settings, configurations, remote ----

    @Test fun olderSettingsLoadMacroOffAndFull() {
        val s = CameraSettings.fromMap(mapOf("zoom" to 2f))
        assertFalse(s.macro)
        assertEquals(FocusRange.FULL, s.focusRange)
        val back = CameraSettings.fromMap(CameraSettings(macro = true, focusRange = FocusRange.FAR).toMap())
        assertTrue(back.macro)
        assertEquals(FocusRange.FAR, back.focusRange)
        assertEquals(listOf("focus range far"), CameraSettings(focusRange = FocusRange.FAR).hiddenChanges("Focus", false))
    }

    @Test fun configurationsStoreThemOnlyWhenSet() {
        val plain = SetupsModel.configOf(CameraSettings(cameraMode = CameraMode.NO_SCOPE))
        assertFalse(plain.containsKey(CameraSettings.MACRO_KEY))
        assertFalse(plain.containsKey(FocusRange.KEY))
        val set = SetupsModel.configOf(CameraSettings(cameraMode = CameraMode.NO_SCOPE, macro = true, focusRange = FocusRange.NEAR))
        assertEquals(true, set[CameraSettings.MACRO_KEY])
        assertEquals("near", set[FocusRange.KEY])
        // A configuration without them loads Macro off and Full, and the changes list names them when the current differs.
        val current = CameraSettings(cameraMode = CameraMode.NO_SCOPE, macro = true, focusRange = FocusRange.FAR)
        val loaded = SetupsModel.apply(plain, current)
        assertFalse(loaded.macro)
        assertEquals(FocusRange.FULL, loaded.focusRange)
        assertEquals(listOf(FocusRange.KEY, CameraSettings.MACRO_KEY).sorted(),
            SetupsModel.changes(current, plain).filter { it == FocusRange.KEY || it == CameraSettings.MACRO_KEY })
        assertTrue(SetupsModel.changes(CameraSettings(cameraMode = CameraMode.NO_SCOPE), plain).none { it == FocusRange.KEY || it == CameraSettings.MACRO_KEY })
    }

    @Test fun keptModeSettingsWithoutThemAreOffAndFull() {
        val current = CameraSettings(cameraMode = CameraMode.SCOPE, macro = true, focusRange = FocusRange.FAR)
        val restored = ScopeModeSettings.restore(current, mapOf("zoom" to 1f), CameraMode.NO_SCOPE)
        assertFalse(restored.macro)
        assertEquals(FocusRange.FULL, restored.focusRange)
        val kept = ScopeModeSettings.restore(CameraSettings(), ScopeModeSettings.cameraSubset(CameraSettings(macro = true, focusRange = FocusRange.NEAR)), CameraMode.NO_SCOPE)
        assertTrue(kept.macro)
        assertEquals(FocusRange.NEAR, kept.focusRange)
        assertTrue("macro on" in ScopeModeSettings.differencesFromPhoto(kept))
        assertTrue(ScopeModeSettings.summary(kept).endsWith("macro on, focus range near"))
    }

    @Test fun remoteCommandsAndMounting() {
        assertEquals(RemoteCommand.SetMacro(true), RemoteCommand.parse("""{"cmd":"setMacro","value":true}"""))
        assertEquals(RemoteCommand.SetFocusRange(FocusRange.FAR), RemoteCommand.parse("""{"cmd":"setFocusRange","value":"far"}"""))
        assertEquals("BAD_VALUE", runCatching { RemoteCommand.parse("""{"cmd":"setFocusRange","value":"middle"}""") }
            .exceptionOrNull().let { (it as CommandError).code })
        assertEquals("BAD_VALUE", runCatching { RemoteCommand.parse("""{"cmd":"setMacro","value":"yes"}""") }
            .exceptionOrNull().let { (it as CommandError).code })
        assertEquals("setMacro", RemoteCommand.SetMacro(false).logName())
        assertEquals("setFocusRange", RemoteCommand.SetFocusRange(FocusRange.NEAR).logName())
        assertEquals(MountingDecision.REFUSE, MountingRules.decide(RemoteCommand.SetMacro(true)))
        assertEquals(MountingDecision.REFUSE, MountingRules.decide(RemoteCommand.SetFocusRange(FocusRange.FAR)))
    }
}
