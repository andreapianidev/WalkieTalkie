package com.immaginet.talky.live

import java.util.Locale
import kotlin.math.floor
import kotlin.math.min
import kotlin.math.roundToInt

enum class LiveBand { HF, CB }

enum class Emission { LSB, USB, AM, FM, CW }

data class Tuning(val hz: Int, val emission: Emission, val bandwidth: Int) {
    val megahertzText: String get() = megahertz(hz)

    companion object {
        val HF_RANGE = 100_000..30_000_000

        fun megahertz(hz: Int): String = String.format(Locale.US, "%.3f", hz / 1_000_000.0)
    }
}

/** Perche' un collegamento non va. Il testo lo sceglie l'interfaccia. */
enum class LiveProblem { FULL, REFUSED, DOWN, CLOSED, TIMEOUT }

sealed interface LinkState {
    data object Idle : LinkState
    data object Connecting : LinkState
    data object Online : LinkState

    /** [refused]: il ricevitore ha detto di no; altrimenti il collegamento e' caduto. */
    data class Failed(val problem: LiveProblem, val refused: Boolean) : LinkState
}

/** Una riga della cascata: potenza per fetta di frequenza, dal bordo sinistro in su. */
class SpectrumSweep(val startHz: Double, val binHz: Double, val dBm: FloatArray) {
    val endHz: Double get() = startHz + binHz * dBm.size
}

sealed interface LiveEvent {
    data class Link(val state: LinkState) : LiveEvent
    data class Signal(val dBm: Double) : LiveEvent
    data class Level(val level: Float) : LiveEvent
    data class SquelchChanged(val open: Boolean) : LiveEvent
    class Sweep(val sweep: SpectrumSweep) : LiveEvent

    /** Il ricevitore manda lo spettro oppure no: una volta sola per collegamento. */
    data class Spectrum(val available: Boolean) : LiveEvent
}

/** Convenzione IARU per l'HF: S9 vale -73 dBm, ogni unita' S 6 dB. */
object SignalScale {
    fun label(dBm: Double): String =
        if (dBm <= -73) "S${floor(maxOf(0.0, 9 + (dBm + 73) / 6)).toInt()}"
        else "S9+${min(60.0, dBm + 73).roundToInt()}"

    /** 0...1 sulla scala S0...S9+40. */
    fun fraction(dBm: Double): Float = ((dBm + 127) / 94).toFloat().coerceIn(0f, 1f)
}

/** Stazioni che trasmettono voce o segnali tutto il giorno, piu' le frequenze di chiamata dei radioamatori. */
data class HFChannel(
    val id: String,
    val name: String,
    val kind: Kind,
    val tuning: Tuning,
    /** Dove sta il trasmettitore; null per le bande radioamatoriali, ascoltate vicino a chi usa l'app. */
    val latitude: Double? = null,
    val longitude: Double? = null
) {
    enum class Kind { AVIATION, TIME, AMATEUR, DIGITAL }

    companion object {
        val ALL = listOf(
            HFChannel("shannon-volmet", "SHANNON VOLMET", Kind.AVIATION, Tuning(5_505_000, Emission.USB, 2800), 52.70, -8.92),
            HFChannel("raf-volmet", "RAF VOLMET", Kind.AVIATION, Tuning(5_450_000, Emission.USB, 2800), 51.75, -1.58),
            HFChannel("newyork-volmet", "NEW YORK VOLMET", Kind.AVIATION, Tuning(6_604_000, Emission.USB, 2800), 40.78, -73.10),
            HFChannel("shanwick", "SHANWICK OCEANIC", Kind.AVIATION, Tuning(8_879_000, Emission.USB, 2800), 52.75, -8.93),
            HFChannel("wwv-10", "WWV 10 MHz", Kind.TIME, Tuning(10_000_000, Emission.AM, 4000), 40.68, -105.04),
            HFChannel("wwv-15", "WWV 15 MHz", Kind.TIME, Tuning(15_000_000, Emission.AM, 4000), 40.68, -105.04),
            HFChannel("chu", "CHU CANADA", Kind.TIME, Tuning(7_850_000, Emission.AM, 4000), 45.30, -75.75),
            HFChannel("ham-80", "80 m SSB", Kind.AMATEUR, Tuning(3_700_000, Emission.LSB, 2800)),
            HFChannel("ham-40", "40 m SSB", Kind.AMATEUR, Tuning(7_150_000, Emission.LSB, 2800)),
            HFChannel("ham-20", "20 m SSB", Kind.AMATEUR, Tuning(14_250_000, Emission.USB, 2800)),
            HFChannel("ft8-20", "FT8 20 m", Kind.DIGITAL, Tuning(14_074_000, Emission.USB, 2800))
        )
    }
}
