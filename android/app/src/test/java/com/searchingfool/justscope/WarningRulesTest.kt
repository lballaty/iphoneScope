// File: android/app/src/test/java/com/searchingfool/justscope/WarningRulesTest.kt
// Description: Unit tests for the phone-warning thresholds (same as the iPhone app): battery 30 % / 10 % and
//              silent while charging, storage 2 GB / 500 MB, heat at Android's moderate / severe thermal status.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Test

class WarningRulesTest {
    @Test fun battery() {
        assertEquals(WarnLevel.NONE, WarningRules.battery(30, false))
        assertEquals(WarnLevel.AMBER, WarningRules.battery(29, false))
        assertEquals(WarnLevel.RED, WarningRules.battery(9, false))
        assertEquals(WarnLevel.NONE, WarningRules.battery(5, true))
        assertEquals(WarnLevel.NONE, WarningRules.battery(-1, false))
    }

    @Test fun storage() {
        assertEquals(WarnLevel.NONE, WarningRules.storage(3_000_000_000))
        assertEquals(WarnLevel.AMBER, WarningRules.storage(1_999_999_999))
        assertEquals(WarnLevel.RED, WarningRules.storage(499_999_999))
    }

    @Test fun heat() {
        assertEquals(WarnLevel.NONE, WarningRules.heat(1))   // light
        assertEquals(WarnLevel.AMBER, WarningRules.heat(2))  // moderate
        assertEquals(WarnLevel.RED, WarningRules.heat(3))    // severe
        assertEquals(WarnLevel.RED, WarningRules.heat(6))    // shutdown
    }
}
