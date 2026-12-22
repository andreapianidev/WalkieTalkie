package com.immaginet.talky.live

/**
 * Come lo SCAN di un baracchino: un attimo su ogni canale, fermo finche' lo squelch resta aperto,
 * avanti 3 secondi dopo che il segnale e' sparito. I tempi sono in secondi.
 */
class CbScan(start: Double) {
    var holding = false
        private set
    private var since = start
    private var lastVoice = start

    fun voice(now: Double) {
        lastVoice = now
    }

    /** Frequenza cambiata a mano durante la scansione: si riparte ad ascoltarla. */
    fun settle(now: Double) {
        since = now
    }

    /** Vero quando e' ora di passare al canale dopo. */
    fun tick(now: Double, online: Boolean, open: Boolean, closedOnNoise: Boolean): Boolean {
        if (!online) {
            since = now
            return false
        }
        if (open) {
            holding = true
            lastVoice = now
            return false
        }
        if (holding) {
            // Se era solo rumore o una portante muta, avanti subito.
            if (!closedOnNoise && now - lastVoice <= 3) return false
            holding = false
            since = now
            return true
        }
        // Assestamento dopo il cambio, piu' qualche pacchetto per decidere.
        if (now - since <= Squelch.SETTLE + 0.45) return false
        since = now
        return true
    }
}
