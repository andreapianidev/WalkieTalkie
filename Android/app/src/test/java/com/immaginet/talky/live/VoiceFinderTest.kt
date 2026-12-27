package com.immaginet.talky.live

import kotlin.math.abs
import kotlin.random.Random
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Una riga di spettro come la manda un Kiwi a zoom 7: 1024 fette da 229 Hz intorno a [middleHz]. */
internal fun fakeSweep(middleHz: Int, dBm: (hz: Double) -> Double): SpectrumSweep {
    val binHz = 30_000_000.0 / 128 / 1024
    val start = middleHz - 512 * binHz
    return SpectrumSweep(start, binHz, FloatArray(1024) { dBm(start + it * binHz).toFloat() })
}

class VoiceFinderTest {
    private val forty = PhoneBand("40", 7_080_000..7_200_000, Emission.LSB)
    private val channels = PhoneBand.CITIZENS[0]
    private val random = Random(7)

    private fun noise() = -110 + random.nextDouble(-2.0, 2.0)

    /** Undici righe: [signal] dice quanti dB sopra il fondo ci sono li' in quella riga. */
    private fun finder(band: PhoneBand, signal: (hz: Double, row: Int) -> Double) = VoiceFinder(band).apply {
        repeat(PhoneBand.ROWS) { row -> add(fakeSweep(band.middle.hz) { hz -> noise() + signal(hz, row) }) }
    }

    /** Una voce in LSB: sotto la portante che non c'e', piu' forte vicino, a parole e pause. */
    private fun lsb(hz: Double, dial: Int, row: Int): Double {
        val below = dial - hz
        if (below !in 200.0..2700.0 || row % 4 == 3) return 0.0
        return if (below < 1100) 28.0 else 18.0
    }

    @Test
    fun `an SSB voice is found on its dial and on its side`() {
        val voices = finder(forty) { hz, row -> lsb(hz, 7_142_000, row) }.voices()
        assertTrue("${voices.firstOrNull()}", abs(voices.first().tuning.hz - 7_142_000) <= 1000)
        assertEquals(Emission.LSB, voices.first().tuning.emission)
    }

    @Test
    fun `two voices are two and the stronger comes first`() {
        val voices = finder(forty) { hz, row -> lsb(hz, 7_100_000, row) + 1.4 * lsb(hz, 7_160_000, row + 1) }.voices()
        assertTrue(abs(voices[0].tuning.hz - 7_160_000) <= 1000)
        assertTrue(voices.any { abs(it.tuning.hz - 7_100_000) <= 1000 })
        for (a in voices) assertTrue(voices.none { it !== a && abs(it.tuning.hz - a.tuning.hz) < 2000 })
    }

    @Test
    fun `noise a carrier and a steady wide signal are not voices on the amateur bands`() {
        assertEquals(emptyList<VoiceFinder.Voice>(), finder(forty) { _, _ -> 0.0 }.voices())
        assertEquals(emptyList<VoiceFinder.Voice>(), finder(forty) { hz, _ -> if (abs(hz - 7_120_000) < 150) 40.0 else 0.0 }.voices())
        assertEquals(emptyList<VoiceFinder.Voice>(), finder(forty) { hz, _ -> if (hz in 7_130_000.0..7_133_000.0) 25.0 else 0.0 }.voices())
    }

    @Test
    fun `the war news station on 14140 is left out`() {
        val twenty = PhoneBand("20", 14_130_000..14_345_000, Emission.USB)
        val voices = finder(twenty) { hz, row -> if (hz - 14_140_000 in 200.0..2700.0 && row % 4 != 3) 30.0 else 0.0 }.voices()
        assertTrue(voices.none { abs(it.tuning.hz - 14_140_000) < 4000 })
    }

    @Test
    fun `a carrier on a CB channel is AM first and FM as second try`() {
        val hz = CitizensBand.channels[18]
        val voices = finder(channels) { f, _ -> if (abs(f - hz) < 150) 35.0 else 0.0 }.voices()
        assertEquals(listOf(hz to Emission.AM, hz to Emission.FM), voices.map { it.tuning.hz to it.tuning.emission })
    }

    @Test
    fun `a CB channel filled edge to edge is FM first`() {
        val hz = CitizensBand.channels[29]
        val first = finder(channels) { f, _ -> if (abs(f - hz) < 4000) 25.0 else 0.0 }.voices().first()
        assertEquals(CitizensBand.tuning(hz, Emission.FM), first.tuning)
    }

    @Test
    fun `channels from 36 up are tried in LSB first and noise gives no channel`() {
        val hz = CitizensBand.channels[37]
        val first = finder(channels) { f, _ -> if (hz - f in 200.0..2700.0) 25.0 else 0.0 }.voices().first()
        assertEquals(CitizensBand.tuning(hz, Emission.LSB), first.tuning)
        assertEquals(emptyList<VoiceFinder.Voice>(), finder(channels) { _, _ -> 0.0 }.voices())
    }

    @Test
    fun `rows of another zoom or band are ignored and few rows say nothing`() {
        val finder = VoiceFinder(forty)
        finder.add(SpectrumSweep(0.0, 29_296.0, FloatArray(1024) { -110f }))
        finder.add(fakeSweep(14_200_000) { -110.0 })
        assertEquals(0, finder.rowCount)
        repeat(7) { row -> finder.add(fakeSweep(forty.middle.hz) { noise() + lsb(it, 7_142_000, row) }) }
        assertEquals(7, finder.rowCount)
        assertTrue(finder.voices().isEmpty())
    }

    @Test
    fun `every CB channel is in one window and each window fits the waterfall`() {
        assertEquals(CitizensBand.channels.sorted(), PhoneBand.CITIZENS.flatMap { it.channels }.sorted())
        for (band in PhoneBand.CITIZENS) {
            val sweep = fakeSweep(band.middle.hz) { -110.0 }
            assertTrue(band.id, sweep.startHz <= band.range.first && sweep.endHz >= band.range.last)
        }
        assertFalse(CitizensBand.DX_CALL !in PhoneBand.CITIZENS[2].range)
    }

    @Test
    fun `bands follow the sun over the receiver`() {
        val noonInRome = 1_798_369_200_000L // 27 dicembre 2026, 11:00 UTC
        assertEquals(listOf("40", "20", "80"), PhoneBand.toTry(Place(41.9, 12.5), noonInRome).map { it.id })
        assertEquals("80", PhoneBand.toTry(Place(35.7, 175.0), noonInRome).first().id)
        val dallas = PhoneBand.toTry(Place(32.8, -96.8), noonInRome)
        assertEquals(3_800_000, dallas.first().range.first)
    }
}
