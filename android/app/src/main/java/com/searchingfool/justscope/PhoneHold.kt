// File: android/app/src/main/java/com/searchingfool/justscope/PhoneHold.kt
// Description: Which way up a photo is saved (build 13, spec "phone hold, Scope Auto shape", operator-agreed 2026-12-31;
//              audit defects D4 and D5). Pure Kotlin, unit-tested in PhoneHoldTest. The hold is the iPhone's capture
//              angle, relative to the app's (portrait) screen: 90 upright, 270 upside down, 0 turned a quarter
//              anticlockwise (the top to the left), 180 turned a quarter clockwise (the top to the right).
//                - Scope: the hold never follows live gravity (it flips when the scope points steeply up). It is the
//                  phone's roll measured by "Calibrate scope level" rounded to the nearest quarter turn (clamped
//                  sideways on the scope: photos saved landscape); with no calibration, or one without a roll (the
//                  phone lay flat, or an older calibration), portrait (90).
//                - No scope: horizon level, as the phone's own camera: the quarter turn nearest the live roll, changed
//                  only 15 degrees past the half-way line (no flicker; the iPhone's margin), the last hold kept while
//                  the phone lies nearly flat (LevelMath's cut-off |z|/|g| > 0.85, about 32 degrees from flat).
//                - Orientation values: JPEG_ORIENTATION / DNG / TIFF / video orientation hint for a hold, from the
//                  sensor's orientation and the display's rotation (a landscape-native tablet shown in portrait, D5);
//                  the upright (screen) orientation all live-picture maths use; the level's roll on the screen.
//                - AutoAspect: Aspect ratio Auto (Scope default): the Eyepiece square while the eyepiece circle is
//                  visible, the whole picture once zoomed in so far that the picture fills the frame, with a margin.
//                - Log lines with the iPhone's words and codes (Design/Phone-Hold.md section 5): "PHONE_HOLD" at each
//                  press and each No scope change; Auto's "ASPECT_RATIO" change and "ASPECT_CROP" press lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, build 13 Android hold)
// Created: 2026-12-31

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.roundToInt

/** Where a hold came from (the log says it at every press; the iPhone's PhoneHold.Source words, Design/Phone-Hold.md). */
enum class HoldSource(val word: String) {
    /** Scope: the roll "Calibrate scope level" measured, rounded to a quarter turn. */
    SCOPE_CALIBRATION("the scope level calibration"),
    /** Scope without a calibration: portrait. */
    SCOPE_PORTRAIT("no scope level calibration: portrait"),
    /**
     * Scope with a calibration that has no roll: made before build 13 (the iPhone's words), or (Android) with the phone
     * lying nearly flat while calibrating (its calibration line says so).
     */
    SCOPE_NO_ROLL("a scope level calibration made before build 13 (no hold recorded): portrait"),
    /** No scope: the live horizon-level reading. */
    HORIZON("the phone's hold"),
    /** No scope with the phone nearly flat: the hold before it lay flat. */
    HORIZON_FLAT("kept from before the phone faced up or down"),
    /** No scope before the first reading (or no accelerometer): portrait (Android only). */
    NO_READING("no gravity reading yet: portrait"),
    /** Debug builds: the device test's diagFakeHold. */
    FAKE("-diagFakeHold (test)");
}

/** A hold with its source and the roll it came from (degrees, clockwise positive; null when none). */
data class ShotHold(val angle: Int, val source: HoldSource, val rollDeg: Double? = null) {
    val isUpright: Boolean get() = angle == PhoneHold.UPRIGHT
    /** Saved photos come out landscape (wider than tall) at this hold. */
    val isSideways: Boolean get() = angle == 0 || angle == 180

    companion object {
        val PORTRAIT = ShotHold(PhoneHold.UPRIGHT, HoldSource.SCOPE_PORTRAIT)
    }
}

object PhoneHold {
    const val UPRIGHT = 90
    const val CODE = "PHONE_HOLD"
    /** No scope: how far past the half-way line (45 degrees) the roll must go before the hold changes (the iPhone's 15). */
    const val SWITCH_PAST_DEG = 15.0

    /** 0..359. */
    fun norm(deg: Int): Int = ((deg % 360) + 360) % 360

    /** A stored or sent hold: 0, 90, 180 or 270; anything else (or none) is upright. */
    fun valid(v: Int?): Int = if (v != null && v in setOf(0, 90, 180, 270)) v else UPRIGHT

    /** The hold for a roll (clockwise positive, as LevelMath and the screen see it): the nearest quarter turn. */
    fun fromRoll(rollDeg: Double): Int {
        if (!rollDeg.isFinite()) return UPRIGHT
        return norm(UPRIGHT + ((LevelMath.normalised(rollDeg) / 90.0).roundToInt()) * 90)
    }

    /** The roll at the middle of a hold (upright 0, top to the right +90, top to the left −90, upside down 180). */
    fun rollOf(hold: Int): Double = LevelMath.normalised((norm(hold) - UPRIGHT).toDouble())

    /**
     * No scope: the next hold from the one in use and a new roll (null: phone nearly flat, keep it). Changes only once
     * the roll is [SWITCH_PAST_DEG] past the half-way line to the next quarter turn.
     */
    fun next(current: Int?, rollDeg: Double?): Int? {
        if (rollDeg == null || !rollDeg.isFinite()) return current
        if (current == null) return fromRoll(rollDeg)
        val off = abs(LevelMath.normalised(rollDeg - rollOf(current)))
        return if (off > 45.0 + SWITCH_PAST_DEG) fromRoll(rollDeg) else current
    }

    /**
     * Scope: the hold from the calibration ([calibrated]: a scope level calibration exists; [rollDeg]: the phone's roll
     * it measured on the screen, null when it has none). Never live gravity.
     */
    fun scope(calibrated: Boolean, rollDeg: Double?, fake: Int? = null): ShotHold = when {
        fake != null -> ShotHold(valid(fake), HoldSource.FAKE)
        !calibrated -> ShotHold(UPRIGHT, HoldSource.SCOPE_PORTRAIT)
        rollDeg == null || !rollDeg.isFinite() -> ShotHold(UPRIGHT, HoldSource.SCOPE_NO_ROLL)
        else -> ShotHold(fromRoll(rollDeg), HoldSource.SCOPE_CALIBRATION, rollDeg)
    }

    /** No scope: the hold to use from the tracked one ([tracked], null before any reading) and the phone flat now. */
    fun noScope(tracked: Int?, flatNow: Boolean, rollDeg: Double?, fake: Int? = null): ShotHold = when {
        fake != null -> ShotHold(valid(fake), HoldSource.FAKE)
        tracked == null -> ShotHold(UPRIGHT, HoldSource.NO_READING)
        flatNow -> ShotHold(tracked, HoldSource.HORIZON_FLAT)
        else -> ShotHold(tracked, HoldSource.HORIZON, rollDeg)
    }

    // ---- orientation values ------------------------------------------------------------------------------------------

    /**
     * The upright orientation of the camera's frames on this screen: how far (clockwise) the sensor's picture is turned
     * to stand upright on the app's screen. The sensor's own orientation on a phone (display rotation 0); a
     * landscape-native tablet shown in portrait (display rotation 90 or 270) takes the display's rotation off (D5).
     * Back camera (the only one the app uses).
     */
    fun uprightOrientation(sensorOrientation: Int, displayRotationDeg: Int): Int = norm(sensorOrientation - displayRotationDeg)

    /**
     * The orientation written into a photo (JPEG_ORIENTATION, EXIF/DNG/TIFF tag, video orientation hint) for [hold],
     * from the frames' upright orientation on the screen ([uprightOrientation]). Upright (90): the screen's own; turned
     * a quarter clockwise (180): one more quarter turn; and so on. The same as Camera2's documented rule
     * (sensor orientation + the device's clockwise turn from its natural orientation; that turn is
     * hold − 90 − display rotation).
     */
    fun outputOrientation(uprightOrientation: Int, hold: Int): Int = norm(uprightOrientation + norm(hold) - UPRIGHT)

    /** The phone's roll as the screen sees it, from the accelerometer's (device axes) and the display's rotation. */
    fun screenRoll(deviceRollDeg: Double, displayRotationDeg: Int): Double = LevelMath.normalised(deviceRollDeg + displayRotationDeg)

    /** How far an icon turns (Compose rotationZ, clockwise positive, −180..180) to stay readable at [hold]. */
    fun iconTurn(hold: Int): Float {
        var t = norm(UPRIGHT - norm(hold))
        if (t > 180) t -= 360
        return t.toFloat()
    }

    /** How far a remote turns the camera's (portrait) picture clockwise to show it upright at [hold] (0, 90, 180, 270). */
    fun remoteTurn(hold: Int): Int = norm(UPRIGHT - norm(hold))

    /** Display rotation constants (Surface.ROTATION_0..270) in degrees. */
    fun rotationDegrees(surfaceRotation: Int): Int = when (surfaceRotation) { 1 -> 90; 2 -> 180; 3 -> 270; else -> 0 }

    /**
     * D5: how the live preview (a TextureView) is corrected when the display is rotated from the device's natural
     * orientation (a landscape-native tablet shown in portrait). The camera's frames arrive upright for the NATURAL
     * orientation, stretched over the view. [contentW] x [contentH]: their true shape in that orientation (the preview
     * buffer [bufferW] x [bufferH], given in the sensor's layout, turned by the sensor's own orientation); the view is
     * first mapped onto that shape (undoing the stretch), then turned by [rotateDeg] (minus the display's rotation) and
     * scaled by [scale] about the centre to fill the view. Null: nothing to correct (display not rotated: every phone).
     */
    data class PreviewFix(val contentW: Float, val contentH: Float, val rotateDeg: Int, val scale: Float)

    fun previewFix(viewW: Float, viewH: Float, bufferW: Int, bufferH: Int, rawSensorOrientation: Int, displayRotationDeg: Int): PreviewFix? {
        val rot = norm(displayRotationDeg)
        if (rot == 0 || viewW <= 0f || viewH <= 0f || bufferW <= 0 || bufferH <= 0) return null
        val quarterSensor = norm(rawSensorOrientation) % 180 != 0
        val cw = (if (quarterSensor) bufferH else bufferW).toFloat()
        val ch = (if (quarterSensor) bufferW else bufferH).toFloat()
        val quarterDisplay = rot % 180 != 0
        val shownW = if (quarterDisplay) ch else cw
        val shownH = if (quarterDisplay) cw else ch
        val scale = max(viewW / shownW, viewH / shownH)
        var turn = norm(-rot)
        if (turn > 180) turn -= 360
        return PreviewFix(cw, ch, turn, scale)
    }

    // ---- log lines (always on) ---------------------------------------------------------------------------------------

    /** "upright", "sideways, top to the left", "upside down", "sideways, top to the right" (the iPhone's words). */
    fun name(hold: Int): String = when (norm(hold)) {
        0 -> "sideways, top to the left"
        180 -> "sideways, top to the right"
        270 -> "upside down"
        else -> "upright"
    }

    /**
     * One press, the iPhone's line: "phone hold: 0° (sideways, top to the left) from the phone's hold, No scope, for
     * single [PHONE_HOLD]" (the orientation written and the roll are in the event's own fields).
     */
    fun pressLine(shot: String, hold: ShotHold, scope: Boolean): String =
        "phone hold: ${hold.angle}° (${name(hold.angle)}) from ${hold.source.word}, ${if (scope) "Scope" else "No scope"}, for $shot [$CODE]"

    /** Once per No scope change, the iPhone's line: "phone hold changed: 90° -> 0° (sideways, top to the left), roll -64.0° [PHONE_HOLD]". */
    fun changedLine(from: Int?, to: Int, rollDeg: Double): String =
        String.format(java.util.Locale.US, "phone hold changed: %s -> %d° (%s), roll %.1f° [%s]",
            from?.let { "$it°" } ?: "none", to, name(to), rollDeg, CODE)

    /** The display and sensor at camera open (D5): what the live-picture maths and the photos use. */
    fun displayLine(sensorOrientation: Int, displayRotationDeg: Int, windowWdp: Int, windowHdp: Int): String {
        val upright = uprightOrientation(sensorOrientation, displayRotationDeg)
        val landscapePicture = upright == 0 || upright == 180
        return "phone hold: sensor $sensorOrientation°, display rotation $displayRotationDeg°, upright $upright°, window ${windowWdp}x$windowHdp dp" +
            (if (landscapePicture) "; WARNING the camera's picture is landscape on this portrait screen" else "") + " [$CODE]"
    }
}

/** Every saved photo's way up, the iPhone's line (Design/Phone-Hold.md section 5). */
object PhotoOrientationLine {
    /** "photo orientation [PHOTO_ORIENTATION] name=… stored=4032x3024 exif=6 upright=3024x4032 portrait". */
    fun text(name: String?, storedW: Int, storedH: Int, exif: Int): String {
        if (storedW <= 0 || storedH <= 0) return "photo orientation [PHOTO_ORIENTATION] name=${name ?: "-"} unreadable"
        val turned = exif in 5..8
        val uw = if (turned) storedH else storedW
        val uh = if (turned) storedW else storedH
        val shape = if (uw > uh) "landscape" else if (uw == uh) "square" else "portrait"
        return "photo orientation [PHOTO_ORIENTATION] name=${name ?: "-"} stored=${storedW}x$storedH exif=$exif upright=${uw}x$uh $shape"
    }
}

// ---- Aspect ratio Auto (Scope's default) ----------------------------------------------------------------------------

/** What Auto chose and why. */
data class AutoShape(val shape: AspectRatio, val reason: String, val coverage: Double?)

object AutoAspect {
    /**
     * The circle covers the frame (every corner inside it) from this share on: the picture fills the frame, so Auto
     * saves the whole picture. Coverage = the circle's radius over the distance from its centre to the farthest corner.
     */
    const val WHOLE_FROM = 1.0
    /** Back to the Eyepiece square only below this (the margin, so it does not flip near the change-over). */
    const val SQUARE_BELOW = 0.9

    /** Coverage of the upright portrait frame ([frameAspect] wide per 1 high) by [circle]; null without a circle. */
    fun coverage(circle: PictureCircle?, frameAspect: Double): Double? {
        if (circle == null || !circle.radius.isFinite() || circle.radius <= 0 || frameAspect <= 0) return null
        val cx = circle.centreX * frameAspect; val cy = circle.centreY
        val far = max(max(hypot(cx, cy), hypot(frameAspect - cx, cy)), max(hypot(cx, 1 - cy), hypot(frameAspect - cx, 1 - cy)))
        if (far <= 0) return null
        return circle.radius / far
    }

    /**
     * The shape from the one shown before ([previous], null at first) and the circle's coverage now. Coverage grows
     * with the zoom in step (the radius scales with it), so these are the iPhone's rules in its terms: whole from the
     * fit zoom, square again below 0.9 of it; no circle seen: the whole picture (nothing cut on a guess). The reasons
     * use the iPhone's words with coverage in place of the zoom.
     */
    fun decide(previous: AspectRatio?, coverage: Double?): AutoShape {
        if (coverage == null) return AutoShape(AspectRatio.FOUR_THREE, "no eyepiece circle seen", null)
        val f = { v: Double -> String.format(java.util.Locale.US, "%.2f", v) }
        return when {
            coverage >= WHOLE_FROM -> AutoShape(AspectRatio.FOUR_THREE,
                "zoomed in to fill the frame (coverage ${f(coverage)}, the circle fills it from ${f(WHOLE_FROM)})", coverage)
            previous == AspectRatio.FOUR_THREE && coverage >= SQUARE_BELOW -> AutoShape(AspectRatio.FOUR_THREE,
                "inside the change-over margin (coverage ${f(coverage)}, square again below ${f(SQUARE_BELOW)})", coverage)
            else -> AutoShape(AspectRatio.EYEPIECE_SQUARE,
                "eyepiece circle visible (coverage ${f(coverage)}, the circle fills the frame from ${f(WHOLE_FROM)})", coverage)
        }
    }

    /** A change of Auto's shape, the iPhone's line: "aspect ratio: Auto now Eyepiece square: eyepiece circle visible (…) [ASPECT_RATIO]". */
    fun changedLine(shape: AutoShape): String = "aspect ratio: Auto now ${shape.shape.recordName}: ${shape.reason} [ASPECT_RATIO]"

    /** At a press, the iPhone's line: "aspect ratio: Auto at the press (single): 4:3, zoomed in to fill the frame (…) [ASPECT_CROP]". */
    fun pressLine(shape: AutoShape, shot: String): String =
        "aspect ratio: Auto at the press ($shot): ${shape.shape.recordName}, ${shape.reason} [ASPECT_CROP]"
}
