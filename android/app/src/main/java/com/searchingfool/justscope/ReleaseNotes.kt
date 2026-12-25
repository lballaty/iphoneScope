// File: android/app/src/main/java/com/searchingfool/justscope/ReleaseNotes.kt
// Description: The release history for About → Release notes and the build's exact revision (counterpart of the
//              iPhone's ReleaseNotes.swift and AppVersion.revision, d2f184a). Notes come from res/values*/release_notes.xml
//              in the app's language; versions newer than the installed app are left out (the next entry may be written
//              ahead). The revision is the Git commit baked in by the build (BuildConfig.GIT_REVISION, "-dirty" when
//              built with local changes, "unknown" without Git). Pure parts (version order, which entries show,
//              revision text) are JVM-tested by ReleaseNotesTest.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.content.Context

object ReleaseNotes {
    data class Release(val version: String, val notes: List<String>)

    /** "0.2.1-android" → [0, 2, 1]; missing parts count as 0. */
    fun parts(version: String): List<Int> = version.substringBefore('-').split('.').map { it.trim().toIntOrNull() ?: 0 }

    /** Negative when [a] is older than [b], 0 when the same, positive when newer. */
    fun compare(a: String, b: String): Int {
        val pa = parts(a); val pb = parts(b)
        for (i in 0 until maxOf(pa.size, pb.size)) {
            val d = pa.getOrElse(i) { 0 } - pb.getOrElse(i) { 0 }
            if (d != 0) return d
        }
        return 0
    }

    /** The indices of [versions] to show for the installed [current] version: all but those newer than it. */
    fun shownIndices(versions: List<String>, current: String): List<Int> =
        versions.indices.filter { compare(versions[it], current) <= 0 }

    /** The revision as shown and logged: the baked-in value, or null when the build could not read it. */
    fun revision(raw: String = BuildConfig.GIT_REVISION): String? = raw.trim().takeIf { it.isNotEmpty() && it != "unknown" }

    /** The history in the app's language, newest first, as far as the installed version. Empty (and logged) on failure. */
    fun load(context: Context): List<Release> = try {
        val r = context.resources
        val versions = r.getStringArray(R.array.release_versions).toList()
        val ids = r.obtainTypedArray(R.array.release_notes_ids)
        try {
            shownIndices(versions, BuildConfig.VERSION_NAME).map { i -> Release(versions[i], r.getStringArray(ids.getResourceId(i, 0)).toList()) }
        } finally {
            ids.recycle()
        }
    } catch (e: Exception) {
        DiagnosticsLog.error("about.release_notes_failed", mapOf("code" to "RELEASE_NOTES_UNREADABLE"), e)
        emptyList()
    }
}
