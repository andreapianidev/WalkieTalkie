package com.immaginet.talky.radio

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.log10
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.sin

private const val SIZE = 1024

/** L'audio passa al player un po' prima di uscire dall'altoparlante. */
private const val OUTPUT_DELAY_S = 0.25

/**
 * Quello che si sente, diviso in bande come sul display di un equalizzatore: FFT di 1024
 * campioni, 24 bande da 60 Hz in su in scala logaritmica, in dB. Gli stessi conti di iPhone,
 * sui campioni veri che il player sta suonando.
 */
class SoundBands(private val clock: () -> Long = System::nanoTime) {
    private class Frame(val time: Double, val bands: FloatArray, val peak: Float)

    class Display(
        val bands: FloatArray,
        /** Livello degli ultimi sei secondi, dal piu' vecchio al piu' nuovo. */
        val history: FloatArray,
        val flowing: Boolean
    ) {
        /** Nel silenzio due letture di fila sono uguali: non c'e' niente da ridisegnare. */
        fun looksLike(other: Display) =
            flowing == other.flowing && bands.contentEquals(other.bands) && history.contentEquals(other.history)
    }

    /** La FFT gira solo mentre qualcuno guarda il quadrante. */
    @Volatile
    var watched = false

    private val window = FloatArray(SIZE) { (0.5 - 0.5 * cos(2 * PI * it / SIZE)).toFloat() }
    private val pending = FloatArray(SIZE)
    private var filled = 0
    private var time = 0.0
    private val frames = ArrayDeque<Frame>()
    private var lastIngest: Long? = null
    private val shown = FloatArray(BANDS)
    private var lastShown = 0L

    @Synchronized
    fun reset() {
        filled = 0
        time = 0.0
        frames.clear()
        shown.fill(0f)
        lastIngest = null
    }

    /** Campioni mono a 16 bit, come escono dai ricevitori e dalla voce delle stanze. */
    fun ingest(samples: ShortArray, rate: Int) = ingest(FloatArray(samples.size) { samples[it] / 32768f }, rate)

    /** Campioni mono fra -1 e 1, nell'ordine in cui arrivano. */
    @Synchronized
    fun ingest(samples: FloatArray, rate: Int) {
        if (rate <= 0 || samples.isEmpty()) return
        lastIngest = clock()
        for (sample in samples) {
            pending[filled++] = sample
            if (filled < SIZE) continue
            filled = 0
            frames.addLast(Frame(time, analyse(rate), pending.maxOf { abs(it) }))
            time += SIZE.toDouble() / rate
        }
        // Una quindicina di secondi: la storia ne mostra sei.
        while (frames.size > 700) frames.removeFirst()
    }

    @Synchronized
    fun display(): Display {
        val now = clock()
        val heard = (frames.lastOrNull()?.time ?: 0.0) - OUTPUT_DELAY_S
        val index = frames.indexOfLast { it.time <= heard }
        val flowing = index >= 0 && lastIngest?.let { now - it < 1_000_000_000L } == true
        val target = if (flowing) frames[index].bands else FloatArray(BANDS)
        // Sale subito, scende piano: come gli strumenti a lancetta.
        val fall = min(0.2, max(0.0, (now - lastShown) / 1e9)).toFloat() * 1.6f
        lastShown = now
        for (i in 0 until BANDS) shown[i] = max(target[i], shown[i] - fall)

        val history = FloatArray(HISTORY)
        val span = 6.0 / HISTORY
        var frame = index
        var column = HISTORY - 1
        while (column >= 0 && frame >= 0) {
            val edge = heard - (HISTORY - 1 - column) * span
            var peak = 0f
            while (frame >= 0 && frames[frame].time > edge - span) peak = max(peak, frames[frame--].peak)
            history[column--] = min(1f, peak)
        }
        return Display(shown.copyOf(), history, flowing)
    }

    private fun analyse(rate: Int): FloatArray {
        val real = FloatArray(SIZE) { pending[it] * window[it] }
        val imag = FloatArray(SIZE)
        fft(real, imag)
        // Un seno a piena scala, con la finestra di Hann, arriva a SIZE / 4: 0 dB.
        val fullScale = (SIZE / 4f) * (SIZE / 4f)
        val top = min(16_000.0, rate / 2 * 0.95)
        return FloatArray(BANDS) { band ->
            val from = max(1, (edgeHz(band, top) / rate * SIZE).toInt())
            val to = min(SIZE / 2 - 1, max(from, (edgeHz(band + 1, top) / rate * SIZE).toInt()))
            var strongest = 0f
            for (i in from..to) strongest = max(strongest, real[i] * real[i] + imag[i] * imag[i])
            val db = 10 * log10(max(strongest / fullScale, 1e-12f))
            min(1f, max(0f, (db + 60) / 60))
        }
    }

    private fun edgeHz(band: Int, top: Double) = 60 * (top / 60).pow(band.toDouble() / BANDS)

    /** Radix 2 sul posto. */
    private fun fft(real: FloatArray, imag: FloatArray) {
        var j = 0
        for (i in 1 until SIZE) {
            var bit = SIZE shr 1
            while (j and bit != 0) {
                j = j xor bit
                bit = bit shr 1
            }
            j = j or bit
            if (i < j) {
                real[i] = real[j].also { real[j] = real[i] }
                imag[i] = imag[j].also { imag[j] = imag[i] }
            }
        }
        var length = 2
        while (length <= SIZE) {
            val angle = -2 * PI / length
            for (k in 0 until length / 2) {
                val wr = cos(angle * k).toFloat()
                val wi = sin(angle * k).toFloat()
                for (start in k until SIZE step length) {
                    val other = start + length / 2
                    val r = real[other] * wr - imag[other] * wi
                    val m = real[other] * wi + imag[other] * wr
                    real[other] = real[start] - r
                    imag[other] = imag[start] - m
                    real[start] += r
                    imag[start] += m
                }
            }
            length *= 2
        }
    }

    companion object {
        const val BANDS = 24
        const val HISTORY = 90
    }
}
