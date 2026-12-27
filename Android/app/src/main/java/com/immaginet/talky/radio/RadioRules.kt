package com.immaginet.talky.radio

import java.text.Collator
import java.util.Locale

/** Stazione Pro senza Talky Pro e senza un pass ancora valido. */
fun RadioStation.isLocked(isPro: Boolean, passUntil: Long?, now: Long): Boolean =
    this.isPro && !isPro && (passUntil ?: 0L) <= now

/**
 * Le stazioni su cui girano avanti, indietro e la ripresa: chi non ha Pro resta sulle gratis,
 * cosi' un salto di dieci non finisce mai contro la paywall.
 */
fun List<RadioStation>.reachable(isPro: Boolean): List<RadioStation> =
    if (isPro) this else filterNot { it.isPro }

/** [offset] stazioni avanti o indietro, girando in tondo. */
fun List<RadioStation>.step(currentId: Int?, offset: Int): RadioStation? {
    if (isEmpty()) return null
    val from = indexOfFirst { it.id == currentId }
    // Da una stazione fuori elenco il passo singolo porta a un capo, il salto conta dall'inizio.
    if (from < 0 && offset == 1) return first()
    if (from < 0 && offset == -1) return last()
    return this[Math.floorMod(from.coerceAtLeast(0) + offset, size)]
}

fun List<RadioStation>.search(query: String, locale: Locale = Locale.getDefault()): List<RadioStation> {
    val wanted = query.trim().lowercase(locale)
    if (wanted.isEmpty()) return this
    return filter { station ->
        listOf(station.name, station.country, station.countryName(locale), station.genre)
            .any { wanted in it.lowercase(locale) }
    }
}

/** Le gratuite in cima: chi non ha Pro vede subito che cosa puo' ascoltare, non una fila di lucchetti. */
fun List<RadioStation>.freeFirst(): List<RadioStation> = sortedWith(compareBy({ it.isPro }, { it.name }))

/** Il paese di chi ascolta per primo, poi gli altri in ordine alfabetico nella lingua dell'app. */
fun List<RadioStation>.byCountry(local: String, locale: Locale = Locale.getDefault()): List<Pair<String, List<RadioStation>>> =
    groupBy { it.country }
        .map { (country, stations) -> country to stations.freeFirst() }
        .sortedWith(
            compareBy<Pair<String, List<RadioStation>>> { it.first != local }
                .thenBy(Collator.getInstance(locale)) { RadioStation.countryName(it.first, locale) }
        )

fun List<RadioStation>.byGenre(): List<Pair<String, List<RadioStation>>> =
    groupBy { it.genre }
        .map { (genre, stations) -> genre to stations.sortedBy { it.name } }
        .sortedBy { it.first }
