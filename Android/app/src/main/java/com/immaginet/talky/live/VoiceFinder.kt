package com.immaginet.talky.live

import kotlin.math.abs
import kotlin.math.floor
import kotlin.math.min
import kotlin.math.roundToInt

/** Su che onde si cerca qualcuno che parla. */
enum class HuntGround {
    AMATEUR, CITIZENS;

    val band: LiveBand get() = if (this == CITIZENS) LiveBand.CB else LiveBand.HF

    fun bands(place: Place): List<PhoneBand> = if (this == CITIZENS) PhoneBand.CITIZENS else PhoneBand.toTry(place)
}

/** Il pezzo di una banda dove si parla: in SSB dove capita sulle bande dei radioamatori e in DX, sui canali in CB. */
data class PhoneBand(
    val id: String,
    val range: IntRange,
    val emission: Emission,
    /** I canali CB del pezzo, vuoto dove chi parla si mette dove trova posto. */
    val channels: List<Int> = emptyList()
) {
    val middle: Tuning get() = tuning((range.first + range.last) / 2)

    fun tuning(hz: Int) = Tuning(hz, emission, 2700)

    companion object {
        /** 30 MHz / 2^7: 234 kHz in vista, la banda intera in una riga sola. */
        const val ZOOM = 7

        /** Righe che bastano a vedere una voce andare e venire: poco piu' di un secondo. */
        const val ROWS = 11

        /** Dove non si sente un radioamatore: sulla 14.140 una stazione russa legge notizie di guerra tutto il giorno. */
        val AVOIDED = listOf(14_140_000)

        /** La CB in tre finestre: i canali dal 19 in su, quelli sotto, la zona DX intorno alla chiamata. */
        val CITIZENS: List<PhoneBand> = listOf(27_180_000..27_410_000, 26_960_000..27_180_000).map { range ->
            PhoneBand("cb${range.first / 1_000_000}", range, Emission.AM, CitizensBand.channels.filter { it in range })
        } + PhoneBand("cbdx", 27_450_000..27_670_000, Emission.USB)

        /**
         * Le bande da provare, la piu' promettente per prima. Di giorno i 40 e i 20 metri, col buio gli 80
         * e i 40: dipende dal sole sopra il ricevitore, non dall'ora del telefono. In America la fonia sta
         * piu' in alto.
         */
        fun toTry(place: Place, atMillis: Long = System.currentTimeMillis()): List<PhoneBand> {
            val americas = place.longitude < -30 && place.longitude > -170
            val m80 = PhoneBand("80", if (americas) 3_800_000..3_990_000 else 3_610_000..3_800_000, Emission.LSB)
            val m40 = PhoneBand("40", if (americas) 7_130_000..7_300_000 else 7_080_000..7_200_000, Emission.LSB)
            val m20 = PhoneBand("20", 14_130_000..14_345_000, Emission.USB)
            val sun = sunHour(place.longitude, atMillis)
            return when {
                sun >= 8 && sun < 16 -> listOf(m40, m20, m80)
                sun >= 16 && sun < 19 || sun >= 6 && sun < 8 -> listOf(m40, m80, m20)
                else -> listOf(m80, m40, m20)
            }
        }

        /** L'ora del sole a quella longitudine, 0...24. */
        fun sunHour(longitude: Double, atMillis: Long): Double {
            val hours = atMillis / 3_600_000.0 + longitude / 15
            return hours - floor(hours / 24) * 24
        }
    }
}

/** Raccoglie le righe della cascata e dice dove c'e' una voce. */
class VoiceFinder(private val band: PhoneBand) {
    /** [strength] e' quanto promette: dB sopra il rumore, piu' il lato giusto e il ritmo. */
    data class Voice(val tuning: Tuning, val strength: Double)

    private val rows = ArrayList<FloatArray>()
    private var startHz = 0.0
    private var binHz = 0.0

    val rowCount: Int get() = rows.size

    fun add(sweep: SpectrumSweep) {
        // Le prime righe dopo un cambio di zoom sono ancora di quello di prima.
        if (sweep.startHz > band.range.first || sweep.endHz < band.range.last || sweep.binHz >= 400) return
        if (sweep.startHz != startHz || sweep.dBm.size != rows.firstOrNull()?.size) {
            rows.clear()
            startHz = sweep.startHz
            binHz = sweep.binHz
        }
        rows += sweep.dBm
    }

    /**
     * Dove vale la pena ascoltare, il punto piu' promettente per primo. Una voce riempie 2,4 kHz da un lato
     * solo della sintonia e va su e giu' con le parole: una portante e' una riga sottile, un disturbo largo
     * non si muove.
     *
     * Soglie di iOS, tarate il 25/12/2026 su 14 bande riprese da nove zone del mondo. Sono larghe apposta,
     * decide [SpeechEar].
     */
    fun voices(): List<Voice> {
        if (rows.size < 8) return emptyList()
        val bins = rows[0].size
        val mean = DoubleArray(bins) { i -> rows.sumOf { it[i].toDouble() } / rows.size }
        val inBand = maxOf(0, bin(band.range.first.toDouble()))..min(bins - 1, bin(band.range.last.toDouble()))
        val floor = percentile(mean.slice(inBand), 0.3)
        if (band.channels.isNotEmpty()) return busyChannels(mean, floor)

        val side = if (band.emission == Emission.LSB) -1 else 1
        val found = ArrayList<Voice>()
        // Chi parla si mette quasi sempre sul kHz tondo.
        for (hz in band.range.first + 3000..band.range.last - 3000 step 1000) {
            if (PhoneBand.AVOIDED.any { abs(it - hz) < 4000 }) continue
            fun span(a: Int, b: Int): IntRange {
                val x = bin(hz + side * a.toDouble())
                val y = bin(hz + side * b.toDouble())
                return min(x, y)..maxOf(x, y)
            }
            val voice = span(300, 2500)
            val low = span(200, 1100)
            val outside = span(-1000, -200)
            if (listOf(voice, low, outside).any { it.first < 0 || it.last >= bins }) continue
            fun above(r: IntRange) = r.sumOf { mean[it] } / r.count() - floor
            val level = above(voice)
            if (level <= 3 || percentile(mean.slice(voice), 0.4) - floor <= 1) continue
            val beat = rows.map { row -> voice.sumOf { row[it].toDouble() } / voice.count() }
            val swing = percentile(beat, 0.9) - percentile(beat, 0.1)
            if (swing <= 5) continue
            // Il grosso della voce sta sotto il kHz e dall'altra parte della sintonia non c'e' niente: e' cio'
            // che dice da che lato mettersi.
            val strength = level + above(low) / 2 - 1.5 * maxOf(0.0, above(outside)) + min(swing, 10.0) / 2
            found += Voice(band.tuning(hz), strength)
        }
        // Le sintonie accanto alla stessa voce sono la stessa voce.
        val kept = ArrayList<Voice>()
        for (v in found.sortedByDescending { it.strength }) {
            if (kept.none { abs(it.tuning.hz - v.tuning.hz) < 2000 }) kept += v
        }
        return kept
    }

    /**
     * I canali CB con dentro qualcosa, il piu' forte per primo. Se e' una voce lo dice [SpeechEar]: qui l'AM
     * si riconosce dalla portante, una riga sottile in mezzo al canale, e l'FM perche' lo riempie tutto. Gli
     * altri modi del canale restano come seconda prova.
     */
    private fun busyChannels(mean: DoubleArray, floor: Double): List<Voice> = band.channels.flatMap { hz ->
        fun peak(from: Int, to: Int): Double {
            val range = bin(hz + from.toDouble())..bin(hz + to.toDouble())
            if (range.first < 0 || range.last >= mean.size) return -200.0
            return range.maxOf { mean[it] }
        }
        val carrier = peak(-500, 500) - floor
        val sides = (peak(-3500, -1000) + peak(1000, 3500)) / 2 - floor
        val level = maxOf(carrier, sides)
        if (level <= 6) return@flatMap emptyList()
        val modes = when {
            CitizensBand.usualEmission(hz) == Emission.LSB -> listOf(Emission.LSB, Emission.AM, Emission.FM)
            carrier - sides > 8 -> listOf(Emission.AM, Emission.FM)
            else -> listOf(Emission.FM, Emission.AM)
        }
        modes.mapIndexed { turn, mode -> Voice(CitizensBand.tuning(hz, mode), level - turn * 12) }
    }.sortedByDescending { it.strength }

    private fun bin(hz: Double): Int = ((hz - startHz) / binHz).roundToInt()

    private fun percentile(values: List<Double>, p: Double): Double {
        if (values.isEmpty()) return 0.0
        return values.sorted()[min(values.size - 1, (values.size * p).toInt())]
    }
}
