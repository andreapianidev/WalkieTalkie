package com.immaginet.talky.radio

import kotlin.math.PI
import kotlin.math.sin
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RadioSoundTest {
    @Test
    fun `only flat is free`() {
        assertEquals(listOf(EqPreset.FLAT), EqPreset.entries.filter { it.allowed(isPro = false) })
        assertTrue(EqPreset.entries.all { it.allowed(isPro = true) })
    }

    @Test
    fun `preset curve follows however many bands the phone has`() {
        assertEquals(listOf(600, 400, 0, -200, -300), EqPreset.BASS.levels(listOf(60, 230, 910, 4_000, 14_000), -1500, 1500))
        val three = EqPreset.BASS.levels(listOf(30, 910, 20_000), -1500, 1500)
        assertEquals(listOf(600, 0, -300), three)
        val ten = EqPreset.ROCK.levels(listOf(31, 62, 125, 250, 500, 1_000, 2_000, 4_000, 8_000, 16_000), -1500, 1500)
        assertEquals(10, ten.size)
        assertTrue(ten[6] in -100..300)
    }

    @Test
    fun `levels stay within what the phone accepts`() {
        assertEquals(listOf(300, -200), EqPreset.BASS.levels(listOf(60, 4_000), -200, 300))
    }

    private var now = 0L
    private val bands = SoundBands { now }

    private fun tone(hz: Int) = FloatArray(44_100) { sin(2 * PI * hz * it / 44_100).toFloat() }

    @Test
    fun `a tone lights its own band and silence nothing`() {
        bands.ingest(tone(1_000), 44_100)
        val heard = bands.display()
        assertTrue(heard.flowing)
        // 1 kHz cade nella banda 12 di 24, da 60 Hz a 16 kHz in scala logaritmica.
        assertEquals(12, heard.bands.indices.maxByOrNull { heard.bands[it] })
        assertTrue(heard.bands[12] > 0.9f)
        assertTrue(heard.bands[22] < 0.2f)

        bands.reset()
        bands.ingest(FloatArray(44_100), 44_100)
        assertArrayEquals(FloatArray(SoundBands.BANDS), bands.display().bands, 0f)
    }

    @Test
    fun `in silence there is nothing to redraw`() {
        assertTrue(bands.display().looksLike(bands.display()))
        bands.ingest(tone(1_000), 44_100)
        val before = bands.display()
        now = 5_000_000_000
        assertFalse(bands.display().looksLike(before))
        // Un quinto di secondo per volta, le barre scendono fino in fondo e poi restano li'.
        repeat(5) { now += 200_000_000; bands.display() }
        assertTrue(bands.display().looksLike(bands.display()))
    }

    @Test
    fun `without fresh audio the screen is not on air`() {
        bands.ingest(tone(1_000), 44_100)
        now = 2_000_000_000
        assertFalse(bands.display().flowing)
    }

    @Test
    fun `a station that never started is retried once, a dropped one insists`() {
        val reconnect = Reconnect()
        assertEquals(1_000L, reconnect.nextDelayMs())
        assertNull(reconnect.nextDelayMs())
        reconnect.newStation()
        reconnect.playing()
        val waits = generateSequence { reconnect.nextDelayMs() }.toList()
        assertEquals(listOf(1_000L, 2_000L, 5_000L, 10_000L, 20_000L), waits)
    }
}
