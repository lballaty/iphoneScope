// File: android/app/src/main/java/com/searchingfool/justscope/VideoSettings.kt
// Description: Video settings and their rules (release plan J10 + E11, Design/Video-Settings.md), the Android port of
//              the iPhone app's VideoSettings.swift: same names, numbers and log lines. Pure (org.json only), so the
//              JVM test VideoSettingsTest checks them:
//                - VideoSettings: resolution (720p / 1080p / 4K), frame rate (24 / 25 / 30 / 60, more where the
//                  camera allows), sound on/off and the microphone, stabilisation (Off / Standard / Cinematic; the
//                  default Off in Scope, Standard in No scope), stored as JSON;
//                - VideoFormatRules: which camera format records a setting (4:3 formats only, the 16:9 video a centre
//                  crop of it), what each choice falls back to and why, the offered choices, the bitrate and MB a
//                  minute, the slowest shutter for a frame rate, the heat advice before the phone throttles, the
//                  always-on log lines;
//                - VideoFrameStep: frame-by-frame stepping in Review (frame number <-> time, clamped);
//                - VideoCandidates: Camera2's lists turned into the rules' candidates (android/PARITY.md, "Video
//                  settings": on Android the camera itself crops a 16:9 recorder stream from the 4:3 picture).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30

package com.searchingfool.justscope

import org.json.JSONObject
import java.util.Locale
import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.roundToLong
import kotlin.math.sqrt

// ---- The settings --------------------------------------------------------------------------------------------------

enum class VideoResolution(val raw: String, val width: Int, val height: Int) {
    HD720("720p", 1280, 720),
    HD1080("1080p", 1920, 1080),
    UHD4K("4K", 3840, 2160);

    /** Shown as is in every language (720p, 1080p, 4K are names, not words). */
    val shownName get() = raw

    /** Next smaller resolution, for a fallback. */
    val smaller: VideoResolution? get() = when (this) { HD720 -> null; HD1080 -> HD720; UHD4K -> HD1080 }

    companion object {
        fun of(raw: String?): VideoResolution? = entries.firstOrNull { it.raw == raw }
    }
}

enum class VideoStabilization(val raw: String) {
    OFF("Off"), STANDARD("Standard"), CINEMATIC("Cinematic");

    /** One step weaker, for a fallback (Cinematic -> Standard -> Off). */
    val weaker: VideoStabilization? get() = when (this) { CINEMATIC -> STANDARD; STANDARD -> OFF; OFF -> null }

    companion object {
        fun of(raw: String?): VideoStabilization? = entries.firstOrNull { it.raw == raw }
    }
}

data class VideoSettings(
    val resolution: VideoResolution = VideoResolution.HD1080,
    /** Frames a second asked for (VideoFormatRules.FRAME_RATE_CHOICES; a higher one where the camera allows). */
    val fps: Int = 30,
    /** Sound in the video. Off by default: a scope on a tripod mostly hears wind and handling. */
    val sound: Boolean = false,
    /** The stabilisation chosen; null = the mode's default (Off in Scope, Standard in No scope). */
    val stabilization: VideoStabilization? = null,
    /** The microphone chosen (the input's id), null = the phone's own. */
    val microphone: String? = null,
) {
    /** The stabilisation in effect in a Scope mode ("scope" / "noScope", CameraMode's keys). */
    fun effectiveStabilization(scopeMode: String?): VideoStabilization =
        stabilization ?: VideoFormatRules.defaultStabilization(scopeMode)

    /** Stored / sent JSON. */
    fun toJson(): JSONObject = JSONObject().apply {
        put("resolution", resolution.raw)
        put("fps", fps)
        put("sound", sound)
        stabilization?.let { put("stabilization", it.raw) }
        microphone?.let { put("microphone", it) }
    }

    val stored: String get() = toJson().toString()

    /** For the log and the setup record: "1080p 30 fps, sound off, stabilisation Off (mode default)". */
    fun logText(scopeMode: String?): String {
        val stab = effectiveStabilization(scopeMode)
        return "${resolution.raw} $fps fps, sound ${if (sound) "on" else "off"}${if (sound && microphone != null) " (microphone chosen)" else ""}, " +
            "stabilisation ${stab.raw}${if (stabilization == null) " (mode default)" else ""}"
    }

    companion object {
        /** SharedPreferences key on the camera phone (the iPhone's UserDefaults key). */
        const val KEY = "videoSettings"

        /**
         * Decodes what is stored or sent; anything missing or unknown falls back to its default, so a newer phone's
         * value never stops an older one from reading the rest.
         */
        fun fromJson(o: JSONObject?): VideoSettings {
            if (o == null) return VideoSettings()
            val res = (o.opt("resolution") as? String)?.let { VideoResolution.of(it) } ?: VideoResolution.HD1080
            val fps = VideoFormatRules.clampFPS((o.opt("fps") as? Number)?.toInt() ?: 30)
            val sound = o.opt("sound") as? Boolean ?: false
            val stab = (o.opt("stabilization") as? String)?.let { VideoStabilization.of(it) }
            val mic = o.opt("microphone") as? String
            return VideoSettings(res, fps, sound, stab, mic)
        }

        fun load(text: String?): VideoSettings =
            if (text.isNullOrBlank()) VideoSettings() else runCatching { fromJson(JSONObject(text)) }.getOrDefault(VideoSettings())

        /**
         * An existing user's old "Stabilize video" switch (Design/Video-Settings.md decision 3): turned off by them = Off
         * in both modes; left on (the old default) = the mode default.
         */
        fun fromOldSwitch(stabilizeVideo: Boolean): VideoSettings =
            VideoSettings(stabilization = if (stabilizeVideo) null else VideoStabilization.OFF)
    }
}

// ---- What the camera offers ----------------------------------------------------------------------------------------

/** One camera format as the rules see it (AVCaptureDevice.Format on iOS, a Camera2 size on Android). */
data class VideoFormatCandidate(
    /** Its position in the camera's list, so the camera code can find it again. */
    val index: Int,
    /** Landscape pixels. */
    val width: Int,
    val height: Int,
    val minFPS: Double,
    val maxFPS: Double,
    val stabilization: Set<VideoStabilization>,
    /** Binned (2x2) formats: less detail, less power, more low-light headroom. */
    val binned: Boolean = false,
    /** Full-range YUV rather than video range. */
    val fullRange: Boolean = true,
) {
    val isFourByThree get() = abs(width.toDouble() / max(height, 1) - 4.0 / 3.0) < 0.01
    fun allows(fps: Int) = fps.toDouble() >= minFPS - 0.01 && fps.toDouble() <= maxFPS + 0.01
    /** The format holds a centred 16:9 crop of [resolution] at its own pixels (no upscaling). */
    fun holds(resolution: VideoResolution) = width >= resolution.width && height >= resolution.height
}

data class VideoCrop(val x: Int, val y: Int, val width: Int, val height: Int)

/** The format chosen for a setting, with what had to give way. */
data class VideoFormatChoice(
    val candidate: VideoFormatCandidate,
    val resolution: VideoResolution,
    val fps: Int,
    val stabilization: VideoStabilization,
    /** What differs from the setting and why, in English for the log ("4K not offered at 60 fps: 1080p"). */
    val fallbacks: List<String>,
) {
    /** The centred 16:9 area of the format's frame that becomes the video (landscape pixels, even numbers). */
    val crop: VideoCrop get() = VideoFormatRules.centreCrop(candidate.width, candidate.height)
}

object VideoFormatRules {
    /** The frame rates offered by name; a higher one (120, 240) only where a 4:3 format reaches it. */
    val FRAME_RATE_CHOICES = listOf(24, 25, 30, 60)
    val HIGH_FRAME_RATES = listOf(120, 240)

    fun clampFPS(fps: Int) = max(1, min(240, fps))

    /** Off in Scope (the scope is on a tripod and stabilisation crops and delays the picture), Standard in No scope. */
    fun defaultStabilization(scopeMode: String?) = if (scopeMode == "noScope") VideoStabilization.STANDARD else VideoStabilization.OFF

    /** The formats a video may use: 4:3 only, so the live picture keeps its 3:4 shape everywhere. */
    fun usable(candidates: List<VideoFormatCandidate>) = candidates.filter { it.isFourByThree && it.maxFPS >= 23.9 }

    /** Resolutions some usable format can record. */
    fun offeredResolutions(candidates: List<VideoFormatCandidate>): List<VideoResolution> {
        val u = usable(candidates)
        return VideoResolution.entries.filter { r -> u.any { it.holds(r) } }
    }

    /** Frame rates offered at a resolution: 24/25/30/60 that a format holding it reaches, plus 120/240 where one does. */
    fun offeredFrameRates(candidates: List<VideoFormatCandidate>, resolution: VideoResolution): List<Int> {
        val u = usable(candidates).filter { it.holds(resolution) }
        return (FRAME_RATE_CHOICES + HIGH_FRAME_RATES).filter { fps -> u.any { it.allows(fps) } }
    }

    /** Stabilisation offered at a resolution and frame rate (Off always). */
    fun offeredStabilization(candidates: List<VideoFormatCandidate>, resolution: VideoResolution, fps: Int): List<VideoStabilization> {
        val u = usable(candidates).filter { it.holds(resolution) && it.allows(fps) }
        return VideoStabilization.entries.filter { s -> s == VideoStabilization.OFF || u.any { s in it.stabilization } }
    }

    /**
     * The format for a setting. Resolution first (the setting's, else the next smaller one that exists), then the
     * frame rate (the setting's, else the fastest under it at that resolution), then stabilisation (the setting's,
     * else one step weaker). Among the formats left: the smallest that holds the crop (less to read out, less heat),
     * then not binned, then full range, then the lowest top frame rate, then the list order. null only when the camera
     * has no usable format.
     */
    fun choose(settings: VideoSettings, scopeMode: String?, candidates: List<VideoFormatCandidate>): VideoFormatChoice? {
        val u = usable(candidates)
        if (u.isEmpty()) return null
        val notes = mutableListOf<String>()
        // 1. Resolution.
        var resolution = settings.resolution
        while (u.none { it.holds(resolution) }) {
            val smaller = resolution.smaller ?: break
            notes += "${resolution.raw} not offered by this camera: ${smaller.raw}"
            resolution = smaller
        }
        var fitting = u.filter { it.holds(resolution) }
        if (fitting.isEmpty()) {
            notes += "no format holds ${resolution.raw}: the largest there is"
            fitting = listOf(u.maxBy { it.width * it.height })
        }
        // 2. Frame rate.
        val asked = clampFPS(settings.fps)
        var fps = asked
        if (fitting.none { it.allows(fps) }) {
            val offered = (FRAME_RATE_CHOICES + HIGH_FRAME_RATES).filter { r -> fitting.any { it.allows(r) } }
            val under = offered.filter { it < asked }.maxOrNull()
            val best = under ?: offered.minOrNull() ?: (fitting.maxOf { it.maxFPS }).toInt()
            notes += "$asked fps not offered at ${resolution.raw}: $best fps"
            fps = best
        }
        val atRate = fitting.filter { it.allows(fps) }
        fitting = atRate.ifEmpty { u.filter { it.holds(resolution) }.ifEmpty { fitting } }
        // 3. Stabilisation.
        var stab = settings.effectiveStabilization(scopeMode)
        while (stab != VideoStabilization.OFF && fitting.none { stab in it.stabilization }) {
            val weaker = stab.weaker ?: VideoStabilization.OFF
            notes += "stabilisation ${stab.raw} not offered at ${resolution.raw} $fps fps: ${weaker.raw}"
            stab = weaker
        }
        if (stab != VideoStabilization.OFF) fitting = fitting.filter { stab in it.stabilization }
        // 4. Among the rest.
        val chosen = fitting.sortedWith(compareBy<VideoFormatCandidate> { it.width * it.height }
            .thenBy { if (it.binned) 1 else 0 }
            .thenBy { if (it.fullRange) 0 else 1 }
            .thenBy { it.maxFPS }
            .thenBy { it.index }).first()
        return VideoFormatChoice(chosen, resolution, fps, stab, notes)
    }

    /** The centred 16:9 area of a landscape frame (even numbers). A 4:3 frame loses a band top and bottom. */
    fun centreCrop(frameWidth: Int, frameHeight: Int): VideoCrop {
        fun even(v: Double) = max(2, (v / 2).toInt() * 2)
        var w = frameWidth
        var h = even(frameWidth.toDouble() * 9 / 16)
        if (h > frameHeight) {
            h = even(frameHeight.toDouble())
            w = even(frameHeight.toDouble() * 16 / 9)
        }
        return VideoCrop((frameWidth - w) / 2 / 2 * 2, (frameHeight - h) / 2 / 2 * 2, w, h)
    }

    /** The 16:9 video's share of the 3:4 portrait picture, for the live mask: x, y, width, height as fractions. */
    fun uprightMask(frameWidth: Int, frameHeight: Int): DoubleArray {
        val c = centreCrop(frameWidth, frameHeight)
        val fw = frameWidth.toDouble(); val fh = frameHeight.toDouble()
        return doubleArrayOf(c.y / fh, c.x / fw, c.height / fh, c.width / fw)
    }

    // ---- Bitrate ----

    /** Bits per pixel per frame for HEVC, from Apple's own sizes (1080p 30 fps HEVC about 60 MB a minute = 8 Mb/s). */
    const val HEVC_BITS_PER_PIXEL = 0.129
    const val H264_BITS_PER_PIXEL = 0.258

    /** Average bits a second asked of the encoder (and the estimate logged). Above 30 fps: 30 x sqrt(fps/30) x 1.2. */
    fun bitrate(width: Int, height: Int, fps: Int, hevc: Boolean): Int {
        val effectiveFPS = if (fps <= 30) fps.toDouble() else 30 * sqrt(fps / 30.0) * 1.2
        val bpp = if (hevc) HEVC_BITS_PER_PIXEL else H264_BITS_PER_PIXEL
        return (width.toDouble() * height * effectiveFPS * bpp).roundToLong().toInt()
    }

    /** Audio: AAC at 128 kb/s, mono (one microphone). */
    const val AUDIO_BITRATE = 128_000

    /** Megabytes a minute for a video bitrate (plus sound when on). */
    fun megabytesPerMinute(videoBitrate: Int, sound: Boolean): Double =
        (videoBitrate + if (sound) AUDIO_BITRATE else 0).toDouble() * 60 / 8 / 1_000_000

    /** Whole minutes of video that fit in [freeBytes], keeping 500 MB free for the phone. */
    fun minutesThatFit(freeBytes: Long, videoBitrate: Int, sound: Boolean): Int {
        val usable = max(0.0, freeBytes.toDouble() - 500_000_000)
        val perMinute = megabytesPerMinute(videoBitrate, sound) * 1_000_000
        return if (perMinute > 0) (usable / perMinute).toInt() else 0
    }

    // ---- Exposure while recording ----

    /** The slowest shutter a frame rate allows: a frame cannot be exposed longer than it lasts. */
    fun slowestShutter(fps: Int): Double = 1 / max(1, fps).toDouble()

    /** A manual shutter clamped for recording at [fps] (null when it already fits). */
    fun shutterForRecording(duration: Double, fps: Int): Double? {
        val limit = slowestShutter(fps)
        return if (duration > limit + 1e-9) limit else null
    }

    // ---- Heat ----

    enum class HeatAdvice(val raw: String) {
        /** Heavy settings on a warm phone: the phone may soon slow the camera. */
        WARM_HEAVY("warmHeavy"),
        /** Hot: frames are likely to be dropped; lower the settings or pause. */
        HOT("hot"),
        /** Critical: the phone may stop the camera at any moment. */
        CRITICAL("critical"),
    }

    /** Heavy settings: 4K, or more than 30 fps, or Cinematic stabilisation. */
    fun isHeavy(resolution: VideoResolution, fps: Int, stabilization: VideoStabilization) =
        resolution == VideoResolution.UHD4K || fps > 30 || stabilization == VideoStabilization.CINEMATIC

    /** Advice for a thermal state (0 nominal, 1 fair, 2 serious, 3 critical; [thermalStateOf] maps Android's). */
    fun heatAdvice(thermalState: Int, resolution: VideoResolution, fps: Int, stabilization: VideoStabilization): HeatAdvice? = when {
        thermalState <= 0 -> null
        thermalState == 1 -> if (isHeavy(resolution, fps, stabilization)) HeatAdvice.WARM_HEAVY else null
        thermalState == 2 -> HeatAdvice.HOT
        else -> HeatAdvice.CRITICAL
    }

    /**
     * Android's PowerManager thermal status (0 none, 1 light, 2 moderate, 3 severe, 4 critical, 5 emergency,
     * 6 shutdown) as the iPhone's four states: light = fair, moderate = serious (Android starts throttling there),
     * severe and above = critical. android/PARITY.md, "Video settings".
     */
    fun thermalStateOf(androidStatus: Int): Int = when {
        androidStatus <= 0 -> 0
        androidStatus == 1 -> 1
        androidStatus == 2 -> 2
        else -> 3
    }

    fun thermalName(state: Int) = when (state) { 0 -> "nominal"; 1 -> "fair"; 2 -> "serious"; else -> "critical" }

    /** Lighter settings to suggest when hot: 1080p, at most 30 fps, Cinematic -> Standard. */
    fun lighter(s: VideoSettings): VideoSettings = s.copy(
        resolution = if (s.resolution == VideoResolution.UHD4K) VideoResolution.HD1080 else s.resolution,
        fps = if (s.fps > 30) 30 else s.fps,
        stabilization = if (s.stabilization == VideoStabilization.CINEMATIC) VideoStabilization.STANDARD else s.stabilization)

    // ---- Dropped frames ----

    /** The recording's dropped frames are worth a warning (more than 2). */
    fun droppedWorthWarning(dropped: Int) = dropped > 2

    /** Dropped share in per cent of the frames expected over [seconds]. */
    fun droppedPercent(dropped: Int, seconds: Double, fps: Int): Double {
        val expected = seconds * fps
        return if (expected > 0) dropped / expected * 100 else 0.0
    }

    // ---- Log lines (always on) ----

    /**
     * "video format [VIDEO_FORMAT]: 1080p 30 fps from 1920x1440 (format's fps 1-60, binned no, full range yes),
     * crop 1920x1080 at 0,180, stabilisation Off, HEVC ~8.0 Mb/s (60 MB/min), sound off; fallbacks: none"
     */
    fun logLine(c: VideoFormatChoice, codec: String, hevc: Boolean, sound: Boolean): String {
        val rate = bitrate(c.resolution.width, c.resolution.height, c.fps, hevc)
        val crop = c.crop
        return String.format(Locale.US, "video format [VIDEO_FORMAT]: %s %d fps from %dx%d (format's fps %.0f-%.0f, binned %s, full range %s), crop %dx%d at %d,%d, stabilisation %s, %s ~%.1f Mb/s (%.0f MB/min), sound %s; fallbacks: %s",
            c.resolution.raw, c.fps, c.candidate.width, c.candidate.height, c.candidate.minFPS, c.candidate.maxFPS,
            if (c.candidate.binned) "yes" else "no", if (c.candidate.fullRange) "yes" else "no",
            crop.width, crop.height, crop.x, crop.y, c.stabilization.raw, codec,
            rate / 1_000_000.0, megabytesPerMinute(rate, sound),
            if (sound) "on" else "off", if (c.fallbacks.isEmpty()) "none" else c.fallbacks.joinToString("; "))
    }

    /** "video settings [VIDEO_SETTINGS]: 1080p 30 fps, sound off, stabilisation Off (mode default), from <source>". */
    fun settingsLine(s: VideoSettings, scopeMode: String?, source: String) =
        "video settings [VIDEO_SETTINGS]: ${s.logText(scopeMode)}, from $source"

    /** "video heat [VIDEO_HEAT]: thermal fair with 4K 30 fps: warned (lighter: 1080p 30 fps)". */
    fun heatLine(state: Int, s: VideoSettings, advice: HeatAdvice?): String {
        val l = lighter(s)
        return "video heat [VIDEO_HEAT]: thermal ${thermalName(state)} with ${s.resolution.raw} ${s.fps} fps: " +
            (if (advice == null) "no warning" else "warned ${advice.raw} (lighter: ${l.resolution.raw} ${l.fps} fps)")
    }

    /** "About 60 MB a minute · 1 h 40 min fit" figures: MB a minute (rounded) and minutes that fit. */
    fun sizeFigures(choice: VideoFormatChoice?, sound: Boolean, freeBytes: Long, hevc: Boolean): Pair<Int, Int>? {
        val c = choice ?: return null
        val rate = bitrate(c.resolution.width, c.resolution.height, c.fps, hevc)
        return megabytesPerMinute(rate, sound).roundToInt() to minutesThatFit(freeBytes, rate, sound)
    }
}

// ---- Manual settings held while recording --------------------------------------------------------------------------

/**
 * While recording, a switch back to automatic is refused when the person set exposure, white balance or focus by hand
 * (Design/Video-Settings.md "Manual exposure held"); changing the manual value itself is allowed. [refusal]'s kinds are
 * the iPhone's command names; Android's screen actions and remote commands map to them (CameraController / RemoteBridge).
 */
object VideoRecordingHold {
    enum class Held(val raw: String) { EXPOSURE("exposure"), WHITE_BALANCE("whiteBalance"), FOCUS("focus") }

    /** [kind]: the command's name. null = allowed. */
    fun refusal(kind: String, manualExposure: Boolean, exposureLocked: Boolean, whiteBalanceAuto: Boolean, focusLocked: Boolean): Held? {
        val exposureHeld = manualExposure || exposureLocked
        return when (kind) {
            "autoExposure" -> if (exposureHeld) Held.EXPOSURE else null
            "toggleExposureLock" -> if (exposureLocked) Held.EXPOSURE else null
            "autoWhiteBalance" -> if (whiteBalanceAuto) null else Held.WHITE_BALANCE
            "unlock", "autoFocusOnly" -> if (focusLocked) Held.FOCUS else if (exposureHeld && kind == "unlock") Held.EXPOSURE else null
            // A tap or hold on the picture focuses and meters there.
            "focusAt", "lockAEAFAt", "focusAndLockCentre" -> if (focusLocked) Held.FOCUS else if (exposureHeld) Held.EXPOSURE else null
            else -> null
        }
    }

    fun logLine(held: Held, kind: String, source: String) =
        "video exposure held [VIDEO_EXPOSURE]: $kind refused while recording (${held.raw} set by hand), from the $source"
}

// ---- What the camera phone tells its remotes ------------------------------------------------------------------------

/** A microphone that can be chosen (the phone's own is "built-in"). */
data class VideoMicrophone(val id: String, val name: String) {
    fun toJson(): JSONObject = JSONObject().put("id", id).put("name", name)
}

/**
 * The camera phone's choices for the settings sheet, on both phones: what can be chosen now and what a recording with
 * the current settings gets. Sent to remotes as `videoOffered` (same keys as the iPhone's Codable value).
 */
data class VideoOffered(
    val resolutions: List<VideoResolution>,
    /** Frame rates offered at the settings' resolution. */
    val frameRates: List<Int>,
    /** Stabilisation offered at the settings' resolution and frame rate. */
    val stabilization: List<VideoStabilization>,
    /** Microphones when more than one is attached (empty: only the phone's own, no choice shown). */
    val microphones: List<VideoMicrophone>,
    /** What a recording gets after fallbacks (resolution, fps, stabilisation). */
    val used: VideoSettings?,
    /** About this many megabytes a minute, and whole minutes that fit in the free storage (null: unknown). */
    val megabytesPerMinute: Double,
    val minutesFit: Int?,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("resolutions", org.json.JSONArray(resolutions.map { it.raw }))
        put("frameRates", org.json.JSONArray(frameRates))
        put("stabilization", org.json.JSONArray(stabilization.map { it.raw }))
        put("microphones", org.json.JSONArray(microphones.map { it.toJson() }))
        used?.let { put("used", it.toJson()) }
        put("megabytesPerMinute", megabytesPerMinute)
        minutesFit?.let { put("minutesFit", it) }
    }

    companion object {
        /** Built from the camera's formats (null: no usable format). */
        fun make(settings: VideoSettings, scopeMode: String?, candidates: List<VideoFormatCandidate>, hevc: Boolean,
                 microphones: List<VideoMicrophone>, freeBytes: Long?): VideoOffered? {
            val choice = VideoFormatRules.choose(settings, scopeMode, candidates) ?: return null
            val used = settings.copy(resolution = choice.resolution, fps = choice.fps, stabilization = choice.stabilization)
            val rate = VideoFormatRules.bitrate(choice.resolution.width, choice.resolution.height, choice.fps, hevc)
            return VideoOffered(VideoFormatRules.offeredResolutions(candidates),
                VideoFormatRules.offeredFrameRates(candidates, choice.resolution),
                VideoFormatRules.offeredStabilization(candidates, choice.resolution, choice.fps),
                if (microphones.size > 1) microphones else emptyList(),
                used,
                VideoFormatRules.megabytesPerMinute(rate, settings.sound),
                freeBytes?.let { VideoFormatRules.minutesThatFit(it, rate, settings.sound) })
        }
    }
}

/** The sound level bar: dBFS to a 0...1 fill and a colour band (green, amber above −12, red above −3). */
object AudioLevelRule {
    const val FLOOR = -50.0
    fun fill(dbfs: Double) = max(0.0, min(1.0, (dbfs - FLOOR) / -FLOOR))
    enum class Band(val raw: String) { NORMAL("normal"), LOUD("loud"), CLIPPING("clipping") }
    fun band(dbfs: Double) = if (dbfs > -3) Band.CLIPPING else if (dbfs > -12) Band.LOUD else Band.NORMAL
    /** Sent to the remote in 2 dB steps, so the state changes only when the bar visibly moves (rounded half away from 0). */
    fun quantised(dbfs: Double): Double {
        val v = max(FLOOR, min(0.0, dbfs)) / 2
        return Math.copySign(floor(abs(v) + 0.5), v) * 2 + 0.0
    }
    /** Android: MediaRecorder.getMaxAmplitude (0..32767, the peak since the last call) as dBFS (−160 for silence). */
    fun dbfs(maxAmplitude: Int): Double = if (maxAmplitude <= 0) -160.0 else 20 * kotlin.math.log10(maxAmplitude / 32767.0)
}

// ---- Review: frame by frame ----------------------------------------------------------------------------------------

object VideoFrameStep {
    /** The frame shown at [seconds] (0-based), for a video of [fps]. */
    fun frame(seconds: Double, fps: Double): Int {
        if (fps <= 0 || seconds <= 0) return 0
        return floor(seconds * fps + 1e-6).toInt()
    }

    /** The start of frame [index], plus half a frame so a seek lands inside it whatever the rounding. */
    fun time(frame: Int, fps: Double): Double = if (fps <= 0) 0.0 else (max(0, frame) + 0.5) / fps

    /** Frames in a video of [duration] seconds. */
    fun frameCount(duration: Double, fps: Double): Int = max(1, (duration * fps).roundToInt())

    /** One step from [current] by [delta] frames, kept inside the video. */
    fun step(current: Int, delta: Int, frameCount: Int): Int = max(0, min(max(0, frameCount - 1), current + delta))

    /** "frame 12 of 150 · 0:00.40" (English, for the log; the screen has its own translated text). */
    fun logText(frame: Int, count: Int, fps: Double): String {
        val t = frame / max(fps, 1.0)
        return String.format(Locale.US, "frame %d of %d · %d:%05.2f", frame + 1, count, t.toInt() / 60, t % 60)
    }

    /** The time part "0:00.40" of a frame (for the screen's translated "Frame 12 of 150 · 0:00.40"). */
    fun timeText(frame: Int, fps: Double): String {
        val t = frame / max(fps, 1.0)
        return String.format(Locale.US, "%d:%05.2f", t.toInt() / 60, t % 60)
    }
}

// ---- Android: Camera2's lists as the rules' candidates -------------------------------------------------------------

object VideoCandidates {
    /**
     * Candidates from Camera2 (pure, so the JVM test can feed lists). On Android a recorder stream of another shape is
     * cropped by the camera itself from the same picture (Camera2: "output streams ... cropping to a smaller region if
     * necessary to maintain the stream's aspect ratio"), so the 16:9 file is made directly and the 4:3 preview stays.
     * Each 16:9 recorder size of a resolution therefore stands for the 4:3 field around it (width x width·3/4), which
     * keeps the rules (4:3 only, centre crop) identical to the iPhone's: its crop is exactly the recorder size.
     *
     * [recorderSizes]: StreamConfigurationMap.getOutputSizes(MediaRecorder) (and SurfaceTexture for the GPU step);
     * [minFrameNs]: getOutputMinFrameDuration for that size (0 = unknown); [aeRanges]: CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES;
     * [standard]: video stabilisation ON or optical stabilisation available; [cinematic]: PREVIEW_STABILIZATION available.
     */
    fun of(recorderSizes: List<Pair<Int, Int>>, minFrameNs: (Pair<Int, Int>) -> Long, aeRanges: List<Pair<Int, Int>>,
           standard: Boolean, cinematic: Boolean): List<VideoFormatCandidate> {
        val aeMax = aeRanges.maxOfOrNull { it.second } ?: 30
        val aeMin = aeRanges.minOfOrNull { it.first } ?: 15
        val stab = buildSet {
            if (standard) add(VideoStabilization.STANDARD)
            if (cinematic) add(VideoStabilization.CINEMATIC)
        }
        return VideoResolution.entries.mapIndexedNotNull { i, r ->
            val size = r.width to r.height
            if (size !in recorderSizes) return@mapIndexedNotNull null
            val ns = minFrameNs(size)
            val sizeMax = if (ns > 0) 1e9 / ns else aeMax.toDouble()
            // High rates (120/240) need a constrained high-speed session, which justScope does not use: AE ranges only.
            VideoFormatCandidate(i, r.width, r.width * 3 / 4, aeMin.toDouble(), min(sizeMax, aeMax.toDouble()), stab)
        }
    }

    /** The AE target range for an exact [fps]: [fps, fps] if offered, else the range ending at it with the highest floor. */
    fun aeRange(aeRanges: List<Pair<Int, Int>>, fps: Int): Pair<Int, Int> =
        aeRanges.firstOrNull { it.first == fps && it.second == fps }
            ?: aeRanges.filter { it.second == fps }.maxByOrNull { it.first }
            ?: aeRanges.filter { fps in it.first..it.second }.minByOrNull { it.second - it.first }
            ?: (fps to fps)
}
