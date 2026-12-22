package com.immaginet.talky.propagation

import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/** Il meteo spaziale di NOAA SWPC (pubblico, senza chiavi), come SpaceWeather.swift. */
data class SpaceReport(
    /** Flusso solare a 10,7 cm: sopra 120 le bande alte si aprono di giorno. */
    val solarFlux: Int,
    /** Indice Kp piu' recente, 0..9: oltre 5 c'e' tempesta geomagnetica. */
    val kp: Double,
    /** Gli ultimi otto Kp a tre ore. */
    val kpDay: List<Double>,
    /** Previsione dei prossimi otto Kp a tre ore. */
    val kpNext: List<Double>,
    /** Scala R dei blackout radio, 0..5. */
    val blackout: Int,
    /** Scala G delle tempeste geomagnetiche, 0..5. */
    val storm: Int,
    /** Raggi X dei GOES in W/m2: i brillamenti spengono l'HF di giorno. */
    val xray: Double?,
    /** Quando e' stato scaricato, in millisecondi. */
    val issued: Long
) {
    /** "C2.4": la classe del brillamento come la scrive la NOAA. */
    val flareClass: String?
        get() {
            val flux = xray?.takeIf { it > 0 } ?: return null
            val (letter, base) = FLARE_CLASSES.firstOrNull { flux >= it.second } ?: FLARE_CLASSES.last()
            return "$letter${"%.1f".format(java.util.Locale.US, flux / base)}"
        }

    fun isStale(now: Long): Boolean = now - issued >= FRESH_FOR_MS

    fun toJson(): String = JSONObject()
        .put("sfi", solarFlux)
        .put("kp", kp)
        .put("kpDay", JSONArray(kpDay))
        .put("kpNext", JSONArray(kpNext))
        .put("r", blackout)
        .put("g", storm)
        .put("xray", xray ?: JSONObject.NULL)
        .put("issued", issued)
        .toString()

    companion object {
        /** La NOAA pubblica il Kp ogni tre ore: un'ora come iOS, meno l'agio del job periodico. */
        const val FRESH_FOR_MS = 55 * 60 * 1000L

        private const val PRODUCTS = "https://services.swpc.noaa.gov/products/"
        private const val XRAYS = "https://services.swpc.noaa.gov/json/goes/primary/xrays-6-hour.json"
        private val FLARE_CLASSES = listOf("X" to 1e-4, "M" to 1e-5, "C" to 1e-6, "B" to 1e-7, "A" to 1e-8)

        fun fromJson(text: String): SpaceReport? = runCatching {
            val json = JSONObject(text)
            SpaceReport(
                solarFlux = json.getInt("sfi"),
                kp = json.getDouble("kp"),
                kpDay = json.getJSONArray("kpDay").doubles(),
                kpNext = json.getJSONArray("kpNext").doubles(),
                blackout = json.getInt("r"),
                storm = json.getInt("g"),
                xray = json.optDouble("xray").takeUnless { it.isNaN() },
                issued = json.getLong("issued")
            )
        }.getOrNull()

        /** Null se mancano flusso o Kp: senza quelli non c'e' niente da stimare. */
        fun parse(
            flux: String?,
            kpRows: String?,
            scales: String?,
            forecast: String?,
            xrays: String?,
            now: Long
        ): SpaceReport? {
            val solarFlux = rows(flux).lastOrNull()?.optString("flux")?.toDoubleOrNull()?.toInt() ?: return null
            val kps = rows(kpRows).mapNotNull { it.number("Kp") }
            val latest = kps.lastOrNull() ?: return null
            val today = scales?.let { runCatching { JSONObject(it).optJSONObject("0") }.getOrNull() }
            fun scale(name: String) = today?.optJSONObject(name)?.optString("Scale")?.toIntOrNull() ?: 0
            return SpaceReport(
                solarFlux = solarFlux,
                kp = latest,
                kpDay = kps.takeLast(8),
                kpNext = rows(forecast)
                    .filter { it.optString("observed") == "predicted" }
                    .mapNotNull { it.number("kp") }
                    .take(8),
                blackout = scale("R"),
                storm = scale("G"),
                xray = rows(xrays).lastOrNull { it.optString("energy") == "0.1-0.8nm" }?.number("flux"),
                issued = now
            )
        }

        /** Da chiamare fuori dal thread principale. */
        fun fetch(): SpaceReport? = parse(
            flux = download(PRODUCTS + "summary/10cm-flux.json"),
            kpRows = download(PRODUCTS + "noaa-planetary-k-index.json"),
            scales = download(PRODUCTS + "noaa-scales.json"),
            forecast = download(PRODUCTS + "noaa-planetary-k-index-forecast.json"),
            xrays = download(XRAYS),
            now = System.currentTimeMillis()
        )

        private fun download(address: String): String? = runCatching {
            val connection = URL(address).openConnection() as HttpURLConnection
            connection.connectTimeout = 15_000
            connection.readTimeout = 15_000
            connection.setRequestProperty("User-Agent", "Talky")
            try {
                if (connection.responseCode != HttpURLConnection.HTTP_OK) return null
                connection.inputStream.bufferedReader().use { it.readText() }
            } finally {
                connection.disconnect()
            }
        }.getOrNull()

        private fun rows(text: String?): List<JSONObject> {
            val array = text?.let { runCatching { JSONArray(it) }.getOrNull() } ?: return emptyList()
            return (0 until array.length()).mapNotNull { array.optJSONObject(it) }
        }

        private fun JSONObject.number(key: String): Double? = (opt(key) as? Number)?.toDouble()

        private fun JSONArray.doubles(): List<Double> = (0 until length()).map { getDouble(it) }
    }
}
