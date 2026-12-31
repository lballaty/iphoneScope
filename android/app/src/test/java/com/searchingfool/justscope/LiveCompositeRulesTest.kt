// File: android/app/src/test/java/com/searchingfool/justscope/LiveCompositeRulesTest.kt
// Description: The live composite's rules (J18, Design/Live-Long-Exposure.md): refresh cadence (frames every 0.2 s for
//              10 s give 10 renders; every 3 s one per frame; nothing new, no render), the self-check tracker, preview
//              size, the label's time text, and the previews of the accumulators (mean of RunningMean, lighten of
//              RunningMax, sampled at 960 px). Same cases as the Mac's Tools/LiveComposite/LiveCompositeCheck.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a5c95f3297497ca6c, J18/E8)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LiveCompositeRulesTest {
    /**
     * Frames combined at [times] (s); as in the app, the refresh is decided when a frame has been combined: at most
     * once a second, and only with a new frame in.
     */
    private fun renders(times: List<Double>, kind: LiveCompositeRules.Kind = LiveCompositeRules.Kind.LONG_STACK): LiveCompositeRules.Tracker {
        val t = LiveCompositeRules.Tracker(kind)
        times.forEachIndexed { i, now ->
            t.combined(i + 1)
            if (t.due(now)) t.rendered(now, 5.0)
        }
        return t
    }

    @Test fun framesEveryFifthOfASecondForTenSecondsGiveTenRenders() {
        val t = renders((1..50).map { it * 0.2 })
        assertEquals(10, t.refreshes)
        assertTrue(t.cadencePass)
        assertTrue((t.shortestGap ?: 0.0) >= LiveCompositeRules.MIN_GAP_SECONDS)
    }

    @Test fun framesEveryThreeSecondsRenderOncePerFrame() {
        val t = renders(listOf(3.0, 6.0, 9.0, 12.0), LiveCompositeRules.Kind.STAR_TRAILS)
        assertEquals(4, t.refreshes)
        assertEquals(3.0, t.shortestGap!!, 0.02)
    }

    @Test fun nothingNewNoRender() {
        assertFalse(LiveCompositeRules.shouldRefresh(5.0, 1.0, 0))
        assertFalse(LiveCompositeRules.shouldRefresh(5.0, null, 0))
        assertTrue(LiveCompositeRules.shouldRefresh(0.0, null, 1))
        assertTrue(LiveCompositeRules.shouldRefresh(1.98, 1.0, 1))
        assertFalse(LiveCompositeRules.shouldRefresh(1.97, 1.0, 3))
        val t = renders(emptyList())
        assertEquals(0, t.refreshes)
        assertNull(t.shortestGap)
        assertTrue(t.cadencePass)
    }

    @Test fun trackerSelfCheckFailsOnTwoCloseRenders() {
        val t = LiveCompositeRules.Tracker(LiveCompositeRules.Kind.STACK)
        t.combined(1); t.rendered(0.0, 3.0); t.combined(2); t.rendered(0.5, 3.0)
        assertFalse(t.cadencePass)
        assertTrue(t.cadenceLine().contains("SELF-CHECK FAIL"))
        assertTrue(t.endLine(1.0).startsWith("[LIVE_COMPOSITE] end: Stack, 2 refreshes in 1.0 s, frames 2"))
    }

    @Test fun kindsAndBlends() {
        assertEquals(LiveCompositeRules.Blend.LIGHTEN, LiveCompositeRules.Kind.STAR_TRAILS.blend)
        listOf(LiveCompositeRules.Kind.LONG_EXPOSURE, LiveCompositeRules.Kind.STACK, LiveCompositeRules.Kind.LONG_STACK)
            .forEach { assertEquals(LiveCompositeRules.Blend.MEAN, it.blend) }
        assertEquals(listOf("longExposure", "stack", "longStack", "starTrails"), LiveCompositeRules.Kind.entries.map { it.key })
        assertEquals(LiveCompositeRules.Kind.LONG_STACK, LiveCompositeRules.Kind.ofKey("longStack"))
    }

    @Test fun previewSizeNeverEnlargedLongSide960() {
        assertEquals(960 to 720, LiveCompositeRules.previewSize(4000, 3000))
        assertEquals(720 to 960, LiveCompositeRules.previewSize(3024, 4032))
        assertEquals(640 to 480, LiveCompositeRules.previewSize(640, 480))
        assertEquals(1 to 1, LiveCompositeRules.previewSize(0, 0))
    }

    @Test fun timeText() {
        assertEquals("0:00", LiveCompositeRules.elapsedText(0.4))
        assertEquals("0:08", LiveCompositeRules.elapsedText(8.9))
        assertEquals("12:05", LiveCompositeRules.elapsedText(725.0))
        assertEquals("1:02:03", LiveCompositeRules.elapsedText(3723.0))
    }

    private fun grey(level: Int) = (0xFF shl 24) or (level shl 16) or (level shl 8) or level

    @Test fun previewOfRunningMeanIsTheMean() {
        val w = 2000; val h = 1500
        val m = RunningMean(w, h)
        val levels = listOf(40, 120, 200)
        levels.forEach { l -> m.add(IntArray(w * h) { grey(l) }) }
        val (pw, ph) = LiveCompositeRules.previewSize(w, h)
        assertEquals(960 to 720, pw to ph)
        val p = m.preview(pw, ph)
        // The mean in linear light, encoded back: as toArgb gives for the whole stack.
        val expected = m.toArgb()[0] and 255
        assertTrue(p.all { (it and 255) == expected })
        val linearMean = levels.map { LinearLight.fromLevel(it).toDouble() }.average()
        assertEquals(linearMean, LiveCompositeRules.meanLuma(p), 0.01)
        assertTrue(LiveCompositeRules.meanPass(LiveCompositeRules.meanLuma(p), m.meanLuma()))
    }

    @Test fun previewOfRunningMaxIsTheLighten() {
        val w = 1920; val h = 1440
        val m = RunningMax(w, h)
        // Two frames, each with a bright dot elsewhere on a dark sky: the lighten keeps both.
        val a = IntArray(w * h) { grey(10) }; val b = IntArray(w * h) { grey(20) }
        for (y in 100 until 120) for (x in 100 until 120) a[y * w + x] = grey(250)
        for (y in 1000 until 1020) for (x in 1500 until 1520) b[y * w + x] = grey(240)
        m.add(a); m.add(b)
        val p = m.preview(960, 720)
        assertEquals(20, p[0] and 255)
        assertEquals(250, p[55 * 960 + 55] and 255)
        assertEquals(240, p[505 * 960 + 755] and 255)
    }

    @Test fun longStackPreviewAtPreviewSize() {
        val s = LongStack()
        val w = 1200; val h = 900
        s.add(IntArray(w * h) { grey(60) }, w, h, 1)
        val (px, pw, ph) = s.preview()!!
        assertEquals(960 to 720, pw to ph)
        assertEquals(pw * ph, px.size)
        assertEquals(60, px[0] and 255)
    }

    @Test fun logLines() {
        assertEquals("[LIVE_COMPOSITE] start: Long exposure, blend mean, preview up to 960 px, refresh every 1.0 s",
            LiveCompositeRules.startLine(LiveCompositeRules.Kind.LONG_EXPOSURE))
        assertEquals("[LIVE_COMPOSITE] refresh 2: frames 5, elapsed 5.2 s, preview 960x720, render 12.3 ms, mean 0.1230, gap 1.00 s",
            LiveCompositeRules.refreshLine(2, 5, 5.2, 960, 720, 12.3, 0.123, 1.0))
        assertEquals("[LIVE_COMPOSITE] stop and keep asked (Star trails, frames 3, from camera)",
            LiveCompositeRules.stopLine(LiveCompositeRules.Kind.STAR_TRAILS, 3, "camera"))
    }
}
