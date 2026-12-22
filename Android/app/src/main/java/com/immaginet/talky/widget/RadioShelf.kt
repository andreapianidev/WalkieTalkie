package com.immaginet.talky.widget

import android.content.Context
import androidx.core.content.edit
import com.immaginet.talky.radio.RadioManager
import com.immaginet.talky.radio.RadioStation

/**
 * Preferite, ascolti e stazione in onda, leggibili anche a processo appena
 * nato da widget, tile e servizio. L'area radio scrive solo [saveFavorites].
 */
object RadioShelf {
    private const val PREFS = "talky_widget"
    private const val FAVORITES = "shelf_favorites"
    private const val RECENTS = "shelf_recents"
    private const val PLAYING = "shelf_playing"
    private const val PASSES = "shelf_passes"

    data class Snapshot(
        val favorites: List<Int> = emptyList(),
        /** La piu' recente per prima. */
        val recents: List<Int> = emptyList(),
        val playing: Boolean = false,
        /** Scadenza in millisecondi del pass guadagnato su una stazione Pro. */
        val passes: Map<Int, Long> = emptyMap()
    ) {
        /** Null finche' non si e' mai ascoltato niente. */
        val last: RadioStation? get() = recents.firstOrNull()?.let(::station)

        val showsRecents: Boolean get() = favorites.isEmpty()

        /** Le preferite nell'ordine in cui si ascoltano; senza preferite, le ultime ascoltate. */
        val presets: List<RadioStation>
            get() {
                val ids = if (showsRecents) {
                    recents
                } else {
                    val rank = recents.withIndex().associate { (index, id) -> id to index }
                    favorites.sortedWith(
                        compareBy<Int> { rank[it] ?: Int.MAX_VALUE }.thenBy { station(it)?.name.orEmpty() }
                    )
                }
                return ids.mapNotNull(::station).take(8)
            }

        fun locked(station: RadioStation, hasPro: Boolean, now: Long): Boolean =
            station.isPro && !hasPro && (passes[station.id] ?: 0) <= now

        /** La stazione dopo [currentId] fra le preferite, o nel catalogo, saltando quelle chiuse. */
        fun next(currentId: Int, hasPro: Boolean, now: Long): RadioStation? {
            val pool = favorites.mapNotNull(::station).ifEmpty { RadioManager.stations }
            val start = pool.indexOfFirst { it.id == currentId }
            return (1..pool.size).map { pool[(start + it) % pool.size] }
                .firstOrNull { !locked(it, hasPro, now) }
        }

        fun heard(id: Int): Snapshot = copy(recents = (listOf(id) + (recents - id)).take(8), playing = true)
    }

    fun station(id: Int): RadioStation? = RadioManager.stations.firstOrNull { it.id == id }

    fun read(context: Context): Snapshot {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        fun ids(key: String) = prefs.getString(key, "").orEmpty().split(',').mapNotNull(String::toIntOrNull)
        return Snapshot(
            favorites = ids(FAVORITES),
            recents = ids(RECENTS),
            playing = prefs.getBoolean(PLAYING, false),
            passes = prefs.getString(PASSES, "").orEmpty().split(',').mapNotNull { entry ->
                val id = entry.substringBefore(':').toIntOrNull()
                val until = entry.substringAfter(':', "").toLongOrNull()
                if (id != null && until != null) id to until else null
            }.toMap()
        )
    }

    /** Dall'area radio, a ogni cambio di preferite o di pass. */
    fun saveFavorites(context: Context, ids: List<Int>, passes: Map<Int, Long> = emptyMap()) {
        write(context, read(context).copy(favorites = ids, passes = passes))
    }

    /** Dal servizio: la stazione che parte, o null quando la radio tace. */
    fun saveOnAir(context: Context, stationId: Int?) {
        val shelf = read(context)
        write(context, if (stationId == null) shelf.copy(playing = false) else shelf.heard(stationId))
    }

    // Si ridisegna solo se cambia qualcosa: il lettore ripubblica lo stato anche a ogni buffering.
    private fun write(context: Context, shelf: Snapshot) {
        if (shelf == read(context)) return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit {
            putString(FAVORITES, shelf.favorites.joinToString(","))
            putString(RECENTS, shelf.recents.joinToString(","))
            putBoolean(PLAYING, shelf.playing)
            putString(PASSES, shelf.passes.entries.joinToString(",") { "${it.key}:${it.value}" })
        }
        TalkyWidgets.refresh(context)
    }
}
