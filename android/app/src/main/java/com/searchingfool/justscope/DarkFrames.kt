// File: android/app/src/main/java/com/searchingfool/justscope/DarkFrames.kt
// Description: Dark frames for Stack (counterpart of the iPhone app's DarkFrames.swift; the flow is
//              DarkFrameCapture.swift): with the scope capped, 8 frames at the stack's shutter and ISO record what
//              the sensor adds on its own (hot pixels, glow). Their average (the "master dark") is kept with its
//              shutter, ISO and size, and subtracted from each Stack frame taken at the same settings.
//              - problem(): a master brighter than 0.08 on average was not taken with the scope capped: refused.
//              - matches(): same size, shutter within 5 %, ISO within 10 %.
//              - subtract(): frame minus master, never below black.
//              - save()/load(): one master kept as two files in a folder the caller chooses:
//                  master.raw16  width x height x 3 unsigned 16-bit samples, little-endian, R G B per pixel,
//                                rows top first, no header; value = 8-bit level x 257 averaged (0..65535);
//                  master.json   the description (same keys as the iPhone's master.json: exposureSeconds, iso,
//                                width, height, frames, mean, hotPixels, taken as ISO-8601 UTC).
//                The size in the JSON is what makes the raw file readable; a raw file of the wrong length is
//                refused on load.
//              Note: the phone's frames are already processed (noise reduction, tone curve), so the subtraction
//              removes hot pixels and glow well but is not the exact raw-sensor correction of astronomy cameras.
//              Pure Kotlin (org.json, java.io; no android.*), unit-tested.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import org.json.JSONObject
import java.io.File
import java.time.Instant
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

object DarkFrames {
    /** Frames taken for one master. */
    const val FRAME_COUNT = 8
    /** A master brighter than this on average was not taken with the scope capped. */
    const val MAX_MEAN = 0.08
    /** A pixel this far above the mean (0..1) is counted as hot. */
    const val HOT_ABOVE = 0.15f
    /** Shutter and ISO tolerances for using a master. */
    const val SHUTTER_TOLERANCE = 0.05
    const val ISO_TOLERANCE = 0.10

    const val RAW_FILE = "master.raw16"
    const val JSON_FILE = "master.json"

    /** The kept master's description, as both phones show it. */
    data class Info(
        val exposureSeconds: Double,
        val iso: Float,
        val width: Int,
        val height: Int,
        val frames: Int,
        /** Mean brightness (0..1) and pixels well above it (hot pixels). */
        val mean: Double,
        val hotPixels: Int,
        val takenMillis: Long,
    ) {
        /** "1/4 s ISO 800, 8 frames, 37 hot pixels" */
        val summary: String get() {
            val shutter = if (exposureSeconds >= 1) String.format(Locale.US, "%.0f s", exposureSeconds)
            else String.format(Locale.US, "1/%.0f s", 1 / exposureSeconds)
            return String.format(Locale.US, "%s ISO %.0f, %d frames, %d hot pixels", shutter, iso, frames, hotPixels)
        }
    }

    /** A master dark: its description and RGB samples (0..65535, interleaved, rows top first). */
    class Master(val info: Info, val rgb16: ShortArray) {
        init { require(rgb16.size == info.width * info.height * 3) { "master samples do not fit ${info.width} x ${info.height}" } }
        fun sample(i: Int) = rgb16[i].toInt() and 0xFFFF
    }

    /** Average of the dark frames (ARGB, all [w] x [h]) as 16-bit RGB; null if none or a size differs. */
    fun average(frames: List<IntArray>, w: Int, h: Int): ShortArray? {
        if (frames.isEmpty() || frames.any { it.size != w * h }) return null
        val n = frames.size
        val out = ShortArray(w * h * 3)
        for (p in 0 until w * h) {
            var r = 0; var g = 0; var b = 0
            for (f in frames) { val v = f[p]; r += (v shr 16) and 255; g += (v shr 8) and 255; b += v and 255 }
            out[p * 3] = (r * 257.0 / n).roundToInt().toShort()
            out[p * 3 + 1] = (g * 257.0 / n).roundToInt().toShort()
            out[p * 3 + 2] = (b * 257.0 / n).roundToInt().toShort()
        }
        return out
    }

    /** Mean brightness (0..1) and hot-pixel count of 16-bit RGB samples. */
    fun measure(rgb16: ShortArray, w: Int, h: Int): Pair<Double, Int> {
        if (w * h == 0 || rgb16.size < w * h * 3) return Pair(1.0, 0)
        val luma = FloatArray(w * h) {
            (0.299f * (rgb16[it * 3].toInt() and 0xFFFF) + 0.587f * (rgb16[it * 3 + 1].toInt() and 0xFFFF) +
                0.114f * (rgb16[it * 3 + 2].toInt() and 0xFFFF)) / 65535f
        }
        var s = 0.0; for (v in luma) s += v
        val mean = s / luma.size
        val limit = mean.toFloat() + HOT_ABOVE
        return Pair(mean, luma.count { it > limit })
    }

    /** Averages and measures the frames into a master (not yet checked: see [problem]). */
    fun make(frames: List<IntArray>, w: Int, h: Int, exposureSeconds: Double, iso: Float, takenMillis: Long): Master? {
        val rgb = average(frames, w, h) ?: return null
        val (mean, hot) = measure(rgb, w, h)
        return Master(Info(exposureSeconds, iso, w, h, frames.size, mean, hot, takenMillis), rgb)
    }

    /** Null if a master of this mean is usable, else why not (for the user and the log). */
    fun problem(mean: Double): String? = if (mean > MAX_MEAN)
        String.format(Locale.US, "too bright for a dark frame (average %.3f, at most %.2f): cap the scope and try again", mean, MAX_MEAN)
    else null

    /** The master fits a stack taken at this shutter, ISO and size. */
    fun matches(info: Info, exposureSeconds: Double, iso: Float, width: Int, height: Int): Boolean =
        info.width == width && info.height == height &&
            abs(info.exposureSeconds / max(exposureSeconds, 1e-6) - 1) <= SHUTTER_TOLERANCE + 1e-9 &&
            abs((info.iso / max(iso, 1f)).toDouble() - 1) <= ISO_TOLERANCE + 1e-6

    /** Frame (ARGB, the master's size) minus master, never below black. Returns a new ARGB frame. */
    fun subtract(master: Master, frame: IntArray): IntArray {
        val n = master.info.width * master.info.height
        require(frame.size >= n) { "frame has ${frame.size} pixels, master ${master.info.width} x ${master.info.height}" }
        return IntArray(n) { p ->
            val v = frame[p]
            fun ch(level: Int, i: Int) = ((level * 257 - master.sample(p * 3 + i)) / 257.0).roundToInt().coerceIn(0, 255)
            (v and (0xFF shl 24)) or (ch((v shr 16) and 255, 0) shl 16) or (ch((v shr 8) and 255, 1) shl 8) or ch(v and 255, 2)
        }
    }

    // Keeping one master

    fun infoToJson(info: Info): JSONObject = JSONObject()
        .put("exposureSeconds", info.exposureSeconds)
        .put("iso", info.iso.toDouble())
        .put("width", info.width)
        .put("height", info.height)
        .put("frames", info.frames)
        .put("mean", info.mean)
        .put("hotPixels", info.hotPixels)
        .put("taken", DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochMilli(info.takenMillis).truncatedTo(ChronoUnit.SECONDS)))

    /** Null if a key is missing or malformed. */
    fun infoFromJson(json: JSONObject): Info? = try {
        Info(
            exposureSeconds = json.getDouble("exposureSeconds"),
            iso = json.getDouble("iso").toFloat(),
            width = json.getInt("width"),
            height = json.getInt("height"),
            frames = json.getInt("frames"),
            mean = json.getDouble("mean"),
            hotPixels = json.getInt("hotPixels"),
            takenMillis = Instant.parse(json.getString("taken")).toEpochMilli(),
        )
    } catch (e: Exception) { null }

    /** Samples as unsigned 16-bit little-endian bytes. */
    fun encodeRaw(rgb16: ShortArray): ByteArray {
        val out = ByteArray(rgb16.size * 2)
        for (i in rgb16.indices) {
            val v = rgb16[i].toInt()
            out[i * 2] = (v and 0xFF).toByte(); out[i * 2 + 1] = ((v shr 8) and 0xFF).toByte()
        }
        return out
    }

    /** Null if the byte count is not width x height x 3 x 2. */
    fun decodeRaw(bytes: ByteArray, w: Int, h: Int): ShortArray? {
        if (bytes.size != w * h * 6) return null
        return ShortArray(w * h * 3) { ((bytes[it * 2].toInt() and 0xFF) or ((bytes[it * 2 + 1].toInt() and 0xFF) shl 8)).toShort() }
    }

    /** Writes master.raw16 and master.json into [dir] (created if needed); the JSON is written last. */
    fun save(master: Master, dir: File) {
        dir.mkdirs()
        writeAtomically(File(dir, RAW_FILE), encodeRaw(master.rgb16))
        writeAtomically(File(dir, JSON_FILE), infoToJson(master.info).toString(2).toByteArray(Charsets.UTF_8))
    }

    /** The kept master, or null if there is none or its files do not agree. */
    fun load(dir: File): Master? {
        val info = loadInfo(dir) ?: return null
        val raw = File(dir, RAW_FILE).takeIf { it.isFile }?.readBytes() ?: return null
        val rgb = decodeRaw(raw, info.width, info.height) ?: return null
        return Master(info, rgb)
    }

    /** The kept master's description only (cheap; for the state at launch). */
    fun loadInfo(dir: File): Info? {
        val f = File(dir, JSON_FILE)
        if (!f.isFile) return null
        return try { infoFromJson(JSONObject(f.readText(Charsets.UTF_8))) } catch (e: Exception) { null }
    }

    fun remove(dir: File) {
        File(dir, RAW_FILE).delete()
        File(dir, JSON_FILE).delete()
    }

    private fun writeAtomically(target: File, bytes: ByteArray) {
        val tmp = File(target.parentFile, target.name + ".tmp")
        tmp.writeBytes(bytes)
        if (!tmp.renameTo(target)) { target.delete(); check(tmp.renameTo(target)) { "could not write ${target.name}" } }
    }
}
