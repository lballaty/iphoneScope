// File: android/app/src/test/java/com/searchingfool/justscope/RepeatRunTest.kt
// Description: Unit tests for Repeat: shots fall on a fixed grid from the start, a busy (long) shot delays the
//              next rather than skipping it, each stop condition ends the run, and a plan with no limit gets one.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Test

class RepeatRunTest {
    private val plan = RepeatPlan(everySeconds = 10, stopAfterShots = 3)

    @Test fun firstShotImmediatelyThenOnGrid() {
        assertEquals(RepeatStep.ShootNow, RepeatRules.decide(plan, 0, 0, 0, 80, false))
        assertEquals(RepeatStep.Wait(7000), RepeatRules.decide(plan, 0, 3000, 1, 80, false))
        assertEquals(RepeatStep.ShootNow, RepeatRules.decide(plan, 0, 10_000, 1, 80, false))
        assertEquals(8L, RepeatRules.secondsToNext(plan, 0, 12_500, 2))
    }

    @Test fun longShotDelaysNotSkips() {
        assertEquals(RepeatStep.Wait(200), RepeatRules.decide(plan, 0, 25_000, 2, 80, busy = true))
        assertEquals(RepeatStep.ShootNow, RepeatRules.decide(plan, 0, 25_000, 2, 80, busy = false))
    }

    @Test fun stops() {
        assertEquals(RepeatStep.Stop(RepeatStop.SHOTS), RepeatRules.decide(plan, 0, 30_000, 3, 80, false))
        val timed = RepeatPlan(everySeconds = 5, stopAfterShots = 0, stopAfterMinutes = 1)
        assertEquals(RepeatStep.Stop(RepeatStop.TIME), RepeatRules.decide(timed, 0, 60_000, 5, 80, false))
        val battery = RepeatPlan(stopAtBattery = 20)
        assertEquals(RepeatStep.Stop(RepeatStop.BATTERY), RepeatRules.decide(battery, 0, 0, 0, 19, false))
        assertEquals(RepeatStep.ShootNow, RepeatRules.decide(battery, 0, 0, 0, -1, false))
    }

    @Test fun alwaysHasALimit() {
        assertEquals(30, RepeatPlan(stopAfterShots = 0, stopAfterMinutes = 0).normalised().stopAfterShots)
    }
}
