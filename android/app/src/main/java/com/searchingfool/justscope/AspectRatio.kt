// File: android/app/src/main/java/com/searchingfool/justscope/AspectRatio.kt
// Description: Photo aspect ratio (operator 2026-12-30: "we need to be able to change the aspect ratio too"). Android
//              port of the iPhone's DigiScope/AspectRatio.swift: the same names, numbers and log lines.
//                - AspectRatio: 4:3 (the whole sensor, default), 3:2, 16:9, 1:1, and in Scope only "Eyepiece square" (a
//                  square around the eyepiece circle the app already finds, EyepieceRing.kt);
//                - AspectCrop: the crop as a rectangle of the upright portrait live picture (0..1, origin top left), the
//                  same space the preview, the remote's picture and the saved photo use, so the live mask and the photo
//                  agree;
//                - photoRect: that rectangle in a saved photo's upright pixels;
//                - AspectRing: the eyepiece ring (kept in zoom-1 sensor-layout terms, EyepieceRing.kt) as a circle of
//                  the upright portrait picture at the zoom the photo is taken at (Android only: the iPhone's ring is
//                  already in that space);
//                - AspectRatioLog: the always-on log lines ("ASPECT_RATIO", "ASPECT_CROP").
//              Photos only: the camera's format is not changed (no session restart, stacking margins as they were);
//              the photo is cropped when it is saved, RAW stays the whole frame, video and timelapse are not cropped.
//              Pure Kotlin, unit-tested in AspectRatioTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/aspectratio)
// Created: 2026-12-30
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): Auto ("auto", Czech "Automaticky"), Scope's default (absent in Scope = Auto, a
//               stored value kept; No scope keeps 4:3): the Eyepiece square while the eyepiece circle is visible, the whole
//               picture once the picture fills the frame (AutoAspect, PhoneHold.kt); the crop's hold is the phone's hold
//               at the press for every photo, live-picture frames included (they are saved horizon-level now)

package com.searchingfool.justscope

import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

// ---- the choice ---------------------------------------------------------------------------------------------------

enum class AspectRatio(val raw: String) {
    /** Scope only, Scope's default: the Eyepiece square while the eyepiece circle shows, else the whole picture (AutoAspect). */
    AUTO("auto"),
    FOUR_THREE("4:3"),
    THREE_TWO("3:2"),
    SIXTEEN_NINE("16:9"),
    SQUARE("1:1"),
    /** Scope only: a square around the eyepiece's image circle, sized to its diameter. */
    EYEPIECE_SQUARE("eyepiece");

    /** Short side over long side (1 for the squares). The ratio follows the photo: 16:9 held upright is 9:16. */
    val shortOverLong: Double
        get() = when (this) {
            AUTO, FOUR_THREE -> 3.0 / 4
            THREE_TWO -> 2.0 / 3
            SIXTEEN_NINE -> 9.0 / 16
            SQUARE, EYEPIECE_SQUARE -> 1.0
        }

    /** English, for the log and the setup record in photos (not translated: other programs read them). */
    val recordName: String get() = when (this) { EYEPIECE_SQUARE -> "Eyepiece square"; AUTO -> "Auto"; else -> raw }

    /**
     * Saved in configurations only when not the mode's default ([defaultFor]: Auto in Scope, 4:3 in No scope), so older
     * saves compare equal; an explicit 4:3 in Scope is stored.
     */
    fun storedValue(scopeMode: String?): String? = if (this == defaultFor(scopeMode)) null else raw

    companion object {
        /** The whole sensor: No scope's default, and what an unknown value reads as. */
        val STANDARD = FOUR_THREE

        /** A mode's default (raw ScopeMode value): Auto in Scope (also when absent: Scope is the app's default), 4:3 in No scope. */
        fun defaultFor(scopeMode: String?): AspectRatio = if (scopeMode == "noScope") FOUR_THREE else AUTO

        /** A stored value, or the mode's default when there is none (absent in Scope = Auto); unknown = 4:3. */
        fun stored(raw: Any?, scopeMode: String?): AspectRatio = if (raw == null) defaultFor(scopeMode) else from(raw)

        /** The settings key (camera settings, configurations) and the remote's state field. */
        const val KEY = "aspectRatio"

        /** A stored or sent value; null or unknown (a newer phone's) reads as 4:3. */
        fun from(raw: Any?): AspectRatio = entries.firstOrNull { it.raw == raw } ?: STANDARD

        /** The choices offered in a mode (raw ScopeMode value "scope" / "noScope"): Auto and Eyepiece square only in Scope. */
        fun offered(scopeMode: String?): List<AspectRatio> =
            if (scopeMode == "noScope") entries.filter { it != EYEPIECE_SQUARE && it != AUTO } else entries.toList()

        /**
         * The value a mode can use: Eyepiece square in No scope becomes 1:1 (the nearest; a configuration saved in Scope
         * and loaded in No scope, or an older remote's command), Auto becomes 4:3 (No scope's default: no eyepiece).
         */
        fun usable(ratio: AspectRatio, scopeMode: String?): AspectRatio = when {
            ratio in offered(scopeMode) -> ratio
            ratio == AUTO -> FOUR_THREE
            else -> SQUARE
        }
    }
}

// ---- the crop -----------------------------------------------------------------------------------------------------

/** A rectangle in a saved photo's upright pixels (origin top left). */
data class PhotoRect(val x: Int, val y: Int, val width: Int, val height: Int)

/** A crop of the upright portrait live picture (0..1 of its width and height, origin top left). */
data class AspectCrop(
    val ratio: AspectRatio,
    val x: Double,
    val y: Double,
    val width: Double,
    val height: Double,
    /** Eyepiece square only: "ring" (around the circle found), "centre" (no ring: the frame's centre); else "frame". */
    val source: String,
    /** Eyepiece square only: the square was larger than the frame and was made smaller to fit, or moved to stay in it. */
    val clamped: Boolean = false,
    /**
     * The phone's hold when the photo was taken, as the camera's horizon-level capture angle (90 upright, 270 upside
     * down, 0 and 180 sideways; PhoneHold.kt): only an off-centre square needs it.
     */
    val captureAngle: Double = 90.0,
    /** Chosen by Auto (Scope's default): the log says so; the setup record names the shape saved. */
    val auto: Boolean = false,
) {
    /** The whole picture (nothing to crop). */
    val isWhole: Boolean get() = width >= 0.9999 && height >= 0.9999

    /**
     * The same rectangle in a saved photo's upright pixels (origin top left), whole pixels inside the photo.
     * Centred ratios: exact from the photo's own size (keep the long side, short = long × ratio; when that is more than
     * the short side keep the short side; 1:1 the short side square), centred. Eyepiece square: the normalised rectangle;
     * an upright photo (taller than wide) is the live picture's space; held upside down (angle 270) it is turned round;
     * a sideways photo (wider than tall) is the sensor's own space turned by the capture angle (0: the live picture's y
     * runs left to right across the photo, its x from the bottom up; 180 the opposite).
     */
    fun photoRect(pw: Int, ph: Int): PhotoRect {
        if (pw <= 0 || ph <= 0) return PhotoRect(0, 0, max(pw, 0), max(ph, 0))
        if (ratio != AspectRatio.EYEPIECE_SQUARE) {
            // Centred: exact from the photo's own size (a photo that is not 4:3 still gets the ratio asked).
            val long = max(pw, ph).toDouble(); val short = min(pw, ph).toDouble()
            var keepLong = long; var keepShort = long * ratio.shortOverLong
            if (keepShort > short) { keepShort = short; keepLong = short / ratio.shortOverLong }
            var cl = min(swiftRound(keepLong), max(pw, ph)); var cs = min(swiftRound(keepShort), min(pw, ph))
            if (ratio == AspectRatio.SQUARE) { val s = min(cl, cs); cl = s; cs = s }
            val (rw, rh) = if (pw >= ph) cl to cs else cs to cl
            return PhotoRect((pw - rw) / 2, (ph - rh) / 2, rw, rh)
        }
        var nx = x; var ny = y; var nw = width; var nh = height
        val angle = swiftRound(captureAngle) % 360
        if (ph >= pw) {
            if (angle == 270) { nx = 1 - x - width; ny = 1 - y - height }
        } else if (angle == 180) {
            // Turned the other way: the live picture's y runs right to left across the photo, its x top to bottom.
            nx = 1 - y - height; ny = x; nw = height; nh = width
        } else {
            // The sensor's own orientation (angle 0): the live picture's y runs left to right, its x from the bottom up.
            nx = y; ny = 1 - x - width; nw = height; nh = width
        }
        val w = pw.toDouble(); val h = ph.toDouble()
        var rw = swiftRound(nw * w); var rh = swiftRound(nh * h)
        rw = max(1, min(pw, rw)); rh = max(1, min(ph, rh))
        // A square stays square in pixels (rounding the two sides apart could differ by one).
        val s = min(rw, rh); rw = s; rh = s
        var rx = swiftRound(nx * w); var ry = swiftRound(ny * h)
        rx = max(0, min(pw - rw, rx)); ry = max(0, min(ph - rh, ry))
        return PhotoRect(rx, ry, rw, rh)
    }

    /** The rectangle as sent to the remotes: [x, y, width, height] of the portrait picture, 4 decimals. */
    val sent: List<Double> get() = listOf(x, y, width, height).map { swiftRound(it * 10_000).toDouble() / 10_000 }

    /**
     * This crop for frames from the live picture (pre-capture, high-speed burst, the remote's seen frame): since build
     * 13 they are saved at the phone's hold like every other photo (PhoneHold.kt), so the crop is the same.
     */
    val forLiveFrames: AspectCrop get() = this

    /** This crop at the phone's hold [hold] (PhoneHold angle). */
    fun atHold(hold: Int): AspectCrop = copy(captureAngle = hold.toDouble())

    companion object {
        /** Highest quality used when a cropped photo is encoded again (Android saves JPEG: quality 95). */
        const val ENCODE_QUALITY = 95

        /** The live picture's shape on Android: the 4:3 sensor upright (the preview box is 3:4). */
        const val FRAME_ASPECT = 0.75

        /**
         * The centred crop for a ratio in a portrait picture [frameAspect] wide per 1 high (0.75 for the 4:3 sensor).
         * Keeps the whole long side, or the whole short side for the squares.
         */
        fun centred(ratio: AspectRatio, frameAspect: Double): AspectCrop {
            val r = ratio.shortOverLong   // the crop is portrait in a portrait picture: width / height = r
            var w = 1.0; var h = 1.0
            if (r <= frameAspect) w = r / frameAspect else h = frameAspect / r
            return AspectCrop(ratio, (1 - w) / 2, (1 - h) / 2, w, h, "frame")
        }

        /**
         * Eyepiece square: the square around a circle (centre as fractions of the picture, radius as a fraction of its
         * height, both at the zoom the photo is taken at), sized to its diameter, made smaller when larger than the
         * picture and moved to stay inside it. No circle: the largest square at the picture's centre.
         */
        fun eyepiece(centreX: Double?, centreY: Double?, radius: Double?, frameAspect: Double): AspectCrop {
            if (centreX == null || centreY == null || radius == null || radius <= 0 ||
                !centreX.isFinite() || !centreY.isFinite() || !radius.isFinite()) {
                return centred(AspectRatio.SQUARE, frameAspect).copy(ratio = AspectRatio.EYEPIECE_SQUARE, source = "centre")
            }
            val biggest = min(1.0, frameAspect)          // in picture heights
            var side = 2 * radius
            var clamped = false
            if (side > biggest) { side = biggest; clamped = true }
            val w = side / frameAspect; val h = side
            val x = centreX - w / 2; val y = centreY - h / 2
            val fx = min(max(x, 0.0), 1 - w); val fy = min(max(y, 0.0), 1 - h)
            if (abs(fx - x) > 1e-9 || abs(fy - y) > 1e-9) clamped = true
            return AspectCrop(AspectRatio.EYEPIECE_SQUARE, fx, fy, w, h, "ring", clamped)
        }

        /** The crop for the setting now: centred for the ratios, around the circle for Eyepiece square. */
        fun plan(ratio: AspectRatio, frameAspect: Double, ringCentreX: Double?, ringCentreY: Double?, ringRadius: Double?): AspectCrop =
            if (ratio == AspectRatio.EYEPIECE_SQUARE) eyepiece(ringCentreX, ringCentreY, ringRadius, frameAspect)
            else centred(ratio, frameAspect)

        /** "x,y,w,h" for the setup record and the log (photo pixels). */
        fun rectText(r: PhotoRect): String = "${r.x},${r.y},${r.width},${r.height}"

        /** A rectangle the remote received, if it is a usable one. */
        fun received(v: List<Double>?): List<Double>? {
            if (v == null || v.size != 4 || !v.all { it.isFinite() } || v[2] <= 0 || v[3] <= 0 ||
                v[0] < -0.001 || v[1] < -0.001 || v[0] + v[2] > 1.001 || v[1] + v[3] > 1.001) return null
            return v
        }

        /** Swift's rounded(): half away from zero (Math.round rounds -2.5 to -2). */
        internal fun swiftRound(v: Double): Int = if (v >= 0) kotlin.math.floor(v + 0.5).toInt() else -kotlin.math.floor(-v + 0.5).toInt()
    }
}

// ---- the eyepiece ring in the picture (Android) ------------------------------------------------------------------

/** A circle in the upright portrait picture: centre as fractions of its width and height, radius a fraction of its height. */
data class PictureCircle(val centreX: Double, val centreY: Double, val radius: Double) {
    /** For the log: "centre 0.52,0.47 r 0.31". */
    val text: String get() = String.format(java.util.Locale.US, "centre %.2f,%.2f r %.2f", centreX, centreY, radius)
}

object AspectRing {
    /**
     * The zoom-1 ring [r1] (sensor layout, radius a fraction of the sensor frame's height; EyepieceRing keeps rings in
     * zoom-1 terms) as a circle of the upright portrait picture the photo is saved from: mapped to the camera's zoom
     * [cameraZoom] (EyepieceRing.mapToZoom, the iPhone's mapToZoom), turned upright by the sensor's orientation (the
     * frame's height is the upright width after a quarter turn, so the radius becomes a share of the upright height by
     * dividing by the frame's aspect), then scaled about the centre by the in-app zoom [softwareZoom] (cameras that
     * zoom in the app: the photo is the centre 1/z of the frame, the ring frames are not zoomed).
     */
    fun inPicture(r1: EyepieceRing.Ring, cameraZoom: Double, softwareZoom: Double, sensorOrientation: Int): PictureCircle {
        val r = EyepieceRing.mapToZoom(r1, cameraZoom)
        val sx = r.centreX; val sy = r.centreY
        val q = ((sensorOrientation % 360) + 360) % 360
        val (ux, uy) = when (q) {
            90 -> (1 - sy) to sx
            180 -> (1 - sx) to (1 - sy)
            270 -> sy to (1 - sx)
            else -> sx to sy
        }
        val quarter = q == 90 || q == 270
        val radius = if (quarter && r.aspect > 0) r.radius / r.aspect else r.radius
        val z = max(1.0, softwareZoom)
        return PictureCircle((ux - 0.5) * z + 0.5, (uy - 0.5) * z + 0.5, radius * z)
    }
}

// ---- log lines (always on; the iPhone writes the same words and codes) --------------------------------------------

object AspectRatioLog {
    /** A change: "aspect ratio: 4:3 -> 16:9 (asked by remote) [ASPECT_RATIO]". */
    fun changed(old: AspectRatio, new: AspectRatio, source: String, note: String = ""): String =
        "aspect ratio: ${old.recordName} -> ${new.recordName} (asked by $source)${if (note.isEmpty()) "" else "; $note"} [ASPECT_RATIO]"

    /** A refusal or a substitution: "aspect ratio: Eyepiece square not offered in No scope, 1:1 used [ASPECT_RATIO]". */
    fun substituted(asked: AspectRatio, used: AspectRatio, scopeMode: String?, source: String): String =
        "aspect ratio: ${asked.recordName} not offered in ${if (scopeMode == "noScope") "No scope" else "Scope"}, ${used.recordName} used (asked by $source) [ASPECT_RATIO]"

    /** One saved photo: "aspect ratio: photo cropped 16:9, 3024x4032 -> 2268x4032 at 378,0 (centred, hold 90°) [ASPECT_CROP]". */
    fun cropped(crop: AspectCrop, photoWidth: Int, photoHeight: Int, rect: PhotoRect, ring: String = ""): String {
        val how = when (crop.source) {
            "ring" -> "around the eyepiece circle${if (ring.isEmpty()) "" else " $ring"}${if (crop.clamped) ", clamped to the frame" else ""}"
            "centre" -> "no eyepiece circle seen, frame centre"
            else -> "centred"
        }
        return "aspect ratio: photo cropped ${if (crop.auto) "Auto as " else ""}${crop.ratio.recordName}, ${photoWidth}x$photoHeight -> ${rect.width}x${rect.height} " +
            "at ${rect.x},${rect.y} ($how, hold ${crop.captureAngle.toInt()}°) [ASPECT_CROP]"
    }

    /** A crop that could not be made: the photo is saved whole, never lost. */
    fun failed(crop: AspectCrop, reason: String): String =
        "aspect ratio: photo NOT cropped to ${crop.ratio.recordName}, saved whole: $reason [ASPECT_CROP]"
}
