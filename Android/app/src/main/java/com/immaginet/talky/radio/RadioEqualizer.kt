package com.immaginet.talky.radio

import android.content.Context
import android.media.audiofx.Equalizer
import androidx.core.content.edit
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProStore
import kotlin.math.ln
import kotlin.math.roundToInt
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Frequenze su cui sono disegnati i preset, le stesse di iPhone. */
private val PRESET_HZ = listOf(60, 230, 910, 4_000, 14_000)

/** Guadagni in dB sulle [PRESET_HZ]. Solo [FLAT] e' gratis. */
enum class EqPreset(val label: Int, val gains: List<Int>) {
    FLAT(R.string.ios_equalizer_preset_flat, listOf(0, 0, 0, 0, 0)),
    BASS(R.string.ios_equalizer_preset_bass, listOf(6, 4, 0, -2, -3)),
    VOCAL(R.string.ios_equalizer_preset_vocal, listOf(-2, 0, 4, 5, 2)),
    ROCK(R.string.ios_equalizer_preset_rock, listOf(4, 2, -1, 3, 5)),
    POP(R.string.ios_equalizer_preset_pop, listOf(2, 4, 3, 0, 2));

    fun allowed(isPro: Boolean): Boolean = isPro || this == FLAT

    /**
     * I livelli in millibel per le bande che ha questo telefono, che possono essere piu' o meno
     * di cinque: il disegno del preset si legge alla frequenza di ogni banda, in scala logaritmica.
     */
    fun levels(centersHz: List<Int>, minMillibel: Int, maxMillibel: Int): List<Int> = centersHz.map { hz ->
        val above = PRESET_HZ.indexOfFirst { it >= hz }
        val db = when (above) {
            -1 -> gains.last().toDouble()
            0 -> gains.first().toDouble()
            else -> {
                val low = ln(PRESET_HZ[above - 1].toDouble())
                val t = (ln(hz.toDouble()) - low) / (ln(PRESET_HZ[above].toDouble()) - low)
                gains[above - 1] + t * (gains[above] - gains[above - 1])
            }
        }
        (db * 100).roundToInt().coerceIn(minMillibel, maxMillibel)
    }
}

object RadioEqualizer {
    private const val KEY = "eq_preset"
    private val saved = MutableStateFlow(EqPreset.FLAT)

    /** La scelta salvata. Senza Pro suona [EqPreset.FLAT] ma la scelta resta per quando torna. */
    val preset: StateFlow<EqPreset> = saved

    private var effect: Equalizer? = null

    fun load(context: Context) {
        val name = prefs(context).getString(KEY, null)
        saved.value = EqPreset.entries.firstOrNull { it.name == name } ?: EqPreset.FLAT
    }

    fun select(context: Context, preset: EqPreset): Boolean {
        if (!preset.allowed(ProStore.isPro)) return false
        saved.value = preset
        prefs(context).edit { putString(KEY, preset.name) }
        apply()
        return true
    }

    /** Alcuni telefoni non offrono l'effetto: la radio suona lo stesso, piatta. */
    fun attach(audioSessionId: Int): Boolean {
        release()
        effect = runCatching { Equalizer(0, audioSessionId) }.getOrNull()
        apply()
        return effect != null
    }

    fun apply() {
        val equalizer = effect ?: return
        val preset = saved.value.takeIf { it.allowed(ProStore.isPro) } ?: EqPreset.FLAT
        runCatching {
            val (min, max) = equalizer.bandLevelRange.map { it.toInt() }
            val centers = (0 until equalizer.numberOfBands).map { equalizer.getCenterFreq(it.toShort()) / 1000 }
            preset.levels(centers, min, max).forEachIndexed { band, level ->
                equalizer.setBandLevel(band.toShort(), level.toShort())
            }
            equalizer.enabled = preset != EqPreset.FLAT
        }
    }

    fun release() {
        effect?.release()
        effect = null
    }

    private fun prefs(context: Context) = context.getSharedPreferences("talky_radio", Context.MODE_PRIVATE)
}
