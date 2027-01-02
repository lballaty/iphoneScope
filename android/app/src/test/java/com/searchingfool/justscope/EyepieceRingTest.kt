// File: android/app/src/test/java/com/searchingfool/justscope/EyepieceRingTest.kt
// Description: The iPhone's EyepieceRingCheck (Tools/EyepieceRing/EyepieceRingCheck/main.swift, feat/photonaming bf8babc)
//              ported to JVM tests on the same drawn frames (160 × 120): a centred circle is found with its size; an
//              off-centre one where it is, needing more zoom; the fit zoom keeps every corner inside the circle and 3%
//              less would not; no ring in a plain picture, a night scene, the Moon alone, a window in a dark room, a
//              lamp, a dim room; a soft edge still fits; a small real circle is still found; the metering correction.
//              Android's own parts too: the 120 px grey copy of a camera frame (row stride), the ring found through it,
//              the on-screen side for each sensor orientation, the Fit zoom for cameras that zoom in the app, and
//              RingWatch (publish on a real change, correction hysteresis, the iPhone's log lines).
//              Partial circles (the iPhone's on-scope cases, 2026-12-25): the 60× circle cut by the frame found from its
//              arcs (fit ×1.9–2.2, corners inside), 54 noisy variations with a branch, a whole circle with a branch, too
//              little arc and a disc at the side give none.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-ring)
// Created: 2026-12-25
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, ringfixes): partial circles
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): typed reasons (the iPhone's EyepieceRingCheck): daylight noDarkEdge,
//               a circle cut on every side partialArc, one filling the frame noDarkEdge; only noDarkEdge and
//               cornersNotDark say "no telescope"

package com.searchingfool.justscope

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.sin

class EyepieceRingTest {
    private val w = 160
    private val h = 120

    /** A frame with a bright, slightly textured circle (centre cx, cy in px, radius r) on black, edge softened over [soft] px. */
    private fun ring(cx: Double, cy: Double, r: Double, inside: Double = 150.0, outside: Double = 6.0, soft: Double = 1.5,
                     fw: Int = w, fh: Int = h): ByteArray {
        val p = ByteArray(fw * fh)
        for (y in 0 until fh) for (x in 0 until fw) {
            val d = hypot(x - cx, y - cy)
            val t = ((r - d) / soft + 0.5).coerceIn(0.0, 1.0)
            val texture = 20 * sin(x * 0.7) * cos(y * 0.5)
            p[y * fw + x] = (outside + t * (inside + texture - outside)).coerceIn(0.0, 255.0).toInt().toByte()
        }
        return p
    }

    private fun found(r: EyepieceRing.Result): EyepieceRing.Ring =
        (r as? EyepieceRing.Result.Found)?.ring ?: run { fail("expected a ring, got $r"); throw IllegalStateException() }

    private fun assertNone(label: String, r: EyepieceRing.Result) =
        assertTrue("$label: no ring expected, got $r", r is EyepieceRing.Result.None)

    @Test fun centredCircleFoundWithItsSize() {
        val g = found(EyepieceRing.find(ring(80.0, 60.0, 55.0), w, h))
        assertEquals("centre x", 0.5, g.centreX, 0.02)
        assertEquals("centre y", 0.5, g.centreY, 0.02)
        assertEquals("radius", 55.0 / 120, g.radius, 0.02)
        assertTrue("a ring needs zoom to crop: ${g.fitFactor}", g.fitFactor > 1.2)
        assertTrue("inside brighter than the whole frame", g.insideMean > g.frameMean + 20)
        assertTrue("metering correction darkens", EyepieceRing.meteringCorrection(g.insideMean, g.frameMean) < -0.3)
    }

    @Test fun offCentreCircleFoundWhereItIsAndNeedsMoreZoom() {
        val g = found(EyepieceRing.find(ring(96.0, 52.0, 55.0), w, h))
        val c = found(EyepieceRing.find(ring(80.0, 60.0, 55.0), w, h))
        assertEquals(96.0 / 160, g.centreX, 0.02)
        assertEquals(52.0 / 120, g.centreY, 0.02)
        assertTrue("${g.fitFactor} vs ${c.fitFactor}", g.fitFactor > c.fitFactor + 0.1)
        assertTrue("offset right and up: ${g.offsetX},${g.offsetY}", g.offsetX > 0.1 && g.offsetY < -0.03)
    }

    @Test fun fitZoomKeepsEveryCornerInsideTheCircleAndNoLess() {
        for ((cx, cy, r) in listOf(Triple(80.0, 60.0, 55.0), Triple(96.0, 52.0, 55.0), Triple(70.0, 66.0, 70.0))) {
            fun worst(z: Double): Double {
                val hw = w / (2 * z); val hh = h / (2 * z)
                return listOf(-1.0 to -1.0, 1.0 to -1.0, -1.0 to 1.0, 1.0 to 1.0).maxOf { (sx, sy) -> hypot(80 + sx * hw - cx, 60 + sy * hh - cy) }
            }
            val z = EyepieceRing.fitFactor(cx, cy, r, w.toDouble(), h.toDouble())
            assertTrue("fit ×$z keeps every corner inside ($cx,$cy r$r)", worst(z) <= r)
            assertTrue("and 3% less zoom would not ($cx,$cy r$r)", worst(z * 0.97) > r * (1 - EyepieceRing.EDGE_MARGIN) - 0.5)
        }
    }

    @Test fun circleLargerThanTheFrameNeedsNoZoom() {
        assertEquals(1.0, EyepieceRing.fitFactor(80.0, 60.0, 120.0, w.toDouble(), h.toDouble()), 0.0)
    }

    @Test fun plainPictureIsNoRing() {
        val plain = ByteArray(w * h) { i -> (110 + 40 * sin((i % w) * 0.3) * cos((i / w) * 0.2)).toInt().toByte() }
        assertNone("plain picture", EyepieceRing.find(plain, w, h))
    }

    @Test fun nightSceneIsNoRing() {
        val night = ByteArray(w * h) { 4 }
        for ((x, y) in listOf(20 to 30, 90 to 80, 140 to 20, 60 to 100)) for (dy in -2..2) for (dx in -2..2) night[(y + dy) * w + x + dx] = 240.toByte()
        assertNone("night scene", EyepieceRing.find(night, w, h))
    }

    @Test fun theMoonAloneIsNotTheImageCircle() {
        assertNone("the Moon alone", EyepieceRing.find(ring(80.0, 60.0, 14.0, inside = 230.0, outside = 3.0), w, h))
    }

    @Test fun softEdgeStillFitted() {
        val g = found(EyepieceRing.find(ring(78.0, 62.0, 50.0, soft = 8.0), w, h))
        assertEquals(50.0 / 120, g.radius, 0.04)
    }

    @Test fun indoorsWithoutAScopeNoFalseRings() {
        // iPhone 12, 2026-12-19: false rings in a dark room.
        val window = ByteArray(w * h) { 10 }
        for (y in 20 until 70) for (x in 90 until 140) window[y * w + x] = 200.toByte()
        assertNone("bright window in a dark room", EyepieceRing.find(window, w, h))
        val lamp = ByteArray(w * h) { 12 }
        for (y in 0 until h) for (x in 0 until w) {
            val d = hypot(x - 110.0, y - 40.0)
            if (d < 30) lamp[y * w + x] = maxOf(12.0, 240 - d * 6).toInt().toByte()
        }
        assertNone("a lamp's glow", EyepieceRing.find(lamp, w, h))
        val dim = ByteArray(w * h) { i ->
            val x = i % w; val y = i / w
            (20 + 12 * sin(x * 0.2) * cos(y * 0.15) + (if (x > 100 && y < 40) 60 else 0)).toInt().toByte()
        }
        assertNone("dim room with a bright corner", EyepieceRing.find(dim, w, h))
    }

    @Test fun smallButRealCircleStillFound() {
        found(EyepieceRing.find(ring(80.0, 60.0, 26.0), w, h))
    }

    @Test fun partialCircleCutByTheFrameIsStillFound() {
        // A big image circle whose edge leaves the frame at the top and bottom (only the sides show the ring).
        val g = found(EyepieceRing.find(ring(80.0, 60.0, 68.0), w, h))
        assertEquals(68.0 / 120, g.radius, 0.03)
        assertTrue(g.fitFactor > 1.0)
    }

    // ---- Partial circles (iPhone on-scope test 2026-12-25; the iPhone's EyepieceRingCheck cases, in the sensor's
    // landscape layout: the iPhone's portrait 120 × 160 frame turned a quarter, so its radius 0.42 of the long side is
    // 0.56 of this frame's height and its 0.10 offset down the portrait picture runs along x here). --------------------

    /** The scope's picture: vignetting to the rim, noise, an optional dark branch across it (the iPhone's scopeFrame, turned). */
    private fun scopeFrame(cx: Double, cy: Double, r: Double, branch: Boolean = false, seed0: Long = 7): ByteArray {
        var seed = seed0
        fun rnd(): Double { seed = seed * 6364136223846793005L + 1442695040888963407L; return (seed ushr 11).toDouble() / (1L shl 53).toDouble() }
        val p = ByteArray(w * h)
        for (y in 0 until h) for (x in 0 until w) {
            val d = hypot(x - cx, y - cy)
            val t = ((r - d) / 4 + 0.5).coerceIn(0.0, 1.0)
            var inside = 170 * (1 - 0.45 * (d / r) * (d / r)) + 25 * sin(y * 0.3 + x * 0.11)
            if (branch && abs(x - (0.3 * y + 70)) < 4) inside = 25.0
            p[y * w + x] = (8 + t * (inside - 8) + (rnd() - 0.5) * 12).coerceIn(0.0, 255.0).toInt().toByte()
        }
        return p
    }

    @Test fun sixtyTimesCircleCutByTheFrameFoundFromItsArcs() {
        // 60×, measured on the scope at zoom 1: radius 0.40–0.42 of the long side, 0.08–0.11 off-centre, fit 2.0–2.1.
        val g = found(EyepieceRing.find(ring(80.0 + 16, 60.0, 0.42 * 160), w, h))
        assertEquals("radius", 0.42 * 160 / 120, g.radius, 0.03)
        assertEquals("offset along the long side", 16.0 / 120, g.offsetX, 0.02)
        assertTrue("fit ×1.9–2.2: ${g.fitFactor}", g.fitFactor in 1.9..2.2)
        assertTrue("arc under 360° and at least 150°: ${g.arcDegrees}", g.arcDegrees < 360 && g.arcDegrees >= EyepieceRing.MIN_ARC_DEGREES)
        // Fit still crops the ring: every corner of the zoomed frame inside the circle less the 4% margin.
        val z = g.fitFactor; val hw = w / (2 * z); val hh = h / (2 * z)
        val cx = g.centreX * w; val cy = g.centreY * h; val r = g.radius * h
        val worst = listOf(-1.0 to -1.0, 1.0 to -1.0, -1.0 to 1.0, 1.0 to 1.0).maxOf { (sx, sy) -> hypot(80 + sx * hw - cx, 60 + sy * hh - cy) }
        assertTrue("corners inside: $worst vs $r", worst <= r * (1 - EyepieceRing.EDGE_MARGIN) + 0.01)
        // The log line names the cut.
        val lines = RingWatch().measured(EyepieceRing.Result.Found(g), g, 1.0, 10.0, true).lines
        assertTrue(lines.toString(), lines.any { it.contains("; frame cuts the circle, edge seen over ${g.arcDegrees}°") })
    }

    @Test fun sixtyTimesWithVignettingNoiseAndABranchFoundInAll54() {
        var n = 0; val fits = ArrayList<Double>()
        for (r in listOf(0.40, 0.41, 0.42)) for (oy in listOf(0.08, 0.10, 0.11)) for (ox in listOf(-0.02, 0.0, 0.02)) for (b in listOf(false, true)) {
            val res = EyepieceRing.find(scopeFrame(80 + oy * 160, 60 + ox * 160, r * 160, b), w, h)
            if (res is EyepieceRing.Result.Found) { n++; fits += res.ring.fitFactor }
        }
        assertEquals("found", 54, n)
        assertTrue("fit ×1.8–2.4: ${fits.minOrNull()}–${fits.maxOrNull()}", fits.min() >= 1.8 && fits.max() <= 2.4)
    }

    @Test fun wholeCircleWithABranchAcrossItFoundAtItsSize() {
        // 20×: the branch used to stop the rays early ("edges do not lie on a circle").
        val g = found(EyepieceRing.find(scopeFrame(80.0, 56.0, 0.28 * 160, branch = true), w, h))
        assertEquals(0.28 * 160 / 120, g.radius, 0.03)
        assertTrue("arc ${g.arcDegrees}", g.arcDegrees >= 300)
    }

    @Test fun tooLittleArcOrADiscAtTheSideIsNoRing() {
        // A circle taller than the frame's long side, cut on all four sides: too little edge to trust its radius.
        assertNone("circle cut on every side", EyepieceRing.find(ring(96.0, 60.0, 0.55 * 160), w, h))
        // A bright disc half out of the frame at the side (a lamp): none.
        assertNone("bright disc at the frame's side", EyepieceRing.find(ring(60.0, 115.0, 0.35 * 160, inside = 220.0), w, h))
        // A circle through three points; none through points on a line.
        val c = EyepieceRing.through(doubleArrayOf(0.0, 10.0), doubleArrayOf(10.0, 0.0), doubleArrayOf(-10.0, 0.0))!!
        assertEquals(0.0, c[0], 1e-9); assertEquals(0.0, c[1], 1e-9); assertEquals(10.0, c[2], 1e-9)
        assertNull(EyepieceRing.through(doubleArrayOf(0.0, 0.0), doubleArrayOf(1.0, 1.0), doubleArrayOf(2.0, 2.0)))
        // Arc in 10° steps: a half circle of points covers 180°.
        val half = (0 until 36).map { k -> val a = k * PI / 36; doubleArrayOf(cos(a) * 50, sin(a) * 50) }
        assertEquals(180, EyepieceRing.arcSeen(half, 0.0, 0.0))
    }

    // ---- Typed reasons (operator 2027-01-01, "No telescope seen"; the iPhone's EyepieceRingCheck cases, turned into this
    // landscape frame: the iPhone's portrait centre (60, 80) is (80, 60) here) -----------------------------------------

    private fun kindOf(r: EyepieceRing.Result): EyepieceRing.NoRingKind? = (r as? EyepieceRing.Result.None)?.kind

    @Test fun typedReasonsSayNoTelescopeOnlyForNoDarkSurround() {
        // Daylight with no scope (low contrast, no dark surround): noDarkEdge, which says no telescope.
        val daylight = ByteArray(w * h)
        for (y in 0 until h) for (x in 0 until w) daylight[y * w + x] = (140 + 30 * sin(x * 0.21) * cos(y * 0.17)).toInt().toByte()
        val day = EyepieceRing.find(daylight, w, h)
        val dayKind = kindOf(day)
        assertEquals(EyepieceRing.NoRingKind.NO_DARK_EDGE, dayKind)
        assertTrue((day as EyepieceRing.Result.None).saysNoTelescope)
        // A telescope zoomed in a little (circle radius 0.55 of the long side, cut on every side, black surround):
        // partialArc, not "no telescope".
        val cut = EyepieceRing.find(ring(80.0, 60.0, 0.55 * 160), w, h)
        assertEquals("$cut", EyepieceRing.NoRingKind.PARTIAL_ARC, kindOf(cut))
        assertFalse((cut as EyepieceRing.Result.None).saysNoTelescope)
        // A room's arc (iPhone 12 desk: dark side 50–69) counts, a black one never; the desk's notOnCircle counts.
        assertTrue(EyepieceRing.Result.None("x", EyepieceRing.NoRingKind.PARTIAL_ARC, 55.0).saysNoTelescope)
        assertFalse(EyepieceRing.Result.None("x", EyepieceRing.NoRingKind.PARTIAL_ARC, 6.0).saysNoTelescope)
        assertTrue(EyepieceRing.Result.None("x", EyepieceRing.NoRingKind.NOT_ON_CIRCLE).saysNoTelescope)
        // Zoomed in further the circle fills the frame: that also reads "no dark edge", which is why the suggestion asks for
        // zoom <= SmartSuggestions.NO_TELESCOPE_MAX_ZOOM (the 60× circle, radius 0.42, is 0.50 at 1.2× and found whole).
        val fill = EyepieceRing.find(ring(80.0, 60.0, 0.7 * 160), w, h)
        assertEquals("$fill", EyepieceRing.NoRingKind.NO_DARK_EDGE, kindOf(fill))
        found(EyepieceRing.find(ring(80.0, 60.0, 0.50 * 160), w, h))
        // Night (the Moon alone): a reason, but not "no telescope".
        val night = EyepieceRing.find(ring(80.0, 60.0, 16.0, inside = 230.0), w, h)
        assertTrue("$night", night is EyepieceRing.Result.None && !night.saysNoTelescope)
        assertEquals(listOf(EyepieceRing.NoRingKind.NO_DARK_EDGE, EyepieceRing.NoRingKind.CORNERS_NOT_DARK),
            EyepieceRing.NoRingKind.entries.filter { it.daylight })
        for (k in listOf(EyepieceRing.NoRingKind.BRIGHT_AREA_TOO_SMALL, EyepieceRing.NoRingKind.ONE_BRIGHTNESS,
                EyepieceRing.NoRingKind.FRAME_TOO_SMALL, EyepieceRing.NoRingKind.NO_FRAME, EyepieceRing.NoRingKind.OTHER,
                EyepieceRing.NoRingKind.PARTIAL_ARC)) assertFalse("$k", k.noCircleFound)
        // A reason made from text alone is OTHER with its text; the keys are the iPhone's raw values.
        val literal = EyepieceRing.Result.None("x")
        assertEquals(EyepieceRing.NoRingKind.OTHER, literal.kind); assertEquals("x", literal.why)
        assertEquals(listOf("frameTooSmall", "oneBrightness", "noDarkEdge", "brightAreaTooSmall", "fewEdges", "noCircle", "notOnCircle",
            "edgesSpread", "centreOutside", "partialArc", "circleTooSmall", "brightNotCircle", "cornersNotDark", "zoomTooBig", "noFrame", "other"),
            EyepieceRing.NoRingKind.entries.map { it.key })
        // The log keeps the text only.
        val lines = RingWatch().measured(EyepieceRing.Result.Found(found(EyepieceRing.find(ring(80.0, 60.0, 55.0), w, h))), null, 1.0, 10.0, true).lines
        assertTrue(lines.isNotEmpty())
        val noneLines = RingWatch().also { it.measured(EyepieceRing.Result.Found(found(EyepieceRing.find(ring(80.0, 60.0, 55.0), w, h))), null, 1.0, 10.0, true) }
            .measured(EyepieceRing.find(daylight, w, h), null, 1.0, 10.0, true).lines
        assertTrue(noneLines.toString(), noneLines.any { it.startsWith("eyepiece ring: none (no dark edge (dark ") })
    }

    // ---- Follow-ups (iPhone on-scope 2026-12-25 10:27–10:30, the iPhone's EyepieceRingCheck cases) ----------------------

    @Test fun keptRingDroppedWhenNothingIsFoundFor3sWithEnoughOfItInView() {
        // 10:29:03: the phone turned slowly in the adapter (well under 1.5 rad/s), nothing was found, the old ring was kept.
        val g = found(EyepieceRing.find(ring(96.0, 60.0, 0.42 * 160), w, h))
        val plain = ByteArray(w * h) { 100 }
        val k = RingKeeper(); val watch = RingWatch()
        val r0 = k.next(EyepieceRing.Result.Found(g), 1.0, 0L, 0.0, plain, w, h)
        watch.measured(r0.result, r0.frame, 1.0, 10.0, true)
        assertTrue(EyepieceRing.arcInView(EyepieceRing.mapToZoom(k.kept!!.ring1, 1.0)) >= EyepieceRing.MIN_ARC_DEGREES)
        val none = EyepieceRing.Result.None("edges do not lie on a circle")
        var t = 500L; var usedUntil = 0L; var last: RingKeeper.Reading? = null
        while (t <= 4000L) {
            last = k.next(none, 1.0, t, 0.2, plain, w, h)
            if (last.usedKept) usedUntil = t
            if (last.lines.any { it.contains("dropped") }) break
            t += 500
        }
        assertTrue("used until $usedUntil", usedUntil < 3500)
        assertEquals(listOf("eyepiece ring: kept ring dropped (not seen again for 3 s at zoom 1.0)"), last!!.lines)
        val o = watch.measured(last.result, last.frame, 1.0, 10.0, true)
        assertNull("Fit says no ring", watch.published)
        assertEquals(0.0, watch.bias, 0.0)
        assertTrue(o.lines.toString(), o.lines.any { it.endsWith("; no ring") })
        // A zoom change starts the 3 s again.
        val k2 = RingKeeper()
        k2.next(EyepieceRing.Result.Found(g), 1.0, 0L, 0.0, plain, w, h)
        k2.next(none, 1.0, 500L, 0.0, plain, w, h); k2.next(none, 1.0, 2500L, 0.0, plain, w, h)
        assertTrue(k2.next(none, 1.1, 4000L, 0.0, plain, w, h).usedKept)
    }

    @Test fun keptRingFoundAgainMovedAtTheSameZoomIsReplacedAndLogged() {
        val g = found(EyepieceRing.find(ring(96.0, 60.0, 0.42 * 160), w, h))
        val plain = ByteArray(w * h) { 100 }
        val k = RingKeeper()
        k.next(EyepieceRing.Result.Found(g), 1.0, 0L, 0.0, plain, w, h)
        val moved = g.copy(centreX = g.centreX + 0.06)   // 0.08 of the height
        val r = k.next(EyepieceRing.Result.Found(moved), 1.0, 1000L, 0.0, plain, w, h)
        assertTrue(r.lines.toString(), r.lines.single().startsWith("eyepiece ring: kept ring dropped (circle moved 0.08 at zoom 1.0"))
        assertEquals(moved.centreX, k.kept!!.ring1.centreX, 1e-9)
        assertTrue("small move: no drop", k.next(EyepieceRing.Result.Found(moved.copy(centreX = moved.centreX + 0.01)), 1.0, 2000L, 0.0, plain, w, h).lines.isEmpty())
    }

    @Test fun keptRingStaysAtTheFitZoomWhereTooLittleOfItIsInView() {
        val f1 = ringAtZoom(1.0)
        val k = RingKeeper()
        k.next(EyepieceRing.find(f1, w, h), 1.0, 0L, 0.0, f1, w, h)
        val fit = k.kept!!.ring1.fitFactor
        assertTrue(EyepieceRing.arcInView(EyepieceRing.mapToZoom(k.kept!!.ring1, fit)) < EyepieceRing.MIN_ARC_DEGREES)
        val fz = ringAtZoom(fit)
        for (s in 1..20) assertTrue("kept at ${s}s", k.next(EyepieceRing.Result.None("x"), fit, s * 1000L, 0.0, fz, w, h).usedKept)
    }

    @Test fun hintNamesWhereTheBlackIsAndTheControl() {
        // Operator's adapter (test plan step 2.4): turning the phone clockwise moves the round image right on the screen.
        assertEquals(EyepieceRing.Side.RIGHT, EyepieceRing.side(0.08, 0.02))
        assertEquals("Black on the left: turn the phone a little anticlockwise", EyepieceRing.hintEnglish(EyepieceRing.Side.RIGHT))
        assertEquals("Black on the right: turn the phone a little clockwise", EyepieceRing.hintEnglish(EyepieceRing.Side.LEFT))
        assertEquals("Black at the top: slide the phone in the adapter", EyepieceRing.hintEnglish(EyepieceRing.Side.LOW))
        assertEquals("Black at the bottom: slide the phone in the adapter", EyepieceRing.hintEnglish(EyepieceRing.Side.HIGH))
        assertEquals(EyepieceRing.Side.LOW, EyepieceRing.side(0.01, 0.10))
    }

    @Test fun meteringCorrection() {
        assertEquals("no correction without a difference", 0.0, EyepieceRing.meteringCorrection(100.0, 100.0), 0.0)
        assertEquals("limited to -3 EV", -3.0, EyepieceRing.meteringCorrection(250.0, 5.0), 0.0)
        assertEquals("limited to +1 EV", 1.0, EyepieceRing.meteringCorrection(10.0, 200.0), 0.0)
        assertEquals("half as bright inside: -1 EV", -1.0, EyepieceRing.meteringCorrection(100.0, 50.0), 1e-9)
    }

    @Test fun cameraFrameCopiedTo120PxAndRingFoundThroughIt() {
        // A 1280 × 960 analysis frame with row padding (stride 1344), as Camera2 gives; ring off-centre to the right.
        val fw = 1280; val fh = 960; val stride = 1344
        val src = ring(800.0, 480.0, 400.0, soft = 6.0, fw = fw, fh = fh)
        val padded = ByteArray(stride * fh)
        for (y in 0 until fh) System.arraycopy(src, y * fw, padded, y * stride, fw)
        val (small, smallH) = EyepieceRing.downsample(padded, fw, fh, stride)
        assertEquals(90, smallH)
        assertEquals(120 * 90, small.size)
        val g = found(EyepieceRing.find(small, EyepieceRing.SEARCH_WIDTH, smallH))
        assertEquals(800.0 / 1280, g.centreX, 0.02)
        assertEquals(0.5, g.centreY, 0.02)
        assertEquals(400.0 / 960, g.radius, 0.02)
    }

    @Test fun sideOnTheUprightScreen() {
        // Circle to the sensor's right (+x). On a 90° sensor (most phones) sensor x runs down the upright picture: low.
        val g = found(EyepieceRing.find(ring(104.0, 60.0, 50.0), w, h))
        val (x90, y90) = EyepieceRing.uprightOffset(g, 90)
        assertEquals(EyepieceRing.Side.LOW, EyepieceRing.side(x90, y90))
        val (x270, y270) = EyepieceRing.uprightOffset(g, 270)
        assertEquals(EyepieceRing.Side.HIGH, EyepieceRing.side(x270, y270))
        val (x0, y0) = EyepieceRing.uprightOffset(g, 0)
        assertEquals(EyepieceRing.Side.RIGHT, EyepieceRing.side(x0, y0))
        val (x180, y180) = EyepieceRing.uprightOffset(g, 180)
        assertEquals(EyepieceRing.Side.LEFT, EyepieceRing.side(x180, y180))
        // Within 5% of the short side: no hint (as the iPhone).
        assertNull(EyepieceRing.side(0.04, -0.05))
        assertEquals(EyepieceRing.Side.HIGH, EyepieceRing.side(0.02, -0.06))
    }

    /** The same scope picture at phone zoom [z]: the zoom-1 circle (cx1, cy1, r1) scaled by z about the frame's centre. */
    private fun ringAtZoom(z: Double, cx1: Double = 86.0, cy1: Double = 58.0, r1: Double = 35.0) =
        ring(80 + (cx1 - 80) * z, 60 + (cy1 - 60) * z, r1 * z)

    @Test fun fitZoomIsTheSameFromAnyZoom() {
        // Seen at 1× and at 1.5× (a whole circle both times): the zoom Fit sets is the same, and capped by the camera.
        val at1 = EyepieceRing.normalize(found(EyepieceRing.find(ringAtZoom(1.0), w, h)), 1.0)
        val at15 = EyepieceRing.normalize(found(EyepieceRing.find(ringAtZoom(1.5), w, h)), 1.5)
        assertEquals(at1.fitFactor, at15.fitFactor, at1.fitFactor * 0.04)
        assertEquals(at1.centreX, at15.centreX, 0.02)
        assertEquals(at1.radius, at15.radius, 0.02)
        assertEquals(2.0, EyepieceRing.fitZoom(at1, 2.0), 0.0)
        // Mapping there and back is exact.
        val back = EyepieceRing.normalize(EyepieceRing.mapToZoom(at1, 2.4), 2.4)
        assertEquals(at1.centreX, back.centreX, 1e-9); assertEquals(at1.radius, back.radius, 1e-9)
        assertEquals(at1.fitFactor, back.fitFactor, 1e-6)
    }

    @Test fun ringSeenAt1xStaysValidAt24xWithOnlyAnArcInView() {
        // iPhone 12 on the scope, 2026-12-25: past about 2× the finder lost the circle and the correction fell to 0.
        val keeper = RingKeeper(); val watch = RingWatch()
        val f1 = ringAtZoom(1.0)
        val r1 = keeper.next(EyepieceRing.find(f1, w, h), 1.0, 0L, 0.0, f1, w, h)
        watch.measured(r1.result, r1.frame, 1.0, 10.0, true)
        val fit1 = EyepieceRing.fitZoom(watch.published!!, 10.0)
        val bias1 = watch.bias
        assertTrue("a correction at 1×: $bias1", bias1 < -0.3)
        // At 2.4× only an arc is in view; whatever the finder makes of it, the fit stays the 1× answer.
        val f24 = ringAtZoom(2.4)
        assertFalse("not whole in view at 2.4×", EyepieceRing.wholeInView(EyepieceRing.mapToZoom(watch.published!!, 2.4)))
        val real = keeper.next(EyepieceRing.find(f24, w, h), 2.4, 500L, 0.0, f24, w, h)
        val o = watch.measured(real.result, real.frame, 2.4, 10.0, true)
        assertEquals(fit1, EyepieceRing.fitZoom(watch.published!!, 10.0), fit1 * 0.05)
        // The finder failing on the arc (the iPhone's case): the ring seen at 1× is used, mapped, and logged.
        val keeper2 = RingKeeper()
        keeper2.next(EyepieceRing.find(f1, w, h), 1.0, 0L, 0.0, f1, w, h)
        val kept = keeper2.next(EyepieceRing.Result.None("edges do not lie on a circle"), 2.4, 1000L, 0.0, f24, w, h)
        assertTrue(kept.usedKept)
        val ringNow = (kept.result as EyepieceRing.Result.Found).ring
        assertEquals(fit1, ringNow.fitFactor, 1e-9)
        assertEquals(listOf("eyepiece ring: kept from zoom 1.0, mapped to 2.4"), kept.lines)
        // Logged once per zoom, not on every reading.
        assertTrue(keeper2.next(EyepieceRing.Result.None("edges do not lie on a circle"), 2.4, 1500L, 0.0, f24, w, h).lines.isEmpty())
        // The exposure warnings get the circle as it lies at 2.4× (radius 35/120 × 2.4 = 0.70 of the height).
        assertEquals(0.70, kept.frame!!.radius, 0.01)
        // Metering stays on the image: still a darkening correction, not a jump back to 0.
        val o2 = watch.measured(kept.result, kept.frame, 2.4, 10.0, true)
        assertTrue("correction kept (${watch.bias})", watch.bias < 0.0)
        assertFalse("no change published while only the zoom changed", o.publishedChanged || o2.publishedChanged)
        assertTrue("Fit still has its ring", watch.published != null)
    }

    @Test fun keptRingDroppedWhenMovedOldOrWholeInViewButUnseen() {
        val f1 = ringAtZoom(1.0); val f24 = ringAtZoom(2.4)
        val none = EyepieceRing.Result.None("edges do not lie on a circle")
        // Phone handled (re-seated in the adapter).
        var k = RingKeeper()
        k.next(EyepieceRing.find(f1, w, h), 1.0, 0L, 0.0, f1, w, h)
        var r = k.next(none, 2.4, 500L, 2.0, f24, w, h)
        assertFalse(r.usedKept); assertNull(k.kept)
        assertTrue(r.lines.single().startsWith("eyepiece ring: kept ring dropped (phone moved, 2.0 rad/s)"))
        // Time limit.
        k = RingKeeper()
        k.next(EyepieceRing.find(f1, w, h), 1.0, 0L, 0.0, f1, w, h)
        r = k.next(none, 2.4, EyepieceRing.MAX_KEEP_MS + 1, 0.0, f24, w, h)
        assertFalse(r.usedKept)
        assertEquals("eyepiece ring: kept ring dropped (not seen whole for 600 s)", r.lines.single())
        // Back at 1× the whole circle would be in view: one missed frame is bridged, none seen for 3 s means it is gone.
        k = RingKeeper()
        k.next(EyepieceRing.find(f1, w, h), 1.0, 0L, 0.0, f1, w, h)
        r = k.next(none, 1.0, 500L, 0.0, f1, w, h)
        assertTrue(r.usedKept); assertTrue(r.lines.any { it.contains("[RING_BRIDGED]") })
        r = k.next(none, 1.0, 500L + EyepieceRing.LOST_AFTER_MS, 0.0, f1, w, h)
        assertFalse(r.usedKept); assertNull(k.kept)
        assertTrue(r.lines.single().contains("whole circle would be in view at zoom 1.0 but none is seen for 3 s"))
        // Nothing kept, nothing found: no ring, no lines.
        r = RingKeeper().next(none, 2.4, 0L, 0.0, f24, w, h)
        assertTrue(r.result is EyepieceRing.Result.None); assertTrue(r.lines.isEmpty())
    }

    /** iPhone build 13 run 19:51: a circle found in every other frame made the metering correction flap -0.8 / 0 EV. */
    @Test fun ringFoundEveryOtherFrameKeepsTheCorrectionSteady() {
        val f1 = ringAtZoom(1.0)
        val none = EyepieceRing.Result.None("only 130° of the circle's edge seen (needs 150°)")
        val k = RingKeeper(); val watch = RingWatch()
        val corrections = ArrayList<Double>(); var drops = 0
        for (i in 0 until 20) {
            val found = if (i % 2 == 0) EyepieceRing.find(f1, w, h) else none
            val r = k.next(found, 1.0, i * 500L, 0.0, f1, w, h)
            drops += r.lines.count { it.contains("dropped") }
            watch.measured(r.result, r.frame, 1.0, 10.0, true)
            corrections += watch.bias
        }
        assertEquals("never dropped", 0, drops)
        assertEquals("correction steady: $corrections", 0, corrections.zipWithNext().count { (a, b) -> abs(a - b) >= 0.15 })
    }

    @Test fun staleFrameIsReadWithItsOwnZoom() {
        // iPhone log 09:15:14: zoom asked 1.5 → 2.0; the next frame was still taken at 1.5 and was read as if at 2.0.
        val zooms = FrameZoomLog(4)
        zooms.record(1_000L, 1.5); zooms.record(2_000L, 2.0)
        assertEquals(1.5, zooms.zoomOf(1_000L)!!, 0.0)
        assertNull("result not arrived yet", zooms.zoomOf(3_000L))
        // That frame does not match the zoom asked for: it is skipped.
        assertFalse(EyepieceRing.sameZoom(zooms.zoomOf(1_000L)!!, 2.0))
        assertTrue(EyepieceRing.sameZoom(2.006, 2.0))
        // Read with its own zoom (1.5) the fit is the 1× answer; read with the asked zoom (2.0) it is far too much.
        val fit1 = found(EyepieceRing.find(ringAtZoom(1.0), w, h)).fitFactor
        val seen = found(EyepieceRing.find(ringAtZoom(1.5), w, h))
        assertEquals(fit1, EyepieceRing.normalize(seen, 1.5).fitFactor, fit1 * 0.04)
        assertTrue(EyepieceRing.normalize(seen, 2.0).fitFactor > fit1 * 1.2)
        // Older entries are overwritten once the log is full.
        for (t in 3L..6L) zooms.record(t * 1000, 1.0)
        assertNull(zooms.zoomOf(1_000L))
    }

    @Test fun ringWatchPublishesCorrectsAndLogsAsTheIphone() {
        val watch = RingWatch()
        val none = EyepieceRing.find(ByteArray(w * h) { 100 }, w, h)
        // First reading, no ring: logged once as "none (why)", nothing published, no correction.
        var o = watch.measured(none, null, 1.0, 8.0, true)
        assertFalse(o.publishedChanged); assertFalse(o.biasChanged)
        assertEquals(1, o.lines.size); assertTrue(o.lines[0], o.lines[0].startsWith("eyepiece ring: none ("))
        o = watch.measured(none, null, 1.0, 8.0, true)
        assertTrue("none again is not logged again", o.lines.isEmpty())
        // A ring appears: published, the correction set (the black edge made the frame darker than the image).
        val seen = EyepieceRing.find(ring(80.0, 60.0, 55.0), w, h)
        val r = found(seen)
        o = watch.measured(seen, r, 1.0, 8.0, true)
        assertTrue(o.publishedChanged); assertTrue(o.biasChanged)
        val expected = EyepieceRing.tenth(EyepieceRing.meteringCorrection(r.insideMean, r.frameMean))
        assertEquals(expected, watch.bias, 1e-9)
        assertTrue(watch.bias < -0.3)
        assertTrue(o.lines.any { it.startsWith("eyepiece ring: metering on the image only, correction -") && it.contains("(was +0.0); image ") })
        assertTrue(o.lines.any { it.startsWith("eyepiece ring: seen: circle centre 0.50,0.50, radius 0.46 of the frame height") &&
            it.contains("crops it (1.0 → ") })
        // The same ring again: nothing changes, nothing logged.
        o = watch.measured(seen, r, 1.0, 8.0, true)
        assertFalse(o.publishedChanged); assertFalse(o.biasChanged); assertTrue(o.lines.isEmpty())
        // Exposure locked or manual: the correction goes back to 0 (logged), the ring stays published.
        o = watch.measured(seen, r, 1.0, 8.0, false)
        assertTrue(o.biasChanged); assertEquals(0.0, watch.bias, 0.0)
        assertTrue(o.lines.single().contains("correction +0.0 EV"))
        assertTrue(watch.published != null)
        // Ring gone: unpublished, "none" logged again after a ring.
        watch.measured(seen, r, 1.0, 8.0, true)
        o = watch.measured(none, null, 1.0, 8.0, true)
        assertTrue(o.publishedChanged); assertNull(watch.published)
        assertEquals(0.0, watch.bias, 0.0)
        assertTrue(o.lines.any { it.endsWith("; no ring") })
        assertTrue(o.lines.any { it.startsWith("eyepiece ring: none (") })
    }

    @Test fun ringWatchIgnoresSmallChanges() {
        val watch = RingWatch()
        val a = EyepieceRing.Result.Found(EyepieceRing.Ring(0.5, 0.5, 0.45, 2.0, 120.0, 60.0, 0.5, 4.0 / 3))
        watch.measured(a, null, 1.0, 8.0, true)
        // 1% fit change, 0.01 centre move, 0.1 EV correction difference: not a real change (iPhone thresholds).
        val b = EyepieceRing.Result.Found(EyepieceRing.Ring(0.51, 0.5, 0.45, 2.02, 120.0, 64.0, 0.5, 4.0 / 3))
        val o = watch.measured(b, null, 1.0, 8.0, true)
        assertFalse(o.publishedChanged); assertFalse(o.biasChanged)
        // 5% fit change is.
        val c = EyepieceRing.Result.Found(EyepieceRing.Ring(0.5, 0.5, 0.45, 2.1, 120.0, 60.0, 0.5, 4.0 / 3))
        assertTrue(watch.measured(c, null, 1.0, 8.0, true).publishedChanged)
    }
}
