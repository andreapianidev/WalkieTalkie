package com.immaginet.talky.live.rooms

/** I minuti d'ascolto gratis di un giorno (LiveTypes.swift: FreeListening). */
data class ListeningDay(val day: String = "", val used: Int = 0) {
    fun secondsLeft(today: String): Int = (SECONDS_PER_DAY - if (day == today) used else 0).coerceAtLeast(0)

    fun spend(today: String, seconds: Int) = ListeningDay(today, (if (day == today) used else 0) + seconds)

    companion object {
        const val SECONDS_PER_DAY = 300
        const val DAY_KEY = "live_free_day"
        const val USED_KEY = "live_free_used"
    }
}

/** Cosa fare quando il collegamento cade o viene rifiutato (hfFailed/pocFailed di iOS). */
object Reconnect {
    private val PAUSES = listOf(2, 3, 5, 10, 15, 15, 15, 15, 15, 15)
    /** Un collegamento che ha retto tanto si e' guadagnato altri tentativi. */
    const val HELD_MS = 30_000L

    /**
     * I secondi da aspettare prima di riprovare, null se non si riprova piu'. Chi era gia' nella
     * stanza ha un paio di minuti di tentativi: un ascensore, una galleria, il cambio di rete.
     * Chi non e' mai entrato ne ha uno solo, e su un server pubblico il collegamento doveva anche
     * aver funzionato.
     */
    fun pause(tries: Int, inRoom: Boolean, wasInRoom: Boolean, refused: Boolean, wasOnline: Boolean): Int? = when {
        refused || !(inRoom || wasOnline) -> null
        tries < (if (inRoom && wasInRoom) PAUSES.size else 1) -> PAUSES[tries]
        else -> null
    }
}
