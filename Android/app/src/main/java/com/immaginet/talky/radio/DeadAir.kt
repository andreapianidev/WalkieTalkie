package com.immaginet.talky.radio

/**
 * L'audio arriva ma non contiene suono: la stazione trasmette silenzio, e per il player va
 * tutto bene. Gli stessi limiti di iPhone (`Shared/RealRadio/SoundBands.swift`).
 */
class DeadAir {
    private var quiet = 0.0

    /** Vero una volta sola, quando il silenzio passa il limite. */
    fun passes(peak: Int, seconds: Double): Boolean {
        if (peak >= FLOOR) {
            quiet = 0.0
            return false
        }
        val before = quiet
        quiet += seconds
        return before < LIMIT_S && quiet >= LIMIT_S
    }

    companion object {
        /** Piu' lungo di ogni pausa vera fra due brani. */
        const val LIMIT_S = 30.0
        /** -66 dB su 16 bit: sotto, non si sente niente nemmeno al massimo. */
        const val FLOOR = 16
    }
}
