package com.immaginet.talky.radio

/**
 * Quando riprovare uno stream che cade. Una stazione che stava suonando merita insistenza;
 * una che non e' mai partita si riprova una volta sola, per non tenere fermo chi ascolta.
 */
class Reconnect {
    private var attempts = 0
    var hasPlayed = false
        private set

    fun newStation() {
        attempts = 0
        hasPlayed = false
    }

    fun playing() {
        attempts = 0
        hasPlayed = true
    }

    /** Attesa prima del prossimo tentativo, null quando e' ora di arrendersi. */
    fun nextDelayMs(): Long? = (if (hasPlayed) DROPPED else NEVER_STARTED).getOrNull(attempts++)

    private companion object {
        val DROPPED = listOf(1_000L, 2_000L, 5_000L, 10_000L, 20_000L)
        val NEVER_STARTED = listOf(1_000L)
    }
}
