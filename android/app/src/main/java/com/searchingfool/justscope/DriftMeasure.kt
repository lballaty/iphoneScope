// File: android/app/src/main/java/com/searchingfool/justscope/DriftMeasure.kt
// Description: Feeds the drift arrow (DriftArrow.kt, Design/Night-and-Astro.md section 8) on Android: turns the live
//              picture's frame-to-frame match (FrameAnalyzer.shiftVector, in sensor-layout grid cells) into a velocity
//              in the upright photo's pixels per second, the iPhone's PictureSteadiness velocity; and gives the view
//              (the upright photo's size, cut by the eyepiece's circle when one is seen) as DriftArrow.Field. Also the
//              badge's texts' choice (full or short). Pure Kotlin, JVM-tested by DriftMeasureTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, androidparity2)
// Created: 2026-12-26

package com.searchingfool.justscope

object DriftMeasure {
    /** Below this grid detail (FrameAnalyzer.detail) the picture is too plain to measure (as the shake meter). */
    const val MIN_DETAIL = 6f

    private fun quarter(orientation: Int) = ((orientation % 360) + 360) % 360

    /** The upright photo's size for a sensor-layout photo of [w] x [h] (a quarter turn swaps the sides). */
    fun uprightSize(w: Int, h: Int, orientation: Int): Pair<Int, Int> = when (quarter(orientation)) {
        90, 270 -> h to w
        else -> w to h
    }

    /**
     * A movement of ([sx], [sy]) in sensor-layout fractions of the frame, as upright fractions (x right, y down). The
     * inverse of CameraMath.viewToSensor for a direction (a rotation, so its inverse is its transpose).
     */
    fun sensorToUprightDelta(sx: Float, sy: Float, orientation: Int): Pair<Float, Float> = when (quarter(orientation)) {
        90 -> -sy to sx      // viewToSensor: (ny, 1 − nx)
        180 -> -sx to -sy
        270 -> sy to -sx     // viewToSensor: (1 − ny, nx)
        else -> sx to sy
    }

    /** A point in sensor-layout fractions as upright fractions (CameraMath.viewToSensor reversed). */
    fun sensorToUprightPoint(sx: Float, sy: Float, orientation: Int): Pair<Float, Float> = when (quarter(orientation)) {
        90 -> (1f - sy) to sx
        180 -> (1f - sx) to (1f - sy)
        270 -> sy to (1f - sx)
        else -> sx to sy
    }

    /**
     * The picture's velocity in upright photo pixels per second from one match: [match] is FrameAnalyzer.shiftVector
     * (cells, content moved by −match), over [dtS] seconds, on a [gridW] x [gridH] grid of the sensor-layout frame; the
     * photo is [jpegW] x [jpegH] in sensor layout; [softwareZoom] for cameras that zoom in the app (the photo is the
     * zoomed crop, so a movement covers more of its pixels).
     */
    fun uprightVelocity(matchX: Float, matchY: Float, dtS: Float, orientation: Int, gridW: Int, gridH: Int,
                        jpegW: Int, jpegH: Int, softwareZoom: Float = 1f): Pair<Float, Float> {
        if (dtS <= 0f) return 0f to 0f
        val (ux, uy) = sensorToUprightDelta(-matchX / gridW, -matchY / gridH, orientation)
        val (pw, ph) = uprightSize(jpegW, jpegH, orientation)
        val z = softwareZoom.coerceAtLeast(1f)
        return ux * pw * z / dtS to uy * ph * z / dtS
    }

    /**
     * The view as the drift arrow measures it: the upright photo, cut by the eyepiece's circle when one is seen
     * ([ring]: sensor layout at the current camera zoom, radius a fraction of the frame's height).
     */
    fun field(jpegW: Int, jpegH: Int, orientation: Int, ring: EyepieceRing.Ring?, softwareZoom: Float = 1f): DriftArrow.Field {
        val (pw, ph) = uprightSize(jpegW, jpegH, orientation)
        val circle = ring?.let { r ->
            val (cx, cy) = sensorToUprightPoint(r.centreX.toFloat(), r.centreY.toFloat(), orientation)
            val z = softwareZoom.coerceAtLeast(1f).toDouble()
            // The radius is a share of the sensor-layout height; the upright height is the other side after a quarter turn.
            val radiusPx = r.radius * jpegH
            DriftArrow.Circle((cx - 0.5) * z + 0.5, (cy - 0.5) * z + 0.5, radiusPx * z / ph)
        }
        return DriftArrow.Field(pw.toDouble(), ph.toDouble(), circle)
    }
}
