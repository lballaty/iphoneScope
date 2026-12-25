// File: android/app/src/main/java/com/searchingfool/justscope/PhotoNaming.kt
// Description: The name every saved photo, RAW and video gets, and the gallery folder ("album") it goes into: port of
//              the iPhone's PhotoNamePattern.swift and PhotoAlbums.swift (feat/photonaming fae9e10, 28f26fc).
//              justScope_<date>_<time>_<session>_<mode>_<number>, e.g. justScope_2026-12-25_0922_Single_001, numbered
//              per day (the counter "<day> <last number>" is kept in the app's preferences). Albums: Android has no
//              Photos-style albums, so the album is the MediaStore folder (RELATIVE_PATH) named like the iPhone's album:
//              Pictures/justScope, or Pictures/justScope – <session> when a session name is set and "Put photos in
//              albums" is on (videos: the same under Movies). Gallery apps show each folder as an album of that name.
//              Review's "justScope album" shows every one of them (isAppFolder), and photos saved before this change
//              (Pictures/justScope, old names) stay where they are and stay readable.
//              PhotoNamePattern is pure (JVM-tested by PhotoNamingTest); PhotoNaming adds the stored settings.
//              Logged: photo.name (the typed session shown as ‹session›, never the words) and photo_names.settings.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-photos)
// Created: 2026-12-25

package com.searchingfool.justscope

import android.content.Context
import android.net.Uri
import android.provider.MediaStore
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone

/** Pure naming rules, the same as the iPhone's PhotoNamePattern (the TEST_ prefix is iPhone test-mode only). */
object PhotoNamePattern {
    const val PRODUCT = "justScope"
    /** Longest session part in a name; the caption keeps the whole session name. */
    const val MAX_SESSION_LENGTH = 40
    /** Longest session part in a folder name (file systems allow 255 bytes; Czech letters take two). */
    const val MAX_FOLDER_SESSION_LENGTH = 60

    private const val REFUSED = "/\\:*?\"<>|_.,;'`"

    /**
     * The session name as a file-name part: spaces become "-", characters file systems or gallery exports refuse are
     * dropped, at most [MAX_SESSION_LENGTH] characters, letters with accents kept.
     */
    fun sessionPart(session: String): String {
        val out = StringBuilder()
        var lastWasDash = false
        session.trim().codePoints().forEach { cp ->
            val refused = Character.isISOControl(cp) || Character.getType(cp) == Character.LINE_SEPARATOR.toInt() ||
                (cp <= 0xFFFF && REFUSED.indexOf(cp.toChar()) >= 0)
            val isSpace = Character.isWhitespace(cp) || Character.isSpaceChar(cp)
            if (refused) {
                // dropped, as the iPhone drops controls, new lines and the refused characters
            } else if (isSpace || cp == '-'.code) {
                if (!lastWasDash && out.isNotEmpty()) { out.append('-'); lastWasDash = true }
            } else {
                out.appendCodePoint(cp)
                lastWasDash = false
            }
        }
        var s = out.toString().trimEnd('-')
        if (s.codePointCount(0, s.length) > MAX_SESSION_LENGTH) {
            s = s.substring(0, s.offsetByCodePoints(0, MAX_SESSION_LENGTH)).trimEnd('-')
        }
        return s
    }

    private fun calendar(date: Date, tz: TimeZone) = Calendar.getInstance(tz, Locale.US).apply { time = date }

    /** "2026-12-25": the day part of a name and of its counter (numbers start again at 1 each day). */
    fun day(date: Date, tz: TimeZone = TimeZone.getDefault()): String {
        val c = calendar(date, tz)
        return String.format(Locale.US, "%04d-%02d-%02d", c.get(Calendar.YEAR), c.get(Calendar.MONTH) + 1, c.get(Calendar.DAY_OF_MONTH))
    }

    /**
     * e.g. justScope_2026-12-25_0922_Jupiter-25-Dec_Lucky_014 (no extension). Date and time in the phone's own time
     * zone, as people read them; the session and mode parts are left out when empty.
     */
    fun name(date: Date, session: String, mode: String?, number: Int, tz: TimeZone = TimeZone.getDefault()): String {
        val c = calendar(date, tz)
        val parts = mutableListOf(PRODUCT, day(date, tz),
            String.format(Locale.US, "%02d%02d", c.get(Calendar.HOUR_OF_DAY), c.get(Calendar.MINUTE)))
        sessionPart(session).takeIf { it.isNotEmpty() }?.let { parts += it }
        mode?.takeIf { it.isNotEmpty() }?.let { parts += it }
        parts += String.format(Locale.US, "%03d", number)
        return parts.joinToString("_")
    }

    /** The next number for [today] from the stored "<day> <last number>" (null or another day: 1), and what to store. */
    fun nextNumber(stored: String?, today: String): Pair<Int, String> {
        var number = 1
        if (stored != null) {
            val space = stored.indexOf(' ')
            if (space > 0 && stored.substring(0, space) == today) {
                stored.substring(space + 1).toIntOrNull()?.let { number = it + 1 }
            }
        }
        return number to "$today $number"
    }

    /** The mode part: the iPhone's CaptureMode names (Single, Burst, Stack, Video, Lucky), never translated. */
    fun modeName(mode: ShootMode): String = mode.name.lowercase(Locale.US).replaceFirstChar { it.uppercase(Locale.US) }

    /** The album for a photo: "justScope – <session>", or "justScope" when no session is set or albums are off. */
    fun album(session: String, useAlbums: Boolean): String {
        val s = session.trim()
        return if (!useAlbums || s.isEmpty()) PRODUCT else "$PRODUCT – $s"
    }

    /** The album as a folder name: characters a file system refuses dropped, the session part kept to a sane length. */
    fun folderName(album: String): String {
        val cleaned = buildString {
            album.codePoints().forEach { cp ->
                val refused = Character.isISOControl(cp) || (cp <= 0xFFFF && "/\\:*?\"<>|".indexOf(cp.toChar()) >= 0)
                if (!refused) appendCodePoint(cp)
            }
        }.trim().trimEnd('.').trim()
        val limit = PRODUCT.length + 3 + MAX_FOLDER_SESSION_LENGTH
        val cut = if (cleaned.codePointCount(0, cleaned.length) > limit) cleaned.substring(0, cleaned.offsetByCodePoints(0, limit)).trim() else cleaned
        return cut.ifEmpty { PRODUCT }
    }

    /** MediaStore RELATIVE_PATH for an album under [base] ("Pictures" or "Movies"), e.g. "Pictures/justScope – Jupiter". */
    fun relativePath(base: String, album: String): String = "$base/${folderName(album)}"

    /**
     * Whether a gallery folder (RELATIVE_PATH, as MediaStore returns it, usually with a trailing "/") is one of the
     * app's: Pictures/justScope (and anything below it), or a session folder Pictures/justScope – …. Review's
     * "justScope album" shows the photos of all of them, as the iPhone's shows every justScope album.
     */
    fun isAppFolder(relativePath: String?, base: String = "Pictures"): Boolean {
        val p = relativePath?.trimEnd('/') ?: return false
        val root = "$base/$PRODUCT"
        return p == root || p.startsWith("$root/") || p.startsWith("$root – ")
    }

    /** The name with the session part replaced by "‹session›", for the always-on log (typed text never goes there). */
    fun logText(name: String, session: String): String {
        val s = sessionPart(session)
        return if (s.isEmpty()) name else name.replace("_${s}_", "_‹session›_")
    }

    /** The album, for the log: "justScope" or "session" (the session name is typed text and never logged). */
    fun logAlbum(album: String): String = if (album == PRODUCT) PRODUCT else "session"
}

/** The person's choices: the session name and "Put photos in albums" (on by default, as on the iPhone). */
data class NameSettings(val sessionName: String = "", val useAlbums: Boolean = true) {
    /** For the log: never the typed words, only whether there are any and how many characters. */
    val summary: String get() = "session ${if (sessionName.isEmpty()) "none" else "set (${sessionName.length} characters)"}, " +
        "albums ${if (useAlbums) "on" else "off"}"
}

object PhotoNaming {
    private const val PREFS = "photo_names"
    private const val KEY_COUNTER = "counter"
    private const val KEY_SESSION = "sessionName"
    private const val KEY_ALBUMS = "useAlbums"
    private val lock = Any()

    fun settings(context: Context): NameSettings {
        val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return NameSettings(p.getString(KEY_SESSION, "") ?: "", p.getBoolean(KEY_ALBUMS, true))
    }

    fun save(context: Context, s: NameSettings, source: String) {
        val clean = s.copy(sessionName = s.sessionName.trim())
        if (clean == settings(context)) return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putString(KEY_SESSION, clean.sessionName).putBoolean(KEY_ALBUMS, clean.useAlbums).apply()
        DiagnosticsLog.info("photo_names.settings", mapOf("summary" to clean.summary, "source" to source))
    }

    /** The next name (any thread), e.g. justScope_2026-12-25_0922_Single_001, without extension. */
    fun next(context: Context, mode: ShootMode, now: Date = Date()): String {
        val s = settings(context)
        val today = PhotoNamePattern.day(now)
        val number = synchronized(lock) {
            val p = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val (n, stored) = PhotoNamePattern.nextNumber(p.getString(KEY_COUNTER, null), today)
            p.edit().putString(KEY_COUNTER, stored).apply()
            n
        }
        val name = PhotoNamePattern.name(now, s.sessionName, PhotoNamePattern.modeName(mode), number)
        val album = PhotoNamePattern.album(s.sessionName, s.useAlbums)
        DiagnosticsLog.info("photo.name", mapOf("name" to PhotoNamePattern.logText(name, s.sessionName),
            "album" to PhotoNamePattern.logAlbum(album)))
        return name
    }

    /** A saved file's name for the log: the typed session shown as ‹session› (never the words). */
    fun logName(context: Context, fileName: String): String = PhotoNamePattern.logText(fileName, settings(context).sessionName)

    /** RELATIVE_PATH for a new item under [base] (Environment.DIRECTORY_PICTURES or DIRECTORY_MOVIES). */
    fun relativePath(context: Context, base: String): String {
        val s = settings(context)
        return PhotoNamePattern.relativePath(base, PhotoNamePattern.album(s.sessionName, s.useAlbums))
    }

    /**
     * A saved item's name without extension (MediaStore DISPLAY_NAME), or null when it cannot be read. Includes items
     * still pending (videos and timelapses get their record before they are published).
     */
    fun nameOf(context: Context, uri: Uri): String? = try {
        val args = android.os.Bundle().apply { putInt(MediaStore.QUERY_ARG_MATCH_PENDING, MediaStore.MATCH_INCLUDE) }
        context.contentResolver.query(uri, arrayOf(MediaStore.MediaColumns.DISPLAY_NAME), args, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0)?.substringBeforeLast('.') else null
        }
    } catch (e: Exception) {
        DiagnosticsLog.warn("photo.name_unreadable", mapOf("exception" to e.javaClass.simpleName, "message" to e.message))
        null
    }
}
