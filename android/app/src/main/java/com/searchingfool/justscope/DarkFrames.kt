// File: android/app/src/main/java/com/searchingfool/justscope/DarkFrames.kt
// Description: Dark frames for Stack (counterpart of the iPhone app's DarkFrames.swift; the flow is
//              DarkFrameCapture.swift): with the scope capped, 8 frames at the stack's shutter and ISO record what
//              the sensor adds on its own (hot pixels, glow). Their average (the "master dark") is kept with its
//              shutter, ISO and size, and subtracted from each Stack frame taken at the same settings.
//              - measure(): mean brightness and hot pixels in linear light, as the iPhone (its grey() reads Core
//                Image's linear working values), so MAX_MEAN 0.08 and HOT_ABOVE 0.15 mean the same on both phones.
//              - problem(): a master brighter than 0.08 on average was not taken with the scope capped: refused.
//              - matches(): same size, shutter within 5 %, ISO within 10 %.
//              - subtract(): frame minus master, never below black.
//              - save()/load(): one master kept as two files in a folder the caller chooses, with the iPhone's
//                names and content:
//                  master.tiff   16-bit RGB TIFF (Tiff16.kt: uncompressed, one strip), samples in LINEAR light
//                                (the iPhone writes Core Image's RGBA16 in linear sRGB; an opaque image comes out
//                                as 3 samples of 16 bits);
//                  master.json   the description (the iPhone's keys: exposureSeconds, iso, width, height, frames,
//                                mean, hotPixels, taken as ISO-8601 UTC). Written after the TIFF.
//                In memory the master stays sRGB-encoded (Master.rgb16 = 8-bit level x 257, averaged), as
//                AstroCapture's DarkAccumulator and DarkBands build and use it; save/load convert.
//                Older builds kept master.raw16 (the in-memory samples, little-endian, no header): load() reads it
//                once, writes master.tiff and a master.json with the mean and hot pixels measured again in linear
//                light, removes the raw file and logs "dark.migrated" (to be dropped after one version).
//              Differences from the iPhone: the frames are averaged and the master subtracted on 8-bit sRGB
//              values (the iPhone does both in linear light; see average()/subtract()); no ICC profile in the TIFF;
//              byte order 'II' where Core Image writes 'MM' (both baseline TIFF, read either way).
//              Note: the phone's frames are already processed (noise reduction, tone curve), so the subtraction
//              removes hot pixels and glow well but is not the exact raw-sensor correction of astronomy cameras.
//              Pure Kotlin (org.json, java.io; no android.*; the migration log goes through a function given to
//              load(), DiagnosticsLog by default), unit-tested.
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

    const val TIFF_FILE = "master.tiff"
    const val JSON_FILE = "master.json"
    /** The format before master.tiff (read once and migrated by load()). */
    const val OLD_RAW_FILE = "master.raw16"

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

    /**
     * Average of the dark frames (ARGB, all [w] x [h]) as 16-bit sRGB-encoded RGB; null if none or a size differs.
     * Averaged in linear light, as the iPhone (Core Image's working space). AstroCapture's DarkAccumulator gives
     * the same master: the two change together.
     */
    fun average(frames: List<IntArray>, w: Int, h: Int): ShortArray? {
        if (frames.isEmpty() || frames.any { it.size != w * h }) return null
        val n = frames.size
        val out = ShortArray(w * h * 3)
        for (p in 0 until w * h) {
            // Float sums in frame order, exactly as DarkAccumulator adds them, so both give the same master.
            var r = 0f; var g = 0f; var b = 0f
            for (f in frames) {
                val v = f[p]
                r += LinearLight.fromLevel((v shr 16) and 255); g += LinearLight.fromLevel((v shr 8) and 255); b += LinearLight.fromLevel(v and 255)
            }
            out[p * 3] = linearToEncoded16(r.toDouble() / n).toShort()
            out[p * 3 + 1] = linearToEncoded16(g.toDouble() / n).toShort()
            out[p * 3 + 2] = linearToEncoded16(b.toDouble() / n).toShort()
        }
        return out
    }

    /** Linear value (0..1) to a 16-bit sRGB-encoded sample, as the in-memory master holds it. */
    fun linearToEncoded16(l: Double): Int = (LinearLight.toEncoded(l.coerceIn(0.0, 1.0)) * 65535).roundToInt().coerceIn(0, 65535)

    /** One 8-bit channel minus a master sample, in linear light, never below black (iPhone: level 100 − level 10 = 99). */
    fun subtractLevel(level: Int, masterSample: Int): Int =
        LinearLight.toLevel((LinearLight.fromLevel(level) - LinearLight.fromEncoded16(masterSample)).coerceAtLeast(0f))

    /**
     * Mean brightness (0..1, linear light) and hot-pixel count of 16-bit sRGB-encoded RGB samples (the in-memory
     * master). Linear as the iPhone's measure (Core Image's working space), so MAX_MEAN and HOT_ABOVE match.
     */
    fun measure(rgb16: ShortArray, w: Int, h: Int): Pair<Double, Int> {
        if (w * h == 0 || rgb16.size < w * h * 3) return Pair(1.0, 0)
        val luma = FloatArray(w * h) {
            0.299f * LinearLight.fromEncoded16(rgb16[it * 3].toInt()) + 0.587f * LinearLight.fromEncoded16(rgb16[it * 3 + 1].toInt()) +
                0.114f * LinearLight.fromEncoded16(rgb16[it * 3 + 2].toInt())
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

    /**
     * Frame (ARGB, the master's size) minus master, never below black. Returns a new ARGB frame. In linear light
     * as the iPhone, the same as AstroCapture's DarkBands.
     */
    fun subtract(master: Master, frame: IntArray): IntArray {
        val n = master.info.width * master.info.height
        require(frame.size >= n) { "frame has ${frame.size} pixels, master ${master.info.width} x ${master.info.height}" }
        return IntArray(n) { p ->
            val v = frame[p]
            fun ch(level: Int, i: Int) = subtractLevel(level, master.sample(p * 3 + i))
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

    /** Samples as unsigned 16-bit little-endian bytes (the old master.raw16 format). */
    fun encodeRaw(rgb16: ShortArray): ByteArray {
        val out = ByteArray(rgb16.size * 2)
        for (i in rgb16.indices) {
            val v = rgb16[i].toInt()
            out[i * 2] = (v and 0xFF).toByte(); out[i * 2 + 1] = ((v shr 8) and 0xFF).toByte()
        }
        return out
    }

    /** The old master.raw16 format; null if the byte count is not width x height x 3 x 2. */
    fun decodeRaw(bytes: ByteArray, w: Int, h: Int): ShortArray? {
        if (bytes.size != w * h * 6) return null
        return ShortArray(w * h * 3) { ((bytes[it * 2].toInt() and 0xFF) or ((bytes[it * 2 + 1].toInt() and 0xFF) shl 8)).toShort() }
    }

    /** How load() reports (event, details); DiagnosticsLog in the app, a list in tests. */
    fun interface Log { fun event(warning: Boolean, event: String, details: Map<String, Any?>) }

    val diagnosticsLog = Log { warning, event, details ->
        if (warning) DiagnosticsLog.warn(event, details) else DiagnosticsLog.info(event, details)
    }

    /** Writes master.tiff (linear light, as the iPhone) and then master.json into [dir] (created if needed). */
    fun save(master: Master, dir: File) {
        dir.mkdirs()
        val target = File(dir, TIFF_FILE)
        val tmp = File(dir, "$TIFF_FILE.tmp")
        tmp.outputStream().buffered(1 shl 16).use { out ->
            Tiff16.write(out, master.info.width, master.info.height) { LinearLight.encoded16ToLinear16(master.sample(it)) }
        }
        moveInto(tmp, target)
        writeAtomically(File(dir, JSON_FILE), infoToJson(master.info).toString(2).toByteArray(Charsets.UTF_8))
    }

    /**
     * The kept master, or null if there is none or its files do not agree (logged through [log]). A master in
     * the old master.raw16 format is migrated: master.tiff written, the mean and hot pixels measured again in
     * linear light into master.json, the raw file removed.
     */
    fun load(dir: File, log: Log = diagnosticsLog): Master? {
        val info = loadInfo(dir) ?: return null
        val tiff = File(dir, TIFF_FILE)
        val raw = File(dir, OLD_RAW_FILE)
        if (tiff.isFile) {
            if (raw.isFile) raw.delete()          // left over from a migration cut short
            val image = try { Tiff16.read(tiff.readBytes()) } catch (e: Exception) {
                log.event(true, "dark.unreadable", mapOf("code" to "DARK_TIFF_UNREADABLE", "file" to TIFF_FILE,
                    "reason" to (e.message ?: e.javaClass.simpleName)))
                return null
            }
            if (image.w != info.width || image.h != info.height) {
                log.event(true, "dark.unreadable", mapOf("code" to "DARK_SIZE_MISMATCH", "file" to TIFF_FILE,
                    "tiff" to "${image.w}x${image.h}", "json" to "${info.width}x${info.height}"))
                return null
            }
            val s = image.rgb16
            for (i in s.indices) s[i] = LinearLight.linear16ToEncoded16(s[i].toInt()).toShort()
            return Master(info, s)
        }
        if (!raw.isFile) return null
        val rgb = decodeRaw(raw.readBytes(), info.width, info.height)
        if (rgb == null) {
            log.event(true, "dark.unreadable", mapOf("code" to "DARK_RAW_WRONG_SIZE", "file" to OLD_RAW_FILE,
                "bytes" to raw.length(), "json" to "${info.width}x${info.height}"))
            return null
        }
        val (mean, hot) = measure(rgb, info.width, info.height)
        val master = Master(info.copy(mean = mean, hotPixels = hot), rgb)
        return try {
            save(master, dir)
            raw.delete()
            log.event(false, "dark.migrated", mapOf("from" to OLD_RAW_FILE, "to" to TIFF_FILE,
                "size" to "${info.width}x${info.height}", "meanBefore" to info.mean, "meanLinear" to mean,
                "hotBefore" to info.hotPixels, "hotLinear" to hot))
            master
        } catch (e: Exception) {
            // The raw master still works for this stack; the migration is tried again next time.
            log.event(true, "dark.migrate_failed", mapOf("code" to "DARK_MIGRATE_FAILED",
                "exception" to e.javaClass.simpleName, "message" to e.message))
            master
        }
    }

    /** The kept master's description only (cheap; for the state at launch). */
    fun loadInfo(dir: File): Info? {
        val f = File(dir, JSON_FILE)
        if (!f.isFile) return null
        return try { infoFromJson(JSONObject(f.readText(Charsets.UTF_8))) } catch (e: Exception) { null }
    }

    fun remove(dir: File) {
        File(dir, TIFF_FILE).delete()
        File(dir, OLD_RAW_FILE).delete()
        File(dir, JSON_FILE).delete()
    }

    private fun writeAtomically(target: File, bytes: ByteArray) {
        val tmp = File(target.parentFile, target.name + ".tmp")
        tmp.writeBytes(bytes)
        moveInto(tmp, target)
    }

    private fun moveInto(tmp: File, target: File) {
        if (!tmp.renameTo(target)) { target.delete(); check(tmp.renameTo(target)) { "could not write ${target.name}" } }
    }
}
