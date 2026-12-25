// File: android/app/src/main/java/com/searchingfool/justscope/CameraReport.kt
// Description: Writes everything the phone reports about its cameras to <files>/diagnostics/camera-report.json:
//              every camera (including the physical lenses behind the logical back camera) and every
//              CameraCharacteristics key with its value, plus the output sizes per format. Sent with "Send
//              diagnostics", so the tester's real Pixel limits reach development; CameraProfile can then load the
//              same file on the emulator so it shows the real phone's controls and limits.
//              No serial numbers or account data: only camera properties, phone model and Android version.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.content.Context
import android.graphics.ImageFormat
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraManager
import android.hardware.camera2.params.StreamConfigurationMap
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

object CameraReport {
    const val FILE_NAME = "camera-report.json"

    fun file(context: Context) = File(File(context.filesDir, "diagnostics"), FILE_NAME)

    /** Writes the report (overwriting the previous one). Returns the file, or null if it could not be written. */
    fun write(context: Context): File? = try {
        val manager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
        val cams = JSONObject()
        val ids = LinkedHashSet<String>()
        manager.cameraIdList.forEach { id ->
            ids += id
            runCatching { ids += manager.getCameraCharacteristics(id).physicalCameraIds }
        }
        ids.forEach { id ->
            runCatching { cams.put(id, describe(manager.getCameraCharacteristics(id))) }
                .onFailure { cams.put(id, JSONObject().put("error", it.toString())) }
        }
        val root = JSONObject()
            .put("format", "justscope-camera-report-1")
            .put("app", BuildConfig.VERSION_NAME)
            .put("manufacturer", Build.MANUFACTURER)
            .put("model", Build.MODEL)
            .put("android", Build.VERSION.RELEASE)
            .put("sdk", Build.VERSION.SDK_INT)
            .put("cameraIdList", JSONArray(manager.cameraIdList.toList()))
            .put("cameras", cams)
        // Shutter delay of the latest photo this run (shot.timing), so a tester's report carries the real number.
        ShutterTiming.last?.let { root.put("lastShotTiming", JSONObject(it)) }
        val f = file(context)
        f.parentFile?.mkdirs()
        f.writeText(root.toString(1))
        DiagnosticsLog.info("camera.report_written", mapOf("cameras" to ids.size, "bytes" to f.length()))
        f
    } catch (e: Exception) {
        DiagnosticsLog.error("camera.report_failed", mapOf("code" to "CAMERA_REPORT_FAILED"), e)
        null
    }

    private fun describe(c: CameraCharacteristics): JSONObject {
        val o = JSONObject()
        for (key in c.keys) {
            val v = runCatching { c.get(key) }.getOrNull() ?: continue
            o.put(key.name, if (v is StreamConfigurationMap) streams(v) else valueText(v))
        }
        runCatching { o.put("physicalCameraIds", JSONArray(c.physicalCameraIds.toList())) }
        return o
    }

    private fun streams(m: StreamConfigurationMap): JSONObject {
        val o = JSONObject()
        val formats = mapOf("JPEG" to ImageFormat.JPEG, "YUV_420_888" to ImageFormat.YUV_420_888,
            "RAW_SENSOR" to ImageFormat.RAW_SENSOR, "PRIVATE" to ImageFormat.PRIVATE)
        formats.forEach { (name, fmt) ->
            runCatching { m.getOutputSizes(fmt) }.getOrNull()?.let { sizes -> o.put(name, JSONArray(sizes.map { it.toString() })) }
        }
        runCatching { m.highSpeedVideoSizes }.getOrNull()?.let { o.put("highSpeedVideo", JSONArray(it.map { s -> s.toString() })) }
        return o
    }

    /** Readable text for any characteristic value, including primitive and object arrays. */
    fun valueText(v: Any): Any = when (v) {
        // Rational is a Number whose text ("1/2") is not valid JSON: write its value instead.
        is android.util.Rational -> v.toDouble()
        is Float -> if (v.isFinite()) v.toDouble() else v.toString()
        is Double -> if (v.isFinite()) v else v.toString()
        is Boolean, is Number, is String -> v
        is IntArray -> JSONArray(v.toList())
        is FloatArray -> JSONArray(v.map { it.toDouble() })
        is LongArray -> JSONArray(v.toList())
        is BooleanArray -> JSONArray(v.toList())
        is ByteArray -> JSONArray(v.map { it.toInt() })
        is Array<*> -> JSONArray(v.map { it?.let { x -> valueText(x) } ?: JSONObject.NULL })
        else -> v.toString()
    }
}
