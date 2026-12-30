// File: android/app/src/main/java/com/searchingfool/justscope/ReviewLibrary.kt
// Description: The review module's gallery layer (counterpart of the iPhone app's Review/ReviewPhotoLibrary.swift,
//              branch release/build6), on MediaStore:
//              - the three sources: Recent (as the iPhone: every gallery photo taken in the last 24 hours, plus
//                the photos JustTaken reported; only the app's own without the photo permission), the app's own
//                folder Pictures/justScope (readable without any permission: the app's own items) and the whole
//                library (READ_MEDIA_IMAGES, or the photos the user picked on Android 14+; READ_EXTERNAL_STORAGE
//                on 11-12);
//              - thumbnails, the photo fitted to the screen, and a region decoder for the 100 % view;
//              - flag (MediaStore IS_FAVORITE; the system asks for photos of other apps), reject (kept by the app in
//                SharedPreferences), delete (always through the system's confirmation);
//              - the setup record and location a photo carries (EXIF GPS + XMP, ReviewMetadata);
//              - writing new bytes over a gallery photo (Edit, Revert).
//              Every open, load, change and failure writes a "review.*" line to DiagnosticsLog with counts, ids and
//              timings, never coordinates or user-typed names.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24
// Last Updated: 2026-12-25 by Claude Opus 5.5 (iphonescope lead-f11abb, android-review-filter): names, modified
//               time, size and type per photo; flag/reject several; the photo index's per-photo read
// Last Updated: 2026-12-30 by Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb worker,
//               feat/videosettings): justScope's own videos in every source (Recent: last 24 hours), their first frame as
//               the fitted picture, their setup record from the MP4's XMP box (J10/E11, ReviewVideo.kt)

package com.searchingfool.justscope

import android.Manifest
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.IntentSender
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapRegionDecoder
import android.graphics.Rect
import android.net.Uri
import android.os.Build
import android.os.Process
import android.os.SystemClock
import android.provider.MediaStore
import android.util.LruCache
import android.util.Size
import androidx.exifinterface.media.ExifInterface
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.IOException
import java.util.Collections

/** This app run: the photos the camera reported after saving (JustTaken), always part of Recent. */
object ReviewSession {
    val capturedIds: MutableSet<Long> = Collections.synchronizedSet(HashSet())

    private val _arrivals = MutableStateFlow(0)
    /** Bumped each time a just-saved photo is found in the gallery, so an open browser reloads. */
    val arrivals: StateFlow<Int> = _arrivals

    fun noteArrived(id: Long?) {
        if (id != null) capturedIds += id
        _arrivals.value = _arrivals.value + 1
    }
}

class ReviewLibrary(private val context: Context) {
    private val resolver get() = context.contentResolver
    private val prefs = context.getSharedPreferences("review", Context.MODE_PRIVATE)
    val rejects = RejectStore(RejectStore.decode(prefs.getStringSet(REJECTED_KEY, null))) { ids ->
        prefs.edit().putStringSet(REJECTED_KEY, RejectStore.encode(ids)).apply()
    }
    val originals = EditOriginals(java.io.File(context.filesDir, "review/originals"))

    companion object {
        private const val REJECTED_KEY = "rejectedIds"
        private val collection: Uri get() = MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)

        /** Thumbnails of the grid (about 24 MB). */
        private val thumbCache = object : LruCache<Long, Bitmap>(24 * 1024 * 1024) {
            override fun sizeOf(key: Long, value: Bitmap) = value.allocationByteCount
        }

        fun uriOf(id: Long): Uri = ContentUris.withAppendedId(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL), id)

        /** The permissions to ask for the whole library on this Android version. */
        fun libraryPermissions(): Array<String> = when {
            Build.VERSION.SDK_INT >= 34 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES, Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED)
            Build.VERSION.SDK_INT >= 33 -> arrayOf(Manifest.permission.READ_MEDIA_IMAGES)
            else -> arrayOf(Manifest.permission.READ_EXTERNAL_STORAGE)
        }

        fun ms(since: Long) = SystemClock.elapsedRealtime() - since
    }

    // ---- Access ------------------------------------------------------------------------------------------------

    fun libraryAccess(): ReviewAccess {
        fun has(p: String) = context.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED
        return when {
            Build.VERSION.SDK_INT >= 33 && has(Manifest.permission.READ_MEDIA_IMAGES) -> ReviewAccess.ALLOWED
            Build.VERSION.SDK_INT >= 34 && has(Manifest.permission.READ_MEDIA_VISUAL_USER_SELECTED) -> ReviewAccess.LIMITED
            Build.VERSION.SDK_INT < 33 && has(Manifest.permission.READ_EXTERNAL_STORAGE) -> ReviewAccess.ALLOWED
            else -> ReviewAccess.NOT_ALLOWED
        }
    }

    // ---- Browsing ----------------------------------------------------------------------------------------------

    /** The photos of [source], newest first. Throws on a gallery failure (the caller logs and shows it). */
    fun open(source: ReviewSource): List<ReviewPhoto> {
        val t0 = SystemClock.elapsedRealtime()
        val list = when (source) {
            ReviewSource.LIBRARY -> ReviewRules.sorted(query(null, null))
            ReviewSource.ALBUM -> ReviewRules.sorted(queryAlbum())
            ReviewSource.RECENT -> {
                // The whole gallery (only the app's own photos without the photo permission), last 24 hours. The
                // query is wide (taken or added in the window) and the rule decides by the time taken.
                val now = System.currentTimeMillis()
                val since = now - ReviewRules.RECENT_WINDOW_MS
                val captured = ReviewSession.capturedIds.toSet()
                ReviewRules.recent(query("${MediaStore.Images.Media.DATE_TAKEN} > ? OR ${MediaStore.Images.Media.DATE_ADDED} > ?",
                    arrayOf(since.toString(), (since / 1000).toString())) + queryIds(captured), now, captured)
            }
        }
        // justScope's own videos (J10/E11): in every source, the last 24 hours only in Recent. The app reads its own
        // videos without any permission; other apps' videos are not shown.
        val videos = runCatching { queryOwnVideos() }.onFailure {
            DiagnosticsLog.warn("review.videos_failed", mapOf("exception" to it.javaClass.simpleName, "message" to it.message))
        }.getOrDefault(emptyList()).let { v ->
            if (source == ReviewSource.RECENT) v.filter { it.takenMs > System.currentTimeMillis() - ReviewRules.RECENT_WINDOW_MS } else v
        }
        val all = if (videos.isEmpty()) list else ReviewRules.sorted(list + videos)
        val newest = all.firstOrNull()?.let { "${(System.currentTimeMillis() - it.takenMs) / 1000} s ago" } ?: "none"
        DiagnosticsLog.info("review.open", mapOf("source" to source.logName, "photos" to list.size, "videos" to videos.size, "newest_taken" to newest,
            "own" to all.count { it.owned }, "access" to libraryAccess().name, "ms" to ms(t0)))
        return all
    }

    /** justScope's videos (Movies/justScope and session folders), the app's own only. */
    private fun queryOwnVideos(ids: Set<Long>? = null): List<ReviewPhoto> {
        val col = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL)
        val projection = arrayOf(MediaStore.Video.Media._ID, MediaStore.Video.Media.DATE_TAKEN, MediaStore.Video.Media.DATE_ADDED,
            MediaStore.Video.Media.WIDTH, MediaStore.Video.Media.HEIGHT, MediaStore.Video.Media.ORIENTATION,
            MediaStore.Video.Media.IS_FAVORITE, MediaStore.Video.Media.OWNER_PACKAGE_NAME, MediaStore.Video.Media.RELATIVE_PATH,
            MediaStore.Video.Media.DISPLAY_NAME, MediaStore.Video.Media.DATE_MODIFIED, MediaStore.Video.Media.SIZE,
            MediaStore.Video.Media.MIME_TYPE)
        val (sel, args) = if (ids != null) "${MediaStore.Video.Media._ID} IN (${ids.joinToString(",") { "?" }})" to ids.map { it.toString() }.toTypedArray()
            else "${MediaStore.Video.Media.OWNER_PACKAGE_NAME} = ?" to arrayOf(context.packageName)
        val out = ArrayList<ReviewPhoto>()
        resolver.query(col, projection, sel, args, "${MediaStore.Video.Media.DATE_ADDED} DESC")?.use { c ->
            while (c.moveToNext()) {
                val id = c.getLong(0)
                val added = c.getLong(2) * 1000
                val taken = if (c.isNull(1)) added else c.getLong(1).takeIf { it > 0 } ?: added
                val mime = c.getString(12) ?: "video/mp4"
                out += ReviewPhoto(id, ContentUris.withAppendedId(col, id).toString(), taken, added, c.getInt(3), c.getInt(4),
                    ((c.getInt(5) % 360) + 360) % 360, c.getInt(6) == 1, c.getString(7) == context.packageName,
                    c.getString(8), c.getString(9), c.getLong(10), c.getLong(11), if (mime.startsWith("video/")) mime else "video/mp4")
            }
        }
        return out
    }

    /**
     * Every justScope album (2026-12-25, as the iPhone's 28f26fc): Pictures/justScope and each session's
     * Pictures/justScope – … folder. The query is wide ("Pictures/justScope…"); PhotoNamePattern.isAppFolder decides.
     */
    private fun queryAlbum(): List<ReviewPhoto> {
        val all = query("${MediaStore.Images.Media.RELATIVE_PATH} LIKE ?", arrayOf(ReviewSource.ALBUM_PATH.trimEnd('/') + "%"))
        val mine = all.filter { PhotoNamePattern.isAppFolder(it.relativePath) }
        DiagnosticsLog.info("review.albums", mapOf("folders" to mine.mapNotNull { it.relativePath }.distinct().size, "photos" to mine.size))
        return mine
    }

    private fun queryIds(ids: Set<Long>): List<ReviewPhoto> {
        if (ids.isEmpty()) return emptyList()
        val list = ids.toList()
        return query("${MediaStore.Images.Media._ID} IN (${list.joinToString(",") { "?" }})", list.map { it.toString() }.toTypedArray())
    }

    private fun query(selection: String?, args: Array<String>?): List<ReviewPhoto> {
        val projection = arrayOf(MediaStore.Images.Media._ID, MediaStore.Images.Media.DATE_TAKEN, MediaStore.Images.Media.DATE_ADDED,
            MediaStore.Images.Media.WIDTH, MediaStore.Images.Media.HEIGHT, MediaStore.Images.Media.ORIENTATION,
            MediaStore.Images.Media.IS_FAVORITE, MediaStore.Images.Media.OWNER_PACKAGE_NAME, MediaStore.Images.Media.RELATIVE_PATH,
            MediaStore.Images.Media.DISPLAY_NAME, MediaStore.Images.Media.DATE_MODIFIED, MediaStore.Images.Media.SIZE,
            MediaStore.Images.Media.MIME_TYPE)
        val out = ArrayList<ReviewPhoto>()
        resolver.query(collection, projection, selection, args, "${MediaStore.Images.Media.DATE_ADDED} DESC")?.use { c ->
            val iId = c.getColumnIndexOrThrow(MediaStore.Images.Media._ID)
            val iTaken = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_TAKEN)
            val iAdded = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_ADDED)
            val iW = c.getColumnIndexOrThrow(MediaStore.Images.Media.WIDTH)
            val iH = c.getColumnIndexOrThrow(MediaStore.Images.Media.HEIGHT)
            val iO = c.getColumnIndexOrThrow(MediaStore.Images.Media.ORIENTATION)
            val iFav = c.getColumnIndexOrThrow(MediaStore.Images.Media.IS_FAVORITE)
            val iOwner = c.getColumnIndexOrThrow(MediaStore.Images.Media.OWNER_PACKAGE_NAME)
            val iPath = c.getColumnIndexOrThrow(MediaStore.Images.Media.RELATIVE_PATH)
            val iName = c.getColumnIndexOrThrow(MediaStore.Images.Media.DISPLAY_NAME)
            val iMod = c.getColumnIndexOrThrow(MediaStore.Images.Media.DATE_MODIFIED)
            val iSize = c.getColumnIndexOrThrow(MediaStore.Images.Media.SIZE)
            val iMime = c.getColumnIndexOrThrow(MediaStore.Images.Media.MIME_TYPE)
            while (c.moveToNext()) {
                val id = c.getLong(iId)
                val added = c.getLong(iAdded) * 1000
                val taken = if (c.isNull(iTaken)) added else c.getLong(iTaken).takeIf { it > 0 } ?: added
                out += ReviewPhoto(id, uriOf(id).toString(), taken, added, c.getInt(iW), c.getInt(iH),
                    ((c.getInt(iO) % 360) + 360) % 360, c.getInt(iFav) == 1, c.getString(iOwner) == context.packageName,
                    c.getString(iPath), c.getString(iName), c.getLong(iMod), c.getLong(iSize), c.getString(iMime))
            }
        } ?: throw IOException("the gallery gave no answer")
        return out
    }

    /** The current state of one photo (after a flag or an edit); null when it is gone. */
    fun refreshed(p: ReviewPhoto): ReviewPhoto? =
        if (p.isVideo) queryOwnVideos(setOf(p.id)).firstOrNull() else queryIds(setOf(p.id)).firstOrNull()

    // ---- Loading -----------------------------------------------------------------------------------------------

    fun thumbnail(p: ReviewPhoto, sidePx: Int): Bitmap? {
        thumbCache.get(p.id)?.let { return it }
        return try {
            resolver.loadThumbnail(Uri.parse(p.uri), Size(sidePx, sidePx), null).also { thumbCache.put(p.id, it) }
        } catch (e: Exception) {
            DiagnosticsLog.warn("review.thumbnail_failed", mapOf("photo" to ReviewRules.ref(p.id), "exception" to e.javaClass.simpleName,
                "message" to e.message))
            null
        }
    }

    fun forgetThumbnail(id: Long) { thumbCache.remove(id) }

    /** The whole photo, upright, decoded at about [maxSide] pixels on its longer side (power-of-two sampling). */
    fun fitted(p: ReviewPhoto, maxSide: Int): Bitmap? {
        // A video (compare, the hold overlay): its first frame, upright (ReviewVideo.kt).
        if (p.isVideo) return VideoFrames.frame(context, Uri.parse(p.uri), 0L, maxSide)
        val t0 = SystemClock.elapsedRealtime()
        val uri = Uri.parse(p.uri)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, bounds) }
        if (bounds.outWidth <= 0) {
            DiagnosticsLog.error("review.load_failed", mapOf("code" to "REVIEW_LOAD_FAILED", "photo" to ReviewRules.ref(p.id), "what" to "fit, bounds"))
            return null
        }
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / (sample * 2) >= maxSide) sample *= 2
        val raw = resolver.openInputStream(uri)?.use { BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample }) }
        if (raw == null) {
            DiagnosticsLog.error("review.load_failed", mapOf("code" to "REVIEW_LOAD_FAILED", "photo" to ReviewRules.ref(p.id), "what" to "fit"))
            return null
        }
        val out = ReviewLoader.upright(raw, orientationOf(p))
        DiagnosticsLog.info("review.load", mapOf("photo" to ReviewRules.ref(p.id), "what" to "fit", "px" to "${out.width}x${out.height}",
            "of" to "${p.shownWidth}x${p.shownHeight}", "ms" to ms(t0)))
        return out
    }

    /**
     * The full EXIF orientation (1–8, mirrored forms included) read from the file itself (MediaStore's ORIENTATION
     * column can lag behind a rewrite until the gallery rescans it, and holds no mirror); the column's plain turn when
     * the file cannot be read. Flip picture writes mirrored orientations (review E13 2026-12-27).
     */
    fun orientationOf(p: ReviewPhoto): Int = try {
        resolver.openInputStream(Uri.parse(p.uri))?.use {
            ExifInterface(it).getAttributeInt(ExifInterface.TAG_ORIENTATION, ExifInterface.ORIENTATION_NORMAL)
        } ?: ReviewGeometry.exifForDegrees(p.orientation)
    } catch (e: Exception) {
        ReviewGeometry.exifForDegrees(p.orientation)
    }

    /** The 100 % view's source: a region decoder (close it with [close]), the photo's EXIF orientation and shown size. */
    class RegionSource(val decoder: BitmapRegionDecoder, val orientation: Int) {
        val rotation get() = ReviewGeometry.exifParts(orientation).first
        val shownWidth get() = if (rotation % 180 == 90) decoder.height else decoder.width
        val shownHeight get() = if (rotation % 180 == 90) decoder.width else decoder.height
        fun close() { runCatching { decoder.recycle() } }
    }

    fun regionSource(p: ReviewPhoto): RegionSource? = try {
        val orientation = orientationOf(p)
        resolver.openInputStream(Uri.parse(p.uri))?.use { s ->
            if (Build.VERSION.SDK_INT >= 31) BitmapRegionDecoder.newInstance(s)
            else @Suppress("DEPRECATION") BitmapRegionDecoder.newInstance(s, false)
        }?.let { RegionSource(it, orientation) }
    } catch (e: Exception) {
        DiagnosticsLog.error("review.load_failed", mapOf("code" to "REVIEW_LOAD_FAILED", "photo" to ReviewRules.ref(p.id), "what" to "100 %"), e)
        null
    }

    /** The [shown] region (in the upright picture) at full resolution, upright. */
    fun decodeRegion(src: RegionSource, shown: PxRect): Bitmap? {
        val dec = src.decoder
        val s = ReviewGeometry.storedRectExif(shown, src.orientation, dec.width, dec.height)
        if (s.width <= 0 || s.height <= 0) return null
        val raw = dec.decodeRegion(Rect(s.l, s.t, s.r, s.b), null) ?: return null
        return ReviewLoader.upright(raw, src.orientation)
    }

    // ---- Info --------------------------------------------------------------------------------------------------

    class Info(val record: ReviewRecord, val position: ReviewPosition?, val edited: Boolean, val bytes: Long)

    /** The setup record and location the photo carries. */
    fun info(p: ReviewPhoto): Info {
        val t0 = SystemClock.elapsedRealtime()
        val uri = Uri.parse(p.uri)
        var position: ReviewPosition? = null
        var exifCaption: String? = null
        var bytes = -1L
        // A video: its setup record is the MP4's XMP box (Mp4Xmp), location in its justscope:gps fields.
        if (p.isVideo) {
            val xmp = resolver.openFileDescriptor(uri, "r")?.use { pfd ->
                bytes = pfd.statSize
                java.io.FileInputStream(pfd.fileDescriptor).channel.use { Mp4Xmp.read(it) }
            }
            val record = ReviewMetadata.parse(xmp, null)
            DiagnosticsLog.info("review.info", mapOf("photo" to ReviewRules.ref(p.id), "video" to true, "setup_rows" to record.setupRows.size,
                "caption" to (record.caption != null), "geo_fields" to record.geoFields.size, "bytes" to bytes, "ms" to ms(t0)))
            return Info(record, null, false, bytes)
        }
        resolver.openFileDescriptor(uri, "r")?.use { pfd ->
            bytes = pfd.statSize
            val exif = ExifInterface(pfd.fileDescriptor)
            exifCaption = exif.getAttribute(ExifInterface.TAG_IMAGE_DESCRIPTION)
            exif.latLong?.let { ll ->
                val alt = exif.getAttributeDouble(ExifInterface.TAG_GPS_ALTITUDE, Double.NaN).takeIf {
                    it.isFinite() && exif.getAttribute(ExifInterface.TAG_GPS_ALTITUDE) != null
                }?.let { a -> if (exif.getAttributeInt(ExifInterface.TAG_GPS_ALTITUDE_REF, 0) == 1) -a else a }
                position = ReviewPosition(ll[0], ll[1], alt)
            }
        } ?: throw IOException("could not open the photo")
        val xmp = resolver.openInputStream(uri)?.use { ReviewMetadata.readXmp(it.buffered()) }
        val record = ReviewMetadata.parse(xmp, exifCaption)
        val edited = originals.hasOriginal(p.id)
        // Never the coordinates or the record's text: counts and presence only.
        DiagnosticsLog.info("review.info", mapOf("photo" to ReviewRules.ref(p.id), "setup_rows" to record.setupRows.size,
            "framing_lines" to record.framing.size, "caption" to (record.caption != null), "location" to (position != null),
            "geo_fields" to record.geoFields.size, "edited" to edited, "bytes" to bytes, "ms" to ms(t0)))
        return Info(record, position, edited, bytes)
    }

    // ---- Flag, reject, delete ----------------------------------------------------------------------------------

    /**
     * Sets Favourite (= Flag). Own photos are changed directly; for other apps' photos the returned IntentSender
     * must be launched (the system asks). Returns null when done.
     */
    fun setFlagged(p: ReviewPhoto, flagged: Boolean): IntentSender? {
        val uri = Uri.parse(p.uri)
        try {
            val n = resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_FAVORITE, if (flagged) 1 else 0) }, null, null)
            if (n > 0) {
                DiagnosticsLog.info("review.flag", mapOf("photo" to ReviewRules.ref(p.id), "flagged" to flagged, "how" to "direct"))
                return null
            }
        } catch (e: SecurityException) {
            // Not this app's photo: the system's request below.
        }
        DiagnosticsLog.info("review.flag_request", mapOf("photo" to ReviewRules.ref(p.id), "flagged" to flagged))
        return MediaStore.createFavoriteRequest(resolver, listOf(uri), flagged).intentSender
    }

    /**
     * Flag or unflag several photos: the app's own directly, the rest with one system request (returned; launch it).
     * Returns null when all were changed directly. Logs counts only.
     */
    fun setFlaggedMany(list: List<ReviewPhoto>, flagged: Boolean): IntentSender? {
        val asks = ArrayList<Uri>()
        var direct = 0
        list.forEach { p ->
            val uri = Uri.parse(p.uri)
            val n = try {
                resolver.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_FAVORITE, if (flagged) 1 else 0) }, null, null)
            } catch (e: SecurityException) {
                0
            }
            if (n > 0) direct++ else asks += uri
        }
        DiagnosticsLog.info("review.flag_many", mapOf("photos" to list.size, "flagged" to flagged, "direct" to direct, "system_request" to asks.size))
        return if (asks.isEmpty()) null else MediaStore.createFavoriteRequest(resolver, asks, flagged).intentSender
    }

    /** Reject or keep several photos (one write of the marks). */
    fun setRejectedMany(list: List<ReviewPhoto>, rejected: Boolean) {
        list.forEach { rejects.set(it.id, rejected) }
        DiagnosticsLog.info("review.reject_many", mapOf("photos" to list.size, "rejected" to rejected, "rejected_total" to rejects.ids.size))
    }

    /** Which of [ids] are still in the gallery (after a delete, to count what the system did not remove). */
    fun stillThere(ids: Collection<Long>): Set<Long> = queryIds(ids.toSet()).mapTo(HashSet()) { it.id }

    /**
     * What the photo index keeps for [p]: its XMP (header only), EXIF exposure, ISO and position. Throws when the
     * photo cannot be read (the caller counts and logs it).
     */
    fun indexEntry(p: ReviewPhoto): ReviewIndexEntry {
        val uri = Uri.parse(p.uri)
        var exposure: Double? = null; var iso: Int? = null; var lat: Double? = null; var lon: Double? = null; var caption: String? = null
        if (p.isVideo) {
            // A video's record is its MP4 XMP box; it has no EXIF.
            val xmp = resolver.openFileDescriptor(uri, "r")?.use { pfd -> java.io.FileInputStream(pfd.fileDescriptor).channel.use { Mp4Xmp.read(it) } }
            return ReviewIndexEntry.build(p.id, ReviewIndexEntry.signature(p.modifiedS, p.bytes), p.name, p.mime, xmp, null, null, null, null, null)
        }
        resolver.openFileDescriptor(uri, "r")?.use { pfd ->
            val exif = ExifInterface(pfd.fileDescriptor)
            exposure = exif.getAttributeDouble(ExifInterface.TAG_EXPOSURE_TIME, Double.NaN).takeIf { it.isFinite() && it > 0 }
            iso = exif.getAttributeInt(ExifInterface.TAG_PHOTOGRAPHIC_SENSITIVITY, 0).takeIf { it > 0 }
            exif.latLong?.let { lat = it[0]; lon = it[1] }
            caption = exif.getAttribute(ExifInterface.TAG_IMAGE_DESCRIPTION)
        } ?: throw IOException("could not open the photo")
        val xmp = if (ReviewNames.isRaw(p.name, p.mime)) null else resolver.openInputStream(uri)?.use { ReviewMetadata.readXmp(it.buffered()) }
        return ReviewIndexEntry.build(p.id, ReviewIndexEntry.signature(p.modifiedS, p.bytes), p.name, p.mime, xmp, caption, exposure, iso, lat, lon)
    }

    fun setRejected(p: ReviewPhoto, rejected: Boolean) {
        rejects.set(p.id, rejected)
        DiagnosticsLog.info("review.reject", mapOf("photo" to ReviewRules.ref(p.id), "rejected" to rejected, "rejected_total" to rejects.ids.size))
    }

    /**
     * The system's confirmation to move [list] to the trash (launch it; RESULT_OK means moved). Recoverable for
     * about 30 days in the gallery's trash (controller condition 2026-12-25: every delete is recoverable). Only
     * justScope photos ([ReviewRules.isJustScope]) may be passed; others throw, so a caller bug never trashes a
     * photo of another app.
     */
    fun deleteRequest(list: List<ReviewPhoto>): IntentSender {
        val others = list.count { !ReviewRules.isJustScope(it) }
        if (others > 0) throw IllegalArgumentException("$others photos are not justScope photos")
        DiagnosticsLog.info("review.delete_request", mapOf("photos" to list.size, "how" to "trash", "ids" to list.joinToString(",") { ReviewRules.ref(it.id) }))
        return MediaStore.createTrashRequest(resolver, list.map { Uri.parse(it.uri) }, true).intentSender
    }

    /** After the system deleted [list]: forget their reject marks, kept originals and thumbnails. */
    fun deleted(list: List<ReviewPhoto>) {
        val ids = list.map { it.id }
        rejects.removeAll(ids)
        val removedFiles = ids.sumOf { originals.remove(it) }
        ids.forEach(::forgetThumbnail)
        DiagnosticsLog.info("review.delete", mapOf("photos" to list.size, "ids" to ids.joinToString(",") { ReviewRules.ref(it) },
            "kept_files_removed" to removedFiles, "rejected_total" to rejects.ids.size))
    }

    // ---- Writing (Edit, Revert) --------------------------------------------------------------------------------

    /** The system's request to let the app change another app's photo (launch it; RESULT_OK means allowed). */
    fun writeRequest(p: ReviewPhoto): IntentSender = MediaStore.createWriteRequest(resolver, listOf(Uri.parse(p.uri))).intentSender

    /** Size of the gallery photo's file now (bytes), -1 when unknown. */
    fun currentBytes(p: ReviewPhoto): Long = try {
        resolver.openFileDescriptor(Uri.parse(p.uri), "r")?.use { it.statSize } ?: -1
    } catch (e: Exception) {
        -1
    }

    /**
     * Writes [bytes] over the gallery photo (truncating it). Throws SecurityException when the app may not write
     * it (another app's photo without the system's permission: ask with [writeRequest] and try again).
     */
    fun overwrite(p: ReviewPhoto, bytes: ByteArray) {
        val uri = Uri.parse(p.uri)
        (resolver.openOutputStream(uri, "wt") ?: throw IOException("could not open the photo for writing")).use { it.write(bytes) }
        forgetThumbnail(p.id)
    }

    /** Whether the app may write the photo now (own photo, or the system allowed it). */
    fun canWrite(p: ReviewPhoto): Boolean =
        p.owned || context.checkUriPermission(Uri.parse(p.uri), Process.myPid(), Process.myUid(),
            android.content.Intent.FLAG_GRANT_WRITE_URI_PERMISSION) == PackageManager.PERMISSION_GRANTED
}
