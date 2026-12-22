package com.immaginet.talky.live

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor

/**
 * Spettro intorno alla sintonia e cascata degli ultimi secondi. Le righe arrivano dal ricevitore, circa
 * nove al secondo; tutti i buffer sono fissi. Si usa dal thread principale.
 */
class Panorama {
    /** Cambia a ogni riga: chi disegna lo legge per ridisegnare. */
    var frame by mutableIntStateOf(0)
        private set

    /** La cascata, la riga piu' nuova in alto: per ogni punto un livello 0...255. */
    val waterfall = ByteArray(COLUMNS * DEPTH)

    /** Lo spettro dell'ultima riga, 0...1 per colonna sopra il fondo. */
    val trace = FloatArray(COLUMNS)

    /** Bordi della finestra in Hz: la sintonia sta sempre nel mezzo. */
    var lowHz = 0.0
        private set
    var highHz = 0.0
        private set

    /** Quanto il segnale nella banda passante sta sopra il rumore, in dB. */
    var marginDb: Float? = null
        private set

    var rows = 0
        private set

    private val history = arrayOfNulls<SpectrumSweep>(DEPTH)
    private var newest = 0
    private var floorDbm = -130f
    private val row = FloatArray(COLUMNS)
    private val smoothed = FloatArray(COLUMNS)
    private var scratch = FloatArray(0)

    fun add(sweep: SpectrumSweep, dialHz: Int, passband: IntRange) {
        if (sweep.dBm.isEmpty()) return
        newest = (newest + DEPTH - 1) % DEPTH
        history[newest] = sweep
        val first = rows == 0
        rows = minOf(DEPTH, rows + 1)

        val span = sweep.endHz - sweep.startHz
        lowHz = dialHz - span / 2
        highHz = dialHz + span / 2

        // Fondo: un quinto delle fette sta sotto. Si muove piano, cosi' i colori non pulsano.
        if (scratch.size < sweep.dBm.size) scratch = FloatArray(sweep.dBm.size)
        sweep.dBm.copyInto(scratch)
        scratch.sort(0, sweep.dBm.size)
        val fifth = scratch[sweep.dBm.size / 5]
        floorDbm += (fifth - floorDbm) * (if (abs(fifth - floorDbm) > 15) 1f else 0.15f)

        // La finestra segue la sintonia, quindi tutte le righe si ridisegnano.
        for (y in 0 until rows) {
            resample(history[(newest + y) % DEPTH]!!)
            for (x in 0 until COLUMNS) waterfall[y * COLUMNS + x] = (level(row[x]) * 255).toInt().toByte()
        }

        resample(sweep)
        val width = (highHz - lowHz) / COLUMNS
        var strongest: Float? = null
        for (x in 0 until COLUMNS) {
            smoothed[x] = if (first) row[x] else (smoothed[x] + row[x]) / 2
            trace[x] = level(smoothed[x])
            val hz = lowHz + (x + 0.5) * width
            if (hz >= dialHz + passband.first && hz <= dialHz + passband.last) {
                strongest = maxOf(strongest ?: row[x], row[x])
            }
        }
        marginDb = strongest?.minus(floorDbm)
        frame++
    }

    /** Ricevitore nuovo o banda cambiata: la storia di prima non vale piu'. */
    fun clear() {
        history.fill(null)
        waterfall.fill(0)
        trace.fill(0f)
        rows = 0
        marginDb = null
        frame++
    }

    /** Per ogni colonna la fetta piu' forte che ci cade dentro, cosi' una portante stretta non sparisce. */
    private fun resample(sweep: SpectrumSweep) {
        val width = (highHz - lowHz) / COLUMNS
        for (column in 0 until COLUMNS) {
            val from = lowHz + column * width
            val a = floor((from - sweep.startHz) / sweep.binHz).toInt()
            val b = ceil((from + width - sweep.startHz) / sweep.binHz).toInt()
            val lower = maxOf(0, a)
            val upper = minOf(sweep.dBm.size, maxOf(b, a + 1))
            var best = -160f
            for (i in lower until upper) best = maxOf(best, sweep.dBm[i])
            row[column] = best
        }
    }

    /** 0 al fondo, 1 a 45 dB sopra: la scala di un S-meter, da S0 a oltre S9. */
    private fun level(dBm: Float): Float = ((dBm - floorDbm + 3) / 45).coerceIn(0f, 1f)

    companion object {
        const val COLUMNS = 256

        /** Circa otto secondi alla velocita' scelta. */
        const val DEPTH = 72
    }
}
