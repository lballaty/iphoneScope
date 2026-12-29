// File: android/app/src/main/java/com/searchingfool/justscope/FlipMode.kt
// Description: Flip picture for star diagonals and refractors (plan E13; the iPhone's FlipMode.swift; design in
//              Design/Flipped-Preview.md). Four modes: Off, Mirror (left–right), Upside down, Turned round. The operator
//              chose "flip where the picture leaves the camera" (2026-12-27). Camera2 mirrors no capture output, so on
//              Android the flip is applied once at each place the picture is shown or saved, and everything shown
//              shares it:
//              - the live preview and the overlays drawn on it (blown highlights, peaking, grid, tap square): one scale
//                transform on each (graphicsLayer, zero per-frame cost); taps come back through the transform, so the
//                camera point is the camera's own with no extra mapping;
//              - photos (Single, Burst, Stack, Lucky, the remote's copies) and RAW: the EXIF orientation composed with
//                the flip (no re-encode, no pixel cost);
//              - the browser remote: a CSS transform on its picture and overlay, taps un-flipped in the page;
//              - the eyepiece hint names the side shown and picks the turn on the camera's picture (the turn moves the
//                real image); the drift arrow is turned to the side shown.
//              The analysis frames stay the camera's own (zero cost); what they measure is mapped where it is shown.
//              Pure Kotlin, JVM-tested by FlipModeTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb flippreview fork, E13)
// Created: 2026-12-27

package com.searchingfool.justscope

enum class FlipMode(val key: String) {
    OFF("off"), MIRROR("mirror"), UPSIDE_DOWN("upsideDown"), TURNED_ROUND("turnedRound");

    val swapsLeftRight get() = this == MIRROR || this == TURNED_ROUND
    val swapsTopBottom get() = this == UPSIDE_DOWN || this == TURNED_ROUND

    /** The preview's and overlays' scale (-1 flips that axis). */
    val scaleX get() = if (swapsLeftRight) -1f else 1f
    val scaleY get() = if (swapsTopBottom) -1f else 1f

    /** A point on the shown picture (0..1, origin top-left) to the camera's own picture; its own inverse. */
    fun unflipped(u: Float, v: Float): Pair<Float, Float> =
        (if (swapsLeftRight) 1f - u else u) to (if (swapsTopBottom) 1f - v else v)

    /** A drift heading (degrees clockwise from right on the camera's upright picture) as shown. */
    fun shownDegrees(degrees: Int): Int {
        val d = when {
            swapsLeftRight && swapsTopBottom -> degrees + 180
            swapsLeftRight -> 180 - degrees
            swapsTopBottom -> -degrees
            else -> degrees
        }
        return ((d % 360) + 360) % 360
    }

    /** An EXIF orientation (1..8) with the flip composed after it: the file shows the flipped picture. */
    fun composeExif(orientation: Int): Int {
        if (this == OFF) return orientation
        val m = MATRICES[orientation] ?: MATRICES.getValue(1)
        val f = intArrayOf(if (swapsLeftRight) -1 else 1, 0, 0, if (swapsTopBottom) -1 else 1)
        val p = intArrayOf(f[0] * m[0] + f[1] * m[2], f[0] * m[1] + f[1] * m[3], f[2] * m[0] + f[3] * m[2], f[2] * m[1] + f[3] * m[3])
        return MATRICES.entries.firstOrNull { it.value.contentEquals(p) }?.key ?: orientation
    }

    /**
     * The eyepiece hint for a circle seen at [cameraSide] (EyepieceRing.Side, on the camera's upright picture): the
     * side the black shows on screen, and whether the fixing turn is clockwise (measured 2026-12-25: clockwise moves the
     * real image right, so a circle sitting right asks for an anticlockwise turn, whatever is shown).
     */
    fun hint(cameraSide: EyepieceRing.Side): Hint = when (cameraSide) {
        EyepieceRing.Side.RIGHT -> Hint(if (swapsLeftRight) Black.RIGHT else Black.LEFT, clockwise = false)
        EyepieceRing.Side.LEFT -> Hint(if (swapsLeftRight) Black.LEFT else Black.RIGHT, clockwise = true)
        EyepieceRing.Side.LOW -> Hint(if (swapsTopBottom) Black.BOTTOM else Black.TOP, clockwise = null)
        EyepieceRing.Side.HIGH -> Hint(if (swapsTopBottom) Black.TOP else Black.BOTTOM, clockwise = null)
    }

    enum class Black { LEFT, RIGHT, TOP, BOTTOM }
    /** [clockwise] null: a slide in the adapter (top and bottom; direction not measured yet). */
    data class Hint(val black: Black, val clockwise: Boolean?)

    companion object {
        /** The phone's mode, for views outside the camera screen; set by CameraController. Photos never read it: each
         *  shot carries the mode taken at its press (review E13 2026-12-27). */
        @Volatile var current: FlipMode = OFF

        /**
         * Why Flip picture can't change now, for the log (null: it can). Refused while recording, capturing, saving,
         * in Repeat (between its shots nothing else is busy), during a timer or Steady wait, and in Lucky, a long stack
         * or dark frames, so no shot or series mixes two flips. Same rule as the iPhone's setFlipMode.
         */
        fun busyReason(recording: Boolean, capturing: Boolean, pendingSaves: Int, repeating: Boolean, countdown: Boolean,
                       astro: Boolean): String? = when {
            recording -> "recording video"
            repeating -> "Repeat is running"
            capturing || astro -> "taking photos"
            countdown -> "the timer is running"
            pendingSaves > 0 -> "photos are still being saved"
            else -> null
        }

        fun of(key: String?): FlipMode = entries.firstOrNull { it.key == key } ?: OFF

        /** Each EXIF orientation as the 2×2 matrix (a, b, c, d) turning the stored pixels into the shown picture (y down). */
        private val MATRICES: Map<Int, IntArray> = mapOf(
            1 to intArrayOf(1, 0, 0, 1), 2 to intArrayOf(-1, 0, 0, 1), 3 to intArrayOf(-1, 0, 0, -1), 4 to intArrayOf(1, 0, 0, -1),
            5 to intArrayOf(0, 1, 1, 0), 6 to intArrayOf(0, -1, 1, 0), 7 to intArrayOf(0, -1, -1, 0), 8 to intArrayOf(0, 1, -1, 0),
        )
    }
}
