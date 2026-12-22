package com.immaginet.talky.pairing

/** Cosa mostrare a chi non trova nessuno, nell'ordine in cui conta. */
enum class PairingAdvice {
    /** Permesso negato: senza non si trovera' mai nessuno. */
    PERMISSION,
    /** Niente Wi-Fi: e' la causa piu' probabile, si dice subito. */
    NO_NETWORK,
    SEARCHING,
    CHECKLIST;

    companion object {
        /** Come `PairingHelpCard.helpDelay` su iOS. */
        const val HELP_DELAY_MILLIS = 20_000L

        fun of(permitted: Boolean, onLocalNetwork: Boolean, searchingMillis: Long): PairingAdvice = when {
            !permitted -> PERMISSION
            !onLocalNetwork -> NO_NETWORK
            searchingMillis < HELP_DELAY_MILLIS -> SEARCHING
            else -> CHECKLIST
        }
    }
}
