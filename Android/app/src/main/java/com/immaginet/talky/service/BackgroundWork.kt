package com.immaginet.talky.service

/**
 * Un'altra sorgente di suono che deve restare viva ad app chiusa (ascolto dal
 * vivo, stanze). Si aggancia con [TalkyForegroundService.hold] e si richiama
 * [TalkyForegroundService.hold] quando cambiano i testi.
 */
interface BackgroundWork {
    /** Cosa si sta ascoltando: "CB 19", il nome della stanza. */
    val title: String

    /** Lo stato dal vivo: frequenza, chi parla. */
    val detail: String

    /** Vero solo mentre registra davvero: decide il tipo microphone. */
    val usesMicrophone: Boolean get() = false

    /** Stop dalla notifica: deve finire chiamando [TalkyForegroundService.release]. */
    fun stop()
}
