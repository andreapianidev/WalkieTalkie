package com.immaginet.talky.live

/**
 * Dice se in un pezzo d'audio c'e' qualcuno che parla. [classify] riceve [WINDOW] campioni a 16 kHz fra -1
 * e 1 e risponde quanto somigliano a una voce, 0...1: nell'app e' [Yamnet].
 */
class SpeechEar(private val classify: (FloatArray) -> Float) {
    /** La finestra che somiglia di piu' a una voce, zero se l'audio non ne riempie una. */
    fun speech(samples: ShortArray, rate: Int): Double {
        val audio = resample(samples, rate)
        var best = 0f
        for (from in 0..audio.size - WINDOW step WINDOW / 4) {
            best = maxOf(best, classify(audio.copyOfRange(from, from + WINDOW)))
        }
        return best.toDouble()
    }

    companion object {
        /**
         * Tarate il 27/12/2026 su 399 pezzi da 1,7 s presi da ricevitori veri, contro il classificatore di
         * iOS: a 0,5 restano tutte le voci che trova lui, mentre fruscio, FT8, telegrafia e canali CB vuoti
         * stanno quasi sempre sotto 0,15.
         */
        const val SPEAKING = 0.5
        const val STILL_SPEAKING = 0.3
        const val NOT_SPEAKING = 0.15

        const val RATE = 16_000
        const val WINDOW = 15_600

        /** I Kiwi mandano circa 12 kHz, il classificatore ne vuole 16. */
        fun resample(samples: ShortArray, rate: Int): FloatArray {
            if (samples.size < 2) return FloatArray(0)
            val step = rate / RATE.toDouble()
            return FloatArray(((samples.size - 1) / step).toInt()) {
                val at = it * step
                val left = at.toInt()
                val part = (at - left).toFloat()
                (samples[left] * (1 - part) + samples[left + 1] * part) / 32768f
            }
        }
    }
}
