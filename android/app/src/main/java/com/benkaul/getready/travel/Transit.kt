package com.benkaul.getready.travel

import com.benkaul.getready.logic.Clock
import com.benkaul.getready.logic.MINUTE_MS
import com.benkaul.getready.logic.TravelMode
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.time.OffsetDateTime
import java.time.format.DateTimeParseException
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt

enum class TransitMode(val label: String) {
    WALK("Walk"), BUS("Bus"), SUBWAY("Train"), RAIL("Rail"), TRAM("Tram"), FERRY("Ferry"), OTHER("Transit");

    companion object {
        fun fromMotis(mode: String) = when (mode.uppercase()) {
            "WALK" -> WALK
            "BUS", "COACH" -> BUS
            "SUBWAY", "METRO" -> SUBWAY
            "RAIL", "REGIONAL_RAIL", "REGIONAL_FAST_RAIL", "LONG_DISTANCE", "SUBURBAN" -> RAIL
            "TRAM", "LIGHT_RAIL" -> TRAM
            "FERRY" -> FERRY
            else -> OTHER
        }
    }
}

data class TransitLeg(
    val mode: TransitMode,
    val agencyName: String?,
    val shortName: String,
    val longName: String,
    val colorHex: String?,
    val textColorHex: String?,
    val headsign: String?,
    val fromName: String?,
    val startAt: Long,
    val endAt: Long,
) {
    val badge: String
        get() = when {
            shortName.isNotEmpty() -> if (mode == TransitMode.BUS) "#$shortName" else shortName
            longName.isNotEmpty() -> longName
            else -> mode.label
        }

    val title: String
        get() {
            val short = if (mode == TransitMode.BUS && shortName.isNotEmpty()) "Bus #$shortName" else shortName
            return when {
                mode == TransitMode.WALK -> mode.label
                short.isNotEmpty() && longName.isNotEmpty() && !short.equals(longName, true) -> "$short · $longName"
                longName.isNotEmpty() -> longName
                short.isNotEmpty() -> short
                else -> mode.label
            }
        }

    val agency: String?
        get() {
            val name = agencyName?.trim().orEmpty()
            val lower = name.lowercase()
            return when {
                name.isEmpty() -> null
                "chicago transit" in lower -> "CTA"
                "metra" in lower -> "Metra"
                "pace" in lower -> "Pace"
                "mta" in lower || "new york city transit" in lower -> "MTA"
                else -> name
            }
        }
}

data class TransitItinerary(
    val id: String,
    val startAt: Long,
    val endAt: Long,
    val durationMinutes: Int,
    val legs: List<TransitLeg>,
) {
    val transitLegs: List<TransitLeg> get() = legs.filter { it.mode != TransitMode.WALK }
    val agency: String? get() = transitLegs.firstOrNull()?.agency

    val summary: String
        get() {
            val route = transitLegs.singleOrNull()?.title ?: transitLegs.joinToString(" → ") { it.badge }
            return listOfNotNull(agency, route).joinToString(" ") + " · Leave ${Clock.time(startAt)}"
        }

    /** Minutes before [deadline] the travel task must start to catch this departure. */
    fun requiredMinutes(deadline: Long): Int {
        val gap = ceilMinutes(deadline - startAt)
        return if (gap in durationMinutes..240) gap else durationMinutes
    }
}

data class TravelEstimate(
    val minutes: Int,
    val mode: TravelMode,
    val departAt: Long?,
    val itineraries: List<TransitItinerary> = emptyList(),
    val source: String,
)

data class TravelPreview(val driving: TravelEstimate?, val transit: TravelEstimate?)

fun ceilMinutes(ms: Long): Int = Math.floorDiv(ms + MINUTE_MS - 1, MINUTE_MS).toInt()

private val json = Json { ignoreUnknownKeys = true; coerceInputValues = true }

@Serializable
private data class MotisPlan(val itineraries: List<MotisItinerary> = emptyList())

@Serializable
private data class MotisItinerary(
    val duration: Long? = null,
    val startTime: String? = null,
    val endTime: String? = null,
    val legs: List<MotisLeg> = emptyList(),
)

@Serializable
private data class MotisLeg(
    val mode: String,
    val agencyName: String? = null,
    val routeShortName: String? = null,
    val routeLongName: String? = null,
    val routeColor: String? = null,
    val routeTextColor: String? = null,
    val headsign: String? = null,
    val from: MotisPlace? = null,
    val startTime: String? = null,
    val endTime: String? = null,
)

@Serializable
private data class MotisPlace(val name: String? = null)

private fun parseTime(raw: String?): Long? = try {
    raw?.let { OffsetDateTime.parse(it).toInstant().toEpochMilli() }
} catch (_: DateTimeParseException) {
    null
}

/** Latest departures that still arrive on time; when none do, the arrivals closest to [arriveBy]. */
fun decodeItineraries(body: String, arriveBy: Long, limit: Int = 4): List<TransitItinerary> {
    val decoded = json.decodeFromString(MotisPlan.serializer(), body).itineraries.mapNotNull { item ->
        val start = parseTime(item.startTime) ?: return@mapNotNull null
        val end = parseTime(item.endTime) ?: return@mapNotNull null
        val legs = item.legs.mapNotNull { leg ->
            val legStart = parseTime(leg.startTime) ?: return@mapNotNull null
            val legEnd = parseTime(leg.endTime) ?: return@mapNotNull null
            TransitLeg(
                mode = TransitMode.fromMotis(leg.mode),
                agencyName = leg.agencyName,
                shortName = leg.routeShortName?.trim().orEmpty(),
                longName = leg.routeLongName?.trim().orEmpty(),
                colorHex = leg.routeColor,
                textColorHex = leg.routeTextColor,
                headsign = leg.headsign,
                fromName = leg.from?.name,
                startAt = legStart,
                endAt = legEnd,
            )
        }
        val routes = legs.filter { it.mode != TransitMode.WALK }
        if (routes.isEmpty()) return@mapNotNull null
        TransitItinerary(
            id = routes.joinToString(">") { it.badge } + "-${start / MINUTE_MS}",
            startAt = start,
            endAt = end,
            durationMinutes = max(1, ceilMinutes(item.duration?.times(1000) ?: (end - start))),
            legs = legs,
        )
    }.distinctBy { it.id }

    val onTime = decoded.filter { it.endAt <= arriveBy + 2 * MINUTE_MS }
        .sortedWith(compareByDescending<TransitItinerary> { it.startAt }.thenBy { it.durationMinutes })
    return onTime.ifEmpty { decoded.sortedBy { abs(it.endAt - arriveBy) } }.take(limit)
}

@Serializable
private data class OsrmResponse(val routes: List<OsrmRoute> = emptyList())

@Serializable
private data class OsrmRoute(val duration: Double)

fun decodeRouteMinutes(body: String): Int? =
    json.decodeFromString(OsrmResponse.serializer(), body).routes.firstOrNull()
        ?.let { max(1, ceilMinutes((it.duration * 1000).roundToInt().toLong())) }

data class Place(val title: String, val subtitle: String, val address: String, val latitude: Double, val longitude: Double)

@Serializable
private data class PhotonResponse(val features: List<PhotonFeature> = emptyList())

@Serializable
private data class PhotonFeature(val properties: PhotonProperties, val geometry: PhotonGeometry)

@Serializable
private data class PhotonGeometry(val coordinates: List<Double>)

@Serializable
private data class PhotonProperties(
    val name: String? = null,
    val housenumber: String? = null,
    val street: String? = null,
    val city: String? = null,
    val state: String? = null,
    val postcode: String? = null,
    val country: String? = null,
)

fun decodePlaces(body: String): List<Place> =
    json.decodeFromString(PhotonResponse.serializer(), body).features.mapNotNull { feature ->
        val p = feature.properties
        val street = listOfNotNull(p.housenumber, p.street).joinToString(" ").ifEmpty { null }
        val title = p.name ?: street ?: return@mapNotNull null
        val (longitude, latitude) = feature.geometry.coordinates.takeIf { it.size >= 2 } ?: return@mapNotNull null
        Place(
            title = title,
            subtitle = listOfNotNull(street.takeIf { it != title }, p.city, p.state ?: p.country).joinToString(", "),
            address = listOfNotNull(title, p.city, p.state, p.postcode).joinToString(", "),
            latitude = latitude,
            longitude = longitude,
        )
    }.distinctBy { it.title to it.subtitle }
