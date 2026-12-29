// File: android/app/src/main/java/com/searchingfool/justscope/CameraProfile.kt
// Description: Camera profile for testing on the emulator (operator, 2026-12-24: "make sure that the emulator is
//              accurately considering all of the real camera parameters"). The emulator's camera has fixed, simple
//              limits; a profile makes the app show and limit its controls exactly as on a real phone:
//              zoom range (and the main-lens limit), manual focus and its range, manual exposure with ISO and
//              shutter ranges, EV range and step, exposure / white-balance locks, manual white balance, RAW.
//              Two formats are read from <files>/camera-profile.json (pushed by tools/load_camera_profile.sh):
//              - a full camera report from a real phone ("justscope-camera-report-1", what Send diagnostics
//                sends): values are taken from the phone's logical back camera and its physical lenses;
//              - a short profile ("justscope-camera-profile-1") with only the fields known, e.g. an estimate.
//              Fields a profile lacks keep the emulator's own values. Requests to the camera are still limited
//              to what the emulator's camera really supports (CameraController keeps both), so a profile can
//              never make the emulator fail. Debug builds only; logged with the source of every value.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

data class CameraProfile(
    val name: String,
    val source: String,
    val zoomMax: Float? = null,
    val manualFocus: Boolean? = null,
    val minFocusDiopters: Float? = null,
    val manualExposure: Boolean? = null,
    val isoMin: Int? = null,
    val isoMax: Int? = null,
    val exposureMinNs: Long? = null,
    val exposureMaxNs: Long? = null,
    val evMin: Int? = null,
    val evMax: Int? = null,
    val evStep: Float? = null,
    val aeLock: Boolean? = null,
    val awbLock: Boolean? = null,
    val manualWb: Boolean? = null,
    val raw: Boolean? = null,
    /** E23 No scope: the logical camera's zoom ratio range and its lens buttons (ratios), so the lens buttons show on the
     *  emulator as on the phone. Short profile: "zoomRatioRange": [0.5, 30], "lensRatios": [0.5, 1, 5]. */
    val zoomMin: Float? = null,
    val zoomMaxAll: Float? = null,
    val lenses: List<LensButton>? = null,
) {
    /** The phone's caps as the profile describes them; outputs, sizes and zoom method stay the emulator's. */
    fun applyTo(hw: CameraCaps): CameraCaps = hw.copy(
        zoomMax = zoomMax ?: hw.zoomMax,
        zoomMin = zoomMin ?: hw.zoomMin,
        zoomMaxAll = zoomMaxAll ?: maxOf(hw.zoomMaxAll, zoomMax ?: hw.zoomMax),
        lenses = lenses ?: hw.lenses,
        manualFocus = manualFocus ?: hw.manualFocus,
        minFocusDiopters = minFocusDiopters ?: hw.minFocusDiopters,
        manualExposure = manualExposure ?: hw.manualExposure,
        isoMin = isoMin ?: hw.isoMin, isoMax = isoMax ?: hw.isoMax,
        exposureMinNs = exposureMinNs ?: hw.exposureMinNs,
        exposureMaxNs = minOf(exposureMaxNs ?: hw.exposureMaxNs, 1_000_000_000L),
        evMin = evMin ?: hw.evMin, evMax = evMax ?: hw.evMax, evStep = evStep ?: hw.evStep,
        aeLock = aeLock ?: hw.aeLock, awbLock = awbLock ?: hw.awbLock, manualWb = manualWb ?: hw.manualWb,
        raw = raw ?: hw.raw,
    )

    /** Which fields the profile set (for the log). */
    fun fieldsSet(): List<String> = listOfNotNull(
        zoomMax?.let { "zoomMax" }, manualFocus?.let { "manualFocus" }, minFocusDiopters?.let { "minFocusDiopters" },
        manualExposure?.let { "manualExposure" }, isoMin?.let { "iso" }, exposureMinNs?.let { "exposure" },
        evMin?.let { "ev" }, aeLock?.let { "aeLock" }, awbLock?.let { "awbLock" }, manualWb?.let { "manualWb" }, raw?.let { "raw" },
        zoomMin?.let { "zoomRatioRange" }, lenses?.let { "lenses" })

    companion object {
        const val FILE = "camera-profile.json"

        fun load(context: Context): CameraProfile? {
            if (!BuildConfig.DEBUG) return null
            val f = File(context.filesDir, FILE)
            if (!f.isFile) return null
            return try {
                parse(f.readText()).also { p ->
                    DiagnosticsLog.info("profile.loaded", mapOf("name" to p.name, "source" to p.source, "fields" to p.fieldsSet().joinToString()))
                }
            } catch (e: Exception) {
                DiagnosticsLog.error("profile.unreadable", mapOf("code" to "PROFILE_UNREADABLE"), e)
                null
            }
        }

        fun parse(text: String): CameraProfile {
            val o = JSONObject(text)
            return when (o.optString("format")) {
                "justscope-camera-profile-1" -> fromShort(o)
                "justscope-camera-report-1" -> fromReport(o)
                else -> throw IllegalArgumentException("unknown profile format '${o.optString("format")}'")
            }
        }

        private fun fromShort(o: JSONObject) = CameraProfile(
            name = o.optString("name", "profile"), source = o.optString("source", "unknown"),
            zoomMax = o.optFloatOrNull("zoomMax"), manualFocus = o.optBoolOrNull("manualFocus"),
            minFocusDiopters = o.optFloatOrNull("minFocusDiopters"), manualExposure = o.optBoolOrNull("manualExposure"),
            isoMin = o.optIntOrNull("isoMin"), isoMax = o.optIntOrNull("isoMax"),
            exposureMinNs = o.optLongOrNull("exposureMinNs"), exposureMaxNs = o.optLongOrNull("exposureMaxNs"),
            evMin = o.optIntOrNull("evMin"), evMax = o.optIntOrNull("evMax"), evStep = o.optFloatOrNull("evStep"),
            aeLock = o.optBoolOrNull("aeLock"), awbLock = o.optBoolOrNull("awbLock"), manualWb = o.optBoolOrNull("manualWb"),
            raw = o.optBoolOrNull("raw"),
            zoomMin = o.optJSONArray("zoomRatioRange")?.optDouble(0)?.toFloat(),
            zoomMaxAll = o.optJSONArray("zoomRatioRange")?.optDouble(1)?.toFloat(),
            lenses = o.optJSONArray("lensRatios")?.let { a -> lensButtons((0 until a.length()).map { a.getDouble(it).toFloat() }) },
        )

        /** Lens buttons from a profile's ratios (below 1 = ultra wide, 1 = main, above = telephoto); none for one ratio. */
        fun lensButtons(ratios: List<Float>): List<LensButton> {
            val b = ratios.distinct().sorted().map { r ->
                LensButton(when { r < 0.95f -> LensKind.ULTRA_WIDE; r > 1.05f -> LensKind.TELE; else -> LensKind.WIDE }, r)
            }
            return if (b.size < 2) emptyList() else b
        }

        // Camera2 constants, so parsing needs no Android classes.
        private const val FACING_BACK = 1
        private const val CAP_MANUAL_SENSOR = 1
        private const val CAP_MANUAL_POST = 2
        private const val CAP_RAW = 3
        private const val CAP_LOGICAL = 11
        private const val LEVEL_3 = 3
        private const val AWB_OFF = 0

        private fun fromReport(o: JSONObject): CameraProfile {
            val cams = o.getJSONObject("cameras")
            val back = cams.keys().asSequence().filter { cams.getJSONObject(it).optInt("android.lens.facing", -1) == FACING_BACK }.toList()
            require(back.isNotEmpty()) { "no back camera in the report" }
            val id = back.firstOrNull { ints(cams.getJSONObject(it), "android.request.availableCapabilities").contains(CAP_LOGICAL) } ?: back.first()
            val c = cams.getJSONObject(id)
            val capsList = ints(c, "android.request.availableCapabilities")
            val manualSensor = capsList.contains(CAP_MANUAL_SENSOR)
            val zoom = range(c.optString("android.control.zoomRatioRange", ""))
            val maxDigital = c.optDouble("android.scaler.availableMaxDigitalZoom", 1.0).toFloat()
            var zoomMax = zoom?.second?.toFloat() ?: maxDigital
            // Main-lens limit from the physical lenses, as on the phone itself.
            val physical = c.optJSONArray("physicalCameraIds")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
            val eqs = physical.mapNotNull { pid ->
                val pc = cams.optJSONObject(pid) ?: return@mapNotNull null
                val f = pc.optJSONArray("android.lens.info.availableFocalLengths")?.optDouble(0)?.toFloat() ?: return@mapNotNull null
                val s = sizeF(pc.optString("android.sensor.info.physicalSize", "")) ?: return@mapNotNull null
                CameraMath.equivalentFocal(f, s.first, s.second)
            }
            var lenses: List<LensButton> = emptyList()
            val ratioMax = zoomMax
            if (zoom != null && eqs.size >= 2) {
                val main = CameraMath.mainLensIndex(eqs)
                zoomMax = CameraMath.mainLensZoomLimit(eqs[main], eqs.filterIndexed { i, _ -> i != main }, zoomMax)
                // E23 No scope: the phone's lens buttons, computed as the phone itself does (LensChoice).
                lenses = LensChoice.buttons(eqs, main, zoom.first.toFloat(), zoom.second.toFloat())
            }
            val iso = intRange(c.optString("android.sensor.info.sensitivityRange", ""))
            val exp = range(c.optString("android.sensor.info.exposureTimeRange", ""))
            val ev = intRange(c.optString("android.control.aeCompensationRange", ""))
            val minFocus = c.optDouble("android.lens.info.minimumFocusDistance", 0.0).toFloat()
            val level = c.optInt("android.info.supportedHardwareLevel", -1)
            return CameraProfile(
                name = "${o.optString("manufacturer")} ${o.optString("model")} (Android ${o.optString("android")})",
                source = "camera report, camera $id",
                zoomMax = zoomMax,
                manualFocus = manualSensor && minFocus > 0f,
                minFocusDiopters = minFocus,
                manualExposure = manualSensor && iso != null && exp != null,
                isoMin = iso?.first, isoMax = iso?.second,
                exposureMinNs = exp?.first?.toLong(), exposureMaxNs = exp?.second?.toLong(),
                evMin = ev?.first, evMax = ev?.second,
                evStep = if (c.has("android.control.aeCompensationStep")) c.optDouble("android.control.aeCompensationStep").toFloat() else null,
                aeLock = c.optBoolean("android.control.aeLockAvailable"),
                awbLock = c.optBoolean("android.control.awbLockAvailable"),
                manualWb = capsList.contains(CAP_MANUAL_POST) && ints(c, "android.control.awbAvailableModes").contains(AWB_OFF),
                raw = capsList.contains(CAP_RAW) && level == LEVEL_3,
                zoomMin = zoom?.first?.toFloat(), zoomMaxAll = ratioMax, lenses = lenses,
            )
        }

        private fun ints(o: JSONObject, key: String): List<Int> =
            o.optJSONArray(key)?.let { a -> (0 until a.length()).map { a.optInt(it) } } ?: emptyList()

        /** "[1.0, 30.0]" → (1.0, 30.0). */
        fun range(s: String): Pair<Double, Double>? {
            val p = s.trim().removePrefix("[").removeSuffix("]").split(",").map { it.trim() }
            if (p.size != 2) return null
            val a = p[0].toDoubleOrNull() ?: return null; val b = p[1].toDoubleOrNull() ?: return null
            return a to b
        }

        fun intRange(s: String) = range(s)?.let { it.first.toInt() to it.second.toInt() }

        /** "9.8x7.4" → (9.8, 7.4). */
        fun sizeF(s: String): Pair<Float, Float>? {
            val p = s.split("x")
            if (p.size != 2) return null
            return (p[0].toFloatOrNull() ?: return null) to (p[1].toFloatOrNull() ?: return null)
        }

        private fun JSONObject.optFloatOrNull(k: String) = if (has(k)) optDouble(k).toFloat() else null
        private fun JSONObject.optIntOrNull(k: String) = if (has(k)) optInt(k) else null
        private fun JSONObject.optLongOrNull(k: String) = if (has(k)) optLong(k) else null
        private fun JSONObject.optBoolOrNull(k: String) = if (has(k)) optBoolean(k) else null
    }
}
