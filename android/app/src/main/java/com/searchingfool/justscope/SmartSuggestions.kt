// File: android/app/src/main/java/com/searchingfool/justscope/SmartSuggestions.kt
// Description: Smart suggestions (plan E29, build 13 first rules; Design/Smart-Suggestions.md), the port of the iPhone's
//              DigiScope/SmartSuggestions.swift with the same names, thresholds and timing: the rules that decide when a
//              small one-tap suggestion chip offers a better way to take the picture under adverse conditions. Never acts
//              by itself: the chip only appears, and nothing changes until the person taps its action. Seven kinds:
//                power:            battery <= 20 % unplugged, Battery saver or a hot phone during a heavy mode -> power saver;
//                handheldShake:    hand-held with Lucky, a Stack that will blur, or a slow single shutter -> Burst;
//                lowLightHandheld: dim and hand-held at a shutter slower than one that stays sharp -> ISO Auto at that shutter;
//                lowLightMounted:  dim on a still mount in Single/Burst -> Stack (very dark in Stack 12 -> a 50-frame stack);
//                shimmer:          heat shimmer at high zoom on a still mount -> Lucky (kept for parity; Android feeds no
//                                  shimmer measure, so it never fires there: android/PARITY.md section 0o);
//                backlit:          blown highlights with a dark subject -> Protect highlights (a bracket on a still mount);
//                noTelescope:      Scope mode ~20 s in daylight with no eyepiece circle ever seen -> No scope (NoTelescopeWatch).
//              Evaluated twice a second by CameraController from values it already keeps (no per-frame work). A rule must
//              hold 3 s; at most one chip every 3 minutes, each kind at most every 10 minutes, a dismissed kind stays
//              quiet for the session in that mode; never while shooting, mounting or in the first 5 s, and while very shaky
//              only noTelescope.
//              Pure Kotlin (SmartSuggestionsTest); SuggestionChip.kt draws the chip.
//              Android addition: SuggestionInputs.sensorKnown (false on a phone without a gyroscope: no motion sample is
//              recorded, so neither hand-held nor mounted is decided from the sensors).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, worktree-agent-a13a9803975018289, E29)
// Created: 2026-12-31
// Last Updated: 2027-01-01 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a08f7c27d5a372940): noTelescope kind (No scope action), NoTelescopeWatch (the iPhone's);
//               noTelescope is judged before the very-shaky guard

package com.searchingfool.justscope

import java.util.Locale

/**
 * A kind of suggestion; [key] is the id in the log and the stored "don't suggest again" list (the iPhone's raw value).
 * noTelescope (operator 2027-01-01): Scope mode, daylight, no eyepiece circle in the picture -> No scope.
 */
enum class Suggestion(val key: String) {
    POWER("power"), HANDHELD_SHAKE("handheldShake"), LOW_LIGHT_HANDHELD("lowLightHandheld"),
    LOW_LIGHT_MOUNTED("lowLightMounted"), SHIMMER("shimmer"), BACKLIT("backlit"), NO_TELESCOPE("noTelescope");

    companion object {
        fun of(key: String): Suggestion? = entries.firstOrNull { it.key == key }
    }
}

/** What the chip's one tap does (carried out by the camera phone through its ordinary functions). */
enum class SuggestionAction(val key: String) {
    POWER_SAVER("powerSaver"), BURST("burst"), ISO_AUTO("isoAuto"), STACK("stack"), LONG_STACK("longStack"),
    LUCKY("lucky"), PROTECT_HIGHLIGHTS("protectHighlights"), BRACKET("bracket"), NO_SCOPE("noScope"),
}

/** What the person did with a chip, or why it went without an answer. */
enum class SuggestionAnswer(val key: String) {
    /** Tapped the action. */
    ACCEPT("accept"),
    /** Tapped x ("not now"): this kind stays quiet for the session in this mode. */
    DISMISS("dismiss"),
    /** "Don't suggest this again" from the chip's card. */
    NEVER_AGAIN("neverAgain"),
    /** Went by itself after SmartSuggestions.SHOW_FOR seconds. */
    TIMEOUT("timeout"),
    /** The situation ended. */
    GONE("gone"),
    /** A shot, recording or Repeat started (never during capture). */
    SHOOTING("shooting"),
    /** Mounting, the screen unseen, suggestions switched off, or this kind turned off. */
    EXCLUDED("excluded");

    companion object {
        fun of(key: String): SuggestionAnswer? = entries.firstOrNull { it.key == key }
    }
}

/** What the rules look at, read from values the camera phone already keeps (the iPhone's SuggestionInputs). */
data class SuggestionInputs(
    val mode: ShootMode,
    /** Stack's frames (12 = Stack; 50…300 = a long stack). */
    val stackFrames: Int = 12,
    /** Lucky is available on this phone (offered in the Shoot tab). */
    val luckyOffered: Boolean = true,
    val autoExposure: Boolean = true,
    val isoAuto: Boolean = false,
    /** The photo's shutter, seconds. */
    val exposure: Double = 1.0 / 60,
    /** The camera's own longest shutter; a slower manual shutter is a Long exposure. */
    val deviceMaxExposure: Double = 1.0,
    val iso: Double = 100.0,
    val maxISO: Double = 3000.0,
    /** The brightness reading (E16): average 0…1 and the share of blown samples; null before a reading. */
    val mean: Double? = null,
    val clipped: Double? = null,
    /** Metering is already Protect highlights. */
    val meteringHighlights: Boolean = false,
    val bracketOn: Boolean = false,
    val zoom: Double = 1.0,
    /** Scope mode (E23); false = No scope. */
    val scope: Boolean = true,
    /** The eyepiece ring is found in the picture now. */
    val ringFound: Boolean = false,
    /** This sample: the motion sensor reads still (under the still limit). */
    val sensorStill: Boolean = true,
    /** Android: the motion sensor exists and runs; false = no sample is recorded for the hand-held window. */
    val sensorKnown: Boolean = true,
    /** The shake dot reads shaking (moving or repositioning): no suggestion at all. */
    val veryShaky: Boolean = false,
    /** The picture's speed, photo px/s; null when the picture has too little detail. */
    val pictureSpeed: Double? = null,
    /** The latest picture check's shimmer (tile disagreement), photo px; null when not measurable (always on Android). */
    val shimmer: Double? = null,
    /** The last shutter press (within 10 s) came from a remote, a clicker or the motion trigger: not held. */
    val remotePressRecent: Boolean = false,
    /** Battery percent on battery; null while charging or unknown. */
    val batteryUnplugged: Int? = null,
    /** Android's Battery saver (the iPhone's Low Power Mode). */
    val lowPowerMode: Boolean = false,
    /** Thermal state serious or worse (Android MODERATE and above, VideoFormatRules.thermalStateOf). */
    val hot: Boolean = false,
    val powerSaverOn: Boolean = false,
    val mounting: Boolean = false,
    /** A shot, recording, Repeat, countdown or Steady wait is running. */
    val busy: Boolean = false,
    /** Nobody sees a chip (the camera phone's screen is dark). */
    val unseen: Boolean = false,
    /**
     * No telescope (NoTelescopeWatch.step): seconds the "Scope mode, no eyepiece circle, daylight" conditions have held,
     * 0 when they do not; and the share of the finder's readings over that time that said "no dark surround".
     */
    val noTelescopeFor: Double = 0.0,
    val noTelescopeShare: Double? = null,
)

/** A chip on screen: which kind, its action, when it appeared, and the values its text names. */
data class ShownSuggestion(
    val kind: Suggestion,
    val action: SuggestionAction,
    /** SmartSuggestions.modeKey when it appeared (a dismissal keeps this kind quiet in this mode). */
    val mode: String,
    /** Seconds (any clock the caller uses consistently) when it appeared. */
    val at: Double,
    val zoom: Double,
    val battery: Int?,
    val lowPowerMode: Boolean,
    val hot: Boolean,
    /** lowLightHandheld: the suggested shutter (s) and ISO Auto's ceiling (null = the camera's highest). */
    val shutter: Double?,
    val ceiling: Double?,
    /** The measured values that triggered it, for the log. */
    val detail: String,
)

object SmartSuggestions {
    /** Preferences (file "suggestions"): the master switch and the turned-off kinds. */
    const val ENABLED_KEY = "suggestionsEnabled"
    const val OFF_KEY = "suggestionsTurnedOff"

    // Timing (Design/Smart-Suggestions.md "Rate limits"), seconds.
    /** How often the rules are evaluated. */
    const val TICK = 0.5
    /** A rule must hold this long before its chip appears (E16's 3 s, Tips.HOLD_MS). */
    const val HOLD = 3.0
    /** Hand-held / mounted is judged over this window (E29 section 4). */
    const val WINDOW = 5.0
    /** At most one chip (any kind) this often. */
    const val GAP = 180.0
    /** Each kind at most this often. */
    const val PER_KIND = 600.0
    /** A chip goes by itself after this long. */
    const val SHOW_FOR = 12.0
    /** Nothing in the first seconds after the camera starts. */
    const val START_QUIET = 5.0

    // Thresholds (sources in Design/Smart-Suggestions.md).
    /** Hand-held: sensors not still in at least this share of the window. */
    const val HANDHELD_SHARE = 0.6
    /** Mounted: sensors still in at least this share of the window. */
    const val MOUNTED_SHARE = 0.8
    /** At least this many samples in the window before hand-held or mounted is decided (8 of the 10 at 2 a second). */
    const val MIN_SAMPLES = 8
    /** Dim: auto ISO at or above E16's dark ISO (Tips.DARK_ISO), or this share of the camera's highest ISO. */
    const val DARK_ISO = 1600.0
    const val DARK_ISO_SHARE = 0.8
    /** Dim: a picture darker than E16's dark mean (Tips.DARK_MEAN). */
    const val DARK_MEAN = 0.12
    /** Dim: auto exposure at the live view's slowest shutter (1/15 s) or slower. */
    const val SLOW_SHUTTER = 1.0 / 15
    /** Very dark (a long stack instead of Stack 12): mean under this, or ISO at this share of the highest. */
    const val VERY_DARK_MEAN = 0.06
    const val VERY_DARK_ISO_SHARE = 0.95
    /** Blur per frame at the current shutter: the settling limit (1.5 px) = will blur. */
    const val BLUR_LIMIT = 1.5
    /** The hand-held shutter keeps the measured blur under the still limit (0.5 px) … */
    const val SHARP_BLUR = 0.5
    /** … within these bounds; 1/60 s when the picture can't be measured. */
    const val FASTEST_HANDHELD = 1.0 / 500
    const val SLOWEST_HANDHELD = 1.0 / 30
    const val DEFAULT_HANDHELD = 1.0 / 60
    /** High magnification: zoom at or above this, or the eyepiece ring found in Scope. */
    const val MAGNIFIED_ZOOM = 3.0
    /** Shimmer: median tile disagreement over the window at or above this (photo px). */
    const val SHIMMER_PX = 0.5
    /** Backlit: over E16's blown share (Tips.CLIPPED_SHARE) with the picture's average under this. */
    const val CLIPPED_SHARE = 0.02
    const val BACKLIT_MEAN = 0.35
    /** Low battery: unplugged at or below this percent. */
    const val LOW_BATTERY = 20
    /** Stack frames suggested for a very dark still scene. */
    const val LONG_STACK_FRAMES = 50
    /** A remote, clicker or trigger press this recent means the phone is not held (seconds). */
    const val REMOTE_PRESS_RECENT = 10.0
    /**
     * No telescope (field session 2027-01-01: 64 min in Scope without a telescope, every photo blurred, nothing said):
     * the conditions must hold this long before the rule applies; with the 3 s hold the chip appears after about 20 s.
     */
    const val NO_TELESCOPE_HOLD = 17.0
    /**
     * … at a zoom where a real eyepiece circle is found whole: the largest measured on the scope (radius 0.42 of the
     * height at 1×, 60×) is 0.50 at 1.2× and found; past about 0.55 only an arc is in view, and a circle filling the
     * frame reads "no dark edge" like daylight (EyepieceRingTest).
     */
    const val NO_TELESCOPE_MAX_ZOOM = 1.2
    /**
     * … with at least this share of the finder's readings saying "no dark surround" (EyepieceRing.NoRingKind
     * .saysNoTelescope), from at least this many readings (2 a second).
     */
    const val NO_TELESCOPE_SHARE_NEEDED = 0.8
    const val NO_TELESCOPE_MIN_READINGS = 20

    /** The iPhone's mode raw value, as in the log and the dismissal key. */
    fun modeKey(m: ShootMode): String = when (m) {
        ShootMode.SINGLE -> "single"; ShootMode.BURST -> "burst"; ShootMode.STACK -> "stack"
        ShootMode.LUCKY -> "lucky"; ShootMode.VIDEO -> "video"
    }

    // Derived situations

    fun longExposure(s: SuggestionInputs): Boolean = !s.autoExposure && s.exposure > s.deviceMaxExposure * 1.001

    fun dim(s: SuggestionInputs): Boolean {
        val isoHigh = s.iso >= DARK_ISO || (s.maxISO > 0 && s.iso >= s.maxISO * DARK_ISO_SHARE)
        val autoish = s.autoExposure || s.isoAuto
        return (autoish && isoHigh) || (s.mean ?: 1.0) < DARK_MEAN || (s.autoExposure && s.exposure >= SLOW_SHUTTER * 0.999)
    }

    fun veryDim(s: SuggestionInputs): Boolean =
        (s.mean ?: 1.0) < VERY_DARK_MEAN || (s.maxISO > 0 && s.iso >= s.maxISO * VERY_DARK_ISO_SHARE)

    fun magnified(s: SuggestionInputs): Boolean = s.zoom >= MAGNIFIED_ZOOM - 0.001 || (s.scope && s.ringFound)

    /** Expected blur in one exposure at the current shutter (photo px); null when the picture can't be measured. */
    fun blur(s: SuggestionInputs): Double? = s.pictureSpeed?.let { it * s.exposure }

    /** Will a frame at the current shutter blur? Measured when possible; otherwise a slow shutter or high magnification. */
    fun blurBad(s: SuggestionInputs): Boolean {
        blur(s)?.let { return it >= BLUR_LIMIT }
        return s.exposure >= SLOW_SHUTTER * 0.999 || magnified(s)
    }

    /**
     * The shutter that keeps the measured picture movement under 0.5 px (motion metering, as Night Sight does), rounded
     * to a familiar 1/n, within 1/500…1/30 s; 1/60 s when the picture can't be measured.
     */
    fun handheldShutter(pictureSpeed: Double?): Double {
        val v = pictureSpeed
        if (v == null || v <= 0) return DEFAULT_HANDHELD
        val t = minOf(maxOf(SHARP_BLUR / v, FASTEST_HANDHELD), SLOWEST_HANDHELD)
        val stops = listOf(30.0, 60.0, 125.0, 250.0, 500.0)
        val n = stops.firstOrNull { 1 / it <= t } ?: 500.0
        return 1 / n
    }

    /** Share of samples in the window that read not still; null until MIN_SAMPLES are there. */
    fun notStillShare(samples: List<Pair<Double, Boolean>>): Double? {
        if (samples.size < MIN_SAMPLES) return null
        return samples.count { it.second }.toDouble() / samples.size
    }

    fun handheld(share: Double?, remotePressRecent: Boolean): Boolean {
        if (share == null || remotePressRecent) return false
        return share >= HANDHELD_SHARE
    }

    fun mounted(share: Double?, remotePressRecent: Boolean): Boolean {
        if (remotePressRecent) return true
        if (share == null) return false
        return 1 - share >= MOUNTED_SHARE
    }

    fun median(values: List<Double>): Double? {
        if (values.isEmpty()) return null
        val v = values.sorted()
        return if (v.size % 2 == 1) v[v.size / 2] else (v[v.size / 2 - 1] + v[v.size / 2]) / 2
    }

    fun heavy(s: SuggestionInputs): Boolean =
        s.mode == ShootMode.STACK || s.mode == ShootMode.LUCKY || s.mode == ShootMode.VIDEO || longExposure(s) || s.bracketOn

    /**
     * The suggestion that applies now, most important first (very shaky suppresses all but noTelescope),
     * leaving out the turned-off kinds; null when none. [share] is the not-still share over the window, [shimmer] the
     * window's median shimmer.
     */
    fun applicable(s: SuggestionInputs, share: Double?, shimmer: Double?, off: Set<Suggestion>): Pair<Suggestion, SuggestionAction>? {
        val noTelescope = s.scope && s.noTelescopeFor >= NO_TELESCOPE_HOLD
        // Very shaky suppresses every kind but No telescope: a phone held by hand in Scope mode is what the field session
        // looked like (the shake dot read "shaking" most of the hour), and the fix is the same however it is held.
        if (s.veryShaky) {
            return if (noTelescope && Suggestion.NO_TELESCOPE !in off) Suggestion.NO_TELESCOPE to SuggestionAction.NO_SCOPE else null
        }
        val list = mutableListOf<Pair<Suggestion, SuggestionAction>>()
        val power = !s.powerSaverOn && heavy(s) && ((s.batteryUnplugged ?: 100) <= LOW_BATTERY || s.lowPowerMode || s.hot)
        if (power) list += Suggestion.POWER to SuggestionAction.POWER_SAVER
        // No telescope next after power.
        if (noTelescope) list += Suggestion.NO_TELESCOPE to SuggestionAction.NO_SCOPE
        val held = handheld(share, s.remotePressRecent)
        val still = mounted(share, s.remotePressRecent)
        val photo = s.mode != ShootMode.VIDEO
        val singleOrBurst = s.mode == ShootMode.SINGLE || s.mode == ShootMode.BURST
        if (held && photo) {
            val slowSingle = s.mode == ShootMode.SINGLE && (s.exposure >= SLOW_SHUTTER * 0.999 || longExposure(s)) && blurBad(s)
            if (s.mode == ShootMode.LUCKY || (s.mode == ShootMode.STACK && (blurBad(s) || magnified(s))) || slowSingle) {
                list += Suggestion.HANDHELD_SHAKE to SuggestionAction.BURST
            }
        }
        if (held && dim(s) && !s.isoAuto && singleOrBurst && s.exposure > handheldShutter(s.pictureSpeed) * 1.01) {
            list += Suggestion.LOW_LIGHT_HANDHELD to SuggestionAction.ISO_AUTO
        }
        if (still && !longExposure(s)) {
            if (dim(s) && singleOrBurst) {
                list += Suggestion.LOW_LIGHT_MOUNTED to SuggestionAction.STACK
            } else if (veryDim(s) && s.mode == ShootMode.STACK && s.stackFrames <= 12) {
                list += Suggestion.LOW_LIGHT_MOUNTED to SuggestionAction.LONG_STACK
            }
        }
        if (still && magnified(s) && (shimmer ?: 0.0) >= SHIMMER_PX && s.luckyOffered && !dim(s) &&
            (singleOrBurst || s.mode == ShootMode.STACK)) {
            list += Suggestion.SHIMMER to SuggestionAction.LUCKY
        }
        if (s.autoExposure && !s.meteringHighlights && !s.bracketOn && (s.clipped ?: 0.0) > CLIPPED_SHARE &&
            (s.mean ?: 1.0) < BACKLIT_MEAN && (singleOrBurst || s.mode == ShootMode.STACK)) {
            list += Suggestion.BACKLIT to (if (still && s.mode == ShootMode.SINGLE) SuggestionAction.BRACKET else SuggestionAction.PROTECT_HIGHLIGHTS)
        }
        return list.firstOrNull { it.first !in off }
    }

    /** The measured values behind a decision, for the always-on log (no personal data); the iPhone's wording. */
    fun detail(s: SuggestionInputs, share: Double?, shimmer: Double?): String {
        fun f(v: Double?, fmt: String) = v?.let { String.format(Locale.US, fmt, it) } ?: "n/a"
        val shutter = if (s.exposure >= 1) String.format(Locale.US, "%.1f s", s.exposure)
            else String.format(Locale.US, "1/%.0f s", 1 / maxOf(s.exposure, 1e-6))
        val mode = modeKey(s.mode)
        return "mode $mode${if (s.mode == ShootMode.STACK) " ${s.stackFrames}" else ""}, " +
            "hand-held ${share?.let { String.format(Locale.US, "%.0f %%", it * 100) } ?: "n/a"} not still of ${WINDOW.toInt()} s" +
            "${if (s.remotePressRecent) " (remote press)" else ""}, " +
            "shutter $shutter ${if (s.autoExposure) "auto" else if (s.isoAuto) "manual, ISO Auto" else "manual"}, " +
            "ISO ${s.iso.toInt()} of ${s.maxISO.toInt()}, mean ${f(s.mean, "%.3f")}, clipped ${f(s.clipped, "%.3f")}, " +
            "zoom ${String.format(Locale.US, "%.1f", s.zoom)}x${if (s.ringFound) " ring" else ""}, " +
            "picture ${f(s.pictureSpeed, "%.0f")} px/s blur ${f(blur(s), "%.2f")} px, shimmer ${f(shimmer, "%.2f")} px, " +
            "battery ${s.batteryUnplugged?.let { "$it %" } ?: "charging"}, lowPower ${if (s.lowPowerMode) "yes" else "no"}, " +
            "hot ${if (s.hot) "yes" else "no"}, saver ${if (s.powerSaverOn) "on" else "off"}, " +
            "metering ${if (s.meteringHighlights) "highlights" else "other"}, bracket ${if (s.bracketOn) "on" else "off"}" +
            (if (s.scope) String.format(Locale.US, ", no telescope %.0f s", s.noTelescopeFor) +
                " (finder ${s.noTelescopeShare?.let { String.format(Locale.US, "%.0f %%", it * 100) } ?: "n/a"} no dark surround)" else "")
    }

    /** The turned-off kinds from their stored form ("backlit,power"); unknown names are dropped. */
    fun off(stored: String): Set<Suggestion> = stored.split(',').mapNotNull { Suggestion.of(it) }.toSet()

    fun stored(off: Set<Suggestion>): String = off.map { it.key }.sorted().joinToString(",")

    /** A suggested shutter as shown ("1/60 s"). */
    fun shutterText(t: Double): String = String.format(Locale.US, "1/%.0f s", 1 / maxOf(t, 1e-6))

    /** A zoom as the chip names it ("4×", "2.5×"). */
    fun zoomText(z: Double): String =
        if (kotlin.math.abs(z - Math.round(z)) < 0.05) "${Math.round(z)}×" else String.format(Locale.US, "%.1f×", z)

    /**
     * Which reason text a chip shows (SuggestionChip.kt maps each to its string resource [ChipText.res]): the power
     * chip names the low battery first, then the heat, then the battery saver; handheldShake says Lucky's own line in
     * Lucky; lowLightMounted and backlit by their action.
     */
    fun chipText(chip: ShownSuggestion): ChipText = when (chip.kind) {
        Suggestion.POWER -> when {
            chip.battery != null && chip.battery <= LOW_BATTERY -> ChipText.POWER_BATTERY
            chip.hot -> ChipText.POWER_HOT
            else -> ChipText.POWER_LOW
        }
        Suggestion.HANDHELD_SHAKE -> if (chip.mode == modeKey(ShootMode.LUCKY)) ChipText.SHAKE_LUCKY else ChipText.SHAKE_OTHER
        Suggestion.LOW_LIGHT_HANDHELD -> ChipText.LOW_HANDHELD
        Suggestion.LOW_LIGHT_MOUNTED -> if (chip.action == SuggestionAction.LONG_STACK) ChipText.LOW_MOUNTED_LONG else ChipText.LOW_MOUNTED_STACK
        Suggestion.SHIMMER -> ChipText.SHIMMER
        Suggestion.BACKLIT -> if (chip.action == SuggestionAction.BRACKET) ChipText.BACKLIT_BRACKET else ChipText.BACKLIT_PROTECT
        Suggestion.NO_TELESCOPE -> ChipText.NO_TELESCOPE
    }

    /** The real value a reason text names (battery %, suggested shutter, zoom), or null. */
    fun chipArg(chip: ShownSuggestion): Any? = when (chipText(chip)) {
        ChipText.POWER_BATTERY -> chip.battery
        ChipText.LOW_HANDHELD -> shutterText(chip.shutter ?: DEFAULT_HANDHELD)
        ChipText.SHIMMER -> zoomText(chip.zoom)
        else -> null
    }

    /** The action button's string resource name. */
    fun actionRes(a: SuggestionAction): String = when (a) {
        SuggestionAction.POWER_SAVER -> "suggest_action_power_saver"
        SuggestionAction.BURST -> "suggest_action_burst"
        SuggestionAction.ISO_AUTO -> "suggest_action_iso_auto"
        SuggestionAction.STACK -> "suggest_action_stack"
        SuggestionAction.LONG_STACK -> "suggest_action_long_stack"
        SuggestionAction.LUCKY -> "suggest_action_lucky"
        SuggestionAction.PROTECT_HIGHLIGHTS -> "suggest_action_protect"
        SuggestionAction.BRACKET -> "suggest_action_bracket"
        SuggestionAction.NO_SCOPE -> "suggest_action_no_scope"
    }

    /** The card's one more sentence, string resource name. */
    fun whyRes(k: Suggestion): String = when (k) {
        Suggestion.POWER -> "suggest_why_power"
        Suggestion.HANDHELD_SHAKE -> "suggest_why_handheld_shake"
        Suggestion.LOW_LIGHT_HANDHELD -> "suggest_why_low_light_handheld"
        Suggestion.LOW_LIGHT_MOUNTED -> "suggest_why_low_light_mounted"
        Suggestion.SHIMMER -> "suggest_why_shimmer"
        Suggestion.BACKLIT -> "suggest_why_backlit"
        Suggestion.NO_TELESCOPE -> "suggest_why_no_telescope"
    }

    /** The reason texts each kind can show. */
    fun texts(k: Suggestion): List<ChipText> = ChipText.entries.filter { it.kind == k }

    /**
     * The device test's fixed measurements for [kind] (debug launch extra diagFakeSuggestion, the iPhone's
     * -diagFakeSuggestion): the real engine is fed these instead of the live values, so it still holds 3 s, logs the
     * values and is rate limited. Busy, mounting and unseen stay the live ones.
     */
    fun fakeInputs(kind: Suggestion, live: SuggestionInputs): SuggestionInputs {
        val base = SuggestionInputs(mode = ShootMode.SINGLE, busy = live.busy, mounting = live.mounting, unseen = live.unseen,
            maxISO = 3200.0, mean = 0.4, clipped = 0.0, deviceMaxExposure = live.deviceMaxExposure)
        return when (kind) {
            Suggestion.POWER -> base.copy(mode = ShootMode.STACK, batteryUnplugged = 15)
            Suggestion.HANDHELD_SHAKE -> base.copy(mode = ShootMode.LUCKY, sensorStill = false)
            Suggestion.LOW_LIGHT_HANDHELD -> base.copy(sensorStill = false, iso = 3200.0, exposure = 1.0 / 30, mean = 0.08, pictureSpeed = 100.0)
            Suggestion.LOW_LIGHT_MOUNTED -> base.copy(iso = 2000.0, exposure = 1.0 / 30, mean = 0.08)
            Suggestion.SHIMMER -> base.copy(zoom = 4.0, shimmer = 0.8)
            Suggestion.BACKLIT -> base.copy(mean = 0.3, clipped = 0.05)
            Suggestion.NO_TELESCOPE -> base.copy(scope = true, zoom = 1.0, noTelescopeFor = 30.0, noTelescopeShare = 1.0)
        }
    }
}

/**
 * How long Scope mode has looked like "no telescope" (operator 2027-01-01; SmartSuggestions.NO_TELESCOPE_*; the iPhone's
 * NoTelescopeWatch), stepped with the rules twice a second from values the app already has: the mode, the published
 * eyepiece ring (seen or kept), the zoom, the statistics' mean brightness and the ring finder's latest typed reason.
 * Counting needs, all the time: Scope mode; no ring seen or kept since Scope was entered (a ring seen once means a
 * telescope, and the count stops for the rest of that stay in Scope); zoom at most NO_TELESCOPE_MAX_ZOOM (a real circle
 * would be in view); the picture brighter than SmartSuggestions.DARK_MEAN (a night sky never counts). Over the time
 * counted, at least NO_TELESCOPE_SHARE_NEEDED of the finder's readings must say "no dark surround" (daylight reasons
 * only; "only N° of the circle's edge seen" is a telescope zoomed in and counts against). Pure; SmartSuggestionsTest has
 * its truth table. Not thread-safe: CameraController steps it on the main thread.
 */
class NoTelescopeWatch {
    companion object {
        /** The ring input means "the finder found a circle in this many of its last 10 readings" (the caller counts). */
        const val RING_HITS_NEEDED = 3
    }
    var inScope = false
        private set
    var ringSeenInScope = false
        private set
    /** When the conditions last started to hold; null when they do not. */
    var since: Double? = null
        private set
    private val readings = ArrayList<Boolean>()
    /** Why it is not counting now ("" when counting), for the log when it changes. */
    var why = "not in Scope"
        private set

    data class Reading(val seconds: Double, val share: Double?)

    /** [finderSaysNoTelescope]: the finder's latest reading (null = none fresh: the ring search is off or was skipped). */
    fun step(now: Double, scope: Boolean, ringFound: Boolean, zoom: Double, mean: Double?, finderSaysNoTelescope: Boolean?): Reading {
        if (scope && !inScope) ringSeenInScope = false
        inScope = scope
        if (scope && ringFound) ringSeenInScope = true
        val reason = when {
            !scope -> "not in Scope"
            ringSeenInScope -> "an eyepiece circle was seen in this stay in Scope"
            zoom > SmartSuggestions.NO_TELESCOPE_MAX_ZOOM + 1e-6 ->
                String.format(Locale.US, "zoom over %.1f×", SmartSuggestions.NO_TELESCOPE_MAX_ZOOM)
            mean != null && mean > SmartSuggestions.DARK_MEAN -> ""
            mean == null -> "no brightness reading"
            else -> String.format(Locale.US, "dark (mean at most %.2f)", SmartSuggestions.DARK_MEAN)
        }
        why = reason
        if (reason.isNotEmpty()) {
            since = null
            readings.clear()
            return Reading(0.0, null)
        }
        val start = since ?: now.also { since = it }
        if (finderSaysNoTelescope != null) {
            readings += finderSaysNoTelescope
            // The last 20 s (2 readings a second), so an hour in Scope keeps a small window.
            if (readings.size > 40) readings.subList(0, readings.size - 40).clear()
        }
        if (readings.size < SmartSuggestions.NO_TELESCOPE_MIN_READINGS) {
            return Reading(0.0, if (readings.isEmpty()) null else share())
        }
        val s = share()
        return Reading(if (s >= SmartSuggestions.NO_TELESCOPE_SHARE_NEEDED) now - start else 0.0, s)
    }

    private fun share(): Double = if (readings.isEmpty()) 0.0 else readings.count { it }.toDouble() / readings.size
}

/** A chip's reason text: its kind and string resource name (values/strings_suggestions.xml). */
enum class ChipText(val kind: Suggestion, val res: String) {
    POWER_BATTERY(Suggestion.POWER, "suggest_power_battery"),
    POWER_HOT(Suggestion.POWER, "suggest_power_hot"),
    POWER_LOW(Suggestion.POWER, "suggest_power_low"),
    SHAKE_LUCKY(Suggestion.HANDHELD_SHAKE, "suggest_shake_lucky"),
    SHAKE_OTHER(Suggestion.HANDHELD_SHAKE, "suggest_shake_other"),
    LOW_HANDHELD(Suggestion.LOW_LIGHT_HANDHELD, "suggest_low_handheld"),
    LOW_MOUNTED_STACK(Suggestion.LOW_LIGHT_MOUNTED, "suggest_low_mounted_stack"),
    LOW_MOUNTED_LONG(Suggestion.LOW_LIGHT_MOUNTED, "suggest_low_mounted_long"),
    SHIMMER(Suggestion.SHIMMER, "suggest_shimmer"),
    BACKLIT_PROTECT(Suggestion.BACKLIT, "suggest_backlit_protect"),
    BACKLIT_BRACKET(Suggestion.BACKLIT, "suggest_backlit_bracket"),
    NO_TELESCOPE(Suggestion.NO_TELESCOPE, "suggest_no_telescope"),
}

/** What one step or answer of the engine reports, for the caller to log and show. */
sealed class SuggestionEvent {
    data class Shown(val chip: ShownSuggestion) : SuggestionEvent()
    data class Ended(val chip: ShownSuggestion, val answer: SuggestionAnswer, val after: Double) : SuggestionEvent()
    /** A rule held but no chip appeared, and why (logged once per kind and reason per session). */
    data class Suppressed(val kind: Suggestion?, val reason: String, val detail: String) : SuggestionEvent()
}

/**
 * The rules' memory between evaluations: the motion window, the hold, the chip on screen and the rate limits. Driven by
 * [step] twice a second and by [answer] when the person taps; returns events for the caller to log. Not thread-safe:
 * CameraController uses it on the main thread only.
 */
class SuggestionEngine {
    private val motion = ArrayList<Pair<Double, Boolean>>()
    private val shimmers = ArrayList<Pair<Double, Double>>()
    var candidate: Pair<Suggestion, SuggestionAction>? = null
        private set
    var since: Double? = null
        private set
    var shown: ShownSuggestion? = null
        private set
    var lastShownAt: Double? = null
        private set
    private val lastByKind = HashMap<Suggestion, Double>()
    /** "kind|mode" pairs dismissed this session. */
    private val quiet = HashSet<String>()
    private val suppressedLogged = HashSet<String>()
    /** When the camera (re)started; nothing for START_QUIET seconds after. */
    var startedAt: Double? = null

    /** One evaluation. [enabled] is the master switch, [off] the turned-off kinds. */
    fun step(now: Double, s: SuggestionInputs, enabled: Boolean, off: Set<Suggestion>): List<SuggestionEvent> {
        val w = SmartSuggestions.WINDOW
        if (s.sensorKnown) motion += now to !s.sensorStill
        motion.removeAll { now - it.first > w }
        s.shimmer?.let { shimmers += now to it }
        shimmers.removeAll { now - it.first > w }
        val share = SmartSuggestions.notStillShare(motion)
        val shimmer = SmartSuggestions.median(shimmers.map { it.second })
        val events = mutableListOf<SuggestionEvent>()

        // A chip on screen goes when a shot starts, the screen can't be seen, the switch is off, it times out, or its
        // situation ends.
        shown?.let { current ->
            val end = when {
                s.busy -> SuggestionAnswer.SHOOTING
                s.mounting || s.unseen || !enabled || current.kind in off -> SuggestionAnswer.EXCLUDED
                now - current.at >= SmartSuggestions.SHOW_FOR -> SuggestionAnswer.TIMEOUT
                SmartSuggestions.applicable(s, share, shimmer, off)?.first != current.kind -> SuggestionAnswer.GONE
                else -> null
            }
            if (end == null) return events
            events += SuggestionEvent.Ended(current, end, now - current.at)
            shown = null
            candidate = null
            since = null
        }

        val starting = startedAt?.let { now - it < SmartSuggestions.START_QUIET } ?: false
        val applies = if (enabled && !s.mounting && !s.busy && !s.unseen && !starting)
            SmartSuggestions.applicable(s, share, shimmer, off) else null
        if (applies == null) {
            candidate = null
            since = null
            if (enabled && s.veryShaky && !s.mounting && !s.busy) {
                // Which rule would apply without the shaking is not worked out: a shaking phone suggests nothing.
                logOnce(events, null, "veryShaky", SmartSuggestions.detail(s, share, shimmer))
            }
            return events
        }
        val sinceNow = since
        if (candidate != applies || sinceNow == null) {
            candidate = applies
            since = now
            return events
        }
        if (now - sinceNow < SmartSuggestions.HOLD - 1e-9) return events
        val key = "${applies.first.key}|${SmartSuggestions.modeKey(s.mode)}"
        val detail = SmartSuggestions.detail(s, share, shimmer)
        if (key in quiet) {
            logOnce(events, applies.first, "dismissedThisSession", detail)
            return events
        }
        lastByKind[applies.first]?.let { last ->
            if (now - last < SmartSuggestions.PER_KIND) {
                logOnce(events, applies.first, "sameKindWithin10min", detail)
                return events
            }
        }
        lastShownAt?.let { last ->
            if (now - last < SmartSuggestions.GAP) {
                logOnce(events, applies.first, "anotherWithin3min", detail)
                return events
            }
        }
        val chip = ShownSuggestion(kind = applies.first, action = applies.second, mode = SmartSuggestions.modeKey(s.mode), at = now,
            zoom = s.zoom, battery = s.batteryUnplugged, lowPowerMode = s.lowPowerMode, hot = s.hot,
            shutter = if (applies.second == SuggestionAction.ISO_AUTO) SmartSuggestions.handheldShutter(s.pictureSpeed) else null,
            ceiling = null, detail = detail)
        shown = chip
        lastShownAt = now
        lastByKind[applies.first] = now
        events += SuggestionEvent.Shown(chip)
        return events
    }

    /**
     * The person answered the chip on screen (accept, dismiss or neverAgain). Returns the ended event, or null when no
     * chip of that kind is showing (a late tap).
     */
    fun answer(a: SuggestionAnswer, kind: Suggestion, now: Double): SuggestionEvent.Ended? {
        val current = shown ?: return null
        if (current.kind != kind) return null
        if (a == SuggestionAnswer.DISMISS) quiet += "${current.kind.key}|${current.mode}"
        shown = null
        candidate = null
        since = null
        return SuggestionEvent.Ended(current, a, now - current.at)
    }

    /** A forced chip: shown at once, still logged and rate-limited after. */
    fun force(chip: ShownSuggestion): SuggestionEvent.Shown {
        shown = chip
        lastShownAt = chip.at
        lastByKind[chip.kind] = chip.at
        return SuggestionEvent.Shown(chip)
    }

    private fun logOnce(events: MutableList<SuggestionEvent>, kind: Suggestion?, reason: String, detail: String) {
        val key = "${kind?.key ?: "any"}|$reason"
        if (!suppressedLogged.add(key)) return
        events += SuggestionEvent.Suppressed(kind, reason, detail)
    }
}
