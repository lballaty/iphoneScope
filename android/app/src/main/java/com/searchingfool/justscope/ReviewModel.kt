// File: android/app/src/main/java/com/searchingfool/justscope/ReviewModel.kt
// Description: Pure logic of the review module (counterpart of the iPhone app's Review/ReviewRouting.swift and
//              the non-PhotoKit parts of ReviewPhotoLibrary.swift, branch release/build6), unit-tested on the JVM
//              (ReviewModelTest):
//              - ReviewSource and the "Recent" rule (as the iPhone: every photo taken in the last 24 hours, plus
//                any photo the camera reported after saving);
//              - ReviewMapRule: the Info map's zoom (2 km across, as the iPhone), the direction line and arrow
//                from the recorded heading, and when the map cannot load tiles;
//              - RejectStore (reject marks, kept by the app) and ComparePick (Compare picks two photos);
//              - ReviewMetadata: the setup record and location detail a photo carries (XMP dc:description and the
//                justscope: fields, the setup JSON as rows), read from the JPEG's APP segments;
//              - ReviewGeometry: the 100 % view's region decoding (viewport -> region of the stored picture,
//                including EXIF-rotated photos);
//              - EditOriginals and EditStart: the untouched original and the edit settings kept in app storage
//                (filesDir/review/originals/<id> and <id>.edit.json), and where an editor session starts;
//              - JustTakenRule: the "a photo just taken must already be there" verdict and log lines.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter): ReviewPhoto carries
//               name, modified time, size and type (photo index); ReviewMetadata.fields; EditOriginals.keptIds

package com.searchingfool.justscope

import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.io.InputStream
import java.util.Locale

/** Where the browser takes its photos from (labels as on the iPhone). */
enum class ReviewSource(val logName: String) {
    RECENT("Recent"), ALBUM("justScope album"), LIBRARY("All photos");

    /**
     * Whether this source shows other apps' photos, so the photo permission is asked for when it opens (as the
     * iPhone asks on opening any source). Without it the app still sees its own photos: Recent then shows only
     * those, All photos shows the "no access" message.
     */
    val needsPermission get() = this != ALBUM

    companion object {
        /**
         * The app's own folder in the gallery (MediaStore RELATIVE_PATH). Session albums sit beside it as
         * "Pictures/justScope – <session>/" (PhotoNamePattern.isAppFolder); Review's album shows them all.
         */
        const val ALBUM_PATH = "Pictures/justScope/"
    }
}

/** Access to the whole photo library. */
enum class ReviewAccess { ALLOWED, LIMITED, NOT_ALLOWED }

/** One gallery photo as the browser needs it (from MediaStore). */
data class ReviewPhoto(
    val id: Long,
    /** content:// URI as text (kept as text so this class stays JVM-testable). */
    val uri: String,
    /** When taken (DATE_TAKEN, else DATE_ADDED), epoch ms. */
    val takenMs: Long,
    /** When added to the gallery, epoch ms. */
    val addedMs: Long,
    /** Stored size (before EXIF rotation). */
    val width: Int,
    val height: Int,
    /** EXIF rotation in degrees (MediaStore ORIENTATION): 0, 90, 180, 270. */
    val orientation: Int,
    val favorite: Boolean,
    /** Saved by this app (it may write, flag and delete it without asking). */
    val owned: Boolean,
    val relativePath: String?,
    /** The gallery name with extension (MediaStore DISPLAY_NAME), e.g. justScope_2026-12-25_0922_Single_001.jpg. */
    val name: String? = null,
    /** Last change in the gallery (DATE_MODIFIED, seconds) and the file size: the photo index's signature. */
    val modifiedS: Long = 0,
    val bytes: Long = 0,
    val mime: String? = null,
) {
    /** Size as shown (after the EXIF rotation). */
    /** A justScope video (Movies/justScope; added 2026-12-30, feat/videosettings): Review's frame viewer (ReviewVideo.kt, E11). */
    val isVideo get() = mime?.startsWith("video/") == true
    val shownWidth get() = if (orientation % 180 == 90) height else width
    val shownHeight get() = if (orientation % 180 == 90) width else height
}

object ReviewRules {
    /** "Recent" covers photos taken in the last 24 hours (the iPhone's ReviewSource.recentWindow). */
    const val RECENT_WINDOW_MS = 24 * 3600 * 1000L

    /**
     * "Recent", as on the iPhone (ReviewPhotoLibrary.open(.recent): every photo of the library whose creation date
     * is later than 24 hours ago, whichever app or device took it, newest first): [candidates] taken after
     * [nowMs] - 24 h, plus any photo the camera reported after saving ([capturedIds], JustTaken), so a just-taken
     * photo is there even when its recorded time is off. Each photo once, newest first.
     */
    fun recent(candidates: List<ReviewPhoto>, nowMs: Long, capturedIds: Set<Long>): List<ReviewPhoto> =
        sorted(candidates.filter { it.takenMs > nowMs - RECENT_WINDOW_MS || it.id in capturedIds }.distinctBy { it.id })

    /** Newest first; equal times by the newer gallery entry. */
    fun sorted(list: List<ReviewPhoto>): List<ReviewPhoto> =
        list.sortedWith(compareByDescending<ReviewPhoto> { it.takenMs }.thenByDescending { it.id })

    /** The index to show after the photo at [index] was deleted, with [countAfter] left; null closes the photo. */
    fun indexAfterDelete(index: Int, countAfter: Int): Int? = if (countAfter <= 0) null else index.coerceIn(0, countAfter - 1)

    /**
     * A justScope photo: saved by this app, or in one of its album folders (Pictures/justScope…). Review deletes
     * only these (controller condition 2026-12-25); other apps' photos can be flagged, rejected and shared.
     */
    fun isJustScope(p: ReviewPhoto) = p.owned || PhotoNamePattern.isAppFolder(p.relativePath)

    /** Splits a choice into the justScope photos (deletable) and the others (left alone). */
    fun deletable(list: List<ReviewPhoto>): Pair<List<ReviewPhoto>, Int> = list.filter(::isJustScope).let { it to (list.size - it.size) }

    /** Short, stable reference to a photo for the log (its MediaStore id), never a name or place. */
    fun ref(id: Long) = "#$id"
}

/** Reject marks, kept by the app (the gallery has no "rejected"), as a set of MediaStore ids. */
class RejectStore(initial: Set<Long>, private val persist: (Set<Long>) -> Unit) {
    var ids: Set<Long> = initial
        private set

    fun isRejected(id: Long) = id in ids

    fun set(id: Long, rejected: Boolean) {
        ids = if (rejected) ids + id else ids - id
        persist(ids)
    }

    /** Forgets deleted photos. */
    fun removeAll(gone: Collection<Long>) {
        if (gone.none { it in ids }) return
        ids = ids - gone.toSet()
        persist(ids)
    }

    /** The rejected ones among [shown], in their order (for "Delete rejected (n)"). */
    fun rejectedAmong(shown: List<ReviewPhoto>) = shown.filter { it.id in ids }

    companion object {
        fun encode(ids: Set<Long>): Set<String> = ids.mapTo(HashSet()) { it.toString() }
        fun decode(saved: Set<String>?): Set<Long> = saved.orEmpty().mapNotNullTo(HashSet()) { it.toLongOrNull() }
    }
}

/** Compare: the user picks two photos. A second tap on a picked photo unpicks it. */
data class ComparePick(val picked: List<Long> = emptyList()) {
    /** The new picks, and the pair to compare once two are picked (picks then cleared). */
    fun tap(id: Long): Pair<ComparePick, Pair<Long, Long>?> {
        if (id in picked) return ComparePick(picked - id) to null
        val now = picked + id
        return if (now.size >= 2) ComparePick() to (now[0] to now[1]) else ComparePick(now) to null
    }
}

/** What a photo carries: its setup record and location detail. */
data class ReviewRecord(
    /** The caption (XMP dc:description, else EXIF ImageDescription). */
    val caption: String? = null,
    /** Setup record rows (name as recorded -> value). */
    val setupRows: List<Pair<String, String>> = emptyList(),
    /** Framing details ("name: value"), user-typed: shown, never logged. */
    val framing: List<String> = emptyList(),
    /** The justscope: location/direction fields (name -> value), e.g. aimElevationDeg. */
    val geoFields: Map<String, String> = emptyMap(),
) {
    val hasSetup get() = setupRows.isNotEmpty() || framing.isNotEmpty()
}

/** Position read from the photo's EXIF GPS tags. */
data class ReviewPosition(val latitude: Double, val longitude: Double, val altitudeM: Double? = null)

object ReviewMetadata {
    private val XMP_NS = "http://ns.adobe.com/xap/1.0/\u0000".toByteArray(Charsets.ISO_8859_1)

    /**
     * The XMP packet of a JPEG, read from its APP segments only (stops at the first non-APP marker, so only the
     * header is read, never the pixels). Null when the photo has none or is not a JPEG.
     */
    fun readXmp(input: InputStream): String? {
        fun byte(): Int = input.read().also { if (it < 0) throw java.io.EOFException() }
        try {
            if (byte() != 0xFF || byte() != 0xD8) return null
            while (true) {
                var b = byte()
                if (b != 0xFF) return null
                while (b == 0xFF) b = byte()          // fill bytes
                val marker = b
                // Header segments only (APPn, comment, tables); the first other marker ends the header.
                if (marker !in 0xE0..0xEF && marker != 0xFE && marker != 0xDB && marker != 0xC4 && marker != 0xDD) return null
                val len = (byte() shl 8) or byte()
                if (len < 2) return null
                val body = ByteArray(len - 2)
                var off = 0
                while (off < body.size) {
                    val n = input.read(body, off, body.size - off)
                    if (n < 0) return null
                    off += n
                }
                if (marker == 0xE1 && body.size >= XMP_NS.size && body.copyOfRange(0, XMP_NS.size).contentEquals(XMP_NS)) {
                    return String(body, XMP_NS.size, body.size - XMP_NS.size, Charsets.UTF_8)
                }
            }
        } catch (e: java.io.EOFException) {
            return null
        }
    }

    fun unescape(s: String): String {
        if ('&' !in s) return s
        val out = StringBuilder(s.length)
        var i = 0
        while (i < s.length) {
            val c = s[i]
            val end = if (c == '&') s.indexOf(';', i) else -1
            if (end > i && end - i <= 10) {
                val ent = s.substring(i + 1, end)
                val rep: String? = when {
                    ent == "amp" -> "&"; ent == "lt" -> "<"; ent == "gt" -> ">"; ent == "quot" -> "\""; ent == "apos" -> "'"
                    ent.startsWith("#x") -> ent.substring(2).toIntOrNull(16)?.let { String(Character.toChars(it)) }
                    ent.startsWith("#") -> ent.substring(1).toIntOrNull()?.let { String(Character.toChars(it)) }
                    else -> null
                }
                if (rep != null) { out.append(rep); i = end + 1; continue }
            }
            out.append(c); i++
        }
        return out.toString()
    }

    private val CAPTION = Regex("<dc:description>.*?<rdf:li[^>]*>(.*?)</rdf:li>", RegexOption.DOT_MATCHES_ALL)
    private val FIELD = Regex("<justscope:(\\w+)>(.*?)</justscope:\\1>", RegexOption.DOT_MATCHES_ALL)
    private val ATTR = Regex("\\bjustscope:(\\w+)=\"([^\"]*)\"")

    /**
     * The record in an XMP packet: the caption, the setup JSON (justscope:setup, written by the Android app) as
     * rows, and every other justscope: field (location and direction detail; the iPhone app writes its setup
     * fields here too, as elements or attributes). [exifCaption] is used when the XMP has no caption.
     */
    fun parse(xmp: String?, exifCaption: String? = null): ReviewRecord {
        if (xmp == null) return ReviewRecord(caption = exifCaption?.takeIf { it.isNotBlank() })
        val caption = CAPTION.find(xmp)?.groupValues?.get(1)?.let(::unescape) ?: exifCaption?.takeIf { it.isNotBlank() }
        val fields = fields(xmp)
        val setup = fields.remove("setup")
        val (rows, framing) = setup?.let(::setupRows) ?: (emptyList<Pair<String, String>>() to emptyList())
        val geo = LinkedHashMap<String, String>()
        val other = mutableListOf<Pair<String, String>>()
        fields.forEach { (k, v) -> if (isGeoField(k)) geo[k] = v else if (!v.trimStart().startsWith("<")) other += k to v }
        return ReviewRecord(caption, rows + other.sortedBy { it.first }, framing, geo)
    }

    /** Every justscope: field of an XMP packet (elements, then attributes), unescaped; the setup JSON is "setup". */
    fun fields(xmp: String?): LinkedHashMap<String, String> {
        val fields = LinkedHashMap<String, String>()
        if (xmp == null) return fields
        FIELD.findAll(xmp).forEach { fields[it.groupValues[1]] = unescape(it.groupValues[2]) }
        ATTR.findAll(xmp).forEach { fields.putIfAbsent(it.groupValues[1], unescape(it.groupValues[2])) }
        return fields
    }

    /** Location and direction fields (CaptureGeo.fields names). */
    fun isGeoField(name: String) = name.startsWith("gps") || name.startsWith("aim")

    /**
     * The setup JSON as rows: plain values under their recorded names (sorted, "app" first), lists joined, the
     * "settings" object's entries as rows, and the "details" object (the framing's user-typed details) as lines.
     */
    fun setupRows(json: String): Pair<List<Pair<String, String>>, List<String>> {
        val o = try { JSONObject(json) } catch (e: Exception) { return listOf("setup" to json) to emptyList() }
        val rows = mutableListOf<Pair<String, String>>()
        val framing = mutableListOf<String>()
        fun text(v: Any?): String = when (v) {
            null, JSONObject.NULL -> "–"
            is JSONArray -> (0 until v.length()).joinToString(", ") { text(v.opt(it)) }
            is Double -> CaptureGeo.number(v)
            else -> v.toString()
        }
        for (k in o.keys().asSequence().toList().sortedWith(compareBy({ it != "app" }, { it }))) {
            val v = o.opt(k)
            when {
                k == "details" && v is JSONObject -> v.keys().forEach { name -> framing += "$name: ${text(v.opt(name))}" }
                v is JSONObject -> v.keys().asSequence().sorted().forEach { name -> rows += name to text(v.opt(name)) }
                else -> rows += k to text(v)
            }
        }
        return rows to framing
    }
}

/** Formatting of the info sheet's values, in the phone's number format (as the iPhone's ShownNumber). */
object ReviewFormat {
    fun fixed(v: Double, decimals: Int, locale: Locale = Locale.getDefault()): String = String.format(locale, "%.${decimals}f", v)

    /** "50.08704, 14.42076" (5 decimals, about a metre), as the iPhone's info view. */
    fun position(p: ReviewPosition, locale: Locale = Locale.getDefault()) =
        "${fixed(p.latitude, 5, locale)}, ${fixed(p.longitude, 5, locale)}"

    /** geo: URI for "Show on map" (always with a dot as decimal separator). */
    fun mapUri(p: ReviewPosition): String {
        val lat = String.format(Locale.US, "%.6f", p.latitude); val lon = String.format(Locale.US, "%.6f", p.longitude)
        return "geo:$lat,$lon?q=$lat,$lon"
    }

    /** A recorded number field ("123.4") shown with [decimals] decimals in the phone's format; the text itself if not a number. */
    fun field(v: String?, decimals: Int, locale: Locale = Locale.getDefault()): String? =
        v?.let { s -> s.toDoubleOrNull()?.let { fixed(it, decimals, locale) } ?: s }
}

/**
 * The small map in Info (the iPhone shows a 2 km x 2 km MapKit region around the photo with a marker): its zoom,
 * the direction line drawn from the position when the photo recorded where it pointed, and whether tiles are
 * loaded. Pure, so it is unit-tested; ReviewMap.kt draws it with osmdroid.
 */
object ReviewMapRule {
    /** The span shown across the map, as on the iPhone (latitudinalMeters/longitudinalMeters 2000). */
    const val SPAN_M = 2000.0
    /** The direction line's length: well inside the half span, so its arrow head is on the map. */
    const val DIRECTION_M = 700.0
    private const val EARTH_R = 6_371_008.8
    /** Metres per 256-px tile pixel at zoom 0 on the equator (Web Mercator). */
    private const val M_PER_PX_Z0 = 156_543.033_92

    /**
     * The zoom at which [spanM] fills [widthDp] at [latitude] (osmdroid scales tiles to dp, so a tile is 256 dp),
     * kept within the zooms OpenStreetMap serves (2..19).
     */
    fun zoomFor(latitude: Double, widthDp: Double, spanM: Double = SPAN_M): Double {
        val cos = kotlin.math.cos(Math.toRadians(latitude.coerceIn(-85.0, 85.0)))
        val z = kotlin.math.ln(M_PER_PX_Z0 * cos * widthDp.coerceAtLeast(1.0) / spanM) / kotlin.math.ln(2.0)
        return z.coerceIn(2.0, 19.0)
    }

    /** The point [distanceM] from ([lat], [lon]) along the true bearing [bearingDeg] (great circle). */
    fun destination(lat: Double, lon: Double, bearingDeg: Double, distanceM: Double): Pair<Double, Double> {
        val d = distanceM / EARTH_R
        val b = Math.toRadians(bearingDeg)
        val p1 = Math.toRadians(lat); val l1 = Math.toRadians(lon)
        val p2 = kotlin.math.asin(kotlin.math.sin(p1) * kotlin.math.cos(d) + kotlin.math.cos(p1) * kotlin.math.sin(d) * kotlin.math.cos(b))
        val l2 = l1 + kotlin.math.atan2(kotlin.math.sin(b) * kotlin.math.sin(d) * kotlin.math.cos(p1),
            kotlin.math.cos(d) - kotlin.math.sin(p1) * kotlin.math.sin(p2))
        val lonDeg = (Math.toDegrees(l2) + 540.0) % 360.0 - 180.0
        return Math.toDegrees(p2) to lonDeg
    }

    /**
     * The direction drawn on the map: the line from the position to its end, then the arrow head's two barbs
     * (each a line from the end back towards the position, 25 degrees off the line). Null without a heading.
     * [headingDeg] must already be true north (ReviewMap turns a magnetic heading into true with the declination).
     */
    fun direction(lat: Double, lon: Double, headingDeg: Double?, lengthM: Double = DIRECTION_M): List<List<Pair<Double, Double>>>? {
        if (headingDeg == null || !headingDeg.isFinite()) return null
        val end = destination(lat, lon, headingDeg, lengthM)
        val back = (headingDeg + 180.0) % 360.0
        val barb = lengthM * 0.22
        return listOf(
            listOf(lat to lon, end),
            listOf(end, destination(end.first, end.second, back - 25.0, barb)),
            listOf(end, destination(end.first, end.second, back + 25.0, barb)),
        )
    }

    /** The recorded heading (justscope:aimHeadingDeg), null when absent or not a number. */
    fun heading(geoFields: Map<String, String>): Double? =
        geoFields["aimHeadingDeg"]?.toDoubleOrNull()?.takeIf { it.isFinite() }?.let { ((it % 360.0) + 360.0) % 360.0 }

    /** Whether the heading was recorded against true north (else magnetic: the map then needs the declination). */
    fun headingIsTrue(geoFields: Map<String, String>) = geoFields["aimHeadingReference"] == "true"

    /** Why the map is not shown, or null when it is (tiles need the internet permission and a network). */
    enum class Offline { NO_PERMISSION, NO_NETWORK }

    fun offlineReason(internetAllowed: Boolean, networkUp: Boolean): Offline? = when {
        !internetAllowed -> Offline.NO_PERMISSION
        !networkUp -> Offline.NO_NETWORK
        else -> null
    }
}

/** A pixel rectangle [l, t, r, b) (own class: android.graphics.Rect is a stub in JVM tests). */
data class PxRect(val l: Int, val t: Int, val r: Int, val b: Int) {
    val width get() = r - l
    val height get() = b - t
    fun contains(o: PxRect) = o.l >= l && o.t >= t && o.r <= r && o.b <= b
}

object ReviewGeometry {
    /**
     * The region to decode for the 100 % view: the viewport plus half a viewport on each side, inside the shown
     * picture ([shownW] x [shownH]). Keeps memory to about four viewports whatever the photo's size.
     */
    fun regionFor(viewport: PxRect, shownW: Int, shownH: Int): PxRect {
        val mx = viewport.width / 2; val my = viewport.height / 2
        return PxRect((viewport.l - mx).coerceAtLeast(0), (viewport.t - my).coerceAtLeast(0),
            (viewport.r + mx).coerceAtMost(shownW), (viewport.b + my).coerceAtMost(shownH))
    }

    /** The viewport inside the shown picture (scroll position and view size, clipped). */
    fun viewport(scrollX: Int, scrollY: Int, viewW: Int, viewH: Int, shownW: Int, shownH: Int) =
        PxRect(scrollX.coerceIn(0, shownW), scrollY.coerceIn(0, shownH),
            (scrollX + viewW).coerceIn(0, shownW), (scrollY + viewH).coerceIn(0, shownH))

    /**
     * An EXIF orientation (1–8) as a clockwise turn followed by an optional left–right mirror of the turned picture:
     * the order ReviewLoader.upright builds its matrix in. Flip picture writes the mirrored forms (2, 4, 5, 7), which
     * the decoders used to treat as plain turns (review E13 2026-12-27: Mirror photos showed unmirrored in Review).
     */
    fun exifParts(orientation: Int): Pair<Int, Boolean> = when (orientation) {
        2 -> 0 to true
        3 -> 180 to false
        4 -> 180 to true
        5 -> 90 to true
        6 -> 90 to false
        7 -> 270 to true
        8 -> 270 to false
        else -> 0 to false
    }

    /** The EXIF orientation for a plain clockwise turn (MediaStore's ORIENTATION column, which has no mirror). */
    fun exifForDegrees(degrees: Int): Int = when (((degrees % 360) + 360) % 360) {
        90 -> 6
        180 -> 3
        270 -> 8
        else -> 1
    }

    /**
     * The stored-picture rectangle that shows as [shown] after EXIF [orientation] (1–8, mirrored forms included).
     * [storedW] x [storedH] is the stored size. The mirror comes last, so it is undone first, across the turned width.
     */
    fun storedRectExif(shown: PxRect, orientation: Int, storedW: Int, storedH: Int): PxRect {
        val (deg, mirror) = exifParts(orientation)
        val turnedW = if (deg % 180 == 90) storedH else storedW
        val unmirrored = if (mirror) PxRect(turnedW - shown.r, shown.t, turnedW - shown.l, shown.b) else shown
        return storedRect(unmirrored, deg, storedW, storedH)
    }

    /**
     * The stored-picture rectangle that shows as [shown] after an EXIF rotation of [orientation] degrees
     * clockwise. [storedW] x [storedH] is the stored (unrotated) size.
     */
    fun storedRect(shown: PxRect, orientation: Int, storedW: Int, storedH: Int): PxRect = when (orientation) {
        90 -> PxRect(shown.t, storedH - shown.r, shown.b, storedH - shown.l)
        180 -> PxRect(storedW - shown.r, storedH - shown.b, storedW - shown.l, storedH - shown.t)
        270 -> PxRect(storedW - shown.b, shown.l, storedW - shown.t, shown.r)
        else -> shown
    }
}

/** An edit's saved state beside the original: the settings and how many bytes the edited photo had when written. */
data class EditSidecar(val edits: PhotoEdits, val writtenBytes: Long) {
    fun toJson(): String = JSONObject(edits.toJson()).put("writtenBytes", writtenBytes).toString()

    companion object {
        fun fromJson(text: String): EditSidecar? {
            val edits = PhotoEdits.fromJson(text) ?: return null
            val written = try { JSONObject(text).optLong("writtenBytes", -1) } catch (e: Exception) { -1L }
            return EditSidecar(edits, written)
        }
    }
}

/**
 * The untouched originals of photos edited in the app, and their edit settings, in [dir]
 * (filesDir/review/originals): "<id>" holds the original bytes, "<id>.edit.json" the settings.
 */
class EditOriginals(private val dir: File) {
    fun original(id: Long) = File(dir, id.toString())
    fun sidecar(id: Long) = File(dir, PhotoEdits.sidecarName(id.toString()))
    fun hasOriginal(id: Long) = original(id).isFile && original(id).length() > 0

    /** The photos with a kept original (edited in the app), in one directory listing (the "Edited" filter). */
    fun keptIds(): Set<Long> = dir.listFiles()?.filter { it.isFile && it.length() > 0 }?.mapNotNullTo(HashSet()) { it.name.toLongOrNull() }.orEmpty()

    /**
     * Keeps [source] as the original of [id] (written to a temporary file first, then renamed, so a half-copied
     * original never replaces a good one). Returns the number of bytes kept.
     */
    fun keep(id: Long, source: InputStream): Long {
        dir.mkdirs()
        val tmp = File(dir, "$id.tmp")
        val n = tmp.outputStream().use { source.copyTo(it) }
        if (n <= 0) { tmp.delete(); throw java.io.IOException("the original is empty") }
        val target = original(id)
        if (target.exists() && !target.delete()) { tmp.delete(); throw java.io.IOException("could not replace the kept original") }
        if (!tmp.renameTo(target)) { tmp.delete(); throw java.io.IOException("could not keep the original") }
        return n
    }

    fun writeSidecar(id: Long, s: EditSidecar) {
        dir.mkdirs()
        val tmp = File(dir, "$id.edit.tmp")
        tmp.writeText(s.toJson())
        val target = sidecar(id)
        if (target.exists()) target.delete()
        if (!tmp.renameTo(target)) { tmp.delete(); throw java.io.IOException("could not save the edit settings") }
    }

    /** The saved settings; null when none or unreadable (a different format or version is not reopened). */
    fun readSidecar(id: Long): EditSidecar? = sidecar(id).takeIf { it.isFile }?.let { f ->
        try { EditSidecar.fromJson(f.readText()) } catch (e: Exception) { null }
    }

    /** Removes the kept original and the settings of [id] (after a revert or a delete). Returns what was removed. */
    fun remove(id: Long): Int = listOf(original(id), sidecar(id)).count { it.exists() && it.delete() }

    fun readOriginal(id: Long): ByteArray = original(id).readBytes()
}

/** Where an editor session starts. */
data class EditStart(
    /** Read the pixels from the kept original (else from the gallery photo as it is now). */
    val fromOriginal: Boolean,
    /** The settings the sliders open with. */
    val edits: PhotoEdits,
    /** The gallery photo was changed by another app after the last save here: it becomes the new base. */
    val changedElsewhere: Boolean,
) {
    companion object {
        /**
         * [hasOriginal]: an original is kept; [sidecar]: the saved settings; [currentBytes]: the gallery photo's
         * size now. When the photo no longer has the size written by the last save, another app changed it: the
         * edit starts from the photo as it is now, with no settings, and Save keeps it as the new original.
         */
        fun decide(hasOriginal: Boolean, sidecar: EditSidecar?, currentBytes: Long): EditStart = when {
            !hasOriginal -> EditStart(false, PhotoEdits.NONE, false)
            sidecar == null -> EditStart(true, PhotoEdits.NONE, false)
            sidecar.writtenBytes > 0 && currentBytes > 0 && sidecar.writtenBytes != currentBytes ->
                EditStart(false, PhotoEdits.NONE, true)
            else -> EditStart(true, sidecar.edits, false)
        }
    }
}

/** "A photo just taken must already be there" (operator, 2026-12-14; ReviewRouting.swift's JustTaken). */
object JustTakenRule {
    /** How long a just-saved photo may take to show in the gallery before it counts as missing. */
    const val LIMIT_MS = 10_000L
    const val POLL_MS = 250L

    enum class Verdict { ARRIVED, WAITING, MISSING }

    fun verdict(found: Boolean, elapsedMs: Long, limitMs: Long = LIMIT_MS): Verdict = when {
        found -> Verdict.ARRIVED
        elapsedMs >= limitMs -> Verdict.MISSING
        else -> Verdict.WAITING
    }

    private fun s(ms: Long) = String.format(Locale.US, "%.2f", ms / 1000.0)

    /** The always-on arrival line. [takenAtMs]: the shutter time (0 when unknown). */
    fun arrivedLine(ref: String, takenAtMs: Long, savedMs: Long, foundMs: Long): String =
        "just-taken: $ref in the gallery, found ${s(foundMs - savedMs)} s after saving" +
            if (takenAtMs > 0) ", ${s(foundMs - takenAtMs)} s after the shutter" else ", shutter time unknown"

    fun missingLine(ref: String, takenAtMs: Long, savedMs: Long, nowMs: Long): String =
        "just-taken: $ref NOT in the gallery ${s(nowMs - savedMs)} s after saving" +
            (if (takenAtMs > 0) " (${s(nowMs - takenAtMs)} s after the shutter)" else " (shutter time unknown)") +
            "; review would not show it"
}
