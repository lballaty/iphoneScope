// File: android/app/src/main/java/com/searchingfool/justscope/ReviewMap.kt
// Description: The small map in Review's Info (the iPhone app's ReviewInfoView shows a MapKit map, 180 pt high,
//              2 km across, with a marker; branch release/build6). Here osmdroid with OpenStreetMap tiles (no API
//              key): a marker at the photo's position and, when the photo recorded where it pointed
//              (justscope:aimHeadingDeg), a line with an arrow head in that direction (a magnetic heading is turned
//              to true north with the declination at the photo's place and time). Tiles are fetched only while
//              Info is open for a photo with a position, never prefetched; the user agent is the app id and the
//              tile cache sits in the app's cache folder (OpenStreetMap tile usage policy). Without internet the
//              position stays as text and a short note says why there is no map. Logs "review.map_shown" /
//              "review.map_offline" with the photo ref, zoom and reason, never coordinates.
// Author: Libor Ballaty <liborballaty@gmail.com>, with Claude Opus 5.5 (iphonescope lead-f11abb review worker, android-review)
// Created: 2026-12-24

package com.searchingfool.justscope

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.hardware.GeomagneticField
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.view.MotionEvent
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import org.osmdroid.config.Configuration
import org.osmdroid.tileprovider.tilesource.TileSourceFactory
import org.osmdroid.util.GeoPoint
import org.osmdroid.views.CustomZoomButtonsController
import org.osmdroid.views.MapView
import org.osmdroid.views.overlay.Marker
import org.osmdroid.views.overlay.Polyline
import java.io.File

/** osmdroid's one-time setup: user agent = the app id, cache in the app's cache folder (no storage permission). */
private object ReviewMapSetup {
    @Volatile private var done = false

    fun configure(context: Context) {
        if (done) return
        val c = Configuration.getInstance()
        c.userAgentValue = BuildConfig.APPLICATION_ID
        val base = File(context.cacheDir, "osmdroid")
        c.osmdroidBasePath = base
        c.osmdroidTileCache = File(base, "tiles")
        // A small cache (the default is 600 MB): Info shows one small map at a time.
        c.tileFileSystemCacheMaxBytes = 50L * 1024 * 1024
        c.tileFileSystemCacheTrimBytes = 40L * 1024 * 1024
        done = true
    }
}

/** Whether tiles can be fetched now: the internet permission, and a network with internet (unknown counts as up). */
private fun offlineReason(context: Context): ReviewMapRule.Offline? {
    val internet = context.checkSelfPermission(Manifest.permission.INTERNET) == PackageManager.PERMISSION_GRANTED
    val network = try {
        val cm = context.getSystemService(ConnectivityManager::class.java)
        cm.getNetworkCapabilities(cm.activeNetwork)?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
    } catch (e: SecurityException) {
        true   // no ACCESS_NETWORK_STATE: let the tile download find out
    }
    return ReviewMapRule.offlineReason(internet, network)
}

/**
 * The Info map for photo [photoId] at [pos], taken at [takenMs], with the photo's recorded location/direction
 * fields [geo]. Shown only while Info is open; tiles load from here.
 */
@SuppressLint("ClickableViewAccessibility")
@Composable
internal fun ReviewInfoMap(photoId: Long, pos: ReviewPosition, takenMs: Long, geo: Map<String, String>) {
    val context = LocalContext.current
    val offline = remember(photoId) { offlineReason(context) }
    if (offline != null) {
        LaunchedEffect(photoId) {
            DiagnosticsLog.warn("review.map_offline", mapOf("photo" to ReviewRules.ref(photoId), "reason" to offline.name))
        }
        Text(stringResource(R.string.review_map_offline), color = ReviewGrey, fontSize = 13.sp,
            modifier = Modifier.padding(vertical = 4.dp).testTag("review-info-map-offline"))
        return
    }
    val recorded = ReviewMapRule.heading(geo)
    val trueHeading = recorded?.let { h ->
        if (ReviewMapRule.headingIsTrue(geo)) h
        else h + GeomagneticField(pos.latitude.toFloat(), pos.longitude.toFloat(), (pos.altitudeM ?: 0.0).toFloat(), takenMs).declination
    }
    Column(Modifier.fillMaxWidth().padding(vertical = 6.dp)) {
        BoxWithConstraints(Modifier.fillMaxWidth().height(180.dp).clip(RoundedCornerShape(8.dp)).testTag("review-info-map")) {
            val widthDp = maxWidth.value.toDouble()
            val zoom = ReviewMapRule.zoomFor(pos.latitude, widthDp)
            val lines = ReviewMapRule.direction(pos.latitude, pos.longitude, trueHeading)
            val lineColor = ReviewAccent.toArgb()
            val strokePx = with(androidx.compose.ui.platform.LocalDensity.current) { 3.dp.toPx() }
            LaunchedEffect(photoId) {
                DiagnosticsLog.info("review.map_shown", mapOf("photo" to ReviewRules.ref(photoId), "zoom" to String.format(java.util.Locale.US, "%.1f", zoom),
                    "width_dp" to widthDp.toInt(), "direction" to (lines != null),
                    "heading_ref" to (if (recorded == null) "none" else if (ReviewMapRule.headingIsTrue(geo)) "true" else "magnetic+declination"),
                    "tiles" to TileSourceFactory.MAPNIK.name(), "user_agent" to Configuration.getInstance().userAgentValue))
            }
            val map = remember(photoId) {
                ReviewMapSetup.configure(context.applicationContext)
                MapView(context).apply {
                    setTileSource(TileSourceFactory.MAPNIK)
                    isTilesScaledToDpi = true
                    setMultiTouchControls(true)
                    zoomController.setVisibility(CustomZoomButtonsController.Visibility.NEVER)
                    minZoomLevel = 2.0
                    maxZoomLevel = 19.0
                    controller.setZoom(zoom)
                    controller.setCenter(GeoPoint(pos.latitude, pos.longitude))
                    lines?.forEach { seg ->
                        overlays += Polyline().apply {
                            setPoints(seg.map { GeoPoint(it.first, it.second) })
                            outlinePaint.color = lineColor
                            outlinePaint.strokeWidth = strokePx
                            outlinePaint.strokeCap = android.graphics.Paint.Cap.ROUND
                        }
                    }
                    val mapView = this
                    overlays += Marker(mapView).apply {
                        position = GeoPoint(pos.latitude, pos.longitude)
                        setAnchor(Marker.ANCHOR_CENTER, Marker.ANCHOR_BOTTOM)
                        setInfoWindow(null)
                        setOnMarkerClickListener { _, _ -> true }
                    }
                    // Panning the map must not scroll the Info sheet.
                    setOnTouchListener { v, e ->
                        if (e.actionMasked == MotionEvent.ACTION_DOWN) v.parent?.requestDisallowInterceptTouchEvent(true)
                        false
                    }
                }
            }
            DisposableEffect(map) {
                map.onResume()
                onDispose { map.onPause(); map.onDetach() }
            }
            AndroidView(factory = { map }, modifier = Modifier.fillMaxWidth().height(180.dp))
        }
        Text(stringResource(R.string.review_map_attribution), color = ReviewGrey, fontSize = 10.sp,
            modifier = Modifier.padding(top = 2.dp))
        if (trueHeading != null) {
            Text(stringResource(R.string.review_map_direction), color = ReviewGrey, fontSize = 11.sp)
        }
    }
}
