// File: android/app/src/main/java/com/searchingfool/justscope/PressHold.kt
// Description: The rules behind press and hold (Design/Press-And-Hold.md, the source of truth for the iPhone and
//              Android): HoldTiming (0.5 s, tap or hold or cancelled), the eight holds and their log names, HoldHints
//              (the one-time "Tip: hold …" line, once per hold, kept between launches), HoldResets (what a hold on a
//              tab or a slider sets back: tab → automatic, slider → its default, picture adjustments → the
//              configuration's values), HoldLock (what a hold on the live picture can lock, given manual focus or
//              exposure) and LastPhotoAction (the last-photo menu's actions the browser remote may ask for). Pure JVM
//              code, unit-tested in PressHoldTest; the screen (HoldUi.kt, CameraScreen.kt) and the controller use it.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-hold)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): Hold.PRESETS, the shutter's hold (the preset list; its press never takes a photo)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 J1): Hold.REVIEW_SELECT, the grid's hold (its one-time hint, as the iPhone's reviewSelect)

package com.searchingfool.justscope

/** The holds (Design/Press-And-Hold.md), in the order their one-time hints are offered. Logged as `hold.<logName>`. */
enum class Hold(val logName: String) {
    PICTURE("picture"),
    THUMBNAIL("thumbnail"),
    TAB("tab"),
    SLIDER("slider"),
    ZOOM_1X("zoom_1x"),
    SETTINGS("settings"),
    QUICK_ITEM("quick_item"),
    MORE("more"),
    REVIEW_PHOTO("review_photo"),
    /** Review's grid: a hold on a photo starts choosing several (its hint also names ⋯ → Select photos; J1, build 13). */
    REVIEW_SELECT("review_select"),
    /** The shutter: the preset list (pinned, ready-made, recent configurations; operator 2026-12-26). Never a photo. */
    PRESETS("presets");

    val event get() = "hold.$logName"

    companion object {
        fun byLogName(name: String): Hold? = entries.firstOrNull { it.logName == name }
    }
}

/** Tap or hold: a hold is 0.5 s without moving past the touch slop and with one finger; releasing earlier is a tap. */
object HoldTiming {
    const val HOLD_MS = 500L

    enum class Outcome { PENDING, TAP, HOLD, CANCELLED }

    /**
     * What a press is so far: [pressedMs] since the finger went down, [released] when it is up, [movedPx] the
     * farthest it moved from where it went down, [slopPx] the touch slop, [fingers] the most fingers down at once.
     * Moving or a second finger (a pinch) cancels; 0.5 s held makes a hold even if released in the same instant.
     */
    fun outcome(pressedMs: Long, released: Boolean, movedPx: Float, slopPx: Float, fingers: Int): Outcome = when {
        fingers > 1 || movedPx > slopPx -> Outcome.CANCELLED
        pressedMs >= HOLD_MS -> Outcome.HOLD
        released -> Outcome.TAP
        else -> Outcome.PENDING
    }
}

/** The one-time hints: each hold's "Tip: hold … to …" is shown once, the first time that hold is possible. */
class HoldHints(seen: Set<String>) {
    var seen: Set<String> = seen
        private set

    /** The hint to show now: the first of [available] (the holds possible on screen now) not shown before, or null. */
    fun next(available: Collection<Hold>): Hold? = Hold.entries.firstOrNull { it in available && it.logName !in seen }

    /** Records [h] as shown; false when it had been shown already (then it must not show again). */
    fun markShown(h: Hold): Boolean {
        if (h.logName in seen) return false
        seen = seen + h.logName
        return true
    }

    fun wasShown(h: Hold) = h.logName in seen

    companion object {
        fun encode(seen: Set<String>): String = seen.sorted().joinToString(",")
        /** Unknown names (a hold removed in a later version) are dropped. */
        fun decode(saved: String?): Set<String> =
            saved.orEmpty().split(',').map { it.trim() }.filter { Hold.byLogName(it) != null }.toSet()
    }
}

/** The tabs a hold sets back to automatic (Zoom and Shoot have no hold). */
enum class ResetTab { FOCUS, EXPOSURE, COLOUR }

/** The sliders (and EV) a hold sets back to their default; [tag] is the slider's test tag and the remote's name. */
enum class ResetControl(val tag: String) {
    EV("ev"), ISO("iso"), SHUTTER("shutter"), FOCUS("focus"), TEMP("temp"), TINT("tint"),
    DETAIL("detail"), EDGE("edge"), CONTRAST("contrast"), SHADOWS("shadows"), HIGHLIGHTS("highlights");

    companion object {
        fun byTag(tag: String): ResetControl? = entries.firstOrNull { it.tag == tag }
    }
}

object HoldResets {
    /** The tab a hold resets, by its CameraSettings.TABS name; null for Zoom and Shoot. */
    fun tabFor(tabName: String): ResetTab? = when (tabName) {
        "Focus" -> ResetTab.FOCUS
        "Exposure" -> ResetTab.EXPOSURE
        "Colour" -> ResetTab.COLOUR
        else -> null
    }

    /**
     * [s] with [tab] set back to automatic. Focus: auto focus (continuous; the controller also clears an AF lock and
     * stops the scope focus helper). Exposure: Auto, EV 0, Slowest Any, AE unlocked. Colour: white balance Auto (not
     * locked, not manual) and Haze, Detail, Edge protection, Contrast, Shadows, Highlights at [base]'s values (the
     * configuration in use, else the app's defaults). Everything else stays.
     */
    fun tab(tab: ResetTab, s: CameraSettings, base: CameraSettings): CameraSettings = when (tab) {
        ResetTab.FOCUS -> s.copy(focusMode = FocusMode.AUTO)
        ResetTab.EXPOSURE -> s.copy(exposureMode = ExposureMode.AUTO, evIndex = 0, slowestNs = 0L, aeLocked = false)
        ResetTab.COLOUR -> s.copy(wbLocked = false, wbManual = false, haze = base.haze, detail = base.detail,
            edgeProtection = base.edgeProtection, contrast = base.contrast, shadows = base.shadows, highlights = base.highlights)
    }

    /**
     * [s] with one slider back to its default: EV 0; ISO or shutter → Auto exposure; focus distance → auto focus;
     * Temp or Tint → white balance Auto; an adjustment slider → [base]'s value (the configuration's, else 0).
     */
    fun control(c: ResetControl, s: CameraSettings, base: CameraSettings): CameraSettings = when (c) {
        ResetControl.EV -> s.copy(evIndex = 0)
        ResetControl.ISO, ResetControl.SHUTTER -> s.copy(exposureMode = ExposureMode.AUTO)
        ResetControl.FOCUS -> s.copy(focusMode = FocusMode.AUTO)
        ResetControl.TEMP, ResetControl.TINT -> s.copy(wbManual = false, wbLocked = false)
        ResetControl.DETAIL -> s.copy(detail = base.detail)
        ResetControl.EDGE -> s.copy(edgeProtection = base.edgeProtection)
        ResetControl.CONTRAST -> s.copy(contrast = base.contrast)
        ResetControl.SHADOWS -> s.copy(shadows = base.shadows)
        ResetControl.HIGHLIGHTS -> s.copy(highlights = base.highlights)
    }

    /** The value an adjustment slider goes back to (for the message), or null for the others. */
    fun adjustmentDefault(c: ResetControl, base: CameraSettings): Int? = when (c) {
        ResetControl.DETAIL -> base.detail
        ResetControl.EDGE -> base.edgeProtection
        ResetControl.CONTRAST -> base.contrast
        ResetControl.SHADOWS -> base.shadows
        ResetControl.HIGHLIGHTS -> base.highlights
        else -> null
    }

    /** The setting keys that differ (for the log: names and counts only). */
    fun changedKeys(before: CameraSettings, after: CameraSettings): List<String> {
        val a = before.toMap(); val b = after.toMap()
        return b.keys.filter { a[it] != b[it] }.sorted()
    }
}

/** What a hold on the live picture locks: only the automatic one(s); manual focus or exposure is kept and said so. */
object HoldLock {
    enum class Kept { NONE, MANUAL_FOCUS, MANUAL_EXPOSURE, NO_AE_LOCK, NOTHING_TO_LOCK }

    data class Plan(val focus: Boolean, val exposure: Boolean, val kept: Kept) {
        val tapMode: TapMode? get() = when {
            focus && exposure -> TapMode.FOCUS_EXPOSURE
            focus -> TapMode.FOCUS
            exposure -> TapMode.EXPOSURE
            else -> null
        }
    }

    fun plan(focusManual: Boolean, exposureManual: Boolean, aeLockAvailable: Boolean): Plan {
        val focus = !focusManual
        val exposure = !exposureManual && aeLockAvailable
        val kept = when {
            !focus && !exposure -> Kept.NOTHING_TO_LOCK
            focusManual -> Kept.MANUAL_FOCUS
            exposureManual -> Kept.MANUAL_EXPOSURE
            !aeLockAvailable -> Kept.NO_AE_LOCK
            else -> Kept.NONE
        }
        return Plan(focus, exposure, kept)
    }

    enum class Label { BOTH, AF, AE }

    /** The yellow label on the picture after a hold, by what is locked now; null when nothing is. */
    fun label(holdLock: Boolean, afLocked: Boolean, aeLocked: Boolean): Label? = when {
        !holdLock -> null
        afLocked && aeLocked -> Label.BOTH
        afLocked -> Label.AF
        aeLocked -> Label.AE
        else -> null
    }
}

/** The last-photo menu's actions the phone carries out (Share is a download on the remote, a share sheet on the phone). */
enum class LastPhotoAction { DELETE, FLAG, REJECT }
