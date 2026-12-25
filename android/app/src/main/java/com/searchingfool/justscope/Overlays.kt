// File: android/app/src/main/java/com/searchingfool/justscope/Overlays.kt
// Description: What justScope Android draws over the live picture (counterpart of the iPhone app's Overlays.swift):
//              rule-of-thirds grid and centre cross, blown-highlight marks (red), focus peaking (red outlines),
//              the tapped-spot square, the shake dot, the histogram with the blown share, and the loupe's
//              overview box (whole frame with a yellow rectangle on the enlarged area).
//              PictureView maps camera-picture coordinates (upright, 0..1) to the screen, given the visible
//              area, which in-app zoom and the loupe make smaller than the whole picture.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/** The part of the camera picture on screen: centre (cx, cy) and scale (1 = whole picture). */
data class PictureView(val cx: Float, val cy: Float, val scale: Float) {
    val x0 get() = cx - 0.5f / scale
    val y0 get() = cy - 0.5f / scale
    val x1 get() = cx + 0.5f / scale
    val y1 get() = cy + 0.5f / scale
    fun toScreen(u: Float, v: Float, w: Float, h: Float) = Offset((u - x0) * scale * w, (v - y0) * scale * h)
    fun toPicture(px: Float, py: Float, w: Float, h: Float) = Pair(x0 + px / (w * scale), y0 + py / (h * scale))

    companion object {
        /** Clamps a wanted centre so the visible area stays inside the picture. */
        fun of(cx: Float, cy: Float, scale: Float): PictureView {
            val half = 0.5f / scale
            return PictureView(cx.coerceIn(half, 1f - half), cy.coerceIn(half, 1f - half), scale)
        }
    }
}

/** The grid in [c] (the theme's text colour, see-through). */
fun DrawScope.drawGrid(c: Color) {
    for (i in 1..2) {
        drawLine(c, Offset(size.width * i / 3, 0f), Offset(size.width * i / 3, size.height), 1.5f)
        drawLine(c, Offset(0f, size.height * i / 3), Offset(size.width, size.height * i / 3), 1.5f)
    }
    val m = Offset(size.width / 2, size.height / 2)
    drawLine(c, m.copy(x = m.x - 18f), m.copy(x = m.x + 18f), 1.5f)
    drawLine(c, m.copy(y = m.y - 18f), m.copy(y = m.y + 18f), 1.5f)
}

/** Blown-out areas in red; the mask covers the whole picture, so cells are placed through the view. */
fun DrawScope.drawBlown(mask: GridMask, view: PictureView) {
    val cw = 1f / mask.cols; val ch = 1f / mask.rows
    val red = Color(0xAAFF2020) // fixed colour: blown-highlight marks are red in every theme (a mark on the picture, as the iPhone's)
    for (r in 0 until mask.rows) for (c in 0 until mask.cols) {
        if (!mask.get(c, r)) continue
        val a = view.toScreen(c * cw, r * ch, size.width, size.height)
        val b = view.toScreen((c + 1) * cw, (r + 1) * ch, size.width, size.height)
        if (b.x < 0 || b.y < 0 || a.x > size.width || a.y > size.height) continue
        drawRect(red, a, Size(b.x - a.x, b.y - a.y))
    }
}

/** Peaking: the mask covers [area] (picture coordinates), drawn through the current view. */
fun DrawScope.drawPeaking(mask: GridMask, area: FloatArray, view: PictureView) {
    val cw = (area[2] - area[0]) / mask.cols; val ch = (area[3] - area[1]) / mask.rows
    val red = Color(0xFFFF3030) // fixed colour: focus-peaking outlines are red in every theme (a mark on the picture, as the iPhone's)
    for (r in 0 until mask.rows) for (c in 0 until mask.cols) {
        if (!mask.get(c, r)) continue
        val a = view.toScreen(area[0] + c * cw, area[1] + r * ch, size.width, size.height)
        val b = view.toScreen(area[0] + (c + 1) * cw, area[1] + (r + 1) * ch, size.width, size.height)
        drawRect(red, a, Size(maxOf(1.5f, b.x - a.x), maxOf(1.5f, b.y - a.y)))
    }
}

/** The tapped-spot square in [c] (the theme's "on" colour). */
fun DrawScope.drawTapSquare(u: Float, v: Float, view: PictureView, c: Color) {
    val p = view.toScreen(u, v, size.width, size.height)
    val half = size.minDimension * 0.08f
    drawRect(c, Offset(p.x - half, p.y - half), Size(half * 2, half * 2), style = Stroke(3f))
}

@Composable
fun ShakeDot(shake: Shake, modifier: Modifier = Modifier) {
    // Still = green: no role means "all right" (Design/Themes.md has none), so the traffic-light green stays.
    val c = when (shake) { Shake.STILL -> Color(0xFF34C759); Shake.SETTLING -> th.warning; Shake.SHAKING -> th.error } // fixed colour: the shake dot's "still" green (no theme role for "all right")
    Box(modifier.size(14.dp).background(c, CircleShape).testTag("shake-${shake.name}"))
}

@Composable
fun Histogram(stats: FrameStats, modifier: Modifier = Modifier) {
    val bars = th.text.copy(alpha = 0.85f); val blown = th.error
    Column(modifier.background(th.scrim(0.6f), RoundedCornerShape(6.dp)).padding(4.dp)) {
        Canvas(Modifier.width(96.dp).height(40.dp).testTag("histogram")) {
            val max = (stats.histogram.maxOrNull() ?: 1).coerceAtLeast(1).toFloat()
            val bw = size.width / stats.histogram.size
            stats.histogram.forEachIndexed { i, n ->
                val h = size.height * (n / max)
                drawRect(if (i >= 62) blown else bars, Offset(i * bw, size.height - h), Size(bw, h))
            }
        }
        if (stats.blownFraction >= 0.001f) {
            Text(stringResource(R.string.blown, String.format(java.util.Locale.US, "%.1f", stats.blownFraction * 100)),
                color = th.error, fontSize = 10.sp)
        }
    }
}

/** The loupe's overview: the whole frame (grey thumbnail) and a rectangle in the "on" colour on the enlarged area. */
@Composable
fun LoupeOverview(stats: FrameStats?, view: PictureView, modifier: Modifier = Modifier) {
    val edge = th.text.copy(alpha = 0.6f); val area = th.on
    Canvas(modifier.width(54.dp).height(72.dp).background(th.background).testTag("loupe-overview")) {
        if (stats != null) {
            val cw = size.width / stats.thumbCols; val ch = size.height / stats.thumbRows
            for (r in 0 until stats.thumbRows) for (c in 0 until stats.thumbCols) {
                val g = stats.thumb[r * stats.thumbCols + c] / 255f
                drawRect(Color(g, g, g), Offset(c * cw, r * ch), Size(cw + 0.5f, ch + 0.5f))
            }
        }
        drawRect(edge, Offset.Zero, size, style = Stroke(1.5f))
        drawRect(area, Offset(view.x0 * size.width, view.y0 * size.height),
            Size((view.x1 - view.x0) * size.width, (view.y1 - view.y0) * size.height), style = Stroke(2f))
    }
}
