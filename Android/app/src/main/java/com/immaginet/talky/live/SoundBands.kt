package com.immaginet.talky.live

import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.log10
import kotlin.math.pow
import kotlin.math.sin

/** Quello che si sente, in 24 bande logaritmiche da 60 Hz in su: per i ricevitori senza cascata. */
class SoundBands(private val clock: () -> Double = { System.nanoTime() / 1e9 }) {
    private val block = FloatArray(SIZE)
    private var filled = 0
    private val target = FloatArray(COUNT)
    private val shown = FloatArray(COUNT)
    private var lastIngest = -1e9
    private var lastShown = -1e9
    private val real = FloatArray(SIZE)
    private val imag = FloatArray(SIZE)
    private val window = FloatArray(SIZE) { (0.5 - 0.5 * cos(2 * PI * it / SIZE)).toFloat() }
    private val twiddleCos = FloatArray(SIZE / 2) { cos(2 * PI * it / SIZE).toFloat() }
    private val twiddleSin = FloatArray(SIZE / 2) { -sin(2 * PI * it / SIZE).toFloat() }

    @Synchronized
    fun reset() {
        filled = 0
        target.fill(0f)
        shown.fill(0f)
        lastIngest = -1e9
    }

    @Synchronized
    fun ingest(samples: ShortArray, rate: Int) {
        if (rate <= 0) return
        lastIngest = clock()
        for (s in samples) {
            block[filled++] = s / 32768f
            if (filled == SIZE) {
                analyse(rate)
                filled = 0
            }
        }
    }

    /** Riempie [out] con le altezze di adesso (0...1). Vero se l'audio e' arrivato nell'ultimo secondo. */
    @Synchronized
    fun display(out: FloatArray): Boolean {
        val now = clock()
        val flowing = now - lastIngest < 1
        // Sale subito, scende piano: come gli strumenti a lancetta.
        val dt = (now - lastShown).coerceIn(0.0, 0.2).toFloat()
        lastShown = now
        for (i in 0 until COUNT) {
            val t = if (flowing) target[i] else 0f
            shown[i] = if (t >= shown[i]) t else maxOf(t, shown[i] - dt * 1.6f)
            out[i] = shown[i]
        }
        return flowing
    }

    private fun analyse(rate: Int) {
        for (i in 0 until SIZE) {
            real[i] = block[i] * window[i]
            imag[i] = 0f
        }
        transform()
        // Un seno a piena scala con la finestra di Hann da' |X| = n/4: 0 dB.
        val fullScale = (SIZE / 4f).pow(2)
        val top = minOf(16_000.0, rate / 2 * 0.95)
        for (band in 0 until COUNT) {
            val from = 60 * (top / 60).pow(band.toDouble() / COUNT)
            val to = 60 * (top / 60).pow((band + 1.0) / COUNT)
            val first = maxOf(1, (from / rate * SIZE).toInt())
            val last = minOf(SIZE / 2 - 1, maxOf(first, (to / rate * SIZE).toInt()))
            var strongest = 0f
            for (i in first..last) strongest = maxOf(strongest, real[i] * real[i] + imag[i] * imag[i])
            val db = 10 * log10(maxOf(strongest / fullScale, 1e-12f))
            target[band] = ((db + 60) / 60).coerceIn(0f, 1f)
        }
    }

    /** FFT radix-2 sul posto. */
    private fun transform() {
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
            val step = SIZE / length
            for (start in 0 until SIZE step length) {
                for (k in 0 until length / 2) {
                    val a = start + k
                    val b = a + length / 2
                    val wr = twiddleCos[k * step]
                    val wi = twiddleSin[k * step]
                    val xr = real[b] * wr - imag[b] * wi
                    val xi = real[b] * wi + imag[b] * wr
                    real[b] = real[a] - xr
                    imag[b] = imag[a] - xi
                    real[a] += xr
                    imag[a] += xi
                }
            }
            length *= 2
        }
    }

    companion object {
        const val COUNT = 24
        private const val SIZE = 1024
    }
}
