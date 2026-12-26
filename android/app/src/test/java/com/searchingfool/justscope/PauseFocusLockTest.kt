// File: android/app/src/test/java/com/searchingfool/justscope/PauseFocusLockTest.kt
// Description: The focus lock over a camera pause (PauseFocusLock.kt): which locks are kept, the read-back tolerance
//              and the log lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PauseFocusLockTest {
    @Test fun onlyATapLockInAutoFocusIsKept() {
        assertEquals(0.42f, PauseFocusLock.remember(true, true, false, false, true, 0.42f))
        assertNull("not locked", PauseFocusLock.remember(false, true, false, false, true, 0.42f))
        assertNull("no tapped spot", PauseFocusLock.remember(true, false, false, false, true, 0.42f))
        assertNull("manual focus is kept by the settings", PauseFocusLock.remember(true, true, true, false, true, 0.42f))
        assertNull("the assistant holds the lens", PauseFocusLock.remember(true, true, false, true, true, 0.42f))
        assertNull("camera cannot hold a distance", PauseFocusLock.remember(true, true, false, false, false, 0.42f))
        assertNull("lens distance unknown", PauseFocusLock.remember(true, true, false, false, true, null))
        assertEquals("infinity is a distance too", 0f, PauseFocusLock.remember(true, true, false, false, true, 0f))
    }

    @Test fun readBackTolerance() {
        assertEquals(1.5f / 255f * 10f, PauseFocusLock.tolerance(10f), 1e-6f)
        assertEquals(0.01f, PauseFocusLock.tolerance(0.5f), 1e-6f)
        assertTrue(PauseFocusLock.reached(2f, 2.05f, 10f))
        assertFalse(PauseFocusLock.reached(2f, 2.1f, 10f))
        assertFalse(PauseFocusLock.reached(2f, null, 10f))
    }

    @Test fun logLines() {
        assertEquals("focus lock kept over the camera pause: 0.420 D", PauseFocusLock.keptLine(0.42f))
        assertEquals("focus lock put back after the camera pause: wanted 0.420 D, now 0.430 D", PauseFocusLock.putBackLine(0.42f, 0.43f, true))
        assertEquals("focus lock put back after the camera pause: wanted 0.420 D, now unknown – ERROR: not reached",
            PauseFocusLock.putBackLine(0.42f, null, false))
    }
}
