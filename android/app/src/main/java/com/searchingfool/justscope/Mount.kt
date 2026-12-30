// File: android/app/src/main/java/com/searchingfool/justscope/Mount.kt
// Description: Mounting in the presets (release plan J4, Design/Mount-In-Presets.md): each configuration records how the
//              phone is mounted (Scope, Tripod, Handheld, Adapter). Pure rules, the iPhone's (DigiScope/MountRules.swift)
//              with the same values, words and log codes: the values and their mode, the ready-made scenes' mounts, a
//              configuration's mount when none is stored (migration), the current mount (stored, always one that fits
//              the current Scope / No scope mode), the shutter hold's list with the current mount's presets first, the
//              one-time migration with counts, and the log lines. JVM tests: MountTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, J4)
// Created: 2026-12-30

package com.searchingfool.justscope

/** How the phone is mounted. [key]: stored, sent and logged (the same on the iPhone). */
enum class Mount(val key: String) {
    /** On a spotting scope or telescope, in its eyepiece adapter or held to the eyepiece. */
    SCOPE("scope"),
    /** The phone on its own tripod (no scope). */
    TRIPOD("tripod"),
    /** The phone in the hand (no scope). */
    HANDHELD("handheld"),
    /** In an adapter on other optics: binoculars, a microscope. */
    ADAPTER("adapter");

    /** The Scope / No scope mode it belongs to: the scope and adapter mounts look through optics. */
    val mode: CameraMode get() = if (this == SCOPE || this == ADAPTER) CameraMode.SCOPE else CameraMode.NO_SCOPE

    companion object {
        /** The key inside a configuration (its map) and of the current mount (SetupsModel.mount). */
        const val KEY = "mount"

        /** A stored value; null when absent or unknown (a newer phone's). */
        fun of(raw: Any?): Mount? = entries.firstOrNull { it.key == raw }

        /** The mount a mode stands for when nothing better is known. */
        fun defaultFor(mode: CameraMode): Mount = if (mode == CameraMode.SCOPE) SCOPE else HANDHELD

        /** The editor's order: the Scope mode's first. */
        val EDITOR_ORDER = listOf(SCOPE, ADAPTER, TRIPOD, HANDHELD)
    }
}

object MountRules {
    /** The ready-made configurations' mounts (ReadyMade ids): every Scope scene on the scope, the long No scope exposures
     *  on a tripod, the other No scope scenes handheld. */
    val READY_MADE: Map<String, Mount> = mapOf(
        "action" to Mount.SCOPE, "moon" to Mount.SCOPE, "planets" to Mount.SCOPE, "stars" to Mount.SCOPE,
        "nightScene" to Mount.SCOPE, "meteors" to Mount.SCOPE, "aurora" to Mount.SCOPE, "birds" to Mount.SCOPE,
        "landscape" to Mount.SCOPE,
        "nsNight" to Mount.TRIPOD, "nsMeteors" to Mount.TRIPOD, "nsAurora" to Mount.TRIPOD,
        "nsAction" to Mount.HANDHELD, "nsLandscape" to Mount.HANDHELD, "nsPortrait" to Mount.HANDHELD,
        "nsMacro" to Mount.HANDHELD, "nsBacklit" to Mount.HANDHELD,
    )

    /** A configuration's mount: the stored one when it fits its mode, else a ready-made one's own, else the mode's default
     *  (Scope → Scope, No scope → Handheld). Every configuration saved before J4 reads this way. */
    fun effective(stored: Any?, mode: CameraMode, readyMade: String?): Mount {
        Mount.of(stored)?.takeIf { it.mode == mode }?.let { return it }
        readyMade?.let { READY_MADE[it] }?.takeIf { it.mode == mode }?.let { return it }
        return Mount.defaultFor(mode)
    }

    /** The current mount: the stored one while it fits [mode], else the mode's default (a switch never changes the stored one). */
    fun current(stored: String?, mode: CameraMode): Mount = Mount.of(stored)?.takeIf { it.mode == mode } ?: Mount.defaultFor(mode)

    /** The shutter hold's list: QuickSettings.presets for the current mount's configurations, then for the others; ten at most. */
    fun presets(pinned: List<String>, recent: List<String>, all: List<String>, readyMade: Map<String, String>,
                mounts: Map<String, Mount>, current: Mount): List<QuickSettings.Preset> {
        val mine = all.filter { mounts[it] == current }
        val others = all.filter { mounts[it] != current }
        return (QuickSettings.presets(pinned, recent, mine, readyMade) + QuickSettings.presets(pinned, recent, others, readyMade))
            .take(QuickSettings.PRESET_MAX)
    }

    data class Counts(val fromMode: Int, val fromReadyMade: Int, val kept: Int, val byMount: Map<Mount, Int>)

    /** One entry per configuration: its stored mount (or null), mode and ready-made id. */
    data class Entry(val mount: Any?, val mode: CameraMode, val readyMade: String?)

    /** The one-time migration: every configuration gets its effective mount written; the counts say where each came from. */
    fun migrated(entries: List<Entry>): Pair<List<Mount>, Counts> {
        var fromMode = 0; var fromReady = 0; var kept = 0
        val by = LinkedHashMap<Mount, Int>()
        val out = entries.map { e ->
            val m = effective(e.mount, e.mode, e.readyMade)
            when {
                Mount.of(e.mount) == m -> kept++
                e.readyMade != null && READY_MADE[e.readyMade] == m -> fromReady++
                else -> fromMode++
            }
            by[m] = (by[m] ?: 0) + 1
            m
        }
        return Pair(out, Counts(fromMode, fromReady, kept, by))
    }

    const val MIGRATION_VERSION = 1
}

/** The always-on lines, the iPhone's words (MountLog in MountRules.swift). */
object MountLog {
    fun migration(c: MountRules.Counts): String {
        val by = Mount.EDITOR_ORDER.joinToString(" ") { "${it.key}=${c.byMount[it] ?: 0}" }
        return "mount: migration [MOUNT_MIGRATION] v${MountRules.MIGRATION_VERSION} – configurations: ${c.fromMode} from their mode, " +
            "${c.fromReadyMade} ready-made, ${c.kept} kept; $by"
    }
    fun loaded(name: String, mount: Mount, was: Mount, mode: CameraMode) =
        "mount: [MOUNT_SET] ${was.key} -> ${mount.key} by=configuration $name mode=${mode.key}"
    fun edited(name: String, mount: Mount, was: Mount) = "mount: [MOUNT_EDIT] configuration $name ${was.key} -> ${mount.key}"
    fun refused(name: String, mount: String, why: String) = "mount: [MOUNT_EDIT] refused for configuration $name mount=$mount: $why"
    fun saved(name: String, mount: Mount) = "mount: [MOUNT_SAVED] configuration $name recorded ${mount.key}"
    fun launch(stored: String?, current: Mount, mode: CameraMode) =
        "mount: at launch [MOUNT_LAUNCH] current=${current.key} (stored: ${stored ?: "none"}) mode=${mode.key}"
    fun list(current: Mount, first: Int, total: Int) =
        "mount: preset list [MOUNT_LIST] current=${current.key}: $first of $total rows are this mount's, shown first"
}
