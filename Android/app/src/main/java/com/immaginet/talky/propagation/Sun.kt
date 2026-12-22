package com.immaginet.talky.propagation

import kotlin.math.PI
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

data class Spot(val latitude: Double, val longitude: Double)

/** Altezza del sole (formule NOAA, abbastanza per dire giorno o notte). */
object SunPosition {
    fun elevation(spot: Spot, atMillis: Long): Double {
        val n = atMillis / 1000.0 / 86_400 + 2_440_587.5 - 2_451_545.0
        val rad = PI / 180
        val meanLongitude = (280.460 + 0.9856474 * n) % 360
        val anomaly = (357.528 + 0.9856003 * n) % 360 * rad
        val ecliptic = (meanLongitude + 1.915 * sin(anomaly) + 0.020 * sin(2 * anomaly)) * rad
        val obliquity = (23.439 - 0.0000004 * n) * rad
        val declination = asin(sin(obliquity) * sin(ecliptic))
        val ascension = atan2(cos(obliquity) * sin(ecliptic), cos(ecliptic))
        val sidereal = (280.46061837 + 360.98564736629 * n) % 360
        val hourAngle = (sidereal + spot.longitude) * rad - ascension
        val lat = spot.latitude * rad
        return asin(sin(lat) * sin(declination) + cos(lat) * cos(declination) * cos(hourAngle)) / rad
    }

    /** Prossima alba e tramonto nelle 24 ore a passi di 2 minuti; null vicino ai poli. */
    fun nextEvents(spot: Spot, afterMillis: Long): Pair<Long?, Long?> {
        var rise: Long? = null
        var set: Long? = null
        // -0,83 gradi: il disco del sole con la rifrazione.
        var previous = elevation(spot, afterMillis) > -0.83
        for (step in 1..720) {
            val t = afterMillis + step * 120_000L
            val up = elevation(spot, t) > -0.83
            if (up && !previous && rise == null) rise = t
            if (!up && previous && set == null) set = t
            previous = up
            if (rise != null && set != null) break
        }
        return rise to set
    }
}

/**
 * Dove si trova, piu' o meno, chi ascolta, senza chiedere la posizione: il
 * capoluogo del suo fuso orario (Atlantic/Canary e' Las Palmas).
 */
object ApproximatePlace {
    private val SOUTH = setOf("AU", "NZ", "BR", "AR", "CL", "ZA", "UY", "PY", "BO", "PE")
    private val TROPICS = setOf(
        "IN", "ID", "TH", "VN", "PH", "MY", "SG", "NG", "KE", "MX", "CO", "VE", "EC", "GH", "SA", "AE"
    )

    /** [table] e' TimeZoneSpots.txt: `Europe/Rome 41.90 12.48`, una riga per fuso. */
    fun of(table: Sequence<String>, zone: String, rawOffsetMillis: Int, region: String): Spot {
        table.filterNot { it.startsWith("#") }
            .map { it.split(' ').filter(String::isNotEmpty) }
            .firstOrNull { it.size == 3 && it[0] == zone }
            ?.let { return Spot(it[1].toDouble(), it[2].toDouble()) }
        val latitude = when (region) {
            in SOUTH -> -30.0
            in TROPICS -> 15.0
            else -> 45.0
        }
        return Spot(latitude, rawOffsetMillis / 3_600_000.0 * 15)
    }
}
