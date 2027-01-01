package com.immaginet.talky.live.rooms

/**
 * I server pubblici che fanno entrare solo chi presenta un certificato. Talky entra senza, quindi
 * rispondono no a ogni tentativo, e il ping dell'elenco non lo dice: lo si scopre una volta sola e
 * per [KEPT_DAYS] giorni non si propongono piu'. Poi si riprova, le regole di un server cambiano.
 * Gemello di `Shared/RealRadio/ClosedDoors.swift`. Ogni voce e' "host:porta|giorno".
 */
object ClosedDoors {
    const val KEPT_DAYS = 30L

    fun closed(saved: Set<String>, today: Long): Set<String> =
        saved.filter { fresh(it, today) }.map { it.substringBeforeLast('|') }.toSet()

    fun adding(server: String, saved: Set<String>, today: Long): Set<String> =
        saved.filter { fresh(it, today) && it.substringBeforeLast('|') != server }.toSet() + "$server|$today"

    private fun fresh(entry: String, today: Long): Boolean {
        val day = entry.substringAfterLast('|', "").toLongOrNull() ?: return false
        return today - day in 0 until KEPT_DAYS
    }
}
