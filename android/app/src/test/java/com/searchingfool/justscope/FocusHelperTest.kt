// File: android/app/src/test/java/com/searchingfool/justscope/FocusHelperTest.kt
// Description: Unit tests for the scope focus helper on scripted sharpness sequences: rising -> "keep turning",
//              past the peak -> "turn back", back at the peak -> "stop here", steady at the best -> "stop here",
//              turning the wrong way from the start -> "turn the other way", a change of light restarts, and
//              shimmer (seeded random noise and single spikes) gives no direction hints. Also the bar, the click
//              and haptic cue (once, on reaching the best), and the pulse waveform's length.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.util.Random

class FocusHelperTest {
    /** Feeds [scores] with a little seeded shimmer (±[noise], relative); returns every reading. */
    private fun feed(t: FocusHelperTracker, scores: List<Double>, noise: Double = 0.01, seed: Long = 7, brightness: Double? = 0.5) =
        Random(seed).let { r -> scores.map { t.add(it * (1 + noise * (2 * r.nextDouble() - 1)), brightness = brightness) } }

    private fun ramp(from: Double, factor: Double, n: Int) = List(n) { from * Math.pow(factor, it.toDouble()) }

    @Test fun risingSaysKeepTurning() {
        val t = FocusHelperTracker()
        val out = feed(t, ramp(10.0, 1.03, 20))
        assertEquals(FocusHint.STARTING, out[2].hint)
        assertEquals(FocusHint.SHARPER, out.last().hint)
        assertEquals(1.0, out.last().level, 1e-9)
        assertTrue("a best held while rising", t.best > 10)
    }

    @Test fun pastPeakSaysTurnBackThenStopHere() {
        val t = FocusHelperTracker()
        val up = ramp(10.0, 1.04, 30)
        val peak = up.last()
        val down = ramp(peak / 1.04, 1 / 1.04, 10)
        val outDown = feed(t, up + down).drop(up.size)
        assertTrue("past the best: ${outDown.map { it.hint }}", outDown.any { it.hint == FocusHint.PAST_BEST })
        assertEquals(FocusHint.PAST_BEST, outDown.last().hint)
        assertTrue("level fell", outDown.last().level < 0.8)
        // Turn back up to the peak: the helper says stop.
        val back = ramp(down.last() * 1.04, 1.04, 10)
        val outBack = feed(t, back, seed = 8)
        assertTrue("back at the best: ${outBack.map { it.hint }}", outBack.any { it.hint == FocusHint.AT_BEST })
    }

    @Test fun steadyAtBestSaysStopHere() {
        val t = FocusHelperTracker()
        val out = feed(t, List(20) { 12.0 }, noise = 0.005)
        assertEquals(FocusHint.AT_BEST, out.last().hint)
        assertTrue(t.best > 11.5 && t.best < 12.5)
    }

    @Test fun wrongWayFromStartSaysTurnOtherWay() {
        val t = FocusHelperTracker()
        val out = feed(t, List(8) { 10.0 } + ramp(9.6, 0.96, 10))
        assertEquals(FocusHint.WORSE, out.last().hint)
        assertTrue("never 'past best' without having climbed", out.none { it.hint == FocusHint.PAST_BEST })
    }

    @Test fun lightChangeRestarts() {
        val t = FocusHelperTracker()
        feed(t, List(12) { 10.0 }, brightness = 0.5)
        assertTrue(t.best > 0)
        val r = t.add(10.0, brightness = 0.6)  // +20 % light
        assertNotNull(t.restartedForLight)
        assertEquals(0.5, t.restartedForLight!!.first, 1e-9)
        assertEquals(0.0, r.best, 0.0)
        assertEquals(FocusHint.STARTING, r.hint)
        assertEquals(13, t.readings)
        // A small light change (10 %) does not restart.
        t.add(10.0, brightness = 0.65)
        assertNull(t.restartedForLight)
    }

    @Test fun lonelySpikesAndNoiseGiveNoDirectionHints() {
        // A still knob: ±1.5 % noise on every reading and a single lucky (x1.6) or bad (x0.6) frame every 9th.
        // (Sustained shimmer of ±5 % on every reading does produce direction hints, on the iPhone too: the trend
        // test reads the medians' drift as a trend. Not part of this port's contract; see the port notes.)
        for (seed in 1L..10L) {
            val t = FocusHelperTracker()
            val r = Random(seed)
            val hints = List(80) { i ->
                val spike = if (i % 9 == 4) (if (r.nextBoolean()) 1.6 else 0.6) else 1.0
                t.add(10.0 * spike * (1 + 0.015 * (2 * r.nextDouble() - 1)), brightness = 0.5).hint
            }
            val bad = hints.filter { it == FocusHint.SHARPER || it == FocusHint.WORSE || it == FocusHint.PAST_BEST }
            assertTrue("seed $seed: false hints $bad", bad.isEmpty())
            assertTrue("seed $seed: a lucky frame did not set the best (${t.best})", t.best < 10.4)
            assertEquals(FocusHint.AT_BEST, hints.last())
        }
    }

    @Test fun resetStartsAgain() {
        val t = FocusHelperTracker()
        feed(t, List(12) { 10.0 })
        t.reset()
        assertEquals(0.0, t.best, 0.0)
        assertEquals(0, t.readings)
        assertEquals(FocusHint.STARTING, t.hint)
    }

    @Test fun numbersText() {
        assertEquals("Focus 4.2 · best 45 · star 3.1 px", FocusHelperReading(4.2, 45.0, 0.1, FocusHint.STARTING, 3.14).numbers)
        assertEquals("Focus 42", FocusHelperReading(42.0, 0.0, 1.0, FocusHint.STARTING).numbers)
    }

    @Test fun barAndCues() {
        val bar = FocusFeedback.bar(FocusHelperReading(10.0, 10.0, 1.0, FocusHint.AT_BEST))
        assertEquals(1 / 1.15, bar.fill, 1e-9)
        assertEquals(1 / 1.15, bar.bestMark!!, 1e-9)
        assertNull(FocusFeedback.bar(FocusHelperReading(5.0, 0.0, 1.0, FocusHint.STARTING)).bestMark)

        val f = FocusFeedback()
        val rising = FocusHelperReading(8.0, 10.0, 0.8, FocusHint.SHARPER)
        val atBest = FocusHelperReading(10.0, 10.0, 1.0, FocusHint.AT_BEST)
        val c1 = f.update(rising, sound = true, haptic = true)
        assertEquals(240 + 720 * 0.8, c1.toneHz!!, 1e-9)
        assertFalse(c1.click || c1.haptic)
        val c2 = f.update(atBest, sound = true, haptic = true)
        assertTrue("click and tap on reaching the best", c2.click && c2.haptic)
        val c3 = f.update(atBest, sound = true, haptic = true)
        assertFalse("only once", c3.click || c3.haptic)
        assertNull("sound off: no tone", f.update(rising, sound = false, haptic = true).toneHz)
        assertNull(f.update(null, sound = true, haptic = true).toneHz)

        val pulse = FocusFeedback.pulseSamples(500.0, click = true)
        assertEquals(3840, pulse.size)
        assertEquals(0f, pulse[0], 1e-6f)
        assertTrue(pulse.all { it in -0.31f..0.31f })
    }
}
