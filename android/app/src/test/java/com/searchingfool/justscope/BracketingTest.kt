// File: android/app/src/test/java/com/searchingfool/justscope/BracketingTest.kt
// Description: Unit tests for exposure bracketing (Bracketing.kt, the iPhone's Bracketing.swift): settings and clamping,
//              the order of offsets, EV texts, the auto plan within the camera's range, the manual plan (shutter first,
//              then ISO), the log line, record fields and caption.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build13 meterbracket)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): merge / focusShots summary and clamping, JSON as the
//               iPhone's Codable, the remote command's optional fields, configurations (stored only when on)

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BracketingTest {
    @Test fun settings() {
        assertFalse(BracketSettings().isOn)
        assertEquals(listOf(0.0), BracketSettings().offsets)
        assertEquals(listOf(0.0, -1.0, 1.0, -2.0, 2.0), BracketSettings(5, 3).offsets)
        assertEquals(listOf(0.0, -2.0, 2.0), BracketSettings(3, 6).offsets)
        assertEquals(BracketSettings(5, 6), BracketSettings(9, 7).clamped())
        assertEquals(BracketSettings(3, 3), BracketSettings(4, 4).clamped())
        assertEquals(BracketSettings(0, 1), BracketSettings(1, 1).clamped())
        assertEquals("3 photos, ⅔ EV steps (0, -0.7, +0.7)", BracketSettings(3, 2).summary)
        assertEquals("off", BracketSettings.OFF.summary)
        assertEquals("⅓ EV", BracketSettings.stepText(1))
        assertEquals("2 EV", BracketSettings.stepText(6))
    }

    @Test fun evTexts() {
        assertEquals("-0.7", Bracketing.evText(-2.0 / 3))
        assertEquals("+1", Bracketing.evText(1.0))
        assertEquals("-1", Bracketing.evText(-1.0))
        assertEquals("+0.3", Bracketing.evText(1.0 / 3))
        assertEquals("0", Bracketing.evText(0.0))
        assertEquals("-2", Bracketing.evText(-2.0))
    }

    @Test fun autoPlanClamped() {
        val p = Bracketing.autoPlan(BracketSettings(5, 6), currentBias = 1.0, minBias = -8.0, maxBias = 4.0)
        assertEquals(listOf(1.0, -1.0, 3.0, -3.0, 4.0), p.map { it.targetBias })
        assertEquals(listOf(false, false, false, false, true), p.map { it.limited })
        assertEquals(listOf(1, 2, 3, 4, 5), p.map { it.index })
    }

    @Test fun manualPlanShutterThenIso() {
        val p = Bracketing.manualPlan(BracketSettings(3, 6), duration = 1.0 / 500, iso = 100.0,
            minDuration = 1.0 / 4000, maxDuration = 1.0 / 250, minISO = 50.0, maxISO = 3200.0)
        assertEquals(1.0 / 500, p[0].duration!!, 1e-12); assertEquals(100.0, p[0].iso!!, 1e-9)
        assertEquals(1.0 / 2000, p[1].duration!!, 1e-12); assertEquals(100.0, p[1].iso!!, 1e-9)
        // +2 EV: shutter stops at 1/250 (+1), ISO makes up the other stop.
        assertEquals(1.0 / 250, p[2].duration!!, 1e-12); assertEquals(200.0, p[2].iso!!, 1e-6)
        assertFalse(p[2].limited)
        val lim = Bracketing.manualPlan(BracketSettings(3, 6), 1.0 / 4000, 50.0, 1.0 / 4000, 1.0 / 250, 50.0, 3200.0)
        assertTrue(lim[1].limited)
    }

    @Test fun lineFieldsCaption() {
        val s = Bracketing.Shot(2, -1.0, targetBias = -0.5)
        assertEquals("bracket B1234ABCD: photo 2 of 3 at -1 EV, camera bias -0.50 [BRACKET]", Bracketing.shotLine("B1234ABCD", s, 3))
        val m = Bracketing.Shot(3, 2.0, duration = 0.004, iso = 200.0, limited = true)
        assertEquals("bracket B1: photo 3 of 5 at +2 EV, 1/250 s ISO 200 (limited by the camera's range) [BRACKET]", Bracketing.shotLine("B1", m, 5))
        assertEquals(mapOf("bracketId" to "B1", "bracketIndex" to 2, "bracketCount" to 3, "bracketEV" to "-1"), Bracketing.recordFields("B1", s, 3))
        assertEquals("Bracket 2 of 3, -1 EV", Bracketing.caption(s, 3))
        // bracketEV as the iPhone's record writes it (SetupRecord.number, 2 decimals).
        assertEquals(listOf("-0.67", "1", "0", "0.33", "-4"), listOf(-2.0 / 3, 1.0, 0.0, 1.0 / 3, -4.0).map(Bracketing::recordEV))
        assertTrue(Bracketing.newId().matches(Regex("B[0-9A-F]{8}")))
    }

    // ---- E3/E14: merge and focusShots (worktree-agent-a816bb968860087ff) ----

    @Test fun mergeSummaryAndClamp() {
        assertEquals("3 photos, 1 EV steps (0, -1, +1), merge on", BracketSettings(3, 3, true).summary)
        assertEquals("off (merge kept on)", BracketSettings(0, 3, true).summary)
        assertTrue(BracketSettings(3, 3, true).mergesExposures)
        assertFalse(BracketSettings(0, 3, true).mergesExposures)
        // merge false is "not set" (nil), as the iPhone's clamped.
        assertEquals(BracketSettings(3, 3), BracketSettings(3, 3, false).clamped())
    }

    @Test fun jsonAsTheIphones() {
        // Absent optional fields: off; only set fields are written (the iPhone's Codable).
        assertEquals(setOf("shots", "stepThirds"), BracketSettings(3, 3).toJson().keySet())
        val full = BracketSettings(0, 2, true, 9)
        val o = full.toJson()
        assertEquals(setOf("shots", "stepThirds", "merge", "focusShots"), o.keySet())
        assertEquals(full, BracketSettings.fromJson(org.json.JSONObject(o.toString())))
        assertEquals(BracketSettings(5, 6), BracketSettings.fromJson(org.json.JSONObject("""{"shots":5,"stepThirds":6}""")))
        // An iPhone's JSON with both set reads clamped: the focus bracket wins.
        assertEquals(BracketSettings(0, 3, null, 3), BracketSettings.fromJson(org.json.JSONObject("""{"shots":5,"stepThirds":3,"merge":false,"focusShots":3}""")))
        assertEquals(BracketSettings(), BracketSettings.fromJson(org.json.JSONObject("""{"merge":null,"focusShots":null}""")))
    }

    @Test fun remoteCommand() {
        // An older remote: no merge sent (the phone keeps its own), no focus.
        assertEquals(RemoteCommand.SetBracket(BracketSettings(3, 3), mergeSent = false),
            RemoteCommand.parse("""{"cmd":"bracket","shots":3,"stepThirds":3}"""))
        assertEquals(RemoteCommand.SetBracket(BracketSettings(0, 3, true, 5), mergeSent = true),
            RemoteCommand.parse("""{"cmd":"bracket","shots":0,"stepThirds":3,"merge":true,"focusShots":5}"""))
        assertEquals(RemoteCommand.SetBracket(BracketSettings(5, 3, false, null), mergeSent = true),
            RemoteCommand.parse("""{"cmd":"bracket","shots":5,"stepThirds":3,"merge":false,"focusShots":0}"""))
        val refused = try { RemoteCommand.parse("""{"cmd":"bracket","shots":0,"stepThirds":3,"focusShots":4}"""); null }
            catch (e: CommandError) { e.code }
        assertEquals("BAD_VALUE", refused)
    }

    @Test fun configurationsAndModes() {
        val base = CameraSettings()
        // Saved off: neither key stored (older saves compare equal); a configuration without them loads them off.
        val c = SetupsModel.configOf(base)
        assertFalse(c.containsKey(BracketSettings.MERGE_KEY)); assertFalse(c.containsKey(BracketSettings.FOCUS_KEY))
        assertEquals(emptyList<String>(), SetupsModel.changes(base, c))
        val on = base.copy(focusBracketShots = 5, bracketMerge = true)
        assertEquals(listOf(BracketSettings.MERGE_KEY, BracketSettings.FOCUS_KEY).sorted(), SetupsModel.changes(on, c))
        val loaded = SetupsModel.apply(c, on)
        assertEquals(BracketSettings(), loaded.bracket)
        val cOn = SetupsModel.configOf(on)
        assertEquals(5, cOn[BracketSettings.FOCUS_KEY]); assertEquals(true, cOn[BracketSettings.MERGE_KEY])
        assertEquals(emptyList<String>(), SetupsModel.changes(on, cOn))
        // A configuration with an exposure bracket loads it even while a focus bracket is on now.
        val exposure = SetupsModel.configOf(base.copy(bracketShots = 3))
        assertEquals(BracketSettings(3, 3), SetupsModel.apply(exposure, on).bracket)
    }
}
