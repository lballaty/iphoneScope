// File: android/app/src/main/java/com/searchingfool/justscope/VideoGl.kt
// Description: Picture adjustments on every video frame (counterpart of the iPhone app's VideoRecorder.swift
//              adjust step): camera → SurfaceTexture (external OES texture) → OpenGL ES 2 fragment shader with
//              the same maths as PictureAdjust.tone / AdjustShader (haze, shadows, highlights, contrast, Detail)
//              → the video recorder's input surface, each frame stamped with the camera's own time. Runs on its
//              own thread. As on the iPhone, if adjusting is too slow for the frame rate (15 slow frames in a
//              row) the rest of the recording is written unadjusted rather than dropping frames. Frame rate,
//              frames missed (gaps in the camera times), slow and unadjusted frames are counted (VideoFrameStats,
//              pure and unit-tested) and logged when the recording ends. Haze's dark level is re-read twice a
//              second, as on the iPhone. Edge protection is not applied (the live Enhanced view has none either).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-video)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.graphics.SurfaceTexture
import android.opengl.EGL14
import android.opengl.EGLConfig
import android.opengl.EGLContext
import android.opengl.EGLDisplay
import android.opengl.EGLExt
import android.opengl.EGLSurface
import android.opengl.GLES11Ext
import android.opengl.GLES20
import android.os.Handler
import android.os.HandlerThread
import android.os.SystemClock
import android.view.Surface
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import kotlin.math.abs
import kotlin.math.roundToLong

/** Frame accounting for a recording through the GPU path. Pure (unit-tested). */
class VideoFrameStats(private val intervalNs: Long = 1_000_000_000L / 30, private val adjusting: Boolean = true) {
    var rendered = 0; private set
    /** Camera frames that never arrived here (gaps in the camera times longer than 1.5 frame intervals). */
    var missed = 0L; private set
    /** Frames that took longer than one frame interval to draw. */
    var slow = 0; private set
    /** Frames written without the adjustments (after falling back for being too slow). */
    var unadjusted = 0; private set
    var fellBackAtFrame: Int? = null; private set
    var renderMsTotal = 0.0; private set
    var renderMsMax = 0.0; private set
    var renderMsMaxFrame = 0; private set
    private var firstNs = 0L
    private var lastNs = 0L
    private var slowStreak = 0

    val adjustedNow get() = adjusting && fellBackAtFrame == null

    /** Records one frame drawn: its camera time and how long drawing it took. Returns true when adjusting should stop now. */
    fun frame(timestampNs: Long, renderMs: Double, adjusted: Boolean): Boolean {
        if (rendered == 0) firstNs = timestampNs
        else {
            val gap = timestampNs - lastNs
            if (gap > intervalNs * 3 / 2) missed += (gap.toDouble() / intervalNs).roundToLong() - 1
        }
        lastNs = timestampNs
        rendered++
        renderMsTotal += renderMs
        if (renderMs > renderMsMax) { renderMsMax = renderMs; renderMsMaxFrame = rendered }
        val isSlow = renderMs * 1_000_000 > intervalNs
        if (isSlow) slow++
        if (adjusting && !adjusted) unadjusted++
        if (adjusted && fellBackAtFrame == null) {
            slowStreak = if (isSlow) slowStreak + 1 else 0
            if (slowStreak >= SLOW_STREAK_LIMIT) { fellBackAtFrame = rendered; return true }
        }
        return false
    }

    /** Frames a second between the first and last frame drawn. */
    val fps: Double get() = if (rendered < 2 || lastNs <= firstNs) 0.0 else (rendered - 1) * 1e9 / (lastNs - firstNs)

    fun summary(): Map<String, Any?> = mapOf(
        "frames" to rendered, "missed" to missed, "fps" to Math.round(fps * 10) / 10.0,
        "seconds" to if (rendered < 2) 0.0 else Math.round((lastNs - firstNs) / 1e7) / 100.0,
        "slow" to slow, "unadjusted" to unadjusted, "fellBackAtFrame" to fellBackAtFrame,
        "renderMsMean" to if (rendered == 0) 0.0 else Math.round(renderMsTotal / rendered * 10) / 10.0,
        "renderMsMax" to Math.round(renderMsMax * 10) / 10.0, "renderMsMaxFrame" to renderMsMaxFrame,
    )

    companion object {
        /** 15 slow frames in a row (half a second at 30 fps), as on the iPhone. */
        const val SLOW_STREAK_LIMIT = 15
    }
}

/** Pure helpers for the GPU path (unit-tested). */
object VideoGlMath {
    /** Shader uniforms for [a] at [darkLevel]: the same values AdjustShader gives the live view. */
    fun uniforms(a: Adjustments, darkLevel: Float): Map<String, Float> = mapOf(
        "hazeOffset" to PictureAdjust.hazeOffset(a, darkLevel),
        "hazeSat" to 1f + 0.1f * a.haze,
        "shadows" to a.shadows / 10f,
        "highlights" to a.highlights / 10f,
        "contrast" to 1f + 0.08f * a.contrast,
        "amount" to PictureAdjust.detailAmount(a),
        "threshold" to PictureAdjust.detailThreshold(a),
    )

    /** SurfaceTexture's 90° step (GLConsumer mtxRot90, column-major): (s, t) → (1 − t, s). */
    private val ROT90 = floatArrayOf(0f, 1f, 0f, 0f, -1f, 0f, 0f, 0f, 0f, 0f, 1f, 0f, 1f, 0f, 0f, 1f)

    /**
     * The SurfaceTexture transform without its rotation. The camera tags its frames with the sensor's rotation so a
     * screen shows them upright; the video encoder ignores that tag and takes the frame as stored (the recorder's
     * orientation hint turns it upright on playback). So the GPU path must draw the frame as stored too, or it would
     * be turned twice. The transform is (flip · crop · rotation); the rotation is found as the 90° step after which
     * the matrix is axis-aligned with +x and −y (flip · crop), and removed. Returns the matrix and the steps removed,
     * or the matrix unchanged and null when no step gives that form (then the frames are drawn as the camera tags them).
     */
    fun withoutRotation(m: FloatArray): Pair<FloatArray, Int?> {
        var cur = m.copyOf()
        for (steps in 0..3) {
            if (abs(cur[4]) < 1e-4f && abs(cur[1]) < 1e-4f && cur[0] > 0f && cur[5] < 0f) return cur to steps
            cur = multiply(cur, ROT90)
        }
        return m.copyOf() to null
    }

    /** a · b for column-major 4x4 matrices (as android.opengl.Matrix.multiplyMM, which unit tests cannot call). */
    fun multiply(a: FloatArray, b: FloatArray): FloatArray {
        val r = FloatArray(16)
        for (col in 0..3) for (row in 0..3) {
            var s = 0f
            for (k in 0..3) s += a[k * 4 + row] * b[col * 4 + k]
            r[col * 4 + row] = s
        }
        return r
    }

    /** Applies column-major [m] to texture point (s, t). */
    fun apply(m: FloatArray, s: Float, t: Float): Pair<Float, Float> =
        (m[0] * s + m[4] * t + m[12]) to (m[1] * s + m[5] * t + m[13])

    const val VERTEX = """
        attribute vec4 aPos;
        attribute vec4 aTex;
        uniform mat4 uTex;
        varying vec2 vTex;
        void main() {
            gl_Position = aPos;
            vTex = (uTex * aTex).xy;
        }
    """

    // Keep identical to AdjustShader.SRC (AGSL) and PictureAdjust.tone.
    const val ADJUST = """
        #extension GL_OES_EGL_image_external : require
        #ifdef GL_FRAGMENT_PRECISION_HIGH
        precision highp float;
        #else
        precision mediump float;
        #endif
        uniform samplerExternalOES image;
        varying vec2 vTex;
        uniform float hazeOffset;
        uniform float hazeSat;
        uniform float shadows;
        uniform float highlights;
        uniform float contrast;
        uniform float amount;
        uniform float threshold;
        uniform vec2 texel;

        vec3 tone(vec3 c) {
            vec3 v = c;
            if (hazeOffset > 0.0) {
                v = (v - hazeOffset) / (1.0 - hazeOffset);
                float l0 = dot(v, vec3(0.299, 0.587, 0.114));
                v = l0 + (v - l0) * hazeSat;
            }
            float l = clamp(dot(v, vec3(0.299, 0.587, 0.114)), 0.0, 1.0);
            float d = 1.0 - l;
            float lifted = l + shadows * 1.6 * l * d * d * d - highlights * 1.6 * l * l * l * d;
            v *= (l > 0.0001) ? lifted / l : 1.0;
            v = 0.5 + (v - 0.5) * contrast;
            return clamp(v, 0.0, 1.0);
        }

        void main() {
            vec3 v = tone(texture2D(image, vTex).rgb);
            if (amount > 0.0) {
                vec3 sum = vec3(0.0);
                for (int dy = -1; dy <= 1; dy++) {
                    for (int dx = -1; dx <= 1; dx++) {
                        sum += tone(texture2D(image, vTex + vec2(float(dx), float(dy)) * texel).rgb);
                    }
                }
                vec3 dd = v - sum / 9.0;
                dd = sign(dd) * max(abs(dd) - threshold, vec3(0.0));
                v = clamp(v + amount * dd, 0.0, 1.0);
            }
            gl_FragColor = vec4(v, 1.0);
        }
    """

    const val PLAIN = """
        #extension GL_OES_EGL_image_external : require
        precision mediump float;
        uniform samplerExternalOES image;
        varying vec2 vTex;
        void main() { gl_FragColor = vec4(texture2D(image, vTex).rgb, 1.0); }
    """
}

/**
 * The GPU step between camera and recorder. [start] sets it up (throws with the reason when it cannot, so the
 * caller can record directly instead); [inputSurface] goes to the camera; [stopFrames] then [release] at the end.
 */
class VideoGl private constructor(
    private val output: Surface,
    private val width: Int,
    private val height: Int,
    private val adjust: Adjustments,
    private val darkLevel: () -> Float,
) {
    private val thread = HandlerThread("justScope-videoGl").apply { start() }
    private val handler = Handler(thread.looper)
    private var display: EGLDisplay = EGL14.EGL_NO_DISPLAY
    private var context: EGLContext = EGL14.EGL_NO_CONTEXT
    private var eglSurface: EGLSurface = EGL14.EGL_NO_SURFACE
    private var adjustProgram = 0
    private var plainProgram = 0
    private var texture = 0
    private var surfaceTexture: SurfaceTexture? = null
    lateinit var inputSurface: Surface
        private set
    val stats = VideoFrameStats(adjusting = true)
    @Volatile private var drawing = true
    private val stMatrix = FloatArray(16)
    private var rotationStepsLogged = false
    private var dark = 0f
    var setupMs = 0L
        private set
    var renderer = ""
        private set

    companion object {
        private const val EGL_RECORDABLE_ANDROID = 0x3142
        private val QUAD = floatArrayOf(-1f, -1f, 0f, 0f, 1f, -1f, 1f, 0f, -1f, 1f, 0f, 1f, 1f, 1f, 1f, 1f)

        /** Sets up the GPU path drawing into [output] (the recorder's surface) at [width] x [height]. Throws with the reason. */
        fun start(output: Surface, width: Int, height: Int, adjust: Adjustments, darkLevel: () -> Float): VideoGl {
            val gl = VideoGl(output, width, height, adjust, darkLevel)
            var error: Throwable? = null
            val done = CountDownLatch(1)
            gl.handler.post {
                try { gl.setUp() } catch (t: Throwable) { error = t }
                done.countDown()
            }
            if (!done.await(3, TimeUnit.SECONDS)) { gl.release(); throw IllegalStateException("GPU set-up took over 3 s") }
            error?.let { gl.release(); throw it }
            return gl
        }
    }

    private val quad = ByteBuffer.allocateDirect(QUAD.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(QUAD); position(0) }

    private fun check(what: String) {
        val e = GLES20.glGetError()
        if (e != GLES20.GL_NO_ERROR) throw IllegalStateException("$what: GL error 0x${Integer.toHexString(e)}")
    }

    private fun eglCheck(ok: Boolean, what: String) {
        if (!ok) throw IllegalStateException("$what: EGL error 0x${Integer.toHexString(EGL14.eglGetError())}")
    }

    private fun shader(type: Int, src: String): Int {
        val s = GLES20.glCreateShader(type)
        GLES20.glShaderSource(s, src.trimIndent())
        GLES20.glCompileShader(s)
        val ok = IntArray(1)
        GLES20.glGetShaderiv(s, GLES20.GL_COMPILE_STATUS, ok, 0)
        if (ok[0] == 0) {
            val log = GLES20.glGetShaderInfoLog(s)
            GLES20.glDeleteShader(s)
            throw IllegalStateException("shader did not compile: $log")
        }
        return s
    }

    private fun program(fragment: String): Int {
        val p = GLES20.glCreateProgram()
        GLES20.glAttachShader(p, shader(GLES20.GL_VERTEX_SHADER, VideoGlMath.VERTEX))
        GLES20.glAttachShader(p, shader(GLES20.GL_FRAGMENT_SHADER, fragment))
        GLES20.glLinkProgram(p)
        val ok = IntArray(1)
        GLES20.glGetProgramiv(p, GLES20.GL_LINK_STATUS, ok, 0)
        if (ok[0] == 0) throw IllegalStateException("shader did not link: ${GLES20.glGetProgramInfoLog(p)}")
        return p
    }

    private fun setUp() {
        val t0 = SystemClock.elapsedRealtime()
        display = EGL14.eglGetDisplay(EGL14.EGL_DEFAULT_DISPLAY)
        if (display == EGL14.EGL_NO_DISPLAY) throw IllegalStateException("no EGL display")
        val version = IntArray(2)
        eglCheck(EGL14.eglInitialize(display, version, 0, version, 1), "eglInitialize")
        val attribs = intArrayOf(
            EGL14.EGL_RED_SIZE, 8, EGL14.EGL_GREEN_SIZE, 8, EGL14.EGL_BLUE_SIZE, 8, EGL14.EGL_ALPHA_SIZE, 8,
            EGL14.EGL_RENDERABLE_TYPE, EGL14.EGL_OPENGL_ES2_BIT, EGL_RECORDABLE_ANDROID, 1, EGL14.EGL_NONE,
        )
        val configs = arrayOfNulls<EGLConfig>(1)
        val n = IntArray(1)
        eglCheck(EGL14.eglChooseConfig(display, attribs, 0, configs, 0, 1, n, 0) && n[0] > 0, "no recordable EGL config")
        val config = configs[0]!!
        context = EGL14.eglCreateContext(display, config, EGL14.EGL_NO_CONTEXT, intArrayOf(EGL14.EGL_CONTEXT_CLIENT_VERSION, 2, EGL14.EGL_NONE), 0)
        eglCheck(context != EGL14.EGL_NO_CONTEXT, "eglCreateContext")
        eglSurface = EGL14.eglCreateWindowSurface(display, config, output, intArrayOf(EGL14.EGL_NONE), 0)
        eglCheck(eglSurface != EGL14.EGL_NO_SURFACE, "eglCreateWindowSurface on the recorder")
        eglCheck(EGL14.eglMakeCurrent(display, eglSurface, eglSurface, context), "eglMakeCurrent")
        renderer = GLES20.glGetString(GLES20.GL_RENDERER) ?: "?"
        adjustProgram = program(VideoGlMath.ADJUST)
        plainProgram = program(VideoGlMath.PLAIN)
        val tex = IntArray(1)
        GLES20.glGenTextures(1, tex, 0)
        texture = tex[0]
        GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, texture)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MIN_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_MAG_FILTER, GLES20.GL_LINEAR)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_S, GLES20.GL_CLAMP_TO_EDGE)
        GLES20.glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GLES20.GL_TEXTURE_WRAP_T, GLES20.GL_CLAMP_TO_EDGE)
        check("texture set-up")
        GLES20.glViewport(0, 0, width, height)
        dark = runCatching(darkLevel).getOrDefault(0f)
        val st = SurfaceTexture(texture)
        st.setDefaultBufferSize(width, height)
        st.setOnFrameAvailableListener({ onFrame() }, handler)
        surfaceTexture = st
        inputSurface = Surface(st)
        setupMs = SystemClock.elapsedRealtime() - t0
    }

    private fun onFrame() {
        val st = surfaceTexture ?: return
        if (!drawing) { runCatching { st.updateTexImage() }; return }
        val t0 = System.nanoTime()
        try {
            st.updateTexImage()
            st.getTransformMatrix(stMatrix)
            val (m, steps) = VideoGlMath.withoutRotation(stMatrix)
            if (!rotationStepsLogged) {
                rotationStepsLogged = true
                if (steps == null) DiagnosticsLog.warn("video.gpu_transform_unexpected", mapOf("matrix" to stMatrix.joinToString(",") { String.format(java.util.Locale.US, "%.3f", it) }))
                else DiagnosticsLog.info("video.gpu_transform", mapOf("rotationStepsRemoved" to steps))
            }
            val adjusted = stats.adjustedNow
            val p = if (adjusted) adjustProgram else plainProgram
            GLES20.glUseProgram(p)
            if (adjusted) {
                // Haze's dark level twice a second, as on the iPhone (the scene's haze changes slowly).
                if (adjust.haze > 0 && stats.rendered % 15 == 0) dark = runCatching(darkLevel).getOrDefault(dark)
                VideoGlMath.uniforms(adjust, dark).forEach { (k, v) -> GLES20.glUniform1f(GLES20.glGetUniformLocation(p, k), v) }
                GLES20.glUniform2f(GLES20.glGetUniformLocation(p, "texel"), 1f / width, 1f / height)
            }
            GLES20.glUniformMatrix4fv(GLES20.glGetUniformLocation(p, "uTex"), 1, false, m, 0)
            GLES20.glActiveTexture(GLES20.GL_TEXTURE0)
            GLES20.glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, texture)
            GLES20.glUniform1i(GLES20.glGetUniformLocation(p, "image"), 0)
            val aPos = GLES20.glGetAttribLocation(p, "aPos"); val aTex = GLES20.glGetAttribLocation(p, "aTex")
            quad.position(0)
            GLES20.glVertexAttribPointer(aPos, 2, GLES20.GL_FLOAT, false, 16, quad)
            GLES20.glEnableVertexAttribArray(aPos)
            quad.position(2)
            GLES20.glVertexAttribPointer(aTex, 2, GLES20.GL_FLOAT, false, 16, quad)
            GLES20.glEnableVertexAttribArray(aTex)
            GLES20.glDrawArrays(GLES20.GL_TRIANGLE_STRIP, 0, 4)
            // Finished before timing, so the time includes the GPU's work (as the iPhone times its render).
            if (adjusted) GLES20.glFinish()
            val ts = st.timestamp
            EGLExt.eglPresentationTimeANDROID(display, eglSurface, ts)
            val renderMs = (System.nanoTime() - t0) / 1e6
            if (!EGL14.eglSwapBuffers(display, eglSurface)) {
                DiagnosticsLog.warn("video.gpu_swap_failed", mapOf("egl" to Integer.toHexString(EGL14.eglGetError()), "frame" to stats.rendered))
                return
            }
            if (stats.frame(ts, renderMs, adjusted)) {
                DiagnosticsLog.warn("video.adjust_too_slow", mapOf("frame" to stats.rendered, "renderMs" to Math.round(renderMs * 10) / 10.0,
                    "limitMs" to 33.3, "streak" to VideoFrameStats.SLOW_STREAK_LIMIT))
            }
        } catch (e: Exception) {
            // One bad frame is logged and skipped; the recording goes on.
            DiagnosticsLog.warn("video.gpu_frame_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message, "frame" to stats.rendered))
        }
    }

    /** Stops drawing new frames and waits for the one being drawn (call before stopping the recorder). */
    fun stopFrames() {
        drawing = false
        val done = CountDownLatch(1)
        if (handler.post { done.countDown() }) done.await(1, TimeUnit.SECONDS)
    }

    /** Frees the GPU resources and the thread (any thread; safe to call twice). */
    fun release() {
        drawing = false
        val done = CountDownLatch(1)
        val posted = handler.post {
            try {
                surfaceTexture?.setOnFrameAvailableListener(null)
                if (::inputSurface.isInitialized) inputSurface.release()
                surfaceTexture?.release(); surfaceTexture = null
                if (display != EGL14.EGL_NO_DISPLAY) {
                    EGL14.eglMakeCurrent(display, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_SURFACE, EGL14.EGL_NO_CONTEXT)
                    if (eglSurface != EGL14.EGL_NO_SURFACE) EGL14.eglDestroySurface(display, eglSurface)
                    if (context != EGL14.EGL_NO_CONTEXT) EGL14.eglDestroyContext(display, context)
                    // No eglTerminate: the default display is shared with the app's own drawing.
                    EGL14.eglReleaseThread()
                }
                eglSurface = EGL14.EGL_NO_SURFACE; context = EGL14.EGL_NO_CONTEXT; display = EGL14.EGL_NO_DISPLAY
            } catch (e: Exception) {
                DiagnosticsLog.warn("video.gpu_release_failed", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
            } finally {
                done.countDown()
            }
        }
        if (posted) done.await(2, TimeUnit.SECONDS)
        thread.quitSafely()
    }
}
