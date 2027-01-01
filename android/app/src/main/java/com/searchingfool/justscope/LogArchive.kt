// File: android/app/src/main/java/com/searchingfool/justscope/LogArchive.kt
// Description: The always-on log's archive, the iPhone's LogArchive.swift with the same rules (operator 2027-01-01: "we
//              need to improve the logging and saving to more logs"). The part leaving the raw chain (app-log.2.jsonl) is
//              renamed into <files>/diagnostics/archive/pending-<time>.jsonl by the rotation, then compressed once on the
//              archive thread (lowest priority) to archive/app-log-<first line>-<last line>.jsonl.gz (gzip, read back and
//              compared before the pending file is removed). The archive is kept under 50 MB, oldest unprotected part
//              removed first, one file at a time, only app-log-*.jsonl.gz files; pinned parts may take it to 100 MB.
//              A pin (a window, 10 minutes before included; Android: a crash, ANR or low-memory exit reported by
//              ApplicationExitInfo at the next start) protects the parts it overlaps until sent or 30 days old.
//              log-index.json lists every part and session (first and last line, app version, lines, bytes, parts,
//              missing start, missing lines, dropped parts), the pins and the dropped parts; a session of the last 24 h
//              that lost lines is a warning once. Below 500 MB free no new compressed part is added (said once), except a
//              pinned one. Pure Kotlin (java.io, java.util.zip, org.json), JVM-tested by LogArchiveTest. Not thread-safe:
//              DiagnosticsLog's archive thread only.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker, log archive)
// Created: 2027-01-01

package com.searchingfool.justscope

import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.zip.GZIPInputStream
import java.util.zip.GZIPOutputStream

object Gzip {
    fun compress(data: ByteArray): ByteArray = ByteArrayOutputStream().also { out -> GZIPOutputStream(out).use { it.write(data) } }.toByteArray()
    fun decompress(gz: ByteArray): ByteArray = GZIPInputStream(ByteArrayInputStream(gz)).use { it.readBytes() }
}

data class SessionSpan(val id: String, val app: String, var first: String, var last: String, var lines: Int, var bytes: Long,
                       var minSeq: Long, var maxSeq: Long)

data class PartInfo(var name: String, val first: String?, val last: String?, val rawBytes: Long, var bytes: Long,
                    val sessions: List<SessionSpan>)

data class LogPin(val id: String, val reason: String, val from: String, val to: String, val pinnedAt: String, var sentAt: String? = null)

data class DroppedPart(val name: String, val first: String?, val last: String?, val sessions: List<String>, val reason: String,
                       val at: String, val bytes: Long)

object LogScan {
    private fun value(line: String, key: String): String? {
        val i = line.indexOf(key).takeIf { it >= 0 } ?: return null
        val from = i + key.length
        val to = line.indexOf('"', from).takeIf { it >= 0 } ?: return null
        return line.substring(from, to)
    }

    private fun seq(line: String): Long? {
        val i = line.indexOf("\"seq\":").takeIf { it >= 0 } ?: return null
        var j = i + 6
        var v = 0L
        var digits = 0
        while (j < line.length && line[j].isDigit()) { v = v * 10 + (line[j] - '0'); j++; digits++ }
        return if (digits > 0) v else null
    }

    /** Every complete line (a last line without its newline is still being written and skipped). Android's keys (time,
     *  session) and the iPhone's (t, sess) both. */
    fun scan(data: ByteArray, name: String, bytes: Long? = null): PartInfo {
        val text = String(data, Charsets.UTF_8)
        val sessions = ArrayList<SessionSpan>()
        val at = HashMap<String, Int>()
        var first: String? = null
        var last: String? = null
        var start = 0
        while (start < text.length) {
            val nl = text.indexOf('\n', start)
            if (nl < 0) break
            val line = text.substring(start, nl)
            start = nl + 1
            val t = value(line, "\"time\":\"") ?: value(line, "\"t\":\"") ?: continue
            if (first == null) first = t
            last = t
            val id = value(line, "\"session\":\"") ?: value(line, "\"sess\":\"") ?: "?"
            val s = seq(line) ?: 0L
            val size = line.toByteArray(Charsets.UTF_8).size + 1L
            val i = at[id]
            if (i != null) {
                val e = sessions[i]
                e.last = t; e.lines += 1; e.bytes += size
                if (s > 0) e.minSeq = if (e.minSeq == 0L) s else minOf(e.minSeq, s)
                e.maxSeq = maxOf(e.maxSeq, s)
            } else {
                at[id] = sessions.size
                sessions.add(SessionSpan(id, value(line, "\"app\":\"") ?: "?", t, t, 1, size, s, s))
            }
        }
        return PartInfo(name, first, last, data.size.toLong(), bytes ?: data.size.toLong(), sessions)
    }
}

class LogArchive(val diagnostics: File, val limits: Limits = Limits(), nowMs: Long = System.currentTimeMillis()) {
    data class Limits(
        val capBytes: Long = 50_000_000,
        val hardCapBytes: Long = 100_000_000,
        val minFreeBytes: Long = 500_000_000,
        val pinBeforeMs: Long = 600_000,
        val pinMaxAgeMs: Long = 30L * 86_400_000,
        val wantedDays: Double = 7.0,
        val sendBudget: Long = 15_000_000,
        val chainCount: Int = LogRotation.FILE_COUNT,
        val maxPinSpanMs: Long = 6L * 3_600_000,
    )

    data class Note(val level: String, val text: String)

    val folder = File(diagnostics, FOLDER)
    val indexFile = File(diagnostics, INDEX_NAME)
    val archived = ArrayList<PartInfo>()
    var chain: List<PartInfo> = emptyList(); private set
    val pins = ArrayList<LogPin>()
    val dropped = ArrayList<DroppedPart>()
    var sessions: List<JSONObject> = emptyList(); private set
    private val warned = LinkedHashSet<String>()
    private var lowDisk = false
    private var packagedPins: List<String> = emptyList()
    /** The newest ApplicationExitInfo handled (ms), so an exit is pinned once (Android only; the iPhone ignores it). */
    var lastExitSeenMs = 0L
    /** Since when no compressed part is added for low storage (null: enough); in the index, as the warning line itself can
     *  be in a part dropped for the same reason. */
    var storageLowSince: String? = null; private set

    init {
        folder.mkdirs()
        load()
        lowDisk = storageLowSince != null
        reconcile(nowMs)
    }

    // MARK: index file

    private fun load() {
        val j = try { JSONObject(indexFile.readText()) } catch (e: Exception) { return }
        fun spans(a: JSONArray?) = (0 until (a?.length() ?: 0)).map { i ->
            val s = a!!.getJSONObject(i)
            SessionSpan(s.getString("id"), s.optString("app", "?"), s.getString("first"), s.getString("last"), s.getInt("lines"),
                s.getLong("bytes"), s.optLong("minSeq"), s.optLong("maxSeq"))
        }
        fun parts(a: JSONArray?) = (0 until (a?.length() ?: 0)).map { i ->
            val p = a!!.getJSONObject(i)
            PartInfo(p.getString("name"), p.optString("first").ifEmpty { null }, p.optString("last").ifEmpty { null },
                p.getLong("rawBytes"), p.getLong("bytes"), spans(p.optJSONArray("sessions")))
        }
        archived.addAll(parts(j.optJSONArray("archived")))
        chain = parts(j.optJSONArray("chain"))
        j.optJSONArray("pins")?.let { a -> for (i in 0 until a.length()) a.getJSONObject(i).let { p ->
            pins.add(LogPin(p.getString("id"), p.getString("reason"), p.getString("from"), p.getString("to"), p.getString("pinnedAt"),
                p.optString("sentAt").ifEmpty { null }))
        } }
        j.optJSONArray("dropped")?.let { a -> for (i in 0 until a.length()) a.getJSONObject(i).let { d ->
            val ss = d.optJSONArray("sessions")
            dropped.add(DroppedPart(d.getString("name"), d.optString("first").ifEmpty { null }, d.optString("last").ifEmpty { null },
                (0 until (ss?.length() ?: 0)).map { ss!!.getString(it) }, d.getString("reason"), d.getString("at"), d.optLong("bytes")))
        } }
        j.optJSONArray("warnedSessions")?.let { a -> for (i in 0 until a.length()) warned.add(a.getString(i)) }
        lastExitSeenMs = j.optLong("lastExitSeenMs")
        storageLowSince = j.optString("storageLowSince").ifEmpty { null }
    }

    private fun partJson(p: PartInfo, prefix: String = "") = JSONObject().apply {
        put("name", prefix + p.name); put("first", p.first ?: ""); put("last", p.last ?: ""); put("rawBytes", p.rawBytes); put("bytes", p.bytes)
        put("sessions", JSONArray(p.sessions.map { s -> JSONObject().apply {
            put("id", s.id); put("app", s.app); put("first", s.first); put("last", s.last); put("lines", s.lines); put("bytes", s.bytes)
            put("minSeq", s.minSeq); put("maxSeq", s.maxSeq)
        } }))
    }

    private fun save(notes: MutableList<Note>, nowMs: Long) {
        val all = archived + chain
        val firsts = all.mapNotNull { parse(it.first) }
        val lasts = all.mapNotNull { parse(it.last) }
        val j = JSONObject().apply {
            put("version", 1); put("updated", iso(nowMs))
            put("about", "justScope always-on log index: archived (compressed) and raw parts, sessions, pins, dropped parts. Read the parts oldest first: archive/ by name, then app-log.2.jsonl, app-log.1.jsonl, app-log.jsonl (Tools/LogTests/join-app-logs.py).")
            put("archived", JSONArray(archived.map { partJson(it) }))
            put("chain", JSONArray(chain.map { partJson(it) }))
            put("sessions", JSONArray(sessions))
            put("pins", JSONArray(pins.map { p -> JSONObject().apply {
                put("id", p.id); put("reason", p.reason); put("from", p.from); put("to", p.to); put("pinnedAt", p.pinnedAt)
                p.sentAt?.let { put("sentAt", it) }
            } }))
            put("dropped", JSONArray(dropped.map { d -> JSONObject().apply {
                put("name", d.name); put("first", d.first ?: ""); put("last", d.last ?: ""); put("sessions", JSONArray(d.sessions))
                put("reason", d.reason); put("at", d.at); put("bytes", d.bytes)
            } }))
            put("archiveBytes", archived.sumOf { it.bytes }); put("capBytes", limits.capBytes)
            put("daysHeld", if (firsts.isEmpty() || lasts.isEmpty()) 0.0 else Math.round((lasts.max() - firsts.min()) / 864_000.0) / 100.0)
            put("warnedSessions", JSONArray(warned.toList()))
            put("lastExitSeenMs", lastExitSeenMs)
            storageLowSince?.let { put("storageLowSince", it) }
        }
        try {
            val tmp = File(diagnostics, "$INDEX_NAME.tmp")
            tmp.writeText(j.toString(1))
            if (!tmp.renameTo(indexFile)) { tmp.copyTo(indexFile, overwrite = true); tmp.delete() }
        } catch (e: Exception) {
            notes.add(Note("error", "log index not written: ${e.message} (LOG_INDEX_WRITE_FAILED)"))
        }
    }

    private fun reconcile(nowMs: Long) {
        val files = (folder.list() ?: emptyArray()).filter(::isPart).toSet()
        for (p in archived.filter { it.name !in files }) {
            dropped.add(DroppedPart(p.name, p.first, p.last, p.sessions.map { it.id }, "missing from the archive folder", iso(nowMs), p.bytes))
        }
        archived.removeAll { it.name !in files }
        val known = archived.map { it.name }.toSet()
        for (name in (files - known).sorted()) {
            val f = File(folder, name)
            val data = try { Gzip.decompress(f.readBytes()) } catch (e: Exception) { continue }
            archived.add(LogScan.scan(data, name, f.length()))
        }
        archived.sortBy { it.name }
    }

    // MARK: compressing

    /** Compresses every pending part, oldest first; then the cap and the index. [freeBytes] null: unknown (enough). */
    fun processPending(nowMs: Long, freeBytes: Long?): List<Note> {
        val notes = ArrayList<Note>()
        val pending = (folder.list() ?: emptyArray()).filter { it.startsWith("pending-") && it.endsWith(".jsonl") }.sorted()
        for (name in pending) {
            val f = File(folder, name)
            val data = try { f.readBytes() } catch (e: Exception) {
                notes.add(Note("error", "log archive: $name could not be read (LOG_ARCHIVE_READ_FAILED)")); continue
            }
            val info = LogScan.scan(data, name)
            if (info.first == null) { f.delete(); continue }
            val protected = isProtected(info, nowMs)
            val low = freeBytes != null && freeBytes < limits.minFreeBytes
            if (low && !protected) {
                if (!lowDisk) {
                    lowDisk = true
                    storageLowSince = iso(nowMs)
                    notes.add(Note("warning", String.format(Locale.US, "log archive: storage low (%.0f MB free, under %.0f MB): no new compressed parts until there is room; the raw parts go on as before",
                        (freeBytes ?: 0L) / 1e6, limits.minFreeBytes / 1e6)))
                }
                f.delete()
                notes.addAll(drop(info, "storage low", nowMs))
                continue
            }
            if (!low && lowDisk) {
                lowDisk = false
                storageLowSince = null
                notes.add(Note("info", String.format(Locale.US, "log archive: storage back above %.0f MB, compressed parts are added again", limits.minFreeBytes / 1e6)))
            }
            // Millisecond stamps: several small parts can share a second (iPhone device check 2027-01-01).
            val final = uniqueName("$PART_PREFIX${stampMillis(parse(info.first) ?: 0)}-${stampMillis(parse(info.last) ?: 0)}$PART_SUFFIX")
            try {
                val gz = Gzip.compress(data)
                if (!Gzip.decompress(gz).contentEquals(data)) throw IllegalStateException("read back differs")
                val tmp = File(folder, "$final.tmp")
                tmp.writeBytes(gz)
                if (!tmp.renameTo(File(folder, final))) throw IllegalStateException("rename failed")
                f.delete()
                info.name = final
                info.bytes = gz.size.toLong()
                archived.add(info)
                archived.sortBy { it.name }
                notes.add(Note("info", String.format(Locale.US, "log archive: %s compressed %.2f MB to %.2f MB (%.1f:1)%s", final, data.size / 1e6,
                    gz.size / 1e6, data.size.toDouble() / maxOf(gz.size, 1), if (protected) ", pinned" else "")))
            } catch (e: Exception) {
                notes.add(Note("error", "log archive: $name not compressed (${e.message}); the raw part is kept for the next try (LOG_ARCHIVE_COMPRESS_FAILED)"))
            }
        }
        notes.addAll(enforceCap(nowMs))
        notes.addAll(rebuildIndex(nowMs))
        return notes
    }

    private fun uniqueName(name: String): String {
        if (!File(folder, name).exists()) return name
        // "_0002" sorts after the plain name ("_" is after ".") and the zero-padded numbers among themselves, so the
        // archive read by name stays in time order.
        val base = name.removeSuffix(PART_SUFFIX)
        var n = 2
        fun candidate() = "${base}_${String.format(Locale.US, "%04d", n)}$PART_SUFFIX"
        while (File(folder, candidate()).exists()) n++
        return candidate()
    }

    fun enforceCap(nowMs: Long): List<Note> {
        val notes = ArrayList<Note>()
        var total = archived.sumOf { it.bytes }
        while (total > limits.capBytes) {
            var i = archived.indexOfFirst { !isProtected(it, nowMs) }
            var why = "archive over ${sizeText(limits.capBytes)}"
            if (i < 0) {
                if (total <= limits.hardCapBytes || archived.isEmpty()) break
                i = 0
                why = "archive over ${sizeText(limits.hardCapBytes)} even with only pinned parts left"
            }
            val part = archived[i]
            if (!isPart(part.name)) { archived.removeAt(i); continue }
            val wasProtected = isProtected(part, nowMs)
            File(folder, part.name).delete()
            archived.removeAt(i)
            total -= part.bytes
            notes.add(Note(if (wasProtected) "warning" else "info", String.format(Locale.US, "log archive: oldest part %s removed (%.2f MB, %s to %s): %s",
                part.name, part.bytes / 1e6, part.first ?: "?", part.last ?: "?", why)))
            parse(part.last)?.let { last ->
                if (nowMs - last < limits.wantedDays * 86_400_000) notes.add(Note("warning", String.format(Locale.US,
                    "log archive: holds under %.0f days: a part only %.1f days old was removed to stay under the cap (the log is filling fast)",
                    limits.wantedDays, (nowMs - last) / 86_400_000.0)))
            }
            notes.addAll(drop(part, why, nowMs))
        }
        return notes
    }

    private fun drop(part: PartInfo, reason: String, nowMs: Long): List<Note> {
        dropped.add(DroppedPart(part.name, part.first, part.last, part.sessions.map { it.id }, reason, iso(nowMs), part.bytes))
        val recent = part.sessions.filter { s -> parse(s.last)?.let { nowMs - it < 86_400_000 } ?: false }
        if (recent.isEmpty()) return emptyList()
        return listOf(Note("warning", "log archive: lines of session${if (recent.size == 1) "" else "s"} ${recent.joinToString { it.id }} from the last 24 h are gone (${part.name}, ${part.first ?: "?"} to ${part.last ?: "?"}, $reason) (LOG_SESSION_PART_DROPPED)"))
    }

    // MARK: pins

    fun isProtected(part: PartInfo, nowMs: Long): Boolean {
        val first = parse(part.first) ?: return false
        val last = parse(part.last) ?: return false
        if (nowMs - last >= limits.pinMaxAgeMs) return false
        return pins.any { p ->
            val from = parse(p.from); val to = parse(p.to)
            p.sentAt == null && from != null && to != null && first <= to && last >= from
        }
    }

    fun pin(reason: String, fromMs: Long, toMs: Long, nowMs: Long): List<Note> {
        val start = maxOf(fromMs, toMs - limits.maxPinSpanMs) - limits.pinBeforeMs
        val p = LogPin("${stampMillis(nowMs)}-${pins.size + 1}", reason, iso(start), iso(toMs), iso(nowMs))
        if (pins.any { it.reason == p.reason && it.from == p.from && it.to == p.to }) return emptyList()
        pins.add(p)
        val notes = ArrayList(rebuildIndex(nowMs))
        val covered = (archived + chain).filter { part ->
            val f = parse(part.first); val l = parse(part.last)
            f != null && l != null && f <= toMs && l >= start
        }.map { it.name }
        notes.add(0, Note("info", "log pinned: ${p.from} to ${p.to} ($reason); kept from the cap until sent or 30 days old; parts now: ${if (covered.isEmpty()) "none on the phone (that time is no longer in the log)" else covered.joinToString()}"))
        return notes
    }

    fun markSent(nowMs: Long): List<Note> {
        if (packagedPins.isEmpty()) return emptyList()
        var n = 0
        for (p in pins) if (p.id in packagedPins && p.sentAt == null) { p.sentAt = iso(nowMs); n++ }
        packagedPins = emptyList()
        if (n == 0) return emptyList()
        return listOf(Note("info", "log pins sent: $n; their parts are ordinary archive parts again (removed oldest first at the cap)")) + rebuildIndex(nowMs)
    }

    /** Archived parts for a package, oldest first: every protected one, then the newest others within the budget. */
    fun partsForSending(nowMs: Long): List<File> {
        val chosen = HashSet<String>()
        var budget = limits.sendBudget
        for (p in archived) if (isProtected(p, nowMs)) { chosen.add(p.name); budget -= p.bytes }
        for (p in archived.reversed()) {
            if (p.name in chosen) continue
            if (p.bytes > budget) break
            chosen.add(p.name); budget -= p.bytes
        }
        packagedPins = pins.filter { it.sentAt == null }.map { it.id }
        return archived.filter { it.name in chosen }.map { File(folder, it.name) }.filter { it.isFile }
    }

    // MARK: index

    fun rebuildIndex(nowMs: Long): List<Note> {
        val notes = ArrayList<Note>()
        val newChain = ArrayList<PartInfo>()
        for (name in LogRotation.namesOldestFirst(limits.chainCount)) {
            val f = File(diagnostics, name)
            if (!f.isFile || f.length() == 0L) continue
            val size = f.length()
            if (name != LogRotation.FILE_NAME) {
                val head = firstLineTime(f)
                val cached = chain.firstOrNull { it.rawBytes == size && it.first != null && it.first == head }
                if (cached != null) { cached.name = name; newChain.add(cached); continue }
            }
            newChain.add(LogScan.scan(f.readBytes(), name))
        }
        chain = newChain
        data class Acc(val id: String, val app: String, var first: String, var last: String, var lines: Int, var bytes: Long,
                       var minSeq: Long, var maxSeq: Long, val parts: MutableList<String>)
        val merged = LinkedHashMap<String, Acc>()
        for (part in archived.map { it.copy(name = "$FOLDER/${it.name}") } + chain) for (s in part.sessions) {
            val e = merged[s.id]
            if (e == null) merged[s.id] = Acc(s.id, s.app, s.first, s.last, s.lines, s.bytes, s.minSeq, s.maxSeq, mutableListOf(part.name))
            else {
                if (s.first < e.first) e.first = s.first
                if (s.last > e.last) e.last = s.last
                e.lines += s.lines; e.bytes += s.bytes
                if (s.minSeq > 0) e.minSeq = if (e.minSeq == 0L) s.minSeq else minOf(e.minSeq, s.minSeq)
                e.maxSeq = maxOf(e.maxSeq, s.maxSeq)
                if (part.name !in e.parts) e.parts.add(part.name)
            }
        }
        val list = merged.values.sortedBy { it.first }
        sessions = list.map { e ->
            val startMissing = e.minSeq > 1
            val missing = if (e.minSeq > 0) maxOf(0L, (e.maxSeq - e.minSeq + 1) - e.lines) else 0L
            val droppedParts = dropped.filter { e.id in it.sessions }.map { it.name }
            if (e.id !in warned && (startMissing || missing > 0 || droppedParts.isNotEmpty()) &&
                (parse(e.last)?.let { nowMs - it < 86_400_000 } == true)) {
                warned.add(e.id)
                val what = listOfNotNull(if (startMissing) "its start (lines before the first kept one)" else null,
                    if (missing > 0) "$missing lines in the middle" else null,
                    if (droppedParts.isNotEmpty()) "dropped part${if (droppedParts.size == 1) "" else "s"} ${droppedParts.joinToString()}" else null)
                notes.add(Note("warning", "log index: session ${e.id} from the last 24 h (${e.first} to ${e.last}) is incomplete on the phone: ${what.joinToString("; ")} (LOG_SESSION_INCOMPLETE)"))
            }
            JSONObject().apply {
                put("id", e.id); put("app", e.app); put("first", e.first); put("last", e.last); put("lines", e.lines); put("bytes", e.bytes)
                put("parts", JSONArray(e.parts)); put("startMissing", startMissing); put("missingLines", missing)
                put("droppedParts", JSONArray(droppedParts))
            }
        }
        val horizon = nowMs - 60L * 86_400_000
        pins.removeAll { (parse(it.pinnedAt) ?: nowMs) < horizon }
        dropped.removeAll { (parse(it.at) ?: nowMs) < horizon }
        warned.retainAll(merged.keys)
        save(notes, nowMs)
        return notes
    }

    private fun firstLineTime(f: File): String? = try {
        f.inputStream().use { input ->
            val head = ByteArray(4096)
            val n = input.read(head)
            if (n <= 0) null else {
                val nl = head.take(n).indexOf('\n'.code.toByte())
                if (nl < 0) null else LogScan.scan(head.copyOf(nl + 1), "").first
            }
        }
    } catch (e: Exception) { null }

    fun summary(nowMs: Long): String {
        val pinned = archived.count { isProtected(it, nowMs) }
        val active = pins.count { it.sentAt == null }
        return String.format(Locale.US, "log index: %d sessions; archive %d parts, %.2f MB of %s (%d pinned by %d active pin%s); raw parts %d, %.1f MB; %d dropped parts recorded",
            sessions.size, archived.size, archived.sumOf { it.bytes } / 1e6, sizeText(limits.capBytes), pinned, active, if (active == 1) "" else "s",
            chain.size, chain.sumOf { it.rawBytes } / 1e6, dropped.size) +
            (storageLowSince?.let { "; no new compressed parts since $it (storage low)" } ?: "")
    }

    companion object {
        const val FOLDER = "archive"
        const val INDEX_NAME = "log-index.json"
        const val PART_PREFIX = "app-log-"
        const val PART_SUFFIX = ".jsonl.gz"

        fun isPart(name: String) = name.startsWith(PART_PREFIX) && name.endsWith(PART_SUFFIX)

        /** "50 MB", or "8 kB" under 1 MB. */
        fun sizeText(bytes: Long): String =
            if (bytes >= 1_000_000) String.format(Locale.US, "%.0f MB", bytes / 1e6) else String.format(Locale.US, "%.0f kB", bytes / 1e3)

        private fun fmt(p: String) = SimpleDateFormat(p, Locale.US).apply { timeZone = TimeZone.getTimeZone("UTC") }
        fun iso(ms: Long): String = fmt("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").format(Date(ms))
        fun parse(s: String?): Long? {
            if (s.isNullOrEmpty()) return null
            return try { fmt("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").parse(s)?.time } catch (e: Exception) {
                try { fmt("yyyy-MM-dd'T'HH:mm:ss'Z'").parse(s)?.time } catch (e2: Exception) { null }
            }
        }
        fun stamp(iso: String?): String = parse(iso)?.let { fmt("yyyyMMdd'T'HHmmss'Z'").format(Date(it)) } ?: "unknown"
        fun stampMillis(ms: Long): String = fmt("yyyyMMdd'T'HHmmssSSS'Z'").format(Date(ms))
    }
}
