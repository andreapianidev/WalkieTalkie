package com.immaginet.talky.live

import kotlin.math.roundToInt

/**
 * I 40 canali CB, uguali nei paesi CEPT e FCC, e la zona DX in SSB sopra il 40, dove si chiama sulla
 * 27.555 USB. AM dall'1 al 35 e LSB dal 36 al 40 e' l'uso degli operatori, non una regola.
 */
object CitizensBand {
    /** Canale 1 in testa. Il 24 e il 25 stanno sotto il 23, da sempre. */
    val channels: List<Int> = listOf(
        26_965, 26_975, 26_985, 27_005, 27_015, 27_025, 27_035, 27_055, 27_065, 27_075,
        27_085, 27_105, 27_115, 27_125, 27_135, 27_155, 27_165, 27_175, 27_185, 27_205,
        27_215, 27_225, 27_255, 27_235, 27_245, 27_265, 27_275, 27_285, 27_295, 27_305,
        27_315, 27_325, 27_335, 27_345, 27_355, 27_365, 27_375, 27_385, 27_395, 27_405
    ).map { it * 1000 }

    const val DX_CALL = 27_555_000

    /** Dove la manopola puo' andare: dal canale 1 alla fine della zona DX. */
    val dial = 26_960_000..27_860_000

    /** Le frequenze della scansione DX, sul passo di 5 kHz. */
    val dxSteps: List<Int> = (27_415_000..27_855_000 step 5_000).toList()

    /** Prima accensione: la chiamata DX, dove c'e' piu' gente quando la banda e' aperta. */
    val firstTuning = tuning(DX_CALL, Emission.USB)

    fun channelAt(hz: Int): Int? = channels.indexOf(hz).takeIf { it >= 0 }?.plus(1)

    fun isDx(hz: Int): Boolean = hz > channels[39] + 5_000

    fun usualEmission(hz: Int): Emission = when {
        isDx(hz) -> Emission.USB
        (channelAt(hz) ?: 0) >= 36 -> Emission.LSB
        else -> Emission.AM
    }

    fun tuning(hz: Int, emission: Emission): Tuning {
        val bandwidth = when (emission) {
            Emission.AM -> 2250 // passa +-4,5 kHz
            Emission.FM -> 5000
            Emission.LSB, Emission.USB -> 2700
            Emission.CW -> 500
        }
        return Tuning(hz, emission, bandwidth)
    }

    /** L'emissione segue il canale; se l'ha scelta chi ascolta (FM, per esempio) resta quella. */
    fun retune(from: Tuning, hz: Int): Tuning =
        tuning(hz, if (from.emission == usualEmission(from.hz)) usualEmission(hz) else from.emission)

    /**
     * Canale dopo canale fra i 40, a passi di 5 kHz nella zona DX. Fuori griglia (dopo una sintonia
     * fine) va al primo canale nella direzione. [delta] vale 1 o -1.
     */
    fun step(from: Tuning, delta: Int): Tuning {
        val hz = from.hz
        if (isDx(hz)) {
            val next = if (delta > 0) dxSteps.firstOrNull { it > hz } ?: dxSteps.first()
            else dxSteps.lastOrNull { it < hz } ?: dxSteps.last()
            return tuning(next, from.emission)
        }
        channelAt(hz)?.let { return retune(from, channels[(it - 1 + delta + 40) % 40]) }
        val next = if (delta > 0) channels.filter { it > hz }.minOrNull() ?: channels[0]
        else channels.filter { it < hz }.maxOrNull() ?: channels[39]
        return retune(from, next)
    }

    fun nextMode(from: Tuning): Tuning {
        val order = listOf(Emission.AM, Emission.FM, Emission.LSB, Emission.USB)
        return tuning(from.hz, order[(order.indexOf(from.emission) + 1) % order.size])
    }

    /** Accetta "27.555", "27,555" e anche "27555" (kHz). Null se non e' CB. */
    fun parseTyped(text: String): Int? {
        val value = text.replace(',', '.').trim().toDoubleOrNull() ?: return null
        if (value.isNaN()) return null
        val hz = (if (value < 100) value * 1_000_000 else value * 1000).roundToInt()
        return hz.takeIf { it in dial }
    }
}
