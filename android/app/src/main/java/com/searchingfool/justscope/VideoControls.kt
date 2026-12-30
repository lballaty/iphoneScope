// File: android/app/src/main/java/com/searchingfool/justscope/VideoControls.kt
// Description: The camera phone's video settings on Android (release plan J10, Design/Video-Settings.md): the stored
//              VideoSettings (an existing user's old "Stabilize video" switch read once), the Photo / Video switch's
//              last photo mode, what this camera offers (Camera2's recorder sizes, AE target frame rates, video and
//              optical stabilisation, preview stabilisation as Cinematic) as VideoSettings.kt candidates, the HEVC
//              encoder check, the attached microphones (AudioManager inputs), the free storage, and the live values
//              shown on screen and sent to remotes (videoOffered, audioLevel). The rules themselves are in
//              VideoSettings.kt; CameraController records with them.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/videosettings)
// Created: 2026-12-30

package com.searchingfool.justscope

import android.content.Context
import android.content.pm.PackageManager
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraMetadata
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.MediaRecorder
import android.os.Build
import android.os.StatFs
import android.util.Size
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

class VideoControls(private val context: Context) {
    private val prefs = context.getSharedPreferences("video", Context.MODE_PRIVATE)

    private val _settings = MutableStateFlow(VideoSettings())
    /** The person's video settings (what is asked; [offered] says what a recording gets). */
    val settings: StateFlow<VideoSettings> = _settings

    private val _offered = MutableStateFlow<VideoOffered?>(null)
    /** This camera's choices and what the settings get after fallbacks (null until the camera is known). */
    val offered: StateFlow<VideoOffered?> = _offered

    private val _audioLevel = MutableStateFlow<Double?>(null)
    /** The sound level while recording with sound (dBFS, 2 dB steps), else null. */
    val audioLevel: StateFlow<Double?> = _audioLevel

    /** This camera's candidates (VideoCandidates.of) and its AE target ranges. */
    @Volatile var candidates: List<VideoFormatCandidate> = emptyList()
        private set
    @Volatile var aeRanges: List<Pair<Int, Int>> = emptyList()
        private set
    /** Camera2's stabilisation abilities, for the request. */
    @Volatile var videoStabOn = false
        private set
    @Volatile var oisOn = false
        private set
    @Volatile var previewStab = false
        private set

    /** The phone has an HEVC encoder (MediaRecorder's HEVC needs one); else H.264 at twice the bitrate. */
    val hevc: Boolean by lazy {
        runCatching {
            MediaCodecList(MediaCodecList.REGULAR_CODECS).codecInfos.any { info ->
                info.isEncoder && info.supportedTypes.any { it.equals(MediaFormat.MIMETYPE_VIDEO_HEVC, ignoreCase = true) }
            }
        }.getOrDefault(false).also { DiagnosticsLog.info("video.codec", mapOf("hevcEncoder" to it)) }
    }

    val codecName get() = if (hevc) "HEVC" else "H.264"

    /** Loads the stored settings; the first time, the old Stabilize video switch decides the stabilisation. */
    fun load(oldStabilizeSwitch: Boolean) {
        val text = prefs.getString(VideoSettings.KEY, null)
        val s = if (text != null) VideoSettings.load(text) else VideoSettings.fromOldSwitch(oldStabilizeSwitch)
        _settings.value = s
        DiagnosticsLog.info("video.settings", mapOf("code" to "VIDEO_SETTINGS", "line" to VideoFormatRules.settingsLine(s, null,
            if (text != null) "stored" else "old Stabilize video switch ${if (oldStabilizeSwitch) "on" else "off"}")))
    }

    fun store(s: VideoSettings) {
        _settings.value = s
        prefs.edit().putString(VideoSettings.KEY, s.stored).apply()
    }

    /** The photo mode Photo goes back to (Single if none). */
    var lastPhotoMode: ShootMode
        get() = runCatching { ShootMode.valueOf(prefs.getString("lastPhotoMode", null) ?: "SINGLE") }.getOrDefault(ShootMode.SINGLE)
            .let { if (it == ShootMode.VIDEO) ShootMode.SINGLE else it }
        set(v) { if (v != ShootMode.VIDEO) prefs.edit().putString("lastPhotoMode", v.name).apply() }

    /** Reads this camera's video abilities (once per camera open); logged. */
    fun readCamera(chars: CameraCharacteristics) {
        val map = chars.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP) ?: return
        val sizes = VideoSize.recordable(map)
        aeRanges = chars.get(CameraCharacteristics.CONTROL_AE_AVAILABLE_TARGET_FPS_RANGES)?.map { it.lower to it.upper } ?: emptyList()
        val vs = chars.get(CameraCharacteristics.CONTROL_AVAILABLE_VIDEO_STABILIZATION_MODES)?.toList() ?: emptyList()
        val ois = chars.get(CameraCharacteristics.LENS_INFO_AVAILABLE_OPTICAL_STABILIZATION)?.toList() ?: emptyList()
        videoStabOn = CameraMetadata.CONTROL_VIDEO_STABILIZATION_MODE_ON in vs
        oisOn = CameraMetadata.LENS_OPTICAL_STABILIZATION_MODE_ON in ois
        previewStab = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && PREVIEW_STABILIZATION in vs
        candidates = VideoCandidates.of(sizes, { (w, h) ->
            runCatching { map.getOutputMinFrameDuration(MediaRecorder::class.java, Size(w, h)) }.getOrDefault(0L)
        }, aeRanges, standard = videoStabOn || oisOn, cinematic = previewStab)
        DiagnosticsLog.info("video.camera", mapOf("recorderSizes" to sizes.filter { s -> VideoResolution.entries.any { it.width == s.first && it.height == s.second } }
            .joinToString { "${it.first}x${it.second}" }, "aeRanges" to aeRanges.joinToString { "${it.first}-${it.second}" },
            "videoStabilization" to vs.joinToString(), "ois" to ois.joinToString(), "cinematic" to previewStab,
            "candidates" to candidates.joinToString { "${it.width}x${it.height} ${it.minFPS.toInt()}-${it.maxFPS.toInt()} fps" }))
    }

    /** The attached microphones ("built-in" first); more than one = a choice. */
    fun microphones(): List<VideoMicrophone> = inputDevices().map { (id, d) ->
        VideoMicrophone(id, if (id == BUILT_IN) context.getString(R.string.video_mic_builtin) else d.productName?.toString()?.takeIf { it.isNotBlank() } ?: typeName(d.type))
    }

    /** The device for a chosen microphone id (null = the phone's own). */
    fun device(id: String?): AudioDeviceInfo? = if (id == null || id == BUILT_IN) null else inputDevices().firstOrNull { it.first == id }?.second

    private fun inputDevices(): List<Pair<String, AudioDeviceInfo>> {
        val am = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val all = runCatching { am.getDevices(AudioManager.GET_DEVICES_INPUTS).toList() }.getOrDefault(emptyList())
        val builtIn = all.firstOrNull { it.type == AudioDeviceInfo.TYPE_BUILTIN_MIC }
        val external = all.filter { it.type in EXTERNAL_TYPES }
        return listOfNotNull(builtIn?.let { BUILT_IN to it }) + external.map { "${it.type}-${it.id}" to it }
    }

    private fun typeName(type: Int) = when (type) {
        AudioDeviceInfo.TYPE_USB_DEVICE, AudioDeviceInfo.TYPE_USB_HEADSET -> "USB"
        AudioDeviceInfo.TYPE_WIRED_HEADSET -> "Headset"
        AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> "Bluetooth"
        else -> "Microphone"
    }

    fun freeBytes(): Long? = runCatching { StatFs(context.filesDir.absolutePath).availableBytes }.getOrNull()

    fun hasMicPermission() = context.checkSelfPermission(android.Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    /** Recomputes what is offered for the current settings and Scope mode. */
    fun refreshOffered(scopeMode: String?) {
        _offered.value = VideoOffered.make(_settings.value, scopeMode, candidates, hevc, microphones(), freeBytes())
    }

    fun setLevel(dbfs: Double?) { _audioLevel.value = dbfs }

    companion object {
        const val BUILT_IN = "built-in"
        /** CONTROL_VIDEO_STABILIZATION_MODE_PREVIEW_STABILIZATION (API 33). */
        const val PREVIEW_STABILIZATION = 2
        private val EXTERNAL_TYPES = setOf(AudioDeviceInfo.TYPE_USB_DEVICE, AudioDeviceInfo.TYPE_USB_HEADSET,
            AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_BLUETOOTH_SCO)
    }
}
