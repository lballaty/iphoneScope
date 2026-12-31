// File: android/app/src/main/java/com/searchingfool/justscope/RawAndResolution.kt
// Description: RAW and high-resolution photo rules (release plan J15 + E7, Design/RAW-And-High-Resolution.md), a port of
//              the iPhone's DigiScope/RawAndResolution.swift with the same names, numbers and log lines ([RAW_PLAN],
//              [PHOTO_SAVED], [PHOTO_RESOLUTION]): which RAW a shot takes, in which modes and at which zoom; Stack saved
//              as a 16-bit TIFF too; Burst RAW up to 10 frames; large files refused when under 1 GB would stay free; the
//              photo sizes offered (Standard ~12 MP, Full = the sensor's maximum-resolution mode). Android has Bayer RAW
//              only (no ProRAW), and its RAW_SENSOR stream is always the whole sensor (Camera2 does not crop RAW for
//              zoom), so a "whole sensor" shot is taken in the same capture, not a second one.
//              Pure Kotlin (no Android types), unit-tested in RawAndResolutionTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, feat/rawhighres)
// Created: 2026-12-30

package com.searchingfool.justscope

import java.util.Locale

enum class RawKind(val key: String, val logName: String) {
    BAYER("bayer", "Bayer"), PRO_RAW("proRAW", "ProRAW");

    companion object {
        const val SETTINGS_KEY = "rawKind"
        fun of(key: Any?): RawKind = entries.firstOrNull { it.key == key } ?: BAYER
    }
}

enum class PhotoResolution(val key: String) {
    STANDARD("standard"), FULL("full");

    companion object {
        /** Kept per Scope mode ("scope" / "noScope"), as on the iPhone. */
        fun settingsKey(mode: CameraMode) = "photoResolution.${mode.key}"
        fun of(key: Any?): PhotoResolution = entries.firstOrNull { it.key == key } ?: STANDARD
    }
}

data class PixelSize(val width: Int, val height: Int) {
    val pixels: Int get() = width * height
    val megapixels: Int get() = pixels / 1_000_000
    val text: String get() = "${width}x$height"
}

enum class RawShot(val key: String) {
    SINGLE("single"), BURST("burst"), STACK("stack"), LONG_STACK("longStack"), LUCKY("lucky"), VIDEO("video"),
    REPEAT_SINGLE("repeatSingle")
}

object RawPlanRule {
    const val BURST_MAX_SHOTS = 10

    enum class Skip(val text: String) {
        OFF("RAW off"),
        UNSUPPORTED("no RAW on this camera"),
        MODE("no RAW in this mode"),
        ZOOMED_BURST("zoomed burst (Bayer RAW needs 1x; the whole-sensor RAW is Single only)"),
        ZOOMED_LENS("zoomed on a lens-switching camera (Bayer RAW needs 1x)"),
        BURST_TOO_LONG("burst of more than 10 frames"),
        LOW_STORAGE("storage low"),
    }

    data class Plan(val inCapture: RawKind? = null, val sensorFrameAfter: Boolean = false, val stackTiff: Boolean = false,
                    val skipped: Skip? = null) {
        val takesRaw: Boolean get() = inCapture != null || sensorFrameAfter
        val kind: RawKind? get() = inCapture ?: if (sensorFrameAfter) RawKind.BAYER else null
    }

    fun kind(chosen: RawKind, bayer: Boolean, proRaw: Boolean): RawKind? = when (chosen) {
        RawKind.PRO_RAW -> if (proRaw) RawKind.PRO_RAW else if (bayer) RawKind.BAYER else null
        RawKind.BAYER -> if (bayer) RawKind.BAYER else if (proRaw) RawKind.PRO_RAW else null
    }

    fun offersKindChoice(bayer: Boolean, proRaw: Boolean) = bayer && proRaw

    fun plan(shot: RawShot, wanted: Boolean, chosen: RawKind, bayer: Boolean, proRaw: Boolean, zoomed: Boolean,
             lensSwitching: Boolean, burstShots: Int = 0): Plan {
        if (!wanted) return Plan(skipped = Skip.OFF)
        return when (shot) {
            RawShot.LUCKY, RawShot.VIDEO -> Plan(skipped = Skip.MODE)
            RawShot.STACK, RawShot.LONG_STACK -> Plan(stackTiff = true)
            RawShot.SINGLE, RawShot.REPEAT_SINGLE, RawShot.BURST -> {
                val k = kind(chosen, bayer, proRaw) ?: return Plan(skipped = Skip.UNSUPPORTED)
                when {
                    shot == RawShot.BURST && burstShots > BURST_MAX_SHOTS -> Plan(skipped = Skip.BURST_TOO_LONG)
                    k == RawKind.PRO_RAW || !zoomed -> Plan(inCapture = k)
                    shot == RawShot.BURST -> Plan(skipped = Skip.ZOOMED_BURST)
                    lensSwitching -> Plan(skipped = Skip.ZOOMED_LENS)
                    else -> Plan(sensorFrameAfter = true)
                }
            }
        }
    }

    fun planLine(shot: RawShot, plan: Plan, zoom: Double): String {
        val what = when {
            plan.stackTiff -> "combined result saved as 16-bit TIFF too (no RAW per frame)"
            plan.inCapture != null -> "${plan.inCapture.logName} RAW in the same capture"
            plan.sensorFrameAfter -> "Bayer RAW of the whole sensor at 1x right after the photo (zoomed in)"
            else -> "no RAW: ${plan.skipped?.text ?: "none"}"
        }
        return "raw plan [RAW_PLAN] shot=${shot.key} zoom=${"%.2f".format(Locale.US, zoom)}: $what"
    }
}

object LargeFileGuard {
    const val RESERVE_BYTES = 1_000_000_000L

    fun estimate(rawKind: RawKind?, rawPixels: Int, tiffPixels: Int = 0, fullPhotoPixels: Int = 0): Long {
        var bytes = 0.0
        when (rawKind) {
            RawKind.BAYER -> bytes += rawPixels * 2.0
            RawKind.PRO_RAW -> bytes += rawPixels * 2.1
            null -> {}
        }
        bytes += tiffPixels * 6.0
        bytes += fullPhotoPixels * 0.5
        return bytes.toLong()
    }

    fun allows(freeBytes: Long?, needed: Long): Boolean = freeBytes == null || freeBytes - needed >= RESERVE_BYTES

    fun megabytes(bytes: Long) = "%.1f MB".format(Locale.US, bytes / 1_000_000.0)
}

object ResolutionRule {
    const val STANDARD_MAX_PIXELS = 13_000_000
    /** iOS-only (deferred photo delivery); kept so the two rule sets read the same sizes the same way. */
    val DEFERRED_ONLY = PixelSize(5712, 4284)

    fun usable(sizes: List<PixelSize>) = sizes.filter { it != DEFERRED_ONLY }.sortedBy { it.pixels }
    fun standard(sizes: List<PixelSize>): PixelSize? = usable(sizes).let { u -> u.lastOrNull { it.pixels <= STANDARD_MAX_PIXELS } ?: u.firstOrNull() }
    fun full(sizes: List<PixelSize>): PixelSize? {
        val s = standard(sizes) ?: return null
        val l = usable(sizes).lastOrNull() ?: return null
        return if (l.pixels >= 1.5 * s.pixels) l else null
    }
    fun offersFull(sizes: List<PixelSize>) = full(sizes) != null
    fun appliesFull(shot: RawShot) = shot == RawShot.SINGLE || shot == RawShot.REPEAT_SINGLE
    fun size(shot: RawShot, choice: PhotoResolution, sizes: List<PixelSize>): PixelSize? =
        if (choice == PhotoResolution.FULL && appliesFull(shot)) full(sizes) ?: standard(sizes) else standard(sizes)

    fun line(mode: String, choice: PhotoResolution, sizes: List<PixelSize>, `when`: String): String =
        "photo resolution [PHOTO_RESOLUTION] $`when`: mode=$mode choice=${choice.key} standard=${standard(sizes)?.text ?: "none"} " +
            "full=${full(sizes)?.text ?: "not offered"} sizes=${sizes.joinToString(",") { it.text }}"
}

object SavedPhotoLine {
    data class Part(val format: String, val size: PixelSize?, val bytes: Long)

    fun text(name: String?, photo: Part?, raw: Part?, rawKind: RawKind?, rawNote: String? = null): String {
        fun part(p: Part) = "${p.format} ${p.size?.text ?: "?x?"} ${LargeFileGuard.megabytes(p.bytes)}"
        val sb = StringBuilder("photo saved [PHOTO_SAVED] name=${name ?: "-"}")
        sb.append(" photo=").append(photo?.let(::part) ?: "none")
        if (raw != null) {
            sb.append(" raw=${rawKind?.logName ?: "RAW"} ").append(part(raw))
            if (rawNote != null) sb.append(" ($rawNote)")
        } else sb.append(" raw=none")
        return sb.toString()
    }
}
