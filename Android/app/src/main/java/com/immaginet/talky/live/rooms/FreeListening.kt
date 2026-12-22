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
    const val DELAY_MS = 2_000L

    /**
     * Un secondo tentativo, uno solo. Nella stanza basta che non sia un rifiuto; su un server
     * pubblico il collegamento doveva anche aver funzionato.
     */
    fun retry(inRoom: Boolean, refused: Boolean, wasOnline: Boolean, retried: Boolean) =
        !refused && !retried && (inRoom || wasOnline)
}
