package com.benkaul.getready.travel

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.location.Location
import android.location.LocationManager
import android.os.Build
import android.os.CancellationSignal
import android.util.LruCache
import androidx.core.location.LocationManagerCompat
import com.benkaul.getready.logic.MINUTE_MS
import com.benkaul.getready.logic.TravelMode
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.time.Instant
import java.time.temporal.ChronoUnit
import kotlin.coroutines.resume

data class Coordinate(val latitude: Double, val longitude: Double)

/**
 * Place search, travel times and map tiles from free services that need no API key:
 * Photon and OpenStreetMap, OSRM for driving and walking, Transitous for scheduled transit.
 */
class TravelService(private val context: Context) {
    private val tiles = LruCache<String, Bitmap>(24)

    val hasLocationPermission: Boolean
        get() = context.checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED

    /** Matches for [query], nearest first when the phone's location is known. */
    suspend fun search(query: String): List<Place> {
        val bias = lastLocation()?.let { "&lat=${it.latitude}&lon=${it.longitude}" }.orEmpty()
        val encoded = URLEncoder.encode(query, "UTF-8")
        return decodePlaces(getText("https://photon.komoot.io/api/?limit=6&lang=en&q=$encoded$bias"))
    }

    /** Null when the phone's location or a route is unavailable. */
    suspend fun estimate(to: Coordinate, mode: TravelMode, arriveBy: Long): TravelEstimate? =
        currentLocation()?.let { estimate(it, to, mode, arriveBy) }

    suspend fun preview(to: Coordinate, arriveBy: Long): TravelPreview? {
        val from = currentLocation() ?: return null
        return coroutineScope {
            val driving = async { estimate(from, to, TravelMode.DRIVING, arriveBy) }
            val transit = async { estimate(from, to, TravelMode.TRANSIT, arriveBy) }
            TravelPreview(driving.await(), transit.await())
        }
    }

    private suspend fun estimate(from: Coordinate, to: Coordinate, mode: TravelMode, arriveBy: Long): TravelEstimate? =
        try {
            when (mode) {
                TravelMode.DRIVING ->
                    route("https://router.project-osrm.org/route/v1/driving", from, to, mode, arriveBy, "Typical time, without live traffic")
                TravelMode.WALKING ->
                    route("https://routing.openstreetmap.de/routed-foot/route/v1/foot", from, to, mode, arriveBy, "Walking route")
                TravelMode.TRANSIT -> transit(from, to, arriveBy)
            }
        } catch (e: CancellationException) {
            throw e
        } catch (_: IOException) {
            null
        } catch (_: IllegalArgumentException) { // malformed response
            null
        }

    private suspend fun route(
        base: String, from: Coordinate, to: Coordinate, mode: TravelMode, arriveBy: Long, source: String,
    ): TravelEstimate? {
        val path = "${from.longitude},${from.latitude};${to.longitude},${to.latitude}"
        val minutes = decodeRouteMinutes(getText("$base/$path?overview=false")) ?: return null
        return TravelEstimate(minutes, mode, arriveBy - minutes * MINUTE_MS, source = source)
    }

    private suspend fun transit(from: Coordinate, to: Coordinate, arriveBy: Long): TravelEstimate? {
        val time = Instant.ofEpochMilli(arriveBy).truncatedTo(ChronoUnit.SECONDS)
        val body = getText(
            "https://api.transitous.org/api/v5/plan?fromPlace=${from.latitude},${from.longitude}" +
                "&toPlace=${to.latitude},${to.longitude}&time=$time&arriveBy=true&numItineraries=6",
        )
        val itineraries = decodeItineraries(body, arriveBy)
        val best = itineraries.firstOrNull() ?: return null
        return TravelEstimate(
            minutes = best.requiredMinutes(arriveBy),
            mode = TravelMode.TRANSIT,
            departAt = best.startAt,
            itineraries = itineraries,
            source = best.agency?.let { "$it schedule" } ?: "Scheduled transit",
        )
    }

    /** One 256 px OpenStreetMap tile, or null when it cannot be loaded. */
    suspend fun tile(zoom: Int, x: Int, y: Int): Bitmap? {
        val key = "$zoom/$x/$y"
        tiles[key]?.let { return it }
        return try {
            val bytes = get("https://tile.openstreetmap.org/$key.png")
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)?.also { tiles.put(key, it) }
        } catch (_: IOException) {
            null
        }
    }

    private suspend fun getText(url: String) = get(url).decodeToString()

    private suspend fun get(url: String): ByteArray = withContext(Dispatchers.IO) {
        val connection = URL(url).openConnection() as HttpURLConnection
        try {
            connection.connectTimeout = 10_000
            connection.readTimeout = 10_000
            connection.setRequestProperty("User-Agent", "GetReady-Android/1.1 (https://github.com/Benjo1313/GetReady)")
            if (connection.responseCode !in 200..299) throw IOException("HTTP ${connection.responseCode}")
            connection.inputStream.use { it.readBytes() }
        } finally {
            connection.disconnect()
        }
    }

    @SuppressLint("MissingPermission")
    private fun lastLocation(): Location? {
        if (!hasLocationPermission) return null
        val manager = context.getSystemService(LocationManager::class.java)
        return manager.getProviders(true).mapNotNull(manager::getLastKnownLocation).maxByOrNull { it.time }
    }

    @SuppressLint("MissingPermission")
    private suspend fun currentLocation(): Coordinate? {
        if (!hasLocationPermission) return null
        val last = lastLocation()
        if (last != null && System.currentTimeMillis() - last.time < 5 * MINUTE_MS) return last.coordinate
        val manager = context.getSystemService(LocationManager::class.java)
        val enabled = manager.getProviders(true)
        val provider = listOfNotNull(
            LocationManager.FUSED_PROVIDER.takeIf { Build.VERSION.SDK_INT >= 31 },
            LocationManager.NETWORK_PROVIDER,
            LocationManager.GPS_PROVIDER,
        ).firstOrNull { it in enabled } ?: return last?.coordinate
        val fresh = withTimeoutOrNull(6_000) {
            suspendCancellableCoroutine { continuation ->
                val signal = CancellationSignal()
                continuation.invokeOnCancellation { signal.cancel() }
                LocationManagerCompat.getCurrentLocation(manager, provider, signal, Runnable::run) {
                    if (continuation.isActive) continuation.resume(it)
                }
            }
        }
        return (fresh ?: last)?.coordinate
    }

    private val Location.coordinate get() = Coordinate(latitude, longitude)
}
