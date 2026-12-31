// File: android/app/src/main/java/com/searchingfool/justscope/Setups.kt
// Description: Framings and configurations (Setups), as on the iPhone (Setups.swift):
//              - a configuration is a named copy of every camera setting except per-phone choices (grid, exposure
//                warnings, loupe and its position, full screen, the open tab and Colour view);
//              - a framing is a physical setup: a name, five details (field names renameable, by default Scope,
//                Eyepiece, Magnification, Adapter, Notes) and the configuration it uses;
//              - "in use" remembers the framing and configuration loaded; "changed" lists what differs since;
//              - "Action" is added once as a ready-made configuration for moving subjects (Burst 15 keep 3,
//                continuous AF, tap sets focus only, timer off) and never replaces or re-adds a user's;
//              - "Record setup in photos" (on by default) writes a caption into each photo.
//              SetupsModel is pure (unit-tested); SetupsStore keeps it in a JSON file. Names the user typed never
//              go into the diagnostics log.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-pixel)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, czech-code):
//              ready-made configurations carry a stable id (ReadyMade) and are shown under their name in the chosen
//              language; the stored English name stays the key; one-time migration tags existing ones (logged)
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): presetList, the shutter hold's presets
// Last Updated: 2026-12-29 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               scopemodeandroid): Scope / No scope (plan E23): each configuration records its mode ("cameraMode") and each
//               framing remembers one (Q1); the one-time migration marks everything saved before as Scope (logged with
//               counts); the quick choice and the shutter hold list only the current mode's; the scenes per mode
//               (Scope: Birds and wildlife, Landscape, Action shown as Birds in flight; No scope: Night, Action,
//               Landscape, Portrait, Close-up, Backlit, Meteors, Aurora; a scene's lens as "lensChoice"), offered once
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/scopefocusinfinity): every Scope ready-made is focus at infinity + tap = exposure (ScopeFocusRule);
//               a Scope save records "focusChosen" only when the focus is not at infinity (never "changed"); the one-time
//               migration "scopeFocus": 1 (logged with counts)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/aspectratio): a configuration stores photos' aspect ratio only when not 4:3; none loads 4:3; the
//               changes list gets "aspectRatio" when the current ratio differs
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               J4): each configuration's "mount" (never "changed", never in the settings), the current mount, its
//               migration ("mounts": 1), the hold list's current mount first (Mount.kt)
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build13 meterbracket): the zebra level is per phone (never in a configuration); metering and bracketing are
//               camera settings, so they are in configurations
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a816bb968860087ff, E3/E14 Android): Merge bracket and the focus bracket are stored in a
//               configuration only when on (older saves compare equal); a configuration without them loads them off, and
//               the changes list compares them even when the configuration has none
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               worktree-agent-a81a86168092629cb): a configuration stores macro and focusRange only when on / not full
//               (J16/J17); none loads Macro off and Full; the changes list gets them when the current value differs
// Last Updated: 2026-12-31 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 Android hold): the aspect ratio is stored only when not the configuration's mode default
//               (Scope Auto, No scope 4:3); none loads that default (a Scope configuration saved at 4:3 before Auto
//               existed now loads Auto, as the spec intends)

package com.searchingfool.justscope

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/**
 * The app's ready-made configurations (operator 2026-12-25: a person who chooses Czech sees everything in Czech). Each
 * is stored under its English name, which stays the key everywhere (framing links, in use, pins, recent, remote
 * commands, the photo's settings record); what is shown is its name in the viewing language. Same ids as the iPhone
 * (NamedConfiguration.readyMade). A ready-made entry the user renames loses its id and keeps the user's name.
 */
object ReadyMade {
    /** id → stored (English) name. */
    val STORED: Map<String, String> = linkedMapOf("action" to "Action", "moon" to "Moon", "planets" to "Planets",
        "stars" to "Stars", "nightScene" to "Night scene", "meteors" to "Meteors", "aurora" to "Aurora",
        // E23 Scope scenes.
        "birds" to "Birds and wildlife", "landscape" to "Landscape",
        // E23 No scope scenes: their own stored names (the keys must differ from the Scope ones), shown without the suffix.
        "nsNight" to "Night (no scope)", "nsAction" to "Action (no scope)", "nsLandscape" to "Landscape (no scope)",
        "nsPortrait" to "Portrait", "nsMacro" to "Close-up", "nsBacklit" to "Backlit",
        "nsMeteors" to "Meteors (no scope)", "nsAurora" to "Aurora (no scope)")

    /** The ids a list saved before 2026-12-25 may be tagged with by name (iOS ReadyMade.taggedByName). */
    val TAGGED_BY_NAME = setOf("action", "moon", "planets", "stars", "nightScene", "meteors", "aurora")

    /** The E23 scenes (offered once, by SetupsModel.scenesAdded), Scope ones then No scope ones; ids and stored names
     *  as iOS (Design/Scope-Modes.md section 3). */
    val SCOPE_SCENE_IDS = listOf("birds", "landscape")
    val NO_SCOPE_SCENE_IDS = listOf("nsNight", "nsAction", "nsLandscape", "nsPortrait", "nsMacro", "nsBacklit", "nsMeteors", "nsAurora")

    /** The id of a ready-made stored name (exact, case-sensitive), or null. */
    fun idOf(storedName: String): String? = STORED.entries.firstOrNull { it.value == storedName }?.key

    fun res(id: String): Int? = when (id) {
        "action" -> R.string.ready_made_action
        "moon" -> R.string.ready_made_moon
        "planets" -> R.string.ready_made_planets
        "stars" -> R.string.ready_made_stars
        "nightScene" -> R.string.ready_made_night_scene
        "meteors" -> R.string.ready_made_meteors
        "aurora" -> R.string.ready_made_aurora
        "birds" -> R.string.ready_made_birds
        "landscape", "nsLandscape" -> R.string.ready_made_landscape
        "nsNight" -> R.string.ready_made_night
        "nsAction" -> R.string.ready_made_ns_action
        "nsPortrait" -> R.string.ready_made_portrait
        "nsMacro" -> R.string.ready_made_macro
        "nsBacklit" -> R.string.ready_made_backlit
        "nsMeteors" -> R.string.ready_made_meteors
        "nsAurora" -> R.string.ready_made_aurora
        else -> null
    }

    /** The shown name of an id in [context]'s language (the stored name for an unknown id). */
    fun label(context: Context): (String) -> String = { id -> res(id)?.let { context.getString(it) } ?: STORED[id] ?: id }

    /** The shown names of an id in every language the app has (English, Czech): names a user's configuration may not take. */
    fun allLabels(context: Context): (String) -> List<String> = { id ->
        AppLanguage.SUPPORTED.map { lang ->
            val conf = android.content.res.Configuration(context.resources.configuration).apply { setLocale(java.util.Locale(lang)) }
            label(context.createConfigurationContext(conf))(id)
        }.distinct()
    }
}

/** [mode]: the mode the framing belongs to (Q1: choosing it switches to that mode); Scope for framings saved before E23. */
data class Framing(val name: String, val details: List<String>, val config: String, val mode: CameraMode = CameraMode.SCOPE)

data class SetupsModel(
    val configs: Map<String, Map<String, Any>> = emptyMap(),
    val framings: List<Framing> = emptyList(),
    val fieldNames: List<String> = DEFAULT_FIELDS,
    val framingInUse: String? = null,
    val configInUse: String? = null,
    val recordInPhotos: Boolean = true,
    val actionAdded: Boolean = false,
    /** "Record location and direction": off unless turned on (it needs location permission). */
    val recordLocation: Boolean = false,
    /** The night configurations (Moon, Planets, Stars, Night scene) have been offered (once per install). */
    val nightAdded: Boolean = false,
    /** The Settings button's quick choice (QuickSettings.kt): configurations pinned there, in pin order. */
    val pinned: List<String> = emptyList(),
    /** Most recently loaded configurations, newest first (QuickSettings.RECENT_KEPT at most). */
    val recent: List<String> = emptyList(),
    /** Ready-made configurations: stored name → ReadyMade id. Shown in the viewing language; a renamed one drops out. */
    val readyMade: Map<String, String> = emptyMap(),
    /** The one-time migration that gave existing ready-made entries their id has run (2026-12-25). */
    val readyMadeIds: Boolean = false,
    /** Meteors and Aurora (build 12, plan E10) have been offered: their own flag, so a phone that already had the
     *  night ones gets them too. */
    val skyAdded: Boolean = false,
    /** E23: the one-time migration that marked every configuration and framing saved before it as Scope has run. */
    val modesTagged: Boolean = false,
    /** E23: the scenes per mode (ReadyMade.SCOPE_SCENE_IDS, NO_SCOPE_SCENE_IDS) have been offered (once per install). */
    val scenesAdded: Boolean = false,
    /** Scope focus at infinity: the one-time migration (ScopeFocusRule.migrate, file key "scopeFocus": 1) has run. */
    val scopeFocusMigrated: Boolean = false,
    /** J4: the current mount (Mount key), set when a configuration loads; null = the mode's default. A Scope / No scope
     *  switch leaves it as it is (MountRules.current reads a mount of the other mode as the mode's default). */
    val mount: String? = null,
    /** J4: the one-time migration that wrote every configuration's mount has run (file key "mounts": 1). */
    val mountsTagged: Boolean = false,
) {
    /** J4: a configuration's mount (its "mount", else from its ready-made id or its mode). */
    fun mountOf(name: String): Mount = MountRules.effective(configs[name]?.get(Mount.KEY), modeOf(name), readyMade[name])

    /** J4: the current mount in [mode]. */
    fun currentMount(mode: CameraMode): Mount = MountRules.current(mount, mode)

    /** J4: the one-time migration; null when it has run, otherwise the model and the counts. */
    fun withMounts(): Pair<SetupsModel, MountRules.Counts>? {
        if (mountsTagged) return null
        val names = configs.keys.toList()
        val (mounts, counts) = MountRules.migrated(names.map { MountRules.Entry(configs[it]?.get(Mount.KEY), modeOf(it), readyMade[it]) })
        val next = LinkedHashMap<String, Map<String, Any>>()
        names.forEachIndexed { i, n -> next[n] = configs.getValue(n) + (Mount.KEY to mounts[i].key) }
        return Pair(copy(configs = next, mountsTagged = true), counts)
    }

    /** J4: the editor's choice; null when the configuration is missing or [m] is not a mount of its mode. The configuration
     *  in use passes its new mount to the current one. */
    fun withConfigMount(name: String, m: Mount): SetupsModel? {
        val c = configs[name] ?: return null
        if (m.mode != modeOf(name)) return null
        return copy(configs = configs + (name to (c + (Mount.KEY to m.key))), mount = if (configInUse == name) m.key else mount)
    }

    /** The mode a configuration belongs to (its "cameraMode"; Scope when missing or unknown). */
    fun modeOf(name: String): CameraMode = CameraMode.of(configs[name]?.get(CameraMode.SETTINGS_KEY))

    /** The configurations of [mode], in the library's order. */
    fun configsOf(mode: CameraMode): List<String> = configs.keys.filter { modeOf(it) == mode }

    /** The quick choice as the Settings button shows it in [mode] (five at most, that mode's configurations only). */
    fun quickList(mode: CameraMode): List<QuickSettings.Item> = QuickSettings.list(pinned, recent, configsOf(mode))

    /** The shutter hold's preset list in [mode] (QuickSettings.presets: pinned, ready-made, recent; ten at most; that mode's only). */
    fun presetList(mode: CameraMode): List<QuickSettings.Preset> {
        // J4: the current mount's presets first.
        val names = configsOf(mode)
        return MountRules.presets(pinned, recent, names, readyMade, names.associateWith { mountOf(it) }, currentMount(mode))
    }

    /**
     * The one-time E23 migration (design section 5): every configuration without a mode gets "cameraMode": "scope"
     * (framings are Scope already: Framing.mode defaults to it). Null when it has run; otherwise the model and the
     * counts (configurations marked, framings, configurations that had a mode already).
     */
    fun withModes(): Pair<SetupsModel, Map<String, Int>>? {
        if (modesTagged) return null
        var marked = 0
        val next = configs.mapValues { (_, c) ->
            if (c.containsKey(CameraMode.SETTINGS_KEY)) c else { marked++; c + (CameraMode.SETTINGS_KEY to CameraMode.SCOPE.key) }
        }
        return Pair(copy(configs = LinkedHashMap(next), framings = framings.map { it.copy(mode = CameraMode.SCOPE) }, modesTagged = true),
            mapOf("configsMarked" to marked, "framings" to framings.size, "configsWithMode" to configs.size - marked))
    }

    /**
     * The E23 scenes, offered once with the night ones' rules: each whose name is free is added (never over a user's
     * name, any letter case); deleting or renaming one keeps it gone. [lenses]: this phone's No scope lens buttons (a
     * scene's lens is set as its zoom ratio; a phone without that lens gets 1x). Returns the model and per scene whether
     * it was added.
     */
    fun withScenesOnce(base: CameraSettings, lenses: List<LensButton>, evStep: Float = 1f / 6): Pair<SetupsModel, List<Pair<String, Boolean>>> {
        if (scenesAdded) return Pair(this, emptyList())
        var next = configs
        var ids = readyMade
        val outcome = sceneConfigs(base, lenses, evStep).map { (name, c0) ->
            val c = ScopeFocusRule.readyMadeAtInfinity(c0)
            val taken = next.keys.any { it.equals(name, ignoreCase = true) }
            if (!taken) { next = next + (name to c); ReadyMade.idOf(name)?.let { ids = ids + (name to it) } }
            name to !taken
        }
        return Pair(copy(configs = next, scenesAdded = true, readyMade = ids), outcome)
    }

    /** What a configuration is shown as: a ready-made one in the viewing language ([label]: id → name), others as stored. */
    fun shownName(name: String, label: (String) -> String): String = readyMade[name]?.let(label) ?: name

    /** The configurations' stored names, in the order of their shown names. */
    fun configsByShownName(label: (String) -> String): List<String> {
        val collator = java.text.Collator.getInstance().apply { strength = java.text.Collator.SECONDARY }
        return configs.keys.sortedWith { a, b -> collator.compare(shownName(a, label), shownName(b, label)) }
    }

    /**
     * True when [name] is shown (in any language, [labels]: id → its names) or stored by a ready-made entry other than
     * [self], ignoring letter case: a new or renamed configuration may not take it ("already exists").
     */
    fun takenByReadyMade(name: String, labels: (String) -> List<String>, self: String? = null): Boolean {
        val n = name.trim()
        return readyMade.any { (stored, id) -> stored != self && (labels(id) + stored).any { it.equals(n, ignoreCase = true) } }
    }

    /**
     * The one-time migration (saved lists from before 2026-12-25 have no ids): every configuration whose stored name is
     * exactly a ready-made name gets that id; nothing else changes. Null when it has run already; otherwise the model
     * and the ids tagged.
     */
    fun withReadyMadeIds(): Pair<SetupsModel, List<String>>? {
        if (readyMadeIds) return null
        // Only the seven that existed then (E23 review, as iOS taggedByName): a user's own "Portrait" or "Landscape" is
        // never taken for an E23 scene (those are added with their ids).
        val tagged = configs.keys.mapNotNull { n -> ReadyMade.idOf(n)?.takeIf { it in ReadyMade.TAGGED_BY_NAME }?.let { n to it } }.toMap()
        return Pair(copy(readyMade = readyMade + tagged, readyMadeIds = true), tagged.values.toList())
    }

    companion object {
        val DEFAULT_FIELDS = listOf("Scope", "Eyepiece", "Magnification", "Adapter", "Notes")
        const val ACTION = "Action"

        /** Settings kept per phone, never in a configuration. */
        val PER_PHONE = setOf("grid", "exposureWarnings", "loupe", "loupeX", "loupeY", "fullScreen", "tab", "colourView",
            // As on the iPhone: peaking and screen off belong to the phone, not to a configuration.
            "peaking", "screenOff", "brightView", ZebraLevel.KEY)

        /**
         * A configuration of [s]; photos' aspect ratio only when not the mode's default (AspectRatio.storedValue: Scope
         * Auto, No scope 4:3), so older saves compare equal.
         */
        fun configOf(s: CameraSettings): Map<String, Any> = s.toMap().filterKeys { it !in PER_PHONE }
            .let { c -> if (s.aspectRatio.storedValue(s.cameraMode.key) == null) c - AspectRatio.KEY else c }
            // Merge bracket and the focus bracket (E3/E14) only when on, as the iPhone's optional fields: older saves compare equal.
            .let { c -> if (!s.bracketMerge) c - BracketSettings.MERGE_KEY else c }
            .let { c -> if (s.focusBracketShots <= 0) c - BracketSettings.FOCUS_KEY else c }
            // Macro and the autofocus range (J16/J17) only when on / not Full, so older saves compare equal.
            .let { c -> if (!s.macro) c - CameraSettings.MACRO_KEY else c }
            .let { c -> if (s.focusRange == FocusRange.FULL) c - FocusRange.KEY else c }

        /**
         * What a configuration without these keys means (saved before they existed, or at their usual value). The aspect
         * ratio's is the configuration's mode default ([absentMeans]); listed here so it is never compared as a plain key.
         */
        private val ABSENT_MEANS: Map<String, Any> = mapOf(AspectRatio.KEY to AspectRatio.STANDARD.raw,
            CameraSettings.MACRO_KEY to false, FocusRange.KEY to FocusRange.FULL.raw,
            BracketSettings.MERGE_KEY to false, BracketSettings.FOCUS_KEY to 0)

        /** [ABSENT_MEANS] for [config]: its aspect ratio absent = its mode's default (Scope Auto, No scope 4:3). */
        private fun absentMeans(config: Map<String, Any>): Map<String, Any> = ABSENT_MEANS +
            (AspectRatio.KEY to AspectRatio.defaultFor(CameraMode.of(config[CameraMode.SETTINGS_KEY]).key).raw)

        /** A configuration's aspect ratio (absent: its mode's default). */
        private fun configAspect(config: Map<String, Any>): AspectRatio =
            AspectRatio.stored(config[AspectRatio.KEY], CameraMode.of(config[CameraMode.SETTINGS_KEY]).key)
        /** The ones compared even when a configuration leaves them out (aspect ratio, Macro, range: their own lines below). */
        private val OPTIONAL_COMPARED = listOf(BracketSettings.MERGE_KEY, BracketSettings.FOCUS_KEY)

        /**
         * Loads a configuration onto the current settings (per-phone choices stay as they are). A configuration without
         * an aspect ratio (saved at 4:3, or before it existed) loads 4:3; without macro / focusRange, Macro off and Full.
         */
        fun apply(config: Map<String, Any>, current: CameraSettings): CameraSettings =
            CameraSettings.fromMap(current.toMap() + absentMeans(config) + config.filterKeys { it !in PER_PHONE && it != Mount.KEY })

        /**
         * Keys whose values differ between the current settings and a configuration. Photos' aspect ratio is compared
         * even when the configuration has none (none = 4:3): "aspectRatio" in the list.
         */
        fun changes(current: CameraSettings, config: Map<String, Any>): List<String> {
            val now = configOf(current)
            // Numbers compare as numbers: a saved 0 (read back from JSON) equals the live 0.0f.
            fun same(a: Any?, b: Any?) = if (a is Number && b is Number) kotlin.math.abs(a.toDouble() - b.toDouble()) < 1e-6
                else a?.toString() == b?.toString()
            // A scene's lensChoice (E23) is how it was loaded, not a setting: never "changed".
            // Nor is focusChosen (how it was saved, ScopeFocusRule).
            // Nor is its mount (J4: a property of the configuration, set as the current mount when it loads).
            val keys = config.keys.filter { k -> k != LENS_CHOICE && k != ScopeFocusRule.CHOSEN_KEY && k !in ABSENT_MEANS && k != Mount.KEY &&
                !same(now[k], config[k]) }
            val aspectDiffers = configAspect(config) != current.aspectRatio
            // Merge bracket and the focus bracket: compared even when the configuration has none (none = off).
            val optional = OPTIONAL_COMPARED.filter { k -> !same(current.toMap()[k], config[k] ?: ABSENT_MEANS[k]) }
            // Macro and the range likewise: compared even when the configuration has none (none = off / Full).
            val macroDiffers = (config[CameraSettings.MACRO_KEY] as? Boolean ?: false) != current.macro
            val rangeDiffers = FocusRange.from(config[FocusRange.KEY]) != current.focusRange
            return (keys + optional + listOfNotNull(AspectRatio.KEY.takeIf { aspectDiffers }, CameraSettings.MACRO_KEY.takeIf { macroDiffers },
                FocusRange.KEY.takeIf { rangeDiffers })).sorted()
        }

        /**
         * The ready-made configuration for moving subjects, the iPhone's (FastShooting.swift actionConfiguration):
         * built from the user's current settings (zoom, focus distance, colour and picture stay theirs), with Burst
         * 15 keep 3, continuous AF and auto exposure (lock cleared, EV 0), tap focuses only, no timer, Repeat off,
         * not armed, RAW off, Fast shutter on, Slowest 1/1000 s, high-speed burst on, 1 s pre-capture.
         */
        fun actionConfig(base: CameraSettings): Map<String, Any> = configOf(base.copy(cameraMode = CameraMode.SCOPE,
            shootMode = ShootMode.BURST, burstShots = 15, burstKeep = 3, focusMode = FocusMode.AUTO,
            exposureMode = ExposureMode.AUTO, aeLocked = false, evIndex = 0, tapMode = TapMode.FOCUS, timerSeconds = 0,
            repeatOn = false, armed = false, raw = false, fastShutter = true, slowestNs = 1_000_000L, highSpeedBurst = true,
            preCaptureS = 1f))

        val NIGHT_NAMES = listOf("Moon", "Planets", "Stars", "Night scene")

        /**
         * The iPhone's night configurations (NightSetups.swift), each built from the current settings (zoom and focus
         * stay the user's): Moon = Lucky Moon, manual 1/250 s ISO 200, Detail 2; Planets = Lucky Planet, 1/125 s ISO
         * 800, Detail 2; Stars = long Stack 100 frames, 1 s ISO 1250, night mode (red); Night scene = long Stack 50,
         * 1/4 s ISO 800, night mode. All: RAW off, Repeat off, motion trigger off, EV 0, auto white balance.
         */
        val SKY_NAMES = listOf("Meteors", "Aurora")

        /**
         * Meteors and Aurora (iPhone NightSetups.swift skyEventConfigurations, plan E10): the night ones' common settings
         * (manual exposure, RAW off, trigger off, auto white balance, night mode) with zoom 1x (a wide view of the sky)
         * and Repeat on with a time limit. Meteors = Single, 1 s ISO 1250, a photo every 1 s for 60 min, no timelapse
         * (look through the photos for the streaks); Aurora = Single, 1/2 s ISO 1600, every 2 s for 30 min, a 15 fps
         * timelapse. The battery stop stays the user's (20 % if it was off).
         */
        fun skyConfigs(base: CameraSettings): List<Pair<String, Map<String, Any>>> {
            fun sky(exposureNs: Long, iso: Int, every: Int, minutes: Int, timelapse: Boolean) = configOf(base.copy(
                cameraMode = CameraMode.SCOPE, shootMode = ShootMode.SINGLE, exposureMode = ExposureMode.MANUAL, exposureNs = exposureNs, iso = iso,
                aeLocked = false, evIndex = 0, wbLocked = false, wbManual = false, raw = false, trigger = TriggerSensitivity.OFF,
                armed = false, nightMode = true, zoom = 1f, repeatOn = true, repeatEvery = every, repeatShots = 0,
                repeatMinutes = minutes, repeatTimelapse = timelapse, repeatFps = 15, repeatTrails = false,
                repeatBattery = if (base.repeatBattery == 0) 20 else base.repeatBattery))
            return listOf(
                "Meteors" to sky(1_000_000_000L, 1250, every = 1, minutes = 60, timelapse = false),
                "Aurora" to sky(500_000_000L, 1600, every = 2, minutes = 30, timelapse = true),
            )
        }

        fun nightConfigs(base: CameraSettings): List<Pair<String, Map<String, Any>>> {
            fun night(mode: ShootMode, exposureNs: Long, iso: Int, red: Boolean, detail: Int?, target: LuckyImaging.Target = LuckyImaging.Target.MOON,
                      frames: Int = Stacker.FRAMES) = configOf(base.copy(cameraMode = CameraMode.SCOPE,
                shootMode = mode, luckyTarget = target, stackFrames = frames, exposureMode = ExposureMode.MANUAL, exposureNs = exposureNs,
                iso = iso, aeLocked = false, evIndex = 0, wbLocked = false, wbManual = false, raw = false, trigger = TriggerSensitivity.OFF,
                armed = false, repeatOn = false, nightMode = red, detail = detail ?: base.detail))
            return listOf(
                "Moon" to night(ShootMode.LUCKY, 4_000_000L, 200, red = false, detail = 2, target = LuckyImaging.Target.MOON),
                "Planets" to night(ShootMode.LUCKY, 8_000_000L, 800, red = false, detail = 2, target = LuckyImaging.Target.PLANET),
                "Stars" to night(ShootMode.STACK, 1_000_000_000L, 1250, red = true, detail = null, frames = 100),
                "Night scene" to night(ShootMode.STACK, 250_000_000L, 800, red = true, detail = null, frames = 50),
            )
        }

        /**
         * The E23 scenes (design section 3; starting points, to be tuned in testing), each built from the current
         * settings with RAW, Repeat and the motion trigger off and the mode it belongs to:
         * - Scope: Birds and wildlife = Single, Steady timer, Haze Low, focus at infinity, a tap sets exposure only;
         *   Landscape = Single, Haze Low, focus at infinity, tap = exposure (every Scope ready-made is focus ∞ + tap =
         *   exposure, ScopeFocusRule.readyMadeAtInfinity, operator 2026-12-30).
         * - No scope (auto focus and exposure unless said): Night = Stack (12), auto exposure; Action = the Action
         *   configuration on the telephoto where there is one; Landscape = Single, focus at infinity, ultra wide where
         *   there is one, Haze off; Portrait = Single, telephoto where there is one, tap = focus + exposure, Detail off
         *   (no fake blur, Q5); Close-up = Single, 1x, autofocus (the phone itself switches to its close-focus lens where
         *   it does); Backlit = Single, EV +0.7, Shadows up, Highlights held, tap = focus + exposure; Meteors and Aurora =
         *   the Scope ones on the ultra wide where there is one.
         * A No scope scene names its lens as "lensChoice" (ultraWide / wide / telephoto, the shared name): loading it
         * sets this phone's zoom for that lens (CameraController.loadConfig); the zoom saved beside it is the fallback.
         * [evStep]: the camera's EV step (Backlit's +0.7). Grid, peaking and exposure warnings belong to the phone, never
         * to a configuration, so the scenes leave them.
         */
        fun sceneConfigs(base: CameraSettings, lenses: List<LensButton>, evStep: Float = 1f / 6): List<Pair<String, Map<String, Any>>> {
            val wide = LensChoice.ratioFor(LensKind.ULTRA_WIDE, lenses)
            val tele = LensChoice.ratioFor(LensKind.TELE, lenses)
            fun lens(k: LensKind) = mapOf(LENS_CHOICE to k.key)
            val ev07 = if (evStep > 0f) kotlin.math.round(0.7f / evStep).toInt() else 0
            val plain = base.copy(raw = false, repeatOn = false, armed = false, trigger = TriggerSensitivity.OFF, aeLocked = false,
                evIndex = 0, exposureMode = ExposureMode.AUTO, focusMode = FocusMode.AUTO, wbLocked = false, wbManual = false,
                nightMode = false, fastShutter = false, highSpeedBurst = false, preCaptureS = 0f)
            val scope = plain.copy(cameraMode = CameraMode.SCOPE)
            val no = plain.copy(cameraMode = CameraMode.NO_SCOPE, haze = 0)
            val single = ShootMode.SINGLE
            val sky = skyConfigs(base).associate { (n, c) -> n to c }
            fun noScopeSky(name: String) = sky.getValue(name) + mapOf(CameraMode.SETTINGS_KEY to CameraMode.NO_SCOPE.key, "zoom" to wide) +
                lens(LensKind.ULTRA_WIDE)
            return listOf(
                "Birds and wildlife" to configOf(scope.copy(shootMode = single, timerSeconds = CameraSettings.STEADY, haze = 1,
                    focusMode = FocusMode.MANUAL, focusDiopters = 0f, tapMode = TapMode.EXPOSURE)),
                "Landscape" to configOf(scope.copy(shootMode = single, haze = 1, focusMode = FocusMode.MANUAL, focusDiopters = 0f,
                    tapMode = TapMode.EXPOSURE)),
                "Night (no scope)" to configOf(no.copy(shootMode = ShootMode.STACK, stackFrames = Stacker.FRAMES, zoom = 1f)) + lens(LensKind.WIDE),
                "Action (no scope)" to (actionConfig(base) + mapOf(CameraMode.SETTINGS_KEY to CameraMode.NO_SCOPE.key, "zoom" to tele, "haze" to 0) +
                    lens(LensKind.TELE)),
                "Landscape (no scope)" to configOf(no.copy(shootMode = single, focusMode = FocusMode.MANUAL, focusDiopters = 0f, zoom = wide)) +
                    lens(LensKind.ULTRA_WIDE),
                "Portrait" to configOf(no.copy(shootMode = single, zoom = tele, tapMode = TapMode.FOCUS_EXPOSURE, detail = 0)) + lens(LensKind.TELE),
                "Close-up" to configOf(no.copy(shootMode = single, zoom = 1f, tapMode = TapMode.FOCUS)) + lens(LensKind.WIDE),
                "Backlit" to configOf(no.copy(shootMode = single, zoom = 1f, tapMode = TapMode.FOCUS_EXPOSURE, evIndex = ev07,
                    shadows = 4, highlights = 4)) + lens(LensKind.WIDE),
                "Meteors (no scope)" to noScopeSky("Meteors"),
                "Aurora (no scope)" to noScopeSky("Aurora"),
            )
        }

        /** A No scope scene's lens (the shared key; not a camera setting, so changes() never counts it). */
        const val LENS_CHOICE = "lensChoice"
    }

    /**
     * The ready-made night configurations (iPhone NightSetups.swift), offered once: each one whose name is free is
     * added; one of the user's under the same name (any letter case) is never replaced; once offered they are not
     * offered again (deleting or renaming one keeps it gone). Returns the model and, per configuration, whether it
     * was added (for the log).
     */
    fun withNightOnce(base: CameraSettings): Pair<SetupsModel, List<Pair<String, Boolean>>> {
        if (nightAdded) return Pair(this, emptyList())
        var next = configs
        var ids = readyMade
        val outcome = nightConfigs(base).map { (name, c0) ->
            val c = ScopeFocusRule.readyMadeAtInfinity(c0)
            val taken = next.keys.any { it.equals(name, ignoreCase = true) }
            if (!taken) { next = next + (name to c); ReadyMade.idOf(name)?.let { ids = ids + (name to it) } }
            name to !taken
        }
        return Pair(copy(configs = next, nightAdded = true, readyMade = ids), outcome)
    }

    /** Meteors and Aurora, offered once by their own flag, with the night ones' rules (never over a user's name). */
    fun withSkyOnce(base: CameraSettings): Pair<SetupsModel, List<Pair<String, Boolean>>> {
        if (skyAdded) return Pair(this, emptyList())
        var next = configs
        var ids = readyMade
        val outcome = skyConfigs(base).map { (name, c0) ->
            val c = ScopeFocusRule.readyMadeAtInfinity(c0)
            val taken = next.keys.any { it.equals(name, ignoreCase = true) }
            if (!taken) { next = next + (name to c); ReadyMade.idOf(name)?.let { ids = ids + (name to it) } }
            name to !taken
        }
        return Pair(copy(configs = next, skyAdded = true, readyMade = ids), outcome)
    }

    fun withActionOnce(base: CameraSettings): SetupsModel =
        if (actionAdded || configs.containsKey(ACTION)) copy(actionAdded = true)
        else copy(configs = configs + (ACTION to ScopeFocusRule.readyMadeAtInfinity(actionConfig(base))), actionAdded = true,
            readyMade = readyMade + (ACTION to "action"))

    /** [focusChosen]: saved in Scope with the focus not at infinity (ScopeFocusRule.focusChosenOnSave); it then wins at start. */
    /** J4: a new configuration records the current mount; one saved over keeps its own mount when it fits the mode it is
     *  now saved in, else the current mount. */
    fun saveNew(name: String, s: CameraSettings, focusChosen: Boolean = false) =
        copy(configs = configs + (name to (withChosen(configOf(s), focusChosen) + (Mount.KEY to currentMount(s.cameraMode).key))),
            configInUse = name)
    fun saveHere(name: String, s: CameraSettings, focusChosen: Boolean = false): SetupsModel {
        val kept = Mount.of(configs[name]?.get(Mount.KEY))?.takeIf { it.mode == s.cameraMode } ?: currentMount(s.cameraMode)
        return copy(configs = configs + (name to (withChosen(configOf(s), focusChosen) + (Mount.KEY to kept.key))), configInUse = name)
    }
    private fun withChosen(c: Map<String, Any>, chosen: Boolean) = if (chosen) c + (ScopeFocusRule.CHOSEN_KEY to true) else c

    /** The one-time Scope focus migration (ScopeFocusRule.migrate); null when it has run. */
    fun withScopeFocus(last: CameraSettings): Triple<SetupsModel, CameraSettings, ScopeFocusRule.Migration>? {
        if (scopeFocusMigrated) return null
        val (next, nextLast, counts) = ScopeFocusRule.migrate(configs, readyMade, last)
        return Triple(copy(configs = next, scopeFocusMigrated = true), nextLast, counts)
    }

    /**
     * Renamed; framings, in use, pins and recent follow. A ready-made entry renamed becomes the user's name (its id is
     * dropped), except when [new] is its own stored name or one of its shown names ([labels]: id → names in every
     * language): that is no rename at all, so nothing changes.
     */
    fun renameConfig(old: String, new: String, labels: (String) -> List<String> = { emptyList() }): SetupsModel {
        val c = configs[old] ?: return this
        // Letter case ignored, as on the iPhone (ReadyMade.renameKeepsReadyMade).
        readyMade[old]?.let { id -> if ((labels(id) + old).any { it.equals(new.trim(), ignoreCase = true) }) return this }
        return copy(configs = configs - old + (new to c),
            framings = framings.map { if (it.config == old) it.copy(config = new) else it },
            configInUse = if (configInUse == old) new else configInUse,
            pinned = QuickSettings.renamed(pinned, old, new), recent = QuickSettings.renamed(recent, old, new),
            readyMade = readyMade - old)
    }

    /** Deleting a configuration keeps its framings: they show it as not found. */
    fun deleteConfig(name: String) = copy(configs = configs - name, configInUse = if (configInUse == name) null else configInUse,
        pinned = pinned - name, recent = recent - name, readyMade = readyMade - name)

    /** Loaded: in use, and first in the recent list (quick choice). */
    fun loaded(name: String) = copy(configInUse = name, recent = QuickSettings.recentAfter(name, recent))

    /** Pinned or unpinned; null when five are pinned already (or the configuration does not exist). */
    fun pin(name: String, on: Boolean): SetupsModel? {
        if (!configs.containsKey(name)) return null
        return QuickSettings.pinned(name, on, pinned)?.let { copy(pinned = it) }
    }

    fun addFraming(f: Framing) = copy(framings = framings.filter { it.name != f.name } + f)
    fun replaceFraming(oldName: String, f: Framing) = copy(framings = framings.map { if (it.name == oldName) f else it },
        framingInUse = if (framingInUse == oldName) f.name else framingInUse)
    fun deleteFraming(name: String) = copy(framings = framings.filter { it.name != name },
        framingInUse = if (framingInUse == name) null else framingInUse)

    fun toJson(): JSONObject = JSONObject().apply {
        put("configs", JSONObject().also { o -> configs.forEach { (k, v) -> o.put(k, JSONObject(v)) } })
        put("framings", JSONArray(framings.map { f ->
            JSONObject().put("name", f.name).put("details", JSONArray(f.details)).put("config", f.config).put("mode", f.mode.key) }))
        put("fieldNames", JSONArray(fieldNames))
        put("framingInUse", framingInUse ?: JSONObject.NULL)
        put("configInUse", configInUse ?: JSONObject.NULL)
        put("recordInPhotos", recordInPhotos)
        put("actionAdded", actionAdded)
        put("recordLocation", recordLocation)
        put("nightAdded", nightAdded)
        put("pinned", JSONArray(pinned))
        put("recent", JSONArray(recent))
        put("readyMade", JSONObject(readyMade))
        put("readyMadeIds", readyMadeIds)
        put("skyAdded", skyAdded)
        // The shared names (Design/Scope-Modes.md): "scopeModes": 1 = the migration ran; the scenes offered.
        if (modesTagged) put("scopeModes", 1)
        put("scopeModeScenesOffered", scenesAdded)
        if (scopeFocusMigrated) put(ScopeFocusRule.MIGRATION_KEY, ScopeFocusRule.MIGRATION_VERSION)
        // J4: the current mount and the migration (the iPhone's names: "currentMount", "mounts": 1).
        mount?.let { put("currentMount", it) }
        if (mountsTagged) put("mounts", MountRules.MIGRATION_VERSION)
    }
}

object SetupsStore {
    private fun file(context: Context) = File(context.filesDir, "setups.json")

    fun load(context: Context): SetupsModel = try {
        val f = file(context)
        if (!f.isFile) SetupsModel() else parse(JSONObject(f.readText()))
    } catch (e: Exception) {
        DiagnosticsLog.error("setups.unreadable", mapOf("code" to "SETUPS_UNREADABLE"), e)
        SetupsModel()
    }

    fun save(context: Context, m: SetupsModel) {
        try {
            val tmp = File(context.filesDir, "setups.json.tmp")
            tmp.writeText(m.toJson().toString())
            tmp.renameTo(file(context))   // replace in one step, so a crash never leaves half a file
        } catch (e: Exception) {
            DiagnosticsLog.error("setups.not_saved", mapOf("code" to "SETUPS_NOT_SAVED"), e)
        }
    }

    fun parse(o: JSONObject): SetupsModel {
        val configs = LinkedHashMap<String, Map<String, Any>>()
        o.optJSONObject("configs")?.let { c -> c.keys().forEach { k -> configs[k] = c.getJSONObject(k).toMap() } }
        val framings = o.optJSONArray("framings")?.let { a ->
            (0 until a.length()).map { i ->
                val f = a.getJSONObject(i)
                val d = f.optJSONArray("details")
                // "mode": optional, framings saved before E23 have none (Scope).
                Framing(f.getString("name"), (0 until (d?.length() ?: 0)).map { d!!.getString(it) }, f.optString("config"),
                    CameraMode.of(f.opt("mode")))
            }
        } ?: emptyList()
        val fields = o.optJSONArray("fieldNames")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: SetupsModel.DEFAULT_FIELDS
        return SetupsModel(configs, framings, fields,
            o.optString("framingInUse").takeIf { !o.isNull("framingInUse") && it.isNotEmpty() },
            o.optString("configInUse").takeIf { !o.isNull("configInUse") && it.isNotEmpty() },
            o.optBoolean("recordInPhotos", true), o.optBoolean("actionAdded", false), o.optBoolean("recordLocation", false),
            o.optBoolean("nightAdded", false),
            // Optional: files saved before the quick choice (2026-12-25) have neither.
            strings(o.optJSONArray("pinned")), strings(o.optJSONArray("recent")),
            // Optional: files saved before the ready-made ids (2026-12-25) have neither; migrateReadyMadeIds tags them.
            readyMade = o.optJSONObject("readyMade")?.let { r -> r.keys().asSequence().associateWith { r.getString(it) } } ?: emptyMap(),
            readyMadeIds = o.optBoolean("readyMadeIds", false),
            // Optional: files saved before build 12 have none.
            skyAdded = o.optBoolean("skyAdded", false),
            // Optional: files saved before E23 have neither; migrateModes marks them.
            modesTagged = o.optInt("scopeModes", 0) >= 1,
            scenesAdded = o.optBoolean("scopeModeScenesOffered", false),
            // Optional: files saved before Scope focus at infinity have none; migrateScopeFocus runs it.
            scopeFocusMigrated = o.optInt(ScopeFocusRule.MIGRATION_KEY, 0) >= ScopeFocusRule.MIGRATION_VERSION,
            // Optional: files saved before J4 have neither; migrateMounts runs it.
            mount = o.optString("currentMount").takeIf { !o.isNull("currentMount") && it.isNotEmpty() },
            mountsTagged = o.optInt("mounts", 0) >= MountRules.MIGRATION_VERSION)
    }

    /** J4: every configuration's mount, once (SetupsModel.withMounts), logged with the counts. The caller saves the result. */
    fun migrateMounts(m: SetupsModel): SetupsModel {
        val (next, counts) = m.withMounts() ?: return m
        DiagnosticsLog.info("mount.migration", mapOf("code" to "MOUNT_MIGRATION", "fromMode" to counts.fromMode,
            "fromReadyMade" to counts.fromReadyMade, "kept" to counts.kept, "line" to MountLog.migration(counts)))
        return next
    }

    /**
     * Marks every configuration and framing saved before E23 as Scope, once (SetupsModel.withModes), and logs the counts
     * (design section 5: "the change happens once and is logged with counts"). The caller saves the result.
     */
    fun migrateModes(m: SetupsModel): SetupsModel {
        val (next, counts) = m.withModes() ?: return m
        DiagnosticsLog.info("scope_mode.migration", counts + mapOf("code" to "SCOPE_MODE_MIGRATION",
            "line" to ScopeModeLog.migration(counts.getValue("configsMarked"), counts.getValue("configsWithMode"),
                counts.getValue("framings"), 0)))
        return next
    }

    /**
     * Scope focus at infinity, once (SetupsModel.withScopeFocus): logged with the counts. Returns the model and the last
     * settings to use (changed only when they were Scope and not at infinity); the caller saves both.
     */
    fun migrateScopeFocus(m: SetupsModel, last: CameraSettings): Pair<SetupsModel, CameraSettings> {
        val (next, nextLast, counts) = m.withScopeFocus(last) ?: return Pair(m, last)
        DiagnosticsLog.info("scope_focus.migration", mapOf("code" to "SCOPE_FOCUS_MIGRATION", "readyMadeSet" to counts.readyMadeSet,
            "ownSet" to counts.ownSet, "ownKept" to counts.ownKept, "noScope" to counts.noScope,
            "lastChanged" to (counts.lastBefore != null), "line" to ScopeFocusRule.migrationLine(counts)))
        return Pair(next, nextLast)
    }

    /**
     * Gives the ready-made entries of lists saved before 2026-12-25 their id, once (SetupsModel.withReadyMadeIds), and
     * logs it: which ids were tagged and how many configurations stay as the user's names (user-typed names are never
     * logged). The caller saves the result.
     */
    fun migrateReadyMadeIds(m: SetupsModel): SetupsModel {
        val (next, ids) = m.withReadyMadeIds() ?: return m
        DiagnosticsLog.info("setups.ready_made_ids", mapOf("tagged" to ids.joinToString(), "taggedCount" to ids.size,
            "userNames" to (next.configs.size - next.readyMade.size), "configs" to next.configs.size))
        return next
    }

    private fun strings(a: JSONArray?): List<String> = if (a == null) emptyList() else (0 until a.length()).map { a.getString(it) }

    private fun JSONObject.toMap(): Map<String, Any> = keys().asSequence().associateWith { k ->
        // Any number type (some JSON readers give BigDecimal for 2.5): whole numbers stay Int/Long, others Double.
        when (val v = get(k)) {
            is Int, is Long, is Double, is Boolean, is String -> v
            is Number -> if (v.toDouble() == Math.floor(v.toDouble()) && v.toString().none { it == '.' || it == 'E' || it == 'e' })
                v.toLong().let { l -> if (l in Int.MIN_VALUE..Int.MAX_VALUE) l.toInt() else l } else v.toDouble()
            else -> v.toString()
        }
    }
}

/** Caption encodings for photo metadata: ASCII for EXIF text fields, UTF-8 XMP for the exact text. Pure, tested. */
object Captions {
    /** Plain-letter version: accents dropped (Zábradlí → Zabradli), · → |, × → x, anything else non-ASCII → ?. */
    fun ascii(s: String): String {
        val replaced = s.replace("·", "|").replace("×", "x").replace("–", "-").replace("“", "\"").replace("”", "\"").replace("„", "\"")
        val decomposed = java.text.Normalizer.normalize(replaced, java.text.Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "")
        return decomposed.map { if (it.code in 32..126) it else '?' }.joinToString("")
    }

    /** JSON with every non-ASCII character written as a \\uXXXX escape (still valid JSON, readable everywhere). */
    fun asciiJson(json: String): String = buildString {
        json.forEach { ch -> if (ch.code in 32..126) append(ch) else append("\\u%04x".format(ch.code)) }
    }

    private fun xml(s: String) = s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace("\"", "&quot;")

    private val XMP_NS = "http://ns.adobe.com/xap/1.0/\u0000".toByteArray(Charsets.ISO_8859_1)

    /**
     * Puts [xmp] (UTF-8) into a JPEG as its XMP segment (APP1 with the Adobe XMP namespace), after the JFIF/EXIF
     * segments, replacing any XMP segment already there. Android's ExifInterface stores XMP as ASCII, which
     * loses accented names, so the segment is written here directly.
     */
    fun insertXmp(jpeg: ByteArray, xmp: String): ByteArray {
        require(jpeg.size > 4 && jpeg[0] == 0xFF.toByte() && jpeg[1] == 0xD8.toByte()) { "not a JPEG" }
        val payload = XMP_NS + xmp.toByteArray(Charsets.UTF_8)
        require(payload.size + 2 <= 0xFFFF) { "XMP too large for one segment" }
        val out = java.io.ByteArrayOutputStream(jpeg.size + payload.size + 4)
        out.write(jpeg, 0, 2)
        var p = 2
        var inserted = false
        fun writeXmp() {
            val len = payload.size + 2
            out.write(0xFF); out.write(0xE1); out.write(len shr 8); out.write(len and 0xFF); out.write(payload)
            inserted = true
        }
        while (p + 4 <= jpeg.size && jpeg[p] == 0xFF.toByte()) {
            val marker = jpeg[p + 1].toInt() and 0xFF
            if (marker !in 0xE0..0xEF) break   // past the APPn segments
            val len = ((jpeg[p + 2].toInt() and 0xFF) shl 8) or (jpeg[p + 3].toInt() and 0xFF)
            val isXmp = marker == 0xE1 && len - 2 >= XMP_NS.size &&
                jpeg.copyOfRange(p + 4, p + 4 + XMP_NS.size).contentEquals(XMP_NS)
            if (!isXmp) out.write(jpeg, p, 2 + len)   // an old XMP segment is dropped
            p += 2 + len
        }
        writeXmp()
        out.write(jpeg, p, jpeg.size - p)
        check(inserted)
        return out.toByteArray()
    }

    /**
     * XMP packet with dc:description (the caption, as gallery apps show it) and every setting as JSON (when the
     * setup is recorded), plus the location and direction detail [geo] as justscope: fields (when recorded).
     */
    fun xmp(caption: String?, json: String?, geo: List<Pair<String, String>> = emptyList()): String =
        "<x:xmpmeta xmlns:x=\"adobe:ns:meta/\"><rdf:RDF xmlns:rdf=\"http://www.w3.org/1999/02/22-rdf-syntax-ns#\">" +
            "<rdf:Description rdf:about=\"\" xmlns:dc=\"http://purl.org/dc/elements/1.1/\" xmlns:justscope=\"https://github.com/lballaty/iphoneScope/ns/1.0/\">" +
            (caption?.let { "<dc:description><rdf:Alt><rdf:li xml:lang=\"x-default\">${xml(it)}</rdf:li></rdf:Alt></dc:description>" } ?: "") +
            (json?.let { "<justscope:setup>${xml(it)}</justscope:setup>" } ?: "") +
            geo.joinToString("") { (k, v) -> "<justscope:$k>${xml(v)}</justscope:$k>" } +
            "</rdf:Description></rdf:RDF></x:xmpmeta>"
}

/**
 * The caption written into each photo when "Record setup in photos" is on, in the app's language (gallery apps show
 * it). The settings record beside it (JSON) stays machine-readable.
 */
object SetupCaption {
    /** The caption's words; [EN] for tests and as the reference. */
    data class Words(val mode: String, val framing: String, val config: String, val changed: String, val zoom: String,
                     val session: String = "Session") {
        companion object { val EN = Words("", "Framing", "Config", "changed", "zoom") }
    }

    /**
     * [session]: the session name typed by the person and [photoName]: this item's name (PhotoNaming), both at the end
     * as on the iPhone (2026-12-17), so searching the gallery for either finds the photo.
     */
    fun caption(mode: ShootMode, framing: String?, config: String?, changed: Boolean, exposureNs: Long?, iso: Int?, zoom: Float,
                w: Words = Words.EN, session: String? = null, photoName: String? = null, noScope: String? = null): String =
        listOfNotNull(
            "justScope",
            // E23: a No scope photo says so (in the app's language); Scope captions stay as before.
            noScope,
            w.mode.ifEmpty { mode.name.lowercase().replaceFirstChar { it.uppercase() } },
            framing?.let { "${w.framing} \"$it\"" },
            config?.let { "${w.config} \"$it\"" + if (changed) " (${w.changed})" else "" },
            if (exposureNs != null && iso != null) "${CameraMath.shutterText(exposureNs)} ISO $iso" else null,
            "${w.zoom} ${"%.1f".format(java.util.Locale.US, zoom)}×",
            session?.takeIf { it.isNotBlank() }?.let { "${w.session} \"${it.trim()}\"" },
            photoName?.takeIf { it.isNotEmpty() },
        ).joinToString(" · ")

    /** The words in the app's language now. */
    fun words(context: android.content.Context, mode: ShootMode) = Words(
        context.getString(when (mode) {
            ShootMode.SINGLE -> R.string.mode_single
            ShootMode.BURST -> R.string.mode_burst
            ShootMode.STACK -> R.string.mode_stack
            ShootMode.VIDEO -> R.string.mode_video
            ShootMode.LUCKY -> R.string.mode_lucky
        }),
        context.getString(R.string.caption_framing), context.getString(R.string.caption_config),
        context.getString(R.string.caption_changed), context.getString(R.string.caption_zoom), context.getString(R.string.caption_session))
}
