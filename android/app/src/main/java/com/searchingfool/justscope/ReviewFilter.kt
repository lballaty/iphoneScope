// File: android/app/src/main/java/com/searchingfool/justscope/ReviewFilter.kt
// Description: Pure logic of Review's "choose several photos" and "search and filter" (Design/Review-Select-And-Filter.md,
//              the single source of truth for the iPhone and Android), unit-tested on the JVM (ReviewFilterTest):
//              - ReviewSelection: select mode, ticks, Select all / none, the ones hidden by the filter, pruning;
//              - ReviewIndexEntry: what Review keeps per photo for searching (name, session, framing, configuration,
//                setup text, kind, shutter, ISO, zoom, position, aim), built from the photo's XMP and EXIF;
//              - ReviewIndexMerge: which photos still need reading, merging new reads, forgetting deleted ones;
//              - SearchText: accent- and case-insensitive matching (Czech "zabradli" finds "Zábradlí");
//              - ReviewFilter: the panel's choices (AND across sections, OR inside one), saved as JSON;
//              - FilterOptions: the values that exist in the photos (with counts), offered by the panel;
//              - RangeSnap: two-handle sliders snapped to the values present.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter)
// Created: 2026-12-25
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               build 13 J1): ReviewSelection.startEmpty (⋯ → Select photos)

package com.searchingfool.justscope

import org.json.JSONArray
import org.json.JSONObject
import java.text.Normalizer
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone

// ---- Choosing several photos -----------------------------------------------------------------------------------

/** Select mode and the ticked photos. Ticks hidden by the filter stay ticked. */
data class ReviewSelection(val active: Boolean = false, val ids: Set<Long> = emptySet()) {
    /** Long-press: select mode with that photo ticked. */
    fun start(id: Long) = ReviewSelection(true, setOf(id))
    /** ⋯ → Select photos (J1, build 13): the same select mode, nothing ticked yet. */
    fun startEmpty() = ReviewSelection(true, emptySet())
    fun toggle(id: Long) = copy(ids = if (id in ids) ids - id else ids + id)
    /** Ticks every photo shown (the filter's result); ones already ticked but hidden stay ticked. */
    fun selectAll(shown: Collection<Long>) = copy(ids = ids + shown)
    fun selectNone() = copy(ids = emptySet())
    fun end() = ReviewSelection()
    /** Ticked photos the filter hides now. */
    fun hiddenCount(shown: Collection<Long>): Int { val s = shown.toSet(); return ids.count { it !in s } }
    /** Forgets photos no longer there (deleted, or another source loaded). */
    fun prune(existing: Collection<Long>): ReviewSelection { val e = existing.toSet(); return copy(ids = ids.filterTo(HashSet()) { it in e }) }
    val count get() = ids.size
    /** Compare takes 2 to 4 photos. */
    val canCompare get() = ids.size in 2..4

    companion object {
        /** Flag/Reject on several: when every one already has the mark it is removed, else set on all. */
        fun markAll(states: Collection<Boolean>): Boolean = !(states.isNotEmpty() && states.all { it })
    }
}

// ---- Kinds -----------------------------------------------------------------------------------------------------

enum class PhotoKind(val key: String) {
    SINGLE("Single"), BURST("Burst"), STACK("Stack"), LUCKY("Lucky"), STAR_TRAILS("StarTrails"), VIDEO("Video"), TIMELAPSE("Timelapse");

    companion object {
        fun ofKey(k: String?) = entries.firstOrNull { it.key == k }

        /** A shoot mode name as written in names and settings (Single, Burst, Stack, Video, Lucky; any case). */
        fun ofMode(mode: String?): PhotoKind? = when (mode?.lowercase(Locale.ROOT)) {
            "single" -> SINGLE; "burst" -> BURST; "stack" -> STACK; "lucky" -> LUCKY; "video" -> VIDEO
            else -> null
        }
    }
}

/** What a justScope name says (PhotoNamePattern: justScope_<date>_<time>_<session>_<mode>_<number>). */
data class NameParts(val session: String?, val kind: PhotoKind?)

object ReviewNames {
    private val DAY = Regex("\\d{4}-\\d{2}-\\d{2}")

    /** The session part (dashes back to spaces) and the mode of a justScope name; null for other names. */
    fun parse(fileName: String?): NameParts? {
        val base = fileName?.substringBeforeLast('.') ?: return null
        val parts = base.split('_')
        if (parts.size < 4 || parts[0] != PhotoNamePattern.PRODUCT || !DAY.matches(parts[1])) return null
        if (parts.last().toIntOrNull() == null) return null
        val middle = parts.subList(3, parts.size - 1)
        val kind = middle.lastOrNull()?.let(PhotoKind::ofMode)
        val sessionParts = if (kind != null) middle.dropLast(1) else middle
        val session = sessionParts.joinToString("_").replace('-', ' ').trim().ifEmpty { null }
        return NameParts(session, kind)
    }

    /** The photo's name without extension, as Review shows and searches it. */
    fun base(fileName: String?) = fileName?.substringBeforeLast('.')

    /** "<folder>|<base name>": a JPEG and its RAW (DNG) share it. */
    fun pairKey(relativePath: String?, fileName: String?) = "${relativePath.orEmpty().trimEnd('/')}|${base(fileName).orEmpty()}"

    fun isRaw(fileName: String?, mime: String?) =
        mime == "image/x-adobe-dng" || fileName?.lowercase(Locale.ROOT)?.endsWith(".dng") == true
}

// ---- The index -------------------------------------------------------------------------------------------------

/** What Review keeps per photo to search and filter (cached in app storage, refreshed when the photo changes). */
data class ReviewIndexEntry(
    val id: Long,
    /** "<modified s>:<bytes>": a different value means the photo changed and is read again. */
    val signature: String,
    val name: String? = null,
    val session: String? = null,
    val framing: String? = null,
    val configuration: String? = null,
    /** Caption, record and the framing's details (scope, eyepiece, magnification, adapter, notes) for the search. */
    val text: String = "",
    val kind: PhotoKind? = null,
    val exposureNs: Long? = null,
    val iso: Int? = null,
    val zoom: Double? = null,
    val latitude: Double? = null,
    val longitude: Double? = null,
    val headingDeg: Double? = null,
    val elevationDeg: Double? = null,
    /** Whether the aim is the scope's (calibrated); false: the phone camera's; null: no aim recorded. */
    val aimFromScope: Boolean? = null,
    /** The photo carries a justScope setup record. */
    val hasRecord: Boolean = false,
    /** E23: "Scope" / "No scope" from the setup record (null for photos taken before the modes); the session log's column. */
    val scopeMode: String? = null,
) {
    val hasLocation get() = latitude != null && longitude != null

    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id); put("sig", signature)
        name?.let { put("name", it) }; session?.let { put("session", it) }; framing?.let { put("framing", it) }
        configuration?.let { put("config", it) }
        if (text.isNotEmpty()) put("text", text)
        kind?.let { put("kind", it.key) }; exposureNs?.let { put("exposureNs", it) }; iso?.let { put("iso", it) }
        zoom?.let { put("zoom", it) }; latitude?.let { put("lat", it) }; longitude?.let { put("lon", it) }
        headingDeg?.let { put("heading", it) }; elevationDeg?.let { put("elevation", it) }
        aimFromScope?.let { put("aimScope", it) }
        if (hasRecord) put("record", true)
        scopeMode?.let { put("scopeMode", it) }
    }

    companion object {
        fun fromJson(o: JSONObject): ReviewIndexEntry? = try {
            fun str(k: String) = if (o.has(k) && !o.isNull(k)) o.getString(k) else null
            fun dbl(k: String) = if (o.has(k) && !o.isNull(k)) o.getDouble(k) else null
            ReviewIndexEntry(o.getLong("id"), o.getString("sig"), str("name"), str("session"), str("framing"), str("config"),
                str("text").orEmpty(), PhotoKind.ofKey(str("kind")), if (o.has("exposureNs")) o.getLong("exposureNs") else null,
                if (o.has("iso")) o.getInt("iso") else null, dbl("zoom"), dbl("lat"), dbl("lon"), dbl("heading"), dbl("elevation"),
                if (o.has("aimScope")) o.getBoolean("aimScope") else null, o.optBoolean("record", false), str("scopeMode"))
        } catch (e: Exception) {
            null
        }

        fun signature(modifiedS: Long, bytes: Long) = "$modifiedS:$bytes"

        /**
         * The entry for one photo: [fileName] (MediaStore DISPLAY_NAME), [xmp] (the photo's XMP packet or null),
         * [exifCaption], the EXIF exposure ([exposureS] seconds), [iso] and GPS position. The setup JSON written by
         * the Android app (justscope:setup) gives framing, configuration, session, details, zoom and mode; the
         * iPhone's justscope: fields are used when there is no JSON; the name gives session and mode otherwise.
         */
        fun build(id: Long, signature: String, fileName: String?, mime: String?, xmp: String?, exifCaption: String?,
                  exposureS: Double?, iso: Int?, latitude: Double?, longitude: Double?): ReviewIndexEntry {
            val fields = ReviewMetadata.fields(xmp)
            val record = ReviewMetadata.parse(xmp, exifCaption)
            val setup = fields["setup"]?.let { runCatching { JSONObject(it) }.getOrNull() }
            val settings = setup?.optJSONObject("settings")
            val fromName = ReviewNames.parse(fileName)
            fun s(o: JSONObject?, k: String) = o?.takeIf { it.has(k) && !it.isNull(k) }?.optString(k)?.takeIf { it.isNotBlank() }
            val framing = s(setup, "framing") ?: fields["framing"] ?: fields["framingName"]
            val config = s(setup, "configuration") ?: fields["configuration"] ?: fields["configurationName"]
            val session = s(setup, "sessionName") ?: fields["sessionName"] ?: fromName?.session
            val details = setup?.optJSONObject("details")?.let { d -> d.keys().asSequence().map { k -> "$k: ${d.opt(k)}" }.toList() }.orEmpty()
            val kind = when {
                mime?.startsWith("video/") == true -> PhotoKind.VIDEO
                setup?.optBoolean("starTrails", false) == true -> PhotoKind.STAR_TRAILS
                record.caption?.contains("Star trails") == true -> PhotoKind.STAR_TRAILS
                else -> fromName?.kind ?: PhotoKind.ofMode(s(settings, "shootMode")) ?: PhotoKind.ofMode(fields["captureMode"])
            }
            val zoom = settings?.takeIf { it.has("zoom") }?.optDouble("zoom")?.takeIf { it.isFinite() } ?: fields["zoom"]?.toDoubleOrNull()
            val text = (listOfNotNull(record.caption, s(setup, "record")) + details +
                setupTextFields.mapNotNull { fields[it] }).joinToString(" \n ")
            val g = record.geoFields
            val aimSource = g["aimSource"]
            return ReviewIndexEntry(
                id, signature, ReviewNames.base(fileName), session, framing, config, text, kind,
                exposureS?.takeIf { it > 0 && it.isFinite() }?.let { Math.round(it * 1e9) },
                iso?.takeIf { it > 0 }, zoom, latitude, longitude,
                ReviewMapRule.heading(g), g["aimElevationDeg"]?.toDoubleOrNull()?.takeIf { it.isFinite() },
                when (aimSource) { null -> null; "scope" -> true; else -> false },
                setup != null || record.hasSetup,
                // E23: the Android record's "scopeMode", else the iPhone's justscope: field of the same name.
                scopeMode = s(setup, "scopeMode") ?: fields["scopeMode"],
            )
        }

        /** The iPhone writes its setup fields as justscope: fields; these are searched as text. */
        private val setupTextFields = listOf("scope", "eyepiece", "magnification", "adapter", "notes", "framingDetails")
    }
}

/** Keeping the index up to date without reading a photo twice. */
object ReviewIndexMerge {
    /** The photos to read: not in [index], or changed since (another signature). In [photos]' order. */
    fun needsRead(index: Map<Long, ReviewIndexEntry>, photos: List<Pair<Long, String>>): List<Long> =
        photos.filter { (id, sig) -> index[id]?.signature != sig }.map { it.first }

    /** [index] with [read] added or replaced and [removed] forgotten. */
    fun merge(index: Map<Long, ReviewIndexEntry>, read: Collection<ReviewIndexEntry>, removed: Collection<Long> = emptyList()): Map<Long, ReviewIndexEntry> {
        val out = HashMap(index)
        removed.forEach { out.remove(it) }
        read.forEach { out[it.id] = it }
        return out
    }

    fun toJson(index: Map<Long, ReviewIndexEntry>): String = JSONObject().put("version", VERSION)
        .put("entries", JSONArray().apply { index.values.sortedBy { it.id }.forEach { put(it.toJson()) } }).toString()

    /** The saved index; empty when missing, unreadable or of another version (then rebuilt). */
    fun fromJson(text: String?): Map<Long, ReviewIndexEntry> {
        if (text.isNullOrBlank()) return emptyMap()
        return try {
            val o = JSONObject(text)
            if (o.optInt("version") != VERSION) return emptyMap()
            val a = o.getJSONArray("entries")
            (0 until a.length()).mapNotNull { ReviewIndexEntry.fromJson(a.getJSONObject(it)) }.associateBy { it.id }
        } catch (e: Exception) {
            emptyMap()
        }
    }

    const val VERSION = 1
}

// ---- Search ----------------------------------------------------------------------------------------------------

object SearchText {
    private val MARKS = Regex("\\p{Mn}+")

    /** Lower case without accents: "Zábradlí" -> "zabradli". */
    fun normalise(s: String): String = MARKS.replace(Normalizer.normalize(s, Normalizer.Form.NFD), "").lowercase(Locale.ROOT)

    /** The words of a query, normalised. */
    fun words(query: String): List<String> = normalise(query).split(Regex("\\s+")).filter { it.isNotEmpty() }

    /** Every word of [query] appears somewhere in [haystack] (any order). An empty query matches. */
    fun matches(query: String, haystack: String): Boolean {
        val w = words(query)
        if (w.isEmpty()) return true
        val h = normalise(haystack)
        return w.all { it in h }
    }
}

// ---- The filter ------------------------------------------------------------------------------------------------

enum class DateChoice { TODAY, WEEK, MONTH, CUSTOM }
enum class MarkChoice { FLAGGED, REJECTED, UNMARKED }
enum class LocationChoice { WITH, WITHOUT }
enum class Compass { N, NE, E, SE, S, SW, W, NW;
    companion object {
        /** The 45° sector a heading falls in (N = 337.5° to 22.5°). */
        fun of(headingDeg: Double): Compass = entries[(((headingDeg % 360 + 360) % 360 + 22.5) / 45.0).toInt() % 8]
    }
}
enum class Tilt { UP, LEVEL, DOWN;
    companion object {
        /** Within ±[LEVEL_DEG] counts as level. */
        const val LEVEL_DEG = 5.0
        fun of(elevationDeg: Double): Tilt = when { elevationDeg > LEVEL_DEG -> UP; elevationDeg < -LEVEL_DEG -> DOWN; else -> LEVEL }
    }
}
enum class OtherChoice { EDITED, HAS_RAW }
enum class SortChoice { NEWEST, OLDEST }

/** An inclusive range of numbers (a slider's two handles). */
data class NumRange(val lo: Double, val hi: Double) {
    fun contains(v: Double) = v >= lo - 1e-9 * maxOf(1.0, kotlin.math.abs(lo)) && v <= hi + 1e-9 * maxOf(1.0, kotlin.math.abs(hi))
}

/** Everything a filter is evaluated against for one photo. */
data class FilterSubject(val photo: ReviewPhoto, val entry: ReviewIndexEntry?, val rejected: Boolean, val edited: Boolean, val hasRaw: Boolean) {
    val kind: PhotoKind? get() = entry?.kind ?: ReviewNames.parse(photo.name)?.kind
}

/** When "now" is and where "here" is (null: unknown, Near here then matches nothing). */
data class FilterContext(val nowMs: Long, val timeZone: TimeZone = TimeZone.getDefault(), val locale: Locale = Locale.getDefault(),
                         val here: Pair<Double, Double>? = null)

data class ReviewFilter(
    val search: String = "",
    val date: DateChoice? = null,
    /** CUSTOM: the first and last day (any time on that day, epoch ms); null = open. */
    val fromMs: Long? = null,
    val toMs: Long? = null,
    val kinds: Set<PhotoKind> = emptySet(),
    val marks: Set<MarkChoice> = emptySet(),
    val sessions: Set<String> = emptySet(),
    val framings: Set<String> = emptySet(),
    val configurations: Set<String> = emptySet(),
    /** Shutter in nanoseconds. */
    val shutter: NumRange? = null,
    val iso: NumRange? = null,
    val zoom: NumRange? = null,
    val location: Set<LocationChoice> = emptySet(),
    /** Near here: 1 or 10 km; null = off. */
    val nearKm: Int? = null,
    val compass: Set<Compass> = emptySet(),
    val tilt: Set<Tilt> = emptySet(),
    val other: Set<OtherChoice> = emptySet(),
    val sort: SortChoice = SortChoice.NEWEST,
) {
    /** How many filters are on (Sort is not a filter). */
    val activeCount: Int get() = listOf(search.isNotBlank(), date != null, kinds.isNotEmpty(), marks.isNotEmpty(), sessions.isNotEmpty(),
        framings.isNotEmpty(), configurations.isNotEmpty(), shutter != null, iso != null, zoom != null, location.isNotEmpty(),
        nearKm != null, compass.isNotEmpty(), tilt.isNotEmpty(), other.isNotEmpty()).count { it }
    val isActive get() = activeCount > 0

    /** Clear all: every filter off; the sort order stays. */
    fun cleared() = ReviewFilter(sort = sort)

    fun matches(s: FilterSubject, ctx: FilterContext): Boolean {
        val p = s.photo; val e = s.entry
        if (search.isNotBlank() && !SearchText.matches(search, listOfNotNull(p.name, e?.name, e?.session, e?.framing, e?.configuration, e?.text).joinToString(" \n "))) return false
        if (date != null && !ReviewDates.inside(date, p.takenMs, fromMs, toMs, ctx)) return false
        if (kinds.isNotEmpty() && s.kind !in kinds) return false
        if (marks.isNotEmpty()) {
            val m = when { p.favorite && MarkChoice.FLAGGED in marks -> true; s.rejected && MarkChoice.REJECTED in marks -> true
                !p.favorite && !s.rejected && MarkChoice.UNMARKED in marks -> true; else -> false }
            if (!m) return false
        }
        if (sessions.isNotEmpty() && e?.session !in sessions) return false
        if (framings.isNotEmpty() && e?.framing !in framings) return false
        if (configurations.isNotEmpty() && e?.configuration !in configurations) return false
        if (shutter != null && (e?.exposureNs == null || !shutter.contains(e.exposureNs.toDouble()))) return false
        if (iso != null && (e?.iso == null || !iso.contains(e.iso.toDouble()))) return false
        if (zoom != null && (e?.zoom == null || !zoom.contains(e.zoom))) return false
        if (location.isNotEmpty()) {
            val has = e?.hasLocation == true
            if (!((has && LocationChoice.WITH in location) || (!has && LocationChoice.WITHOUT in location))) return false
        }
        if (nearKm != null) {
            val here = ctx.here ?: return false
            if (e?.latitude == null || e.longitude == null) return false
            if (ReviewDates.distanceKm(here.first, here.second, e.latitude, e.longitude) > nearKm) return false
        }
        if (compass.isNotEmpty() && (e?.headingDeg == null || Compass.of(e.headingDeg) !in compass)) return false
        if (tilt.isNotEmpty() && (e?.elevationDeg == null || Tilt.of(e.elevationDeg) !in tilt)) return false
        if (other.isNotEmpty() && !((s.edited && OtherChoice.EDITED in other) || (s.hasRaw && OtherChoice.HAS_RAW in other))) return false
        return true
    }

    /** The photos shown: those matching, in the chosen order. */
    fun apply(subjects: List<FilterSubject>, ctx: FilterContext): List<FilterSubject> {
        val kept = if (isActive) subjects.filter { matches(it, ctx) } else subjects
        return when (sort) {
            SortChoice.NEWEST -> kept.sortedWith(compareByDescending<FilterSubject> { it.photo.takenMs }.thenByDescending { it.photo.id })
            SortChoice.OLDEST -> kept.sortedWith(compareBy<FilterSubject> { it.photo.takenMs }.thenBy { it.photo.id })
        }
    }

    /** Which sections are on, for the log (never the search text or chosen names). */
    fun logSummary(): String = buildList {
        if (search.isNotBlank()) add("search"); date?.let { add("date:${it.name.lowercase()}") }
        if (kinds.isNotEmpty()) add("kind:${kinds.size}"); if (marks.isNotEmpty()) add("marked:${marks.size}")
        if (sessions.isNotEmpty() || framings.isNotEmpty() || configurations.isNotEmpty()) add("setup:${sessions.size + framings.size + configurations.size}")
        if (shutter != null) add("shutter"); if (iso != null) add("iso"); if (zoom != null) add("zoom")
        if (location.isNotEmpty()) add("location:${location.size}"); nearKm?.let { add("near:${it}km") }
        if (compass.isNotEmpty() || tilt.isNotEmpty()) add("direction:${compass.size + tilt.size}")
        if (other.isNotEmpty()) add("other:${other.size}"); add("sort:${sort.name.lowercase()}")
    }.joinToString(",")

    fun toJson(): String = JSONObject().apply {
        put("search", search); date?.let { put("date", it.name) }; fromMs?.let { put("from", it) }; toMs?.let { put("to", it) }
        put("kinds", JSONArray(kinds.map { it.name })); put("marks", JSONArray(marks.map { it.name }))
        put("sessions", JSONArray(sessions.toList())); put("framings", JSONArray(framings.toList())); put("configs", JSONArray(configurations.toList()))
        shutter?.let { put("shutter", JSONArray(listOf(it.lo, it.hi))) }; iso?.let { put("iso", JSONArray(listOf(it.lo, it.hi))) }
        zoom?.let { put("zoom", JSONArray(listOf(it.lo, it.hi))) }
        put("location", JSONArray(location.map { it.name })); nearKm?.let { put("nearKm", it) }
        put("compass", JSONArray(compass.map { it.name })); put("tilt", JSONArray(tilt.map { it.name }))
        put("other", JSONArray(other.map { it.name })); put("sort", sort.name)
    }.toString()

    companion object {
        /** A saved filter; unknown values are skipped, an unreadable one gives no filter. */
        fun fromJson(text: String?): ReviewFilter {
            if (text.isNullOrBlank()) return ReviewFilter()
            return try {
                val o = JSONObject(text)
                fun strings(k: String): List<String> = o.optJSONArray(k)?.let { a -> (0 until a.length()).map { a.getString(it) } }.orEmpty()
                fun <E : Enum<E>> enums(k: String, values: Array<E>): Set<E> = strings(k).mapNotNullTo(LinkedHashSet()) { n -> values.firstOrNull { it.name == n } }
                fun range(k: String) = o.optJSONArray(k)?.takeIf { it.length() == 2 }?.let { NumRange(it.getDouble(0), it.getDouble(1)) }
                ReviewFilter(
                    search = o.optString("search", ""),
                    date = DateChoice.entries.firstOrNull { it.name == o.optString("date") },
                    fromMs = if (o.has("from")) o.getLong("from") else null, toMs = if (o.has("to")) o.getLong("to") else null,
                    kinds = enums("kinds", PhotoKind.entries.toTypedArray()), marks = enums("marks", MarkChoice.entries.toTypedArray()),
                    sessions = strings("sessions").toSet(), framings = strings("framings").toSet(), configurations = strings("configs").toSet(),
                    shutter = range("shutter"), iso = range("iso"), zoom = range("zoom"),
                    location = enums("location", LocationChoice.entries.toTypedArray()),
                    nearKm = if (o.has("nearKm")) o.getInt("nearKm") else null,
                    compass = enums("compass", Compass.entries.toTypedArray()), tilt = enums("tilt", Tilt.entries.toTypedArray()),
                    other = enums("other", OtherChoice.entries.toTypedArray()),
                    sort = SortChoice.entries.firstOrNull { it.name == o.optString("sort") } ?: SortChoice.NEWEST,
                )
            } catch (e: Exception) {
                ReviewFilter()
            }
        }
    }
}

object ReviewDates {
    private fun cal(ctx: FilterContext, ms: Long) = Calendar.getInstance(ctx.timeZone, ctx.locale).apply { timeInMillis = ms }
    private fun Calendar.dayStart() = apply { set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0) }

    fun startOfDay(ms: Long, ctx: FilterContext) = cal(ctx, ms).dayStart().timeInMillis
    fun endOfDay(ms: Long, ctx: FilterContext) = cal(ctx, ms).dayStart().apply { add(Calendar.DAY_OF_MONTH, 1) }.timeInMillis - 1

    /** The first day of this week in the phone's convention (Monday in Czechia, Sunday in the US). */
    fun startOfWeek(ms: Long, ctx: FilterContext): Long {
        val c = cal(ctx, ms).dayStart()
        while (c.get(Calendar.DAY_OF_WEEK) != c.firstDayOfWeek) c.add(Calendar.DAY_OF_MONTH, -1)
        return c.timeInMillis
    }

    fun startOfMonth(ms: Long, ctx: FilterContext) = cal(ctx, ms).dayStart().apply { set(Calendar.DAY_OF_MONTH, 1) }.timeInMillis

    fun inside(choice: DateChoice, takenMs: Long, fromMs: Long?, toMs: Long?, ctx: FilterContext): Boolean = when (choice) {
        DateChoice.TODAY -> takenMs >= startOfDay(ctx.nowMs, ctx)
        DateChoice.WEEK -> takenMs >= startOfWeek(ctx.nowMs, ctx)
        DateChoice.MONTH -> takenMs >= startOfMonth(ctx.nowMs, ctx)
        DateChoice.CUSTOM -> (fromMs == null || takenMs >= startOfDay(fromMs, ctx)) && (toMs == null || takenMs <= endOfDay(toMs, ctx))
    }

    /** Great-circle distance in km. */
    fun distanceKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
        val r = 6371.0088
        val dLat = Math.toRadians(lat2 - lat1); val dLon = Math.toRadians(lon2 - lon1)
        val a = kotlin.math.sin(dLat / 2).let { it * it } +
            kotlin.math.cos(Math.toRadians(lat1)) * kotlin.math.cos(Math.toRadians(lat2)) * kotlin.math.sin(dLon / 2).let { it * it }
        return 2 * r * kotlin.math.asin(kotlin.math.sqrt(a.coerceIn(0.0, 1.0)))
    }
}

// ---- What the panel offers -------------------------------------------------------------------------------------

/** The values present in the photos, with how many photos have each. */
data class FilterOptions(
    val kinds: Map<PhotoKind, Int>,
    val marks: Map<MarkChoice, Int>,
    val sessions: Map<String, Int>,
    val framings: Map<String, Int>,
    val configurations: Map<String, Int>,
    val shutters: List<Double>,
    val isos: List<Double>,
    val zooms: List<Double>,
    val location: Map<LocationChoice, Int>,
    val compass: Map<Compass, Int>,
    val tilt: Map<Tilt, Int>,
    /** Aims recorded from the scope (calibrated) and from the phone camera. */
    val aimScope: Int,
    val aimPhone: Int,
    val other: Map<OtherChoice, Int>,
) {
    companion object {
        private fun <K> counts(keys: Sequence<K?>): Map<K, Int> = keys.filterNotNull().groupingBy { it }.eachCount()

        fun from(subjects: List<FilterSubject>): FilterOptions {
            val es = subjects.asSequence().mapNotNull { it.entry }
            return FilterOptions(
                kinds = counts(subjects.asSequence().map { it.kind }).toSortedMap(compareBy { it.ordinal }),
                marks = counts(subjects.asSequence().flatMap { s ->
                    buildList { if (s.photo.favorite) add(MarkChoice.FLAGGED); if (s.rejected) add(MarkChoice.REJECTED)
                        if (!s.photo.favorite && !s.rejected) add(MarkChoice.UNMARKED) }.asSequence() }),
                sessions = counts(es.map { it.session }).toSortedMap(String.CASE_INSENSITIVE_ORDER),
                framings = counts(es.map { it.framing }).toSortedMap(String.CASE_INSENSITIVE_ORDER),
                configurations = counts(es.map { it.configuration }).toSortedMap(String.CASE_INSENSITIVE_ORDER),
                shutters = es.mapNotNull { it.exposureNs?.toDouble() }.distinct().sorted().toList(),
                isos = es.mapNotNull { it.iso?.toDouble() }.distinct().sorted().toList(),
                zooms = es.mapNotNull { it.zoom }.map { Math.round(it * 10) / 10.0 }.distinct().sorted().toList(),
                location = counts(subjects.asSequence().map { if (it.entry?.hasLocation == true) LocationChoice.WITH else LocationChoice.WITHOUT }),
                compass = counts(es.map { it.headingDeg?.let(Compass::of) }),
                tilt = counts(es.map { it.elevationDeg?.let(Tilt::of) }),
                aimScope = es.count { it.aimFromScope == true },
                aimPhone = es.count { it.aimFromScope == false },
                other = counts(subjects.asSequence().flatMap { s ->
                    buildList { if (s.edited) add(OtherChoice.EDITED); if (s.hasRaw) add(OtherChoice.HAS_RAW) }.asSequence() }),
            )
        }
    }
}

/** A two-handle slider over the values present: handles sit on those values only. */
class RangeSnap(values: Collection<Double>) {
    val values: List<Double> = values.filter { it.isFinite() }.distinct().sorted()
    val usable get() = values.size >= 2

    /** Index of the value nearest [v] (ties go to the lower one). */
    fun nearestIndex(v: Double): Int {
        if (values.isEmpty()) return 0
        var best = 0
        values.forEachIndexed { i, x -> if (kotlin.math.abs(x - v) < kotlin.math.abs(values[best] - v)) best = i }
        return best
    }

    fun snap(v: Double) = values[nearestIndex(v)]

    /** The range between two handle positions (indices, any order). */
    fun range(a: Int, b: Int): NumRange {
        val lo = minOf(a, b).coerceIn(0, values.lastIndex); val hi = maxOf(a, b).coerceIn(0, values.lastIndex)
        return NumRange(values[lo], values[hi])
    }

    /** Handle positions for [r] (null: the whole range). */
    fun indices(r: NumRange?): Pair<Int, Int> = if (r == null) 0 to values.lastIndex else nearestIndex(r.lo) to nearestIndex(r.hi)

    /** Null when the handles cover every value (the filter is then off). */
    fun rangeOrNull(a: Int, b: Int): NumRange? = if (minOf(a, b) <= 0 && maxOf(a, b) >= values.lastIndex) null else range(a, b)
}
