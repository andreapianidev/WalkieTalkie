package com.immaginet.talky.live

/** I frame binari di un Kiwi: un'etichetta di 3 byte, poi il corpo. */
sealed interface KiwiFrame {
    class Message(val params: Map<String, String?>) : KiwiFrame

    /** L'audio e' `packet` da [SOUND_HEADER] in poi: non si copia. */
    class Sound(val compressed: Boolean, val dBm: Double, val packet: ByteArray) : KiwiFrame

    /** Riga della cascata: inizio in fette dello zoom massimo, zoom, un byte per fetta. */
    class Waterfall(val xBin: Long, val zoom: Int, val dBm: FloatArray) : KiwiFrame

    companion object {
        const val SOUND_HEADER = 10
        private const val WATERFALL_HEADER = 16
        private const val COMPRESSED = 0x10
        val RATES = 4_000.0..192_000.0

        /** I Kiwi arrivano a 14. */
        const val DEEPEST_ZOOM = 20

        /** Un numero mandato dal ricevitore, se e' credibile: toDouble legge anche "Infinity" e "NaN". */
        fun number(params: Map<String, String?>, name: String, range: ClosedFloatingPointRange<Double>): Double? =
            params[name]?.toDoubleOrNull()?.takeIf { it in range }

        fun parse(data: ByteArray): KiwiFrame? {
            if (data.size < 3) return null
            return when (String(data, 0, 3, Charsets.US_ASCII)) {
                "MSG" -> Message(params(if (data.size > 4) String(data, 4, data.size - 4, Charsets.UTF_8) else ""))
                "SND" -> {
                    if (data.size < SOUND_HEADER) return null
                    val meter = (data[8].toInt() and 0xFF shl 8) or (data[9].toInt() and 0xFF)
                    Sound(data[3].toInt() and COMPRESSED != 0, 0.1 * meter - 127, data)
                }
                "W/F" -> {
                    if (data.size <= WATERFALL_HEADER) return null
                    fun word(at: Int): Long = (0..3).fold(0L) { sum, i -> sum or (data[at + i].toLong() and 0xFF shl 8 * i) }
                    // Un byte per fetta: dBm + 255.
                    val bins = FloatArray(data.size - WATERFALL_HEADER) {
                        (data[WATERFALL_HEADER + it].toInt() and 0xFF) - 255f
                    }
                    Waterfall(word(4), (word(8) and 0xFFFF).toInt(), bins)
                }
                else -> null
            }
        }

        /** `nome=valore nome nome=valore`, valori con percent-encoding. */
        fun params(text: String): Map<String, String?> =
            text.split(' ').filter { it.isNotEmpty() }.associate { pair ->
                val eq = pair.indexOf('=')
                if (eq < 0) pair to null else pair.substring(0, eq) to percentDecoded(pair.substring(eq + 1))
            }

        /** URLDecoder trasformerebbe anche i "+" in spazi. */
        private fun percentDecoded(value: String): String = runCatching {
            java.net.URLDecoder.decode(value.replace("+", "%2B"), "UTF-8")
        }.getOrDefault(value)

        /** Banda passante Kiwi per una sintonia, `low_cut` e `high_cut` in Hz. */
        fun passband(t: Tuning): IntRange = when (t.emission) {
            Emission.LSB -> -(t.bandwidth + 300)..-300
            Emission.USB -> 300..t.bandwidth + 300
            Emission.CW -> 500 - t.bandwidth / 2..500 + t.bandwidth / 2
            Emission.AM -> -t.bandwidth * 2..t.bandwidth * 2
            Emission.FM -> -t.bandwidth..t.bandwidth
        }

        fun modName(e: Emission): String = if (e == Emission.FM) "nbfm" else e.name.lowercase()
    }
}

/** IMA ADPCM come lo usa l'audio dei KiwiSDR (prima il nibble basso). Lo stato passa da un pacchetto all'altro. */
class ImaAdpcm {
    private var index = 0
    private var previous = 0

    fun reset() {
        index = 0
        previous = 0
    }

    fun decode(bytes: ByteArray, from: Int = 0): ShortArray {
        val out = ShortArray((bytes.size - from) * 2)
        for (i in from until bytes.size) {
            val b = bytes[i].toInt()
            out[(i - from) * 2] = sample(b and 0x0F)
            out[(i - from) * 2 + 1] = sample(b shr 4 and 0x0F)
        }
        return out
    }

    private fun sample(code: Int): Short {
        val step = STEPS[index]
        index = (index + INDEX_SHIFT[code and 7]).coerceIn(0, STEPS.lastIndex)
        var diff = step shr 3
        if (code and 1 != 0) diff += step shr 2
        if (code and 2 != 0) diff += step shr 1
        if (code and 4 != 0) diff += step
        if (code and 8 != 0) diff = -diff
        previous = (previous + diff).coerceIn(-32768, 32767)
        return previous.toShort()
    }

    private companion object {
        val STEPS = intArrayOf(
            7, 8, 9, 10, 11, 12, 13, 14, 16, 17, 19, 21, 23, 25, 28, 31, 34,
            37, 41, 45, 50, 55, 60, 66, 73, 80, 88, 97, 107, 118, 130, 143,
            157, 173, 190, 209, 230, 253, 279, 307, 337, 371, 408, 449, 494,
            544, 598, 658, 724, 796, 876, 963, 1060, 1166, 1282, 1411, 1552,
            1707, 1878, 2066, 2272, 2499, 2749, 3024, 3327, 3660, 4026,
            4428, 4871, 5358, 5894, 6484, 7132, 7845, 8630, 9493, 10442,
            11487, 12635, 13899, 15289, 16818, 18500, 20350, 22385, 24623,
            27086, 29794, 32767
        )
        val INDEX_SHIFT = intArrayOf(-1, -1, -1, -1, 2, 4, 6, 8)
    }
}
