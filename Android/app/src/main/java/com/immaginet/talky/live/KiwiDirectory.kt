package com.immaginet.talky.live

import java.io.File
import java.net.URI
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import kotlin.math.sqrt

/** Un KiwiSDR pubblico dell'elenco di kiwisdr.com. */
data class KiwiReceiver(
    val id: String,
    val name: String,
    val host: String,
    val port: Int,
    val latitude: Double,
    val longitude: Double,
    val location: String,
    val users: Int,
    val slots: Int
) {
    val freeSlots: Int get() = maxOf(0, slots - users)

    fun distanceKm(from: Place): Int {
        val p1 = Math.toRadians(latitude)
        val p2 = Math.toRadians(from.latitude)
        val dp = Math.toRadians(from.latitude - latitude)
        val dl = Math.toRadians(from.longitude - longitude)
        val a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return (2 * 6371.0 * atan2(sqrt(a), sqrt(1 - a))).roundToInt()
    }
}

data class Place(val latitude: Double, val longitude: Double)

/**
 * Dove si trova, piu' o meno, chi ascolta, senza chiedere la posizione: il capoluogo del suo fuso
 * orario. Serve solo a scegliere un ricevitore vicino.
 */
object ApproximatePlace {
    /** Una riga per fuso: `Europe/Rome 41.90 12.48`. */
    private val zoneSpots: Map<String, Place> by lazy {
        val text = ApproximatePlace::class.java.classLoader
            ?.getResourceAsStream("live/TimeZoneSpots.txt")?.bufferedReader()?.use { it.readText() }.orEmpty()
        text.lineSequence().filterNot { it.startsWith("#") }.mapNotNull { line ->
            val f = line.split(' ')
            if (f.size != 3) return@mapNotNull null
            f[0] to Place(f[1].toDoubleOrNull() ?: return@mapNotNull null, f[2].toDoubleOrNull() ?: return@mapNotNull null)
        }.toMap()
    }

    private val SOUTH = setOf("AU", "NZ", "BR", "AR", "CL", "ZA", "UY", "PY", "BO", "PE")
    private val TROPICS = setOf("IN", "ID", "TH", "VN", "PH", "MY", "SG", "NG", "KE", "MX", "CO", "VE", "EC", "GH", "SA", "AE")

    fun current(zone: TimeZone = TimeZone.getDefault(), region: String = java.util.Locale.getDefault().country): Place {
        zoneSpots[zone.id]?.let { return it }
        // Fuso fuori tabella (GMT+3 e simili): dalla differenza da UTC e dal paese.
        val latitude = when (region) {
            in SOUTH -> -30.0
            in TROPICS -> 15.0
            else -> 45.0
        }
        return Place(latitude, zone.rawOffset / 3_600_000.0 * 15)
    }
}

/**
 * L'elenco pubblico dei ricevitori, ripubblicato ogni pochi minuti da rx.linkfanel.net a partire da
 * kiwisdr.com/public. La copia su disco serve a partire anche quando il sito non risponde.
 */
class KiwiDirectory(private val cache: File) {
    fun cached(): List<KiwiReceiver> = runCatching { parse(cache.readText()) }.getOrDefault(emptyList())

    /** Bloccante: fuori dal thread principale. Vuota se non risponde. */
    fun fetch(): List<KiwiReceiver> = runCatching {
        val js = plainGet(SOURCE)
        parse(js).also { if (it.isNotEmpty()) cache.writeText(js) }
    }.getOrDefault(emptyList())

    companion object {
        /** Solo http: il server non ha https. */
        private const val SOURCE = "http://rx.linkfanel.net/kiwisdr_com.js"

        /** Il file e' un'assegnazione JavaScript di un array di oggetti di sole stringhe, con virgole finali. */
        fun parse(js: String): List<KiwiReceiver> {
            val out = ArrayList<KiwiReceiver>()
            var row: HashMap<String, String>? = null
            var key: String? = null
            var i = js.indexOf('[')
            if (i < 0) return out
            while (i < js.length) {
                when (js[i]) {
                    '{' -> { row = HashMap(); key = null }
                    '}' -> { row?.let { receiver(it) }?.let(out::add); row = null }
                    '"' -> {
                        val text = StringBuilder()
                        i++
                        while (i < js.length && js[i] != '"') {
                            if (js[i] == '\\' && i + 1 < js.length) i++
                            text.append(js[i])
                            i++
                        }
                        val k = key
                        if (k == null) key = text.toString() else { row?.put(k, text.toString()); key = null }
                    }
                }
                i++
            }
            return out
        }

        private fun receiver(row: Map<String, String>): KiwiReceiver? {
            fun s(k: String) = row[k].orEmpty()
            if (s("offline") != "no" || s("status") != "active") return null
            val url = runCatching { URI(s("url")) }.getOrNull()
            val host = url?.host?.takeIf { it.isNotEmpty() } ?: return null
            // Solo HF senza convertitore: la frequenza a schermo e' quella vera.
            if (abs(s("freq_offset").toDoubleOrNull() ?: 0.0) >= 0.001) return null
            val bands = s("bands").split('-').mapNotNull { it.toDoubleOrNull() }
            if (bands.size != 2 || bands[0] > 100_000 || bands[1] < 29_000_000) return null
            val gps = s("gps").trim(' ', '(', ')').split(',').mapNotNull { it.trim().toDoubleOrNull() }
            if (gps.size != 2 || (gps[0] == 0.0 && gps[1] == 0.0)) return null
            // toDouble legge anche "NaN", e la distanza arrotondata chiuderebbe l'app.
            if (gps[0] !in -90.0..90.0 || gps[1] !in -180.0..180.0 || url.port > 65_535) return null
            return KiwiReceiver(
                id = s("id").ifEmpty { host },
                name = s("name").trim(),
                host = host,
                port = if (url.port > 0) url.port else 8073,
                latitude = gps[0],
                longitude = gps[1],
                location = s("loc").trim(),
                users = s("users").toIntOrNull() ?: 0,
                slots = s("users_max").toIntOrNull() ?: 0
            )
        }
    }
}
