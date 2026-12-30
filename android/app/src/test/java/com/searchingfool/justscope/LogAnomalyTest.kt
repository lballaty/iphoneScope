// File: android/app/src/test/java/com/searchingfool/justscope/LogAnomalyTest.kt
// Description: The anomaly table (LogAnomaly.kt, feat/loglonger): each Android expectation fires on its event, ordinary
//              lines do not, the cooldown keeps a lasting condition to one hit, COUNT and FALL need their number within
//              their time (battery-fast: the iPhone 13's 75 % → 65 % in 10 min on 29 Dec fires, a normal drain does not),
//              and the battery line is logged on every 5 % step or charging, saver or thermal change only (BatteryLog).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/loglonger)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LogAnomalyTest {
    private fun ids(d: AnomalyDetector, t: Double, level: String, event: String, details: Map<String, Any?> = emptyMap()) =
        d.observe(AnomalyLine(t, level, event, details)).map { it.id }

    @Test fun eachExpectationFiresOnItsEvent() {
        val d = AnomalyDetector()
        assertEquals(listOf("error", "save-failed"), ids(d, 0.0, "ERROR", "error", mapOf("code" to "BURST_NOT_SAVED")))
        assertEquals(listOf("thermal"), ids(d, 1.0, "INFO", "battery.heat", mapOf("thermalStatus" to 3)))
        assertEquals(listOf("camera-failed"), ids(d, 2.0, "WARN", "camera.disconnected"))
        assertEquals(listOf("self-check"), ids(d, 3.0, "ERROR", "layout.self_check", mapOf("result" to "FAILED")))
        assertEquals(listOf("user-report"), ids(d, 4.0, "INFO", "diagnostics.note_screen", mapOf("action" to "shown")))
        assertEquals(listOf("user-report"), ids(d, 5.0, "INFO", "feedback.screen", mapOf("action" to "shown")))
        assertEquals(listOf("live-picture-slow"), ids(d, 6.0, "WARN", "picture.slow"))
    }

    @Test fun ordinaryLinesDoNotFire() {
        val d = AnomalyDetector()
        val quiet = listOf(
            AnomalyLine(0.0, "INFO", "photo.saved", mapOf("bytes" to 3_000_000)),
            AnomalyLine(1.0, "INFO", "battery.heat", mapOf("thermalStatus" to 2)),
            AnomalyLine(2.0, "INFO", "scope_mode.self_check", mapOf("result" to "PASS")),
            AnomalyLine(3.0, "INFO", "diagnostics.note_screen", mapOf("action" to "cancelled")),
            AnomalyLine(4.0, "INFO", "remote.disconnect", mapOf("by" to "browser")),
            AnomalyLine(5.0, "WARN", "menu.page_fits", mapOf("result" to "PASS")),
            AnomalyLine(6.0, "ERROR", "logs.kept_failed"),
            AnomalyLine(7.0, "INFO", "device.battery", mapOf("percent" to 80, "charging" to false, "thermal" to 0)),
        )
        for (l in quiet) assertTrue("${l.event} fired", d.observe(l).isEmpty())
    }

    @Test fun cooldownKeepsALastingConditionToOneHit() {
        val d = AnomalyDetector()
        assertEquals(listOf("live-picture-slow"), ids(d, 0.0, "WARN", "picture.slow"))
        assertTrue(ids(d, 600.0, "WARN", "picture.slow").isEmpty())
        assertEquals(listOf("live-picture-slow"), ids(d, 1801.0, "WARN", "picture.slow"))
        // Save failures every time (cooldown 0).
        assertEquals(listOf("save-failed"), ids(d, 0.0, "WARN", "video.record_failed"))
        assertEquals(listOf("save-failed"), ids(d, 1.0, "WARN", "video.record_failed"))
    }

    @Test fun linkDropsNeedThreeWithinTenMinutes() {
        val d = AnomalyDetector()
        assertTrue(ids(d, 0.0, "INFO", "remote.connection_ended").isEmpty())
        assertTrue(ids(d, 400.0, "INFO", "remote.connection_ended").isEmpty())
        assertTrue("the first is over 10 min old", ids(d, 700.0, "INFO", "remote.connection_ended").isEmpty())
        assertEquals(listOf("link-drops"), ids(d, 800.0, "INFO", "remote.connection_ended"))
    }

    @Test fun batteryFallingFast() {
        fun b(p: Int, charging: Boolean = false) = mapOf("percent" to p, "charging" to charging, "thermal" to 0)
        // 29 Dec, iPhone 13 in the cold: 75 % at 14:08, 70 % at 14:14, 65 % at 14:18.
        val d = AnomalyDetector()
        assertTrue(ids(d, 0.0, "INFO", "device.battery", b(75)).isEmpty())
        assertTrue(ids(d, 369.0, "INFO", "device.battery", b(70)).isEmpty())
        val hit = d.observe(AnomalyLine(612.0, "INFO", "device.battery", b(65)))
        assertEquals(listOf("battery-fast"), hit.map { it.id })
        assertTrue(hit[0].evidence, hit[0].evidence.startsWith("75 % to 65 % in 10 min"))
        // A normal drain: 5 % every 12 min.
        val n = AnomalyDetector()
        for (i in 0..6) assertTrue(ids(n, i * 720.0, "INFO", "device.battery", b(80 - 5 * i)).isEmpty())
        // Charging lines never count.
        val c = AnomalyDetector()
        assertTrue(ids(c, 0.0, "INFO", "device.battery", b(90, true)).isEmpty())
        assertTrue(ids(c, 60.0, "INFO", "device.battery", b(75)).isEmpty())
    }

    @Test fun batteryLineOnlyOnStepsAndChanges() {
        val s = BatteryLog.State(75, false, false, 0)
        assertTrue(BatteryLog.shouldLog(null, s))
        assertFalse(BatteryLog.shouldLog(s, s.copy(percent = 74 + 1)))
        assertFalse(BatteryLog.shouldLog(s, s.copy(percent = 79)))
        assertTrue(BatteryLog.shouldLog(s, s.copy(percent = 74)))
        assertTrue(BatteryLog.shouldLog(s, s.copy(charging = true)))
        assertTrue(BatteryLog.shouldLog(s, s.copy(powerSave = true)))
        assertTrue(BatteryLog.shouldLog(s, s.copy(thermal = 2)))
        assertEquals("device: battery 75%, on battery; battery saver off, thermal none", BatteryLog.line(s))
    }
}
