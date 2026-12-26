// File: android/app/src/test/java/com/searchingfool/justscope/DriftArrowTest.kt
// Description: The drift arrow's rules (DriftArrow.kt): the iPhone's Tools/AstroMeasurements/DriftArrowCheck ported
//              (Design/Night-and-Astro.md section 8). Synthetic drift fed 10 checks a second through the real
//              PictureDrift, the tracker asked once a second: direction and compass words, time to leave (rectangle,
//              image circle against a step-by-step walk, rounding, badge words), a steady drift with tremor, a fast
//              drift, a breeze with no drift never shows an arrow, slow sway, drift in a breeze, still / too slow /
//              show-hide margin, one odd reading, reversal, bump restarting the countdown, no detail, time running out,
//              log lines, loupe lift and the wire names. The noisy cases use the Swift check's own seeded generator
//              (same LCG, same seeds), so the runs are deterministic and match the Mac's.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

import com.searchingfool.justscope.DriftArrow.Compass
import com.searchingfool.justscope.DriftArrow.Field
import com.searchingfool.justscope.DriftArrow.Hidden
import com.searchingfool.justscope.DriftArrow.Label
import com.searchingfool.justscope.DriftArrow.Status
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.json.JSONObject
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

class DriftArrowTest {
    /** The Swift check's small repeatable random numbers (64-bit LCG, wrapping), so the seeds give the same runs. */
    private class Rng(private var state: Long) {
        fun next(): Double {
            state = state * 6364136223846793005L + 1442695040888963407L
            return (state ushr 11).toDouble() / (1L shl 53).toDouble()
        }

        fun gaussian(): Double {
            val u = max(next(), 1e-12)
            val v = next()
            return sqrt(-2 * ln(u)) * cos(2 * PI * v)
        }
    }

    private class Part(val f: Double, val a: Double, var px: Double, var py: Double)

    private fun parts(g: Rng): List<Part> = (0 until 3).map {
        val f = 1 + 3 * g.next()
        val a = 20 + 60 * g.next()
        val px = 2 * PI * g.next()
        val py = 2 * PI * g.next()
        Part(f, a, px, py)
    }

    /** The iPhone 12's upright photo: 3024 x 4032. */
    private val photo = Field(3024.0, 4032.0, null)

    private fun near(a: Double?, b: Double, tol: Double = 0.01): Boolean = a != null && abs(a - b) <= tol

    /** Feeds `seconds` of checks at 10 a second through a real PictureDrift; asks the tracker once a second. */
    private fun feed(
        seconds: Int,
        field: Field = photo,
        jumpAt: Set<Int> = emptySet(),
        noDetailAt: Set<Int> = emptySet(),
        tracker: DriftArrowTracker = DriftArrowTracker(),
        velocity: (Double) -> Pair<Double, Double>,
    ): List<Status> {
        val drift = PictureDrift()
        val out = ArrayList<Status>()
        for (i in 0 until seconds * 10) {
            val t = i.toDouble() / 10
            val (vx, vy) = velocity(t)
            val second = t.toInt()
            val jumped = second in jumpAt && i % 10 == 0
            val tiles = if (second in noDetailAt) 2 else 16
            val measurable = jumped || tiles >= 4
            val zero = jumped || tiles < 4
            drift.add(t, if (zero) 0f else vx.toFloat(), if (zero) 0f else vy.toFloat(), measurable, jumped)
            if (i % 10 == 9) out.add(tracker.update(drift.reading(), t, field))
        }
        return out
    }

    // MARK: Direction

    @Test fun direction() {
        val cases = listOf(
            Triple(1f to 0f, 0, "right"), Triple(0f to 1f, 90, "down"), Triple(-1f to 0f, 180, "left"),
            Triple(0f to -1f, 270, "up"), Triple(1f to -1f, 315, "up-right"), Triple(3f to 1f, 20, "18.4° rounds to 20"),
            Triple(-2f to -2f, 225, "up-left"),
        )
        for ((v, want, name) in cases) assertEquals("direction $name", want, DriftArrow.degrees(v.first, v.second))
        assertEquals("359° rounds to 0, never 360", 0, DriftArrow.degrees(1f, -0.01f))
    }

    @Test fun compassWords() {
        val cases = listOf(
            0 to Compass.right, 45 to Compass.downRight, 90 to Compass.down, 135 to Compass.downLeft,
            180 to Compass.left, 225 to Compass.upLeft, 270 to Compass.up, 315 to Compass.upRight,
            350 to Compass.right, 20 to Compass.right, 25 to Compass.downRight,
        )
        for ((d, c) in cases) assertEquals("compass $d°", c, DriftArrow.compass(d))
        assertEquals(20.0, DriftArrow.turn(350.0, 10.0), 1e-9)
        assertEquals(180.0, DriftArrow.turn(90.0, -90.0), 1e-9)
    }

    // MARK: Time to leave

    @Test fun rectangleTimeToLeave() {
        assertTrue("12 px/s right: 126 s", near(DriftArrow.secondsToLeave(12f, 0f, photo), 126.0))
        assertTrue("20 px/s up: 100.8 s", near(DriftArrow.secondsToLeave(0f, -20f, photo), 100.8))
        assertTrue("diagonal: nearer edge, 189 s", near(DriftArrow.secondsToLeave(8f, -6f, photo), 189.0))
        assertNull("no movement, no time", DriftArrow.secondsToLeave(0f, 0f, photo))
    }

    /** Step-by-step: when does a point leaving the centre at (vx, vy) leave the rectangle or the circle? */
    private fun walk(vx: Double, vy: Double, f: Field): Double {
        var t = 0.0
        while (t < 100_000) {
            val x = f.width / 2 + vx * t
            val y = f.height / 2 + vy * t
            if (x < 0 || x > f.width || y < 0 || y > f.height) return t
            val c = f.circle
            if (c != null) {
                val dx = x - c.centreX * f.width
                val dy = y - c.centreY * f.height
                if (sqrt(dx * dx + dy * dy) > c.radius * f.height) return t
            }
            t += 0.01
        }
        return t
    }

    @Test fun eyepieceCircleAgainstTheWalk() {
        val ringed = Field(3024.0, 4032.0, DriftArrow.Circle(0.5, 0.5, 0.3))
        assertTrue("circle inside the frame: 120.96 s", near(DriftArrow.secondsToLeave(10f, 0f, ringed), 120.96))
        val offRing = Field(3024.0, 4032.0, DriftArrow.Circle(0.6, 0.45, 0.32))
        for ((vx, vy) in listOf(10.0 to 0.0, -7.0 to 5.0, 0.0 to -9.0, 3.0 to 11.0, -12.0 to -4.0)) {
            val got = DriftArrow.secondsToLeave(vx.toFloat(), vy.toFloat(), offRing) ?: -1.0
            val want = walk(vx, vy, offRing)
            assertTrue("off-centre circle ($vx, $vy): $got s against the walk's $want s", abs(got - want) <= 0.02)
        }
        val bigRing = Field(3024.0, 4032.0, DriftArrow.Circle(0.5, 0.5, 0.9))
        assertTrue("circle larger than the frame", near(DriftArrow.secondsToLeave(12f, 0f, bigRing), 126.0))
        val farRing = Field(3024.0, 4032.0, DriftArrow.Circle(0.1, 0.1, 0.05))
        assertTrue("centre outside the circle", near(DriftArrow.secondsToLeave(12f, 0f, farRing), 126.0))
    }

    @Test fun shownTimeAndLabel() {
        val cases = listOf(-3.0 to 0, 0.0 to 0, 0.3 to 1, 37.2 to 38, 119.0 to 119, 119.5 to 120, 150.0 to 180, 1799.0 to 1800)
        for ((t, want) in cases) assertEquals("shown time for $t s", want, DriftArrow.rounded(t))
        assertEquals(Label.Recentre, DriftArrow.label(0))
        assertEquals(Label.Seconds(38), DriftArrow.label(38))
        assertEquals(Label.Seconds(119), DriftArrow.label(119))
        assertEquals(Label.Minutes(2), DriftArrow.label(120))
        assertEquals(Label.Minutes(30), DriftArrow.label(1800))
    }

    // MARK: Through the meter's drift average

    @Test fun steadyDriftWithTremor() {
        val rng = Rng(7)
        val steady = feed(60) { t ->
            val x = 8 + 30 * sin(2 * PI * 1.7 * t) + 3 * rng.gaussian()
            val y = -6 + 30 * cos(2 * PI * 1.7 * t) + 3 * rng.gaussian()
            x to y
        }
        val firstShown = steady.indexOfFirst { it.reading != null }.let { if (it < 0) 99 else it }
        assertTrue("shows within 15 s (first at $firstShown s)", firstShown < 15)
        assertTrue("stays shown from 16 s on", steady.drop(16).all { it.reading != null })
        val r15 = steady[15].reading
        val r40 = steady[40].reading
        assertNotNull("reading at 15 s", r15)
        assertNotNull("reading at 40 s", r40)
        if (r15 == null || r40 == null) return
        assertTrue("points up and right (${r15.degrees}°)", DriftArrow.turn(r15.degrees.toDouble(), 323.13) <= 10)
        assertEquals(Compass.upRight, DriftArrow.compass(r40.degrees))
        assertTrue("at 16 s about 173 s (${r15.leavesIn})", abs(r15.leavesIn - 173) <= 30)
        assertTrue(
            "counts down (${r15.leavesIn} → ${r40.leavesIn})",
            r40.leavesIn < r15.leavesIn && abs(r40.leavesIn - 148) <= 30
        )
    }

    @Test fun fastDriftLeft() {
        val fast = feed(30) { t -> (-25 + 20 * sin(2 * PI * 2.3 * t)) to (15 * cos(2 * PI * 2.3 * t)) }
        val a = fast[15].reading
        val b = fast[25].reading
        assertNotNull("reading at 15 s", a)
        assertNotNull("reading at 25 s", b)
        if (a == null || b == null) return
        assertEquals(180, a.degrees)
        assertTrue("about 44 s left at 16 s (${a.leavesIn})", abs(a.leavesIn - 44) <= 3)
        assertTrue("10 s later 10 s less (${a.leavesIn} → ${b.leavesIn})", abs((a.leavesIn - b.leavesIn) - 10) <= 2)
        assertEquals(Label.Seconds(a.leavesIn), DriftArrow.label(a.leavesIn))
    }

    @Test fun breezeWithoutDriftNeverShowsAnArrow() {
        for ((name, wander, limit) in listOf(Triple("wandering phase", 1.5, 0.0), Triple("pure tones", 0.0, 0.0))) {
            var shownSeconds = 0
            var total = 0
            for (seed in 1..5) {
                val g = Rng((seed * 101).toLong())
                val ps = parts(g)
                val st = feed(300) { t ->
                    var vx = 20 * g.gaussian()
                    var vy = 20 * g.gaussian()
                    for (p in ps) {
                        p.px += wander * 0.316 * g.gaussian()
                        p.py += wander * 0.316 * g.gaussian()
                        vx += p.a * sin(2 * PI * p.f * t + p.px)
                        vy += p.a * sin(2 * PI * p.f * t + p.py)
                    }
                    vx to vy
                }
                shownSeconds += st.count { it.reading != null }
                total += st.size
            }
            assertTrue(
                "breeze, no drift, $name: an arrow $shownSeconds of $total s (limit ${(limit * 100).toInt()} %)",
                shownSeconds.toDouble() <= limit * total
            )
        }
    }

    @Test fun meterScatter() {
        val meter = PictureDrift()
        for (i in 0 until 50) {
            val t = i.toDouble() / 10
            val vx = 10 + 30 * sin(2 * PI * 2 * t)
            meter.add(t, vx.toFloat(), 0f, true, false)
        }
        val s = meter.reading()
        assertNotNull("a reading", s)
        if (s == null) return
        assertTrue("scatter ${s.spread} (21.2 true)", abs(s.spread - 21.2f) < 1.5f)
        assertTrue("mean ${s.x} (10 true)", abs(s.x - 10f) < 1f)
    }

    @Test fun driftInBreeze() {
        for ((speed, wantShown) in listOf(30.0 to true, 6.0 to false)) {
            val g = Rng(909)
            val ps = parts(g)
            val st = feed(60) { t ->
                var vx = speed + 20 * g.gaussian()
                var vy = 20 * g.gaussian()
                for (p in ps) {
                    p.px += 0.5 * g.gaussian()
                    p.py += 0.5 * g.gaussian()
                    vx += p.a * sin(2 * PI * p.f * t + p.px)
                    vy += p.a * sin(2 * PI * p.f * t + p.py)
                }
                vx to vy
            }
            val after = st.drop(20)
            val shownShare = after.count { it.reading != null }.toDouble() / (st.size - 20)
            if (wantShown) {
                assertTrue("breeze with a $speed px/s drift: shown ${shownShare * 100} % (at least 70 %)", shownShare >= 0.7)
                val r50 = st[50].reading
                assertTrue(
                    "breeze with a $speed px/s drift: pointing right (${st[50]})",
                    r50 != null && DriftArrow.turn(r50.degrees.toDouble(), 0.0) <= 15
                )
            } else {
                val trembling = after.any { it is Status.HiddenStatus && it.why is Hidden.Trembling }
                assertTrue(
                    "breeze with a $speed px/s drift: hidden (shown ${shownShare * 100} %), reason trembling",
                    shownShare == 0.0 && trembling
                )
            }
        }
    }

    @Test fun slowSwayNeverShowsAnArrow() {
        val sway = feed(120) { t -> (60 * sin(2 * PI * 0.4 * t)) to (40 * sin(2 * PI * 0.4 * t + 1)) }
        assertEquals("slow sway, no drift", 0, sway.count { it.reading != null })
    }

    @Test fun stillSlowAndMargin() {
        val still = feed(20) { t -> (1.2 + 10 * sin(2 * PI * 3 * t)) to -0.3 }
        assertTrue("still: never an arrow", still.all { it.reading == null })
        assertTrue("still: the reason (${still[15]})", (still[15] as? Status.HiddenStatus)?.why is Hidden.Still)

        val slow = feed(20, field = Field(12000.0, 16000.0, null)) { 3.0 to 0.0 }
        val why = (slow[15] as? Status.HiddenStatus)?.why
        assertTrue("too slow: hidden as slow (${slow[15]})", why is Hidden.Slow && abs(why.seconds - 2000) <= 2)

        val wide = Field(16000.0, 20000.0, null)
        val margin = feed(60, field = wide) { t ->
            (if (t < 20) 8000.0 / 1500.0 else if (t < 40) 8000.0 / 2000.0 else 8000.0 / 2600.0) to 0.0
        }
        assertNotNull("margin: shown at 1500 s (${margin[15]})", margin[15].reading)
        assertNotNull("margin: still shown at 2000 s (${margin[35]})", margin[35].reading)
        assertTrue("margin: hidden at 2600 s (${margin[57]})", (margin[57] as? Status.HiddenStatus)?.why is Hidden.Slow)
    }

    @Test fun oneOddReadingDoesNotHideTwoDo() {
        val tracker = DriftArrowTracker()
        var now = 0.0
        var last: Status = Status.HiddenStatus(Hidden.NotMeasured)
        repeat(14) {
            now += 1
            last = tracker.update(PictureDrift.Reading(10f, 0f, minOf(now + 2, 5.0), 30), now, photo)
        }
        assertEquals("shown after 14 s ($last)", 0, last.reading?.degrees)
        now += 1
        val odd = tracker.update(PictureDrift.Reading(-10f, 0f, 5.0, 50), now, photo)
        assertEquals("one odd reading: still shown as before ($odd)", 0, odd.reading?.degrees)
        now += 1
        val odd2 = tracker.update(PictureDrift.Reading(-10f, 0f, 5.0, 50), now, photo)
        assertTrue("two odd readings: hidden, unsteady ($odd2)", (odd2 as? Status.HiddenStatus)?.why is Hidden.Unsteady)
    }

    @Test fun reversal() {
        val rev = feed(50) { t -> (if (t < 20) 12.0 else -12.0) to 0.0 }
        assertEquals("right before (${rev[18]})", 0, rev[18].reading?.degrees)
        assertTrue("hidden while the readings disagree", rev.subList(20, 31).any { it.reading == null })
        assertEquals("left after (${rev[45]})", 180, rev[45].reading?.degrees)
    }

    @Test fun bumpRestartsTheCountdown() {
        val bumped = feed(55, jumpAt = setOf(30)) { 25.0 to 0.0 }
        assertEquals("bump: hidden, not measured", Status.HiddenStatus(Hidden.NotMeasured), bumped[30])
        val before = bumped[28].reading
        val after = bumped[50].reading
        assertTrue("bump: readings before and after (${bumped[28]} / ${bumped[50]})", before != null && after != null)
        if (before == null || after == null) return
        assertTrue(
            "bump: countdown starts again (${before.leavesIn} s at 29 s, ${after.leavesIn} s at 51 s)",
            after.leavesIn > before.leavesIn + 5
        )
    }

    @Test fun noDetail() {
        val cloud = feed(40, noDetailAt = setOf(20, 21)) { 25.0 to 0.0 }
        assertNull("hidden while the picture has no detail (${cloud[21]})", cloud[21].reading)
        assertNotNull("back afterwards (${cloud[38]})", cloud[38].reading)
    }

    @Test fun timeRunningOut() {
        val runOut = feed(50) { 40.0 to 0.0 }
        assertTrue("counts down to under 30 s (${runOut[14]})", (runOut[14].reading?.leavesIn ?: 99) < 30)
        assertEquals("re-centre at 45 s (${runOut[45]})", Label.Recentre, runOut[45].reading?.let { DriftArrow.label(it.leavesIn) })
    }

    // MARK: Log lines

    @Test fun logLines() {
        val log = DriftArrowLog()
        val shown = Status.Shown(DriftArrowReading(325, 120), 10f, 189.0, 10.0)
        val l0 = log.line(Status.HiddenStatus(Hidden.NotMeasured), 0.0)
        assertTrue("first hidden line: $l0", l0?.startsWith("drift arrow: hidden – not measured") == true)
        assertNull("same reason again, no line", log.line(Status.HiddenStatus(Hidden.NotMeasured), 1.0))
        val l1 = log.line(Status.HiddenStatus(Hidden.Confirming(10f)), 2.0)
        assertTrue("new reason, a line: $l1", l1?.contains("confirming") == true)
        val l2 = log.line(shown, 3.0)
        assertTrue(
            "shown line: $l2",
            l2 != null && l2.contains("shown, heading 325° (upRight), 10.0 photo px/s") && l2.contains("leaves view in 120 s")
        )
        assertNull("no reading line within 10 s", log.line(shown, 8.0))
        val l3 = log.line(shown, 13.5)
        assertTrue("a reading line after 10 s: $l3", l3?.startsWith("drift arrow: reading: heading 325°") == true)
        val l4 = log.line(Status.HiddenStatus(Hidden.Unsteady(170, 1f)), 14.0)
        assertTrue("hidden again says why: $l4", l4?.contains("direction not steady (turned 170°") == true)
        val l5 = log.line(Status.Shown(DriftArrowReading(0, 0), 40f, 37.8, 45.0), 15.0)
        assertTrue("run-out says re-centre: $l5", l5?.contains("re-centre") == true)
    }

    // MARK: Place with the loupe on, and the wire

    @Test fun loupeLift() {
        assertEquals(78.0, DriftArrow.loupeLift(36.0), 1e-9)
        assertEquals(104.67, DriftArrow.loupeLift(56.0), 0.01)
        assertEquals(72.0, DriftArrow.loupeLift(10.0), 1e-9)
    }

    @Test fun wireNames() {
        val text = DriftArrowReading(325, 38).toJson().toString()
        assertTrue("keys degrees and leavesIn: $text", text.contains("\"degrees\":325") && text.contains("\"leavesIn\":38"))
        assertEquals(DriftArrowReading(325, 38), DriftArrowReading.fromJson(JSONObject(text)))
        assertNull(DriftArrowReading.fromJson(JSONObject("{\"degrees\":5}")))
    }
}
