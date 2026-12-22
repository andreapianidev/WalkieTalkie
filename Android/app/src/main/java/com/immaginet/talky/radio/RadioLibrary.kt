package com.immaginet.talky.radio

import android.content.Context
import androidx.core.content.edit
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.util.Locale

private const val FAVORITES = "favorite_station_ids"
private const val RECENTS = "recent_station_ids"
private const val FAILURES = "station_failures"
private const val MAX_RECENTS = 10
private const val REST_MS = 7 * 24 * 3600_000L

/** Cosa si ricorda dell'ascolto: preferite, recenti e le stazioni che di recente non partono. */
data class Shelf(
    val favorites: Set<Int> = emptySet(),
    val recents: List<Int> = emptyList(),
    val resting: Set<Int> = emptySet()
)

class RadioLibrary(
    private val catalog: List<RadioStation>,
    private val read: (String) -> String?,
    private val write: (String, String) -> Unit,
    private val now: () -> Long = System::currentTimeMillis
) {
    private var favorites = ids(FAVORITES).toSet()
    private var recents = ids(RECENTS)

    /** id -> (fallimenti di fila, ultimo fallimento). */
    private val failures: MutableMap<Int, Pair<Int, Long>> =
        read(FAILURES).orEmpty().split(';').mapNotNull { entry ->
            val (id, count, last) = entry.split(':').takeIf { it.size == 3 } ?: return@mapNotNull null
            id.toInt() to (count.toInt() to last.toLong())
        }.toMap(mutableMapOf())

    private val state = MutableStateFlow(snapshot())
    val shelf: StateFlow<Shelf> = state

    /**
     * Il catalogo meno le stazioni a riposo: due partenze fallite di fila e la stazione sparisce
     * per sette giorni, poi riceve un'altra possibilita'.
     */
    fun stations(): List<RadioStation> {
        val resting = resting()
        return catalog.filterNot { it.id in resting }
    }

    fun favorites(): List<RadioStation> = stations().filter { it.id in favorites }.sortedBy { it.name }

    fun recents(): List<RadioStation> {
        val shown = stations().associateBy { it.id }
        return recents.mapNotNull(shown::get)
    }

    /**
     * Per i widget: le preferite, l'ultima ascoltata in testa e le altre per nome. Dal catalogo
     * intero, cosi' una preferita che ha dato errore resta e si puo' riprovare.
     */
    fun presets(): List<RadioStation> = catalog
        .filter { it.id in favorites }
        .sortedWith(compareBy({ recents.indexOf(it.id).let { i -> if (i < 0) Int.MAX_VALUE else i } }, { it.name }))

    val hasListened: Boolean get() = recents.isNotEmpty()

    /** Le radio da provare per il primo ascolto, partendo dal Paese del telefono. */
    fun firstStations(region: String = Locale.getDefault().country): List<RadioStation> =
        FirstStation.candidates(RadioStation.countryOfRegion(region), stations().reachable(isPro = false))

    /** L'ultima ascoltata se e' ancora raggiungibile, altrimenti una di casa. */
    fun resumeStation(isPro: Boolean): RadioStation? {
        val pool = stations().reachable(isPro)
        return pool.firstOrNull { it.id == recents.firstOrNull() } ?: firstStations().firstOrNull() ?: pool.firstOrNull()
    }

    fun toggleFavorite(id: Int) {
        favorites = if (id in favorites) favorites - id else favorites + id
        write(FAVORITES, favorites.joinToString(","))
        state.value = snapshot()
    }

    fun recordPlay(id: Int) {
        recents = (listOf(id) + (recents - id)).take(MAX_RECENTS)
        write(RECENTS, recents.joinToString(","))
        state.value = snapshot()
    }

    fun failedToStart(id: Int) {
        failures[id] = (failures[id]?.first ?: 0) + 1 to now()
        saveFailures()
    }

    fun played(id: Int) {
        if (failures.remove(id) != null) saveFailures()
    }

    private fun saveFailures() {
        write(FAILURES, failures.entries.joinToString(";") { "${it.key}:${it.value.first}:${it.value.second}" })
        state.value = snapshot()
    }

    private fun resting(): Set<Int> =
        failures.filterValues { (count, last) -> count >= 2 && now() - last < REST_MS }.keys

    private fun snapshot() = Shelf(favorites, recents, resting().toSet())

    private fun ids(key: String): List<Int> = read(key).orEmpty().split(',').mapNotNull { it.toIntOrNull() }

    companion object {
        fun open(context: Context): RadioLibrary {
            val prefs = context.getSharedPreferences("talky_radio", Context.MODE_PRIVATE)
            return RadioLibrary(
                radioCatalog,
                read = { prefs.getString(it, null) },
                write = { key, value -> prefs.edit { putString(key, value) } }
            )
        }
    }
}
