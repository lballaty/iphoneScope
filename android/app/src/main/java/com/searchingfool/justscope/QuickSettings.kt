// File: android/app/src/main/java/com/searchingfool/justscope/QuickSettings.kt
// Description: Which saved configurations the Settings button offers for a quick choice, the iPhone's rule
//              (QuickSettings.swift, operator 2026-12-19: "the top 5 settings available via a quick slide out …
//              pinning is fine and it should be possible for all 5 and if nothing is pinned then recents"). Pinned
//              ones first (in the order pinned), then the most recently loaded, then the rest in the library's order,
//              five at most; names that no longer exist are left out. Up to five can be pinned. Pure (JVM-tested in
//              QuickSettingsTest, the iPhone's QuickSettingsCheck ported).
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-screens)
// Created: 2026-12-25
// Last Updated: 2026-12-26 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               presethold): the shutter hold's preset list (presets: pinned, then ready-made, then recent; the
//               iPhone's QuickSettings.presets has the same rule)

package com.searchingfool.justscope

object QuickSettings {
    /** How many the quick choice shows, and how many can be pinned. */
    const val COUNT = 5
    /** How many recently loaded names are kept. */
    const val RECENT_KEPT = 10

    enum class Source { PINNED, RECENT, OTHER }

    data class Item(val name: String, val source: Source)

    /** The quick choice, with why each one is there. */
    fun list(pinned: List<String>, recent: List<String>, all: List<String>): List<Item> {
        val existing = all.toSet()
        val out = ArrayList<Item>()
        val taken = HashSet<String>()
        fun add(name: String, source: Source) {
            if (out.size >= COUNT || name !in existing || name in taken) return
            out += Item(name, source); taken += name
        }
        pinned.forEach { add(it, Source.PINNED) }
        recent.forEach { add(it, Source.RECENT) }
        all.forEach { add(it, Source.OTHER) }
        return out
    }

    /** The recent list after loading [name]: moved to the front, at most [RECENT_KEPT]. */
    fun recentAfter(name: String, recent: List<String>): List<String> =
        (listOf(name) + recent.filter { it != name }).take(RECENT_KEPT)

    /** The pinned list after pinning or unpinning; null when pinning would make more than [COUNT]. */
    fun pinned(name: String, pin: Boolean, pinned: List<String>): List<String>? {
        if (!pin) return pinned.filter { it != name }
        if (name in pinned) return pinned
        if (pinned.size >= COUNT) return null
        return pinned + name
    }

    /** A list after renaming one of its names. */
    fun renamed(list: List<String>, old: String, new: String): List<String> = list.map { if (it == old) new else it }

    // ---- The shutter hold's presets (operator 2026-12-26: "a single long hold would provide direct access to the
    // presets and list the pinned ones first"; Design/Press-And-Hold.md) ----

    /** Why a configuration is in the shutter hold's list ([logName] in the log and to the browser remote). */
    enum class PresetSource(val logName: String) { PINNED("pinned"), READY_MADE("readyMade"), RECENT("recent") }

    data class Preset(val name: String, val source: PresetSource)

    /** How many the shutter hold's list shows at most (five pinned plus five ready-made fill it). */
    const val PRESET_MAX = 10

    /**
     * The shutter hold's list: the pinned ones (the quick choice's pins, in pin order, five at most), then the
     * ready-made configurations this phone still has ([readyMade]: stored name → id, in ReadyMade.STORED's order),
     * then the most recently loaded; each name once, names that no longer exist left out, [PRESET_MAX] at most.
     */
    fun presets(pinned: List<String>, recent: List<String>, all: List<String>, readyMade: Map<String, String>): List<Preset> {
        val existing = all.toSet()
        val out = ArrayList<Preset>()
        val taken = HashSet<String>()
        fun add(name: String, source: PresetSource) {
            if (out.size >= PRESET_MAX || name !in existing || name in taken) return
            out += Preset(name, source); taken += name
        }
        pinned.take(COUNT).forEach { add(it, PresetSource.PINNED) }
        ReadyMade.STORED.keys.forEach { id -> all.filter { readyMade[it] == id }.forEach { add(it, PresetSource.READY_MADE) } }
        recent.forEach { add(it, PresetSource.RECENT) }
        return out
    }
}
