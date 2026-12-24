// File: android/app/src/main/java/com/searchingfool/justscope/CameraController.kt
// Description: The camera engine of justScope Android, on Camera2 (the only Android camera API that reaches
//              manual focus distance, ISO, shutter time and the white-balance lock).
//              - Opens the back camera and stays on its main lens: zoom never goes below 1x (ultra-wide) and
//                stops just short of the ratio where a Pixel switches to its telephoto lens.
//              - Focus: continuous auto, a tap that focuses there and locks, or a manual distance.
//              - Exposure: auto with EV compensation, a tap that meters there and locks, or manual ISO/shutter.
//              - White balance: auto or locked.
//              - Photo: optional 2/5/10 s timer, then a full-resolution JPEG saved to the gallery.
//              - Works on cameras without manual controls (emulator, some phones): those controls are
//                reported unavailable and hidden rather than failing.
//              Every state change, error and photo is logged through DiagnosticsLog; errors shown to the user
//              carry a code and the log reference.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.ImageFormat
import android.graphics.Rect
import android.graphics.SurfaceTexture
import android.hardware.camera2.CameraAccessException
import android.hardware.camera2.CameraCaptureSession
import android.hardware.camera2.CameraCharacteristics
import android.hardware.camera2.CameraDevice
import android.hardware.camera2.CameraManager
import android.hardware.camera2.CaptureRequest
import android.hardware.camera2.CaptureResult
import android.hardware.camera2.TotalCaptureResult
import android.hardware.camera2.params.MeteringRectangle
import android.hardware.camera2.params.OutputConfiguration
import android.hardware.camera2.params.SessionConfiguration
import android.media.ImageReader
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.util.Size
import android.view.Surface
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import java.util.concurrent.Executor
import kotlin.math.abs

data class CameraCaps(
    val cameraId: String,
    val sensorOrientation: Int,
    val activeWidth: Int,
    val activeHeight: Int,
    /** How zoom is done: the camera's zoom ratio, a sensor crop, or (neither available) in the app. */
    val zoomKind: ZoomKind,
    val zoomMax: Float,
    val manualFocus: Boolean,
    val minFocusDiopters: Float,
    val manualExposure: Boolean,
    val isoMin: Int,
    val isoMax: Int,
    val exposureMinNs: Long,
    val exposureMaxNs: Long,
    val evMin: Int,
    val evMax: Int,
    val evStep: Float,
    val aeLock: Boolean,
    val awbLock: Boolean,
    val previewSize: Size,
    val jpegSize: Size,
)

data class Readout(val iso: Int? = null, val exposureNs: Long? = null, val focusDiopters: Float? = null, val afState: Int? = null)

data class CameraUiState(
    val settings: CameraSettings = CameraSettings(),
    val caps: CameraCaps? = null,
    val ready: Boolean = false,
    val afLocked: Boolean = false,
    val aeLocked: Boolean = false,
    val tapPoint: Pair<Float, Float>? = null,
    val countdown: Int? = null,
    val capturing: Boolean = false,
    val message: String? = null,
    val error: String? = null,
    val readout: Readout = Readout(),
    val photosSaved: Int = 0,
)

class CameraController(private val context: Context) {
    private val manager = context.getSystemService(Context.CAMERA_SERVICE) as CameraManager
    private val _state = MutableStateFlow(CameraUiState(settings = SettingsStore.load(context)))
    val state: StateFlow<CameraUiState> = _state

    private var thread: HandlerThread? = null
    private var handler: Handler? = null
    private var executor: Executor? = null
    private var device: CameraDevice? = null
    private var session: CameraCaptureSession? = null
    private var jpegReader: ImageReader? = null
    private var previewSurface: Surface? = null
    private var surfaceTexture: SurfaceTexture? = null
    private var resumed = false
    private var meteringRegion: Array<MeteringRectangle>? = null
    private var lastReadoutMs = 0L

    // ---- lifecycle -------------------------------------------------------------------------------

    fun onSurfaceAvailable(st: SurfaceTexture) {
        surfaceTexture = st
        maybeOpen()
    }

    fun onSurfaceDestroyed() {
        closeCamera("surface destroyed")
        surfaceTexture = null
    }

    fun onResume() {
        resumed = true
        maybeOpen()
    }

    fun onPause() {
        resumed = false
        closeCamera("app paused")
    }

    private fun maybeOpen() {
        if (!resumed || surfaceTexture == null || device != null) return
        if (context.checkSelfPermission(android.Manifest.permission.CAMERA) != android.content.pm.PackageManager.PERMISSION_GRANTED) return
        openCamera()
    }

    @SuppressLint("MissingPermission")
    private fun openCamera() {
        val t = HandlerThread("justScope-camera").also { it.start() }
        thread = t
        val h = Handler(t.looper)
        handler = h
        executor = Executor { h.post(it) }
        val caps = try {
            readCaps()
        } catch (e: Exception) {
            fail("CAMERA_NOT_FOUND", str(R.string.err_no_camera), e)
            return
        }
        val clamped = clampSettings(_state.value.settings, caps)
        _state.update { it.copy(caps = caps, settings = clamped, error = null) }
        DiagnosticsLog.info("camera.open", capsDetails(caps))
        try {
            manager.openCamera(caps.cameraId, executor!!, object : CameraDevice.StateCallback() {
                override fun onOpened(camera: CameraDevice) {
                    device = camera
                    startSession(camera, caps)
                }

                override fun onDisconnected(camera: CameraDevice) {
                    DiagnosticsLog.warn("camera.disconnected")
                    camera.close()
                    device = null
                    _state.update { it.copy(ready = false, message = str(R.string.camera_paused_other_app)) }
                }

                override fun onError(camera: CameraDevice, error: Int) {
                    camera.close()
                    device = null
                    fail("CAMERA_ERROR_$error", str(R.string.err_camera_stopped, error))
                }
            })
        } catch (e: Exception) {
            fail("CAMERA_OPEN_FAILED", str(R.string.err_open), e)
        }
    }

    private fun startSession(camera: CameraDevice, caps: CameraCaps) {
        val st = surfaceTexture ?: return
        st.setDefaultBufferSize(caps.previewSize.width, caps.previewSize.height)
        val preview = Surface(st)
        previewSurface = preview
        val reader = ImageReader.newInstance(caps.jpegSize.width, caps.jpegSize.height, ImageFormat.JPEG, 2)
        reader.setOnImageAvailableListener({ r -> onJpeg(r) }, handler)
        jpegReader = reader
        val outputs = listOf(OutputConfiguration(preview), OutputConfiguration(reader.surface))
        val config = SessionConfiguration(SessionConfiguration.SESSION_REGULAR, outputs, executor!!,
            object : CameraCaptureSession.StateCallback() {
                override fun onConfigured(s: CameraCaptureSession) {
                    session = s
                    _state.update { it.copy(ready = true, message = null) }
                    DiagnosticsLog.info("camera.ready", mapOf("preview" to caps.previewSize.toString(), "jpeg" to caps.jpegSize.toString()))
                    updateRepeating()
                }

                override fun onConfigureFailed(s: CameraCaptureSession) {
                    fail("SESSION_CONFIG_FAILED", str(R.string.err_start))
                }
            })
        try {
            camera.createCaptureSession(config)
        } catch (e: Exception) {
            fail("SESSION_CREATE_FAILED", str(R.string.err_start), e)
        }
    }

    private fun closeCamera(reason: String) {
        if (device == null && thread == null) return
        DiagnosticsLog.info("camera.close", mapOf("reason" to reason))
        try { session?.close() } catch (_: Exception) {}
        try { device?.close() } catch (_: Exception) {}
        jpegReader?.close()
        previewSurface?.release()
        session = null; device = null; jpegReader = null; previewSurface = null
        thread?.quitSafely(); thread = null; handler = null; executor = null
        _state.update { it.copy(ready = false, countdown = null, capturing = false) }
    }

    // ---- capabilities ----------------------------------------------------------------------------

    private fun readCaps(): CameraCaps {
        val backIds = manager.cameraIdList.filter {
            manager.getCameraCharacteristics(it).get(CameraCharacteristics.LENS_FACING) == CameraCharacteristics.LENS_FACING_BACK
        }
        require(backIds.isNotEmpty()) { "no back camera" }
        // Prefer the logical multi-camera (the one the Pixel camera app uses); else the first back camera.
        val id = backIds.firstOrNull {
            manager.getCameraCharacteristics(it).get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)
                ?.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_LOGICAL_MULTI_CAMERA) == true
        } ?: backIds.first()
        val c = manager.getCameraCharacteristics(id)
        val capsList = c.get(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES)?.toList() ?: emptyList()
        val manualSensor = capsList.contains(CameraCharacteristics.REQUEST_AVAILABLE_CAPABILITIES_MANUAL_SENSOR)
        val active = c.get(CameraCharacteristics.SENSOR_INFO_ACTIVE_ARRAY_SIZE) ?: Rect(0, 0, 4000, 3000)
        val zoomRange = c.get(CameraCharacteristics.CONTROL_ZOOM_RATIO_RANGE)
        val maxDigital = c.get(CameraCharacteristics.SCALER_AVAILABLE_MAX_DIGITAL_ZOOM) ?: 1f
        val zoomKind = CameraMath.zoomKind(zoomRange?.upper, maxDigital)
        val zoomMax = when (zoomKind) {
            ZoomKind.RATIO -> mainLensLimit(c, zoomRange!!.upper)
            ZoomKind.CROP -> maxDigital
            ZoomKind.SOFTWARE -> CameraMath.SOFTWARE_ZOOM_MAX
        }
        val minFocus = c.get(CameraCharacteristics.LENS_INFO_MINIMUM_FOCUS_DISTANCE) ?: 0f
        val iso = c.get(CameraCharacteristics.SENSOR_INFO_SENSITIVITY_RANGE)
        val exp = c.get(CameraCharacteristics.SENSOR_INFO_EXPOSURE_TIME_RANGE)
        val ev = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_RANGE)
        val evStep = c.get(CameraCharacteristics.CONTROL_AE_COMPENSATION_STEP)?.toFloat() ?: 0f
        val map = c.get(CameraCharacteristics.SCALER_STREAM_CONFIGURATION_MAP)!!
        val jpegSizes = map.getOutputSizes(ImageFormat.JPEG).toList()
        val previewSizes = map.getOutputSizes(SurfaceTexture::class.java).toList()
        val jpeg = pickFourByThree(jpegSizes, Int.MAX_VALUE)
        val preview = pickFourByThree(previewSizes, 1440 * 1080)
        return CameraCaps(
            cameraId = id,
            sensorOrientation = c.get(CameraCharacteristics.SENSOR_ORIENTATION) ?: 90,
            activeWidth = active.width(),
            activeHeight = active.height(),
            zoomKind = zoomKind,
            zoomMax = zoomMax,
            manualFocus = manualSensor && minFocus > 0f,
            minFocusDiopters = minFocus,
            manualExposure = manualSensor && iso != null && exp != null,
            isoMin = iso?.lower ?: 100, isoMax = iso?.upper ?: 100,
            exposureMinNs = exp?.lower ?: 1_000_000L,
            // Cap long exposures at 1 s: longer stalls the preview and is not useful handheld on a scope.
            exposureMaxNs = minOf(exp?.upper ?: 100_000_000L, 1_000_000_000L),
            evMin = ev?.lower ?: 0, evMax = ev?.upper ?: 0, evStep = evStep,
            aeLock = c.get(CameraCharacteristics.CONTROL_AE_LOCK_AVAILABLE) == true,
            awbLock = c.get(CameraCharacteristics.CONTROL_AWB_LOCK_AVAILABLE) == true,
            previewSize = preview,
            jpegSize = jpeg,
        )
    }

    /** Zoom limit that keeps the logical camera on its main lens (see CameraMath.mainLensZoomLimit). */
    private fun mainLensLimit(c: CameraCharacteristics, maxZoom: Float): Float {
        val physical = try { c.physicalCameraIds.toList() } catch (_: Exception) { emptyList() }
        if (physical.size < 2) return maxZoom
        val eqs = physical.mapNotNull { pid ->
            runCatching {
                val pc = manager.getCameraCharacteristics(pid)
                val f = pc.get(CameraCharacteristics.LENS_INFO_AVAILABLE_FOCAL_LENGTHS)?.firstOrNull() ?: return@runCatching null
                val s = pc.get(CameraCharacteristics.SENSOR_INFO_PHYSICAL_SIZE) ?: return@runCatching null
                CameraMath.equivalentFocal(f, s.width, s.height)
            }.getOrNull()
        }
        val main = CameraMath.mainLensIndex(eqs)
        if (main < 0) return maxZoom
        val limit = CameraMath.mainLensZoomLimit(eqs[main], eqs.filterIndexed { i, _ -> i != main }, maxZoom)
        DiagnosticsLog.info("camera.lenses", mapOf("equivalentFocalMm" to eqs.joinToString(), "mainIndex" to main, "zoomLimit" to limit))
        return limit
    }

    private fun pickFourByThree(sizes: List<Size>, maxPixels: Int): Size {
        val fourThree = sizes.filter { abs(it.width * 3 - it.height * 4) <= it.height / 50 && it.width * it.height <= maxPixels }
        return (fourThree.ifEmpty { sizes.filter { it.width * it.height <= maxPixels }.ifEmpty { sizes } })
            .maxBy { it.width * it.height }
    }

    private fun clampSettings(s: CameraSettings, c: CameraCaps) = s.copy(
        zoom = s.zoom.coerceIn(1f, maxOf(1f, c.zoomMax)),
        focusMode = if (c.manualFocus) s.focusMode else FocusMode.AUTO,
        focusDiopters = s.focusDiopters.coerceIn(0f, maxOf(0f, c.minFocusDiopters)),
        exposureMode = if (c.manualExposure) s.exposureMode else ExposureMode.AUTO,
        evIndex = s.evIndex.coerceIn(c.evMin, c.evMax),
        iso = s.iso.coerceIn(c.isoMin, c.isoMax),
        exposureNs = s.exposureNs.coerceIn(c.exposureMinNs, c.exposureMaxNs),
        wbLocked = s.wbLocked && c.awbLock,
    )

    private fun capsDetails(c: CameraCaps): Map<String, Any?> = mapOf(
        "id" to c.cameraId, "orientation" to c.sensorOrientation, "zoomMax" to c.zoomMax,
        "zoomKind" to c.zoomKind.name, "manualFocus" to c.manualFocus, "manualExposure" to c.manualExposure,
        "iso" to "${c.isoMin}-${c.isoMax}", "exposureNs" to "${c.exposureMinNs}-${c.exposureMaxNs}",
        "ev" to "${c.evMin}..${c.evMax} x ${c.evStep}", "aeLock" to c.aeLock, "awbLock" to c.awbLock,
    )

    // ---- user actions ----------------------------------------------------------------------------

    fun updateSettings(change: (CameraSettings) -> CameraSettings) {
        val caps = _state.value.caps
        val before = _state.value.settings
        var next = change(before)
        if (caps != null) next = clampSettings(next, caps)
        if (next == before) return
        // Choosing manual focus or exposure replaces a tap lock of that kind.
        val dropAf = next.focusMode == FocusMode.MANUAL && before.focusMode != FocusMode.MANUAL
        val dropAe = next.exposureMode == ExposureMode.MANUAL && before.exposureMode != ExposureMode.MANUAL
        _state.update {
            it.copy(settings = next,
                afLocked = if (dropAf) false else it.afLocked,
                aeLocked = if (dropAe) false else it.aeLocked)
        }
        SettingsStore.save(context, next)
        val changed = next.toMap().filter { (k, v) -> before.toMap()[k] != v }
        DiagnosticsLog.info("settings.change", changed)
        handler?.post { updateRepeating() }
    }

    /** Tap at (nx, ny) on the upright picture: focus and meter there, then lock both. */
    fun tapToFocus(nx: Float, ny: Float) {
        val caps = _state.value.caps ?: return
        val s = session ?: return
        val (sx, sy) = CameraMath.viewToSensor(nx, ny, caps.sensorOrientation)
        val r = sensorRect(sx, sy, caps)
        meteringRegion = arrayOf(MeteringRectangle(r, MeteringRectangle.METERING_WEIGHT_MAX - 1))
        _state.update { it.copy(tapPoint = nx to ny, afLocked = false, aeLocked = false) }
        DiagnosticsLog.info("tap.focus", mapOf("x" to nx, "y" to ny, "sensorRect" to r.flattenToString()))
        val h = handler ?: return
        h.post {
            try {
                updateRepeating()
                val b = baseRequest(CameraDevice.TEMPLATE_PREVIEW) ?: return@post
                b.addTarget(previewSurface!!)
                val st = _state.value.settings
                if (st.focusMode == FocusMode.AUTO) b.set(CaptureRequest.CONTROL_AF_TRIGGER, CaptureRequest.CONTROL_AF_TRIGGER_START)
                if (st.exposureMode == ExposureMode.AUTO) b.set(CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER, CaptureRequest.CONTROL_AE_PRECAPTURE_TRIGGER_START)
                s.capture(b.build(), null, h)
            } catch (e: Exception) {
                fail("TAP_FOCUS_FAILED", str(R.string.err_focus), e, fatal = false)
                return@post
            }
            // Give focus and exposure time to settle on the spot, then lock them (as on the iPhone).
            h.postDelayed({
                val st = _state.value.settings
                _state.update {
                    it.copy(afLocked = st.focusMode == FocusMode.AUTO,
                        aeLocked = st.exposureMode == ExposureMode.AUTO && caps.aeLock)
                }
                DiagnosticsLog.info("tap.locked", mapOf("af" to _state.value.afLocked, "ae" to _state.value.aeLocked,
                    "afState" to _state.value.readout.afState))
                updateRepeating()
            }, 1000)
        }
    }

    /** Back to continuous auto focus and auto exposure (clears a tap lock). */
    fun unlockTap() {
        meteringRegion = null
        _state.update { it.copy(tapPoint = null, afLocked = false, aeLocked = false) }
        DiagnosticsLog.info("tap.unlock")
        val h = handler ?: return
        h.post {
            try {
                val b = baseRequest(CameraDevice.TEMPLATE_PREVIEW) ?: return@post
                b.addTarget(previewSurface!!)
                b.set(CaptureRequest.CONTROL_AF_TRIGGER, CaptureRequest.CONTROL_AF_TRIGGER_CANCEL)
                session?.capture(b.build(), null, h)
            } catch (e: Exception) {
                DiagnosticsLog.warn("tap.unlock.cancel_failed", mapOf("message" to e.message))
            }
            updateRepeating()
        }
    }

    /** Shutter: starts the timer, or takes the photo at once when the timer is off. Ignored while busy. */
    fun shutter(source: String) {
        val st = _state.value
        if (!st.ready || st.capturing || st.countdown != null) {
            DiagnosticsLog.info("shutter.ignored", mapOf("source" to source, "ready" to st.ready, "busy" to (st.capturing || st.countdown != null)))
            return
        }
        DiagnosticsLog.info("shutter", mapOf("source" to source, "timer" to st.settings.timerSeconds))
        val h = handler ?: return
        val secs = st.settings.timerSeconds
        if (secs <= 0) { h.post { takePhoto() }; return }
        _state.update { it.copy(countdown = secs) }
        fun tick(left: Int) {
            if (handler !== h) return
            if (left <= 0) { _state.update { it.copy(countdown = null) }; takePhoto(); return }
            _state.update { it.copy(countdown = left) }
            h.postDelayed({ tick(left - 1) }, 1000)
        }
        h.postDelayed({ tick(secs - 1) }, 1000)
    }

    fun cancelTimer() {
        if (_state.value.countdown == null) return
        handler?.removeCallbacksAndMessages(null)
        _state.update { it.copy(countdown = null) }
        DiagnosticsLog.info("timer.cancel")
        handler?.post { updateRepeating() }
    }

    fun dismissMessage() = _state.update { it.copy(message = null, error = null) }

    // ---- requests --------------------------------------------------------------------------------

    private fun baseRequest(template: Int): CaptureRequest.Builder? {
        val d = device ?: return null
        val caps = _state.value.caps ?: return null
        val st = _state.value
        val s = st.settings
        val b = d.createCaptureRequest(template)
        b.set(CaptureRequest.CONTROL_MODE, CaptureRequest.CONTROL_MODE_AUTO)
        // Zoom on the main lens. SOFTWARE zoom is applied to the picture on screen and to the saved photo instead.
        if (caps.zoomKind == ZoomKind.RATIO) {
            b.set(CaptureRequest.CONTROL_ZOOM_RATIO, s.zoom)
        } else if (caps.zoomKind == ZoomKind.CROP && s.zoom > 1f) {
            val w = (caps.activeWidth / s.zoom).toInt(); val hgt = (caps.activeHeight / s.zoom).toInt()
            val l = (caps.activeWidth - w) / 2; val t = (caps.activeHeight - hgt) / 2
            b.set(CaptureRequest.SCALER_CROP_REGION, Rect(l, t, l + w, t + hgt))
        }
        // Focus.
        when {
            s.focusMode == FocusMode.MANUAL -> {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_OFF)
                b.set(CaptureRequest.LENS_FOCUS_DISTANCE, s.focusDiopters)
            }
            meteringRegion != null -> {
                b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_AUTO)
                b.set(CaptureRequest.CONTROL_AF_REGIONS, meteringRegion)
            }
            else -> b.set(CaptureRequest.CONTROL_AF_MODE, CaptureRequest.CONTROL_AF_MODE_CONTINUOUS_PICTURE)
        }
        // Exposure.
        if (s.exposureMode == ExposureMode.MANUAL) {
            b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_OFF)
            b.set(CaptureRequest.SENSOR_SENSITIVITY, s.iso)
            b.set(CaptureRequest.SENSOR_EXPOSURE_TIME, s.exposureNs)
            b.set(CaptureRequest.SENSOR_FRAME_DURATION, maxOf(s.exposureNs, 33_333_333L))
        } else {
            b.set(CaptureRequest.CONTROL_AE_MODE, CaptureRequest.CONTROL_AE_MODE_ON)
            b.set(CaptureRequest.CONTROL_AE_EXPOSURE_COMPENSATION, s.evIndex)
            meteringRegion?.let { b.set(CaptureRequest.CONTROL_AE_REGIONS, it) }
            if (caps.aeLock) b.set(CaptureRequest.CONTROL_AE_LOCK, st.aeLocked)
        }
        // White balance.
        b.set(CaptureRequest.CONTROL_AWB_MODE, CaptureRequest.CONTROL_AWB_MODE_AUTO)
        if (caps.awbLock) b.set(CaptureRequest.CONTROL_AWB_LOCK, s.wbLocked)
        return b
    }

    private val readoutCallback = object : CameraCaptureSession.CaptureCallback() {
        override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
            val now = SystemClock.elapsedRealtime()
            if (now - lastReadoutMs < 200) return
            lastReadoutMs = now
            val r = Readout(
                iso = result.get(CaptureResult.SENSOR_SENSITIVITY),
                exposureNs = result.get(CaptureResult.SENSOR_EXPOSURE_TIME),
                focusDiopters = result.get(CaptureResult.LENS_FOCUS_DISTANCE),
                afState = result.get(CaptureResult.CONTROL_AF_STATE),
            )
            if (r != _state.value.readout) _state.update { it.copy(readout = r) }
        }
    }

    private fun updateRepeating() {
        val s = session ?: return
        val surface = previewSurface ?: return
        try {
            val b = baseRequest(CameraDevice.TEMPLATE_PREVIEW) ?: return
            b.addTarget(surface)
            s.setRepeatingRequest(b.build(), readoutCallback, handler)
        } catch (e: CameraAccessException) {
            fail("PREVIEW_FAILED", str(R.string.err_preview), e, fatal = false)
        } catch (e: IllegalStateException) {
            DiagnosticsLog.warn("preview.session_closed", mapOf("message" to e.message))
        }
    }

    // ---- photo -----------------------------------------------------------------------------------

    private fun takePhoto() {
        val s = session ?: return
        val reader = jpegReader ?: return
        val caps = _state.value.caps ?: return
        _state.update { it.copy(capturing = true) }
        try {
            val b = baseRequest(CameraDevice.TEMPLATE_STILL_CAPTURE) ?: return
            b.addTarget(reader.surface)
            b.set(CaptureRequest.JPEG_ORIENTATION, caps.sensorOrientation)
            b.set(CaptureRequest.JPEG_QUALITY, 95.toByte())
            s.capture(b.build(), object : CameraCaptureSession.CaptureCallback() {
                override fun onCaptureCompleted(session: CameraCaptureSession, request: CaptureRequest, result: TotalCaptureResult) {
                    DiagnosticsLog.info("photo.captured", mapOf(
                        "iso" to result.get(CaptureResult.SENSOR_SENSITIVITY),
                        "exposureNs" to result.get(CaptureResult.SENSOR_EXPOSURE_TIME),
                        "focusDiopters" to result.get(CaptureResult.LENS_FOCUS_DISTANCE),
                        "zoom" to _state.value.settings.zoom))
                }

                override fun onCaptureFailed(session: CameraCaptureSession, request: CaptureRequest, failure: android.hardware.camera2.CaptureFailure) {
                    _state.update { it.copy(capturing = false) }
                    fail("CAPTURE_FAILED", str(R.string.err_capture_reason, failure.reason), fatal = false)
                }
            }, handler)
        } catch (e: Exception) {
            _state.update { it.copy(capturing = false) }
            fail("CAPTURE_FAILED", str(R.string.err_capture), e, fatal = false)
        }
    }

    private fun onJpeg(r: ImageReader) {
        val image = r.acquireNextImage() ?: return
        val bytes = try {
            val buf = image.planes[0].buffer
            ByteArray(buf.remaining()).also { buf.get(it) }
        } finally {
            image.close()
        }
        try {
            val caps = _state.value.caps
            val zoom = _state.value.settings.zoom
            val out = if (caps?.zoomKind == ZoomKind.SOFTWARE && zoom > 1.01f) PhotoSaver.centreCrop(bytes, zoom) else bytes
            val name = PhotoSaver.fileName()
            val uri = PhotoSaver.saveJpeg(context, out, name)
            DiagnosticsLog.info("photo.saved", mapOf("name" to name, "bytes" to out.size, "uri" to uri.toString(),
                "softwareZoom" to (out !== bytes)))
            _state.update { it.copy(capturing = false, message = str(R.string.photo_saved), photosSaved = it.photosSaved + 1) }
        } catch (e: Exception) {
            _state.update { it.copy(capturing = false) }
            fail("PHOTO_NOT_SAVED", str(R.string.err_not_saved, e.message ?: e.javaClass.simpleName), e, fatal = false)
        }
    }

    // ---- helpers ---------------------------------------------------------------------------------

    private fun sensorRect(sx: Float, sy: Float, caps: CameraCaps): Rect {
        // With CONTROL_ZOOM_RATIO the region coordinates cover the zoomed picture across the whole active
        // array. With the crop-region fallback they are full-sensor coordinates inside the crop.
        // SOFTWARE zoom: the picture on screen is the centre of the full frame, so the same crop applies.
        val zoom = if (caps.zoomKind == ZoomKind.RATIO) 1f else _state.value.settings.zoom
        val w = caps.activeWidth; val h = caps.activeHeight
        val cw = w / zoom; val ch = h / zoom
        val fx = ((w - cw) / 2 + sx * cw) / w
        val fy = ((h - ch) / 2 + sy * ch) / h
        val a = CameraMath.meteringRect(fx, fy, w, h)
        return Rect(a[0], a[1], a[2], a[3])
    }

    private fun fail(code: String, message: String, t: Throwable? = null, fatal: Boolean = true) {
        val ref = DiagnosticsLog.error("error", mapOf("code" to code, "message" to message), t)
        _state.update { it.copy(error = str(R.string.err_suffix, message, code, ref), ready = if (fatal) false else it.ready) }
    }

    /** A user-visible string in the phone's (or the app's chosen) language. */
    private fun str(id: Int, vararg args: Any): String = context.getString(id, *args)
}
