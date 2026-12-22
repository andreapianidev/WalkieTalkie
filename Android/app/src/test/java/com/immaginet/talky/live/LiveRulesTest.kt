package com.immaginet.talky.live

import java.util.TimeZone
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class LiveRulesTest {
    private fun cb(channel: Int) = CitizensBand.channels[channel - 1].let { CitizensBand.tuning(it, CitizensBand.usualEmission(it)) }

    @Test
    fun `channel plan keeps the historic order of 23 24 25`() {
        assertEquals(40, CitizensBand.channels.size)
        assertEquals(27_255_000, CitizensBand.channels[22])
        assertEquals(27_235_000, CitizensBand.channels[23])
        assertEquals(19, CitizensBand.channelAt(27_185_000))
        assertNull(CitizensBand.channelAt(27_186_000))
    }

    @Test
    fun `channel steps wrap and follow the usual emission`() {
        assertEquals(27_245_000, CitizensBand.step(cb(24), 1).hz)
        assertEquals(cb(1), CitizensBand.step(cb(40), 1))
        assertEquals(Emission.LSB, CitizensBand.step(cb(35), 1).emission)
        // Chi ha scelto FM la tiene cambiando canale.
        val fm = CitizensBand.tuning(cb(9).hz, Emission.FM)
        assertEquals(Emission.FM, CitizensBand.step(fm, 1).emission)
    }

    @Test
    fun `off grid and DX steps go to the next frequency in that direction`() {
        val offGrid = CitizensBand.tuning(27_186_000, Emission.AM)
        assertEquals(20, CitizensBand.channelAt(CitizensBand.step(offGrid, 1).hz))
        assertEquals(19, CitizensBand.channelAt(CitizensBand.step(offGrid, -1).hz))
        val last = CitizensBand.tuning(27_855_000, Emission.USB)
        assertEquals(27_415_000, CitizensBand.step(last, 1).hz)
        assertEquals(27_850_000, CitizensBand.step(last, -1).hz)
    }

    @Test
    fun `typed frequency accepts MHz with dot or comma and kHz`() {
        for (text in listOf("27.555", " 27,555", "27555")) assertEquals(text, 27_555_000, CitizensBand.parseTyped(text))
        assertNull(CitizensBand.parseTyped("28.000"))
        assertNull(CitizensBand.parseTyped("abc"))
    }

    @Test
    fun `free minutes are five a day and start over the next day`() {
        var date = "2026-12-22"
        val store = object : FreeMinutes.Store {
            override var day = ""
            override var usedSeconds = 0
        }
        val free = FreeMinutes(store) { date }
        assertEquals(300, free.secondsLeft)
        repeat(59) { free.spend(5) }
        assertEquals(5, free.secondsLeft)
        free.spend(5)
        free.spend(5)
        assertEquals(0, free.secondsLeft)
        date = "2026-12-23"
        assertEquals(300, free.secondsLeft)
        free.spend(5)
        assertEquals(295, free.secondsLeft)
    }

    @Test
    fun `scan moves on an empty channel after settling and stays on a voice`() {
        val scan = CbScan(0.0)
        assertFalse(scan.tick(0.7, online = true, open = false, closedOnNoise = false))
        assertTrue(scan.tick(0.8, online = true, open = false, closedOnNoise = false))
        assertFalse(scan.tick(1.0, online = true, open = true, closedOnNoise = false))
        assertTrue(scan.holding)
        // Silenzio dopo il passaggio: tre secondi di attesa per la risposta.
        assertFalse(scan.tick(3.9, online = true, open = false, closedOnNoise = false))
        assertTrue(scan.tick(4.1, online = true, open = false, closedOnNoise = false))
        assertFalse(scan.holding)
    }

    @Test
    fun `scan skips noise at once and waits while the receiver is away`() {
        val scan = CbScan(0.0)
        scan.tick(0.1, online = true, open = true, closedOnNoise = false)
        assertTrue(scan.tick(0.2, online = true, open = false, closedOnNoise = true))
        assertFalse(scan.tick(5.0, online = false, open = false, closedOnNoise = false))
        assertFalse(scan.tick(5.5, online = true, open = false, closedOnNoise = false))
    }

    @Test
    fun `squelch opens on a signal above the floor and closes after the tail`() {
        var now = 0.0
        val squelch = Squelch(true) { now }
        squelch.reset(cb(19))
        fun feed(dBm: Double, audio: Float, seconds: Double): Squelch.Gate {
            var gate = Squelch.Gate(false, false, false)
            repeat((seconds * 10).toInt()) {
                now += 0.1
                // La voce sale e scende, il fruscio no.
                gate = squelch.feed(dBm, if (audio > 0.05f && it % 2 == 0) audio / 8 else audio)
            }
            return gate
        }
        assertFalse(feed(-100.0, 0.01f, 2.0).pass)
        assertTrue(feed(-70.0, 0.3f, 1.0).open)
        assertTrue(feed(-100.0, 0.01f, 0.5).open)
        assertFalse(feed(-100.0, 0.01f, 2.0).open)
        squelch.isEnabled = false
        assertTrue(feed(-100.0, 0.01f, 0.5).pass)
    }

    @Test
    fun `squelch mutes a flat carrier`() {
        var now = 0.0
        val squelch = Squelch(true) { now }
        squelch.reset(cb(19))
        repeat(20) { now += 0.1; squelch.feed(-100.0, 0.01f) }
        var opened = false
        repeat(80) { now += 0.1; opened = squelch.feed(-70.0, 0.001f).open || opened }
        assertTrue(opened)
        assertFalse(squelch.isOpen)
        assertTrue(squelch.closedOnNoise)
    }

    private fun receiver(id: String, latitude: Double, users: Int = 0) =
        KiwiReceiver(id, id, id, 8073, latitude, 12.0, id, users, 4)

    private class Memory : SpectrumMemory {
        val missing = HashSet<String>()
        override fun lacksSpectrum(id: String) = id in missing
        override fun note(id: String, sends: Boolean) {
            if (sends) missing.remove(id) else missing.add(id)
        }
    }

    @Test
    fun `receivers are tried from the nearest free one and the failed ones are benched`() {
        var now = 1_000L
        val queue = ReceiverQueue(Memory()) { now }
        val all = listOf(receiver("far", 10.0), receiver("near", 46.0), receiver("full", 45.0, users = 4))
        val home = Place(45.0, 12.0)
        queue.rank(all, home)
        assertEquals("near", queue.current?.id)
        assertTrue(queue.fail(refused = true))
        assertEquals("far", queue.current?.id)
        assertFalse(queue.fail(refused = false))
        now += 200_000
        queue.rank(all, home)
        assertEquals(listOf("far"), queue.candidates.map { it.id })
        now += 500_000
        queue.rank(all, home)
        assertEquals("near", queue.current?.id)
    }

    @Test
    fun `a receiver without spectrum is left three times at most and ranked last`() {
        val memory = Memory()
        val queue = ReceiverQueue(memory) { 0L }
        val all = (1..6).map { receiver("r$it", 45.0 + it * 0.1) }
        queue.rank(all, Place(45.0, 12.0))
        repeat(3) { assertTrue(queue.spectrum(false)) }
        assertFalse(queue.spectrum(false))
        assertEquals("r4", queue.current?.id)
        queue.rank(all, Place(45.0, 12.0))
        assertEquals(listOf("r5", "r6", "r1", "r2", "r3", "r4"), queue.candidates.map { it.id })
    }

    @Test
    fun `S-meter follows the IARU scale`() {
        assertEquals("S9", SignalScale.label(-73.0))
        assertEquals("S3", SignalScale.label(-109.0))
        assertEquals("S9+20", SignalScale.label(-53.0))
        assertEquals("S0", SignalScale.label(-140.0))
    }

    @Test
    fun `place comes from the time zone and falls back to offset and country`() {
        val canary = ApproximatePlace.current(TimeZone.getTimeZone("Atlantic/Canary"), "ES")
        assertTrue(canary.latitude in 27.0..29.0 && canary.longitude in -17.0..-15.0)
        assertEquals(Place(-30.0, 45.0), ApproximatePlace.current(TimeZone.getTimeZone("GMT+3"), "BR"))
    }

    @Test
    fun `jitter buffer waits for a quarter second and rebuilds after a gap`() {
        val buffer = JitterBuffer()
        buffer.push(ShortArray(2000), 12_000)
        assertNull(buffer.poll(drained = true))
        buffer.push(ShortArray(1000), 12_000)
        assertEquals(2000, buffer.poll(drained = true)?.size)
        assertEquals(1000, buffer.poll(drained = false)?.size)
        assertNull(buffer.poll(drained = true))
        buffer.push(ShortArray(500), 12_000)
        assertNull(buffer.poll(drained = true))
        // Oltre un secondo di ritardo si scarta.
        repeat(30) { buffer.push(ShortArray(1000), 12_000) }
        var kept = 0
        while (true) kept += buffer.poll(drained = false)?.size ?: break
        assertTrue(kept in 12_000..13_500)
    }

    @Test
    fun `panorama keeps the dial in the middle and measures the signal in the passband`() {
        val panorama = Panorama()
        val dBm = FloatArray(1024) { -110f }
        dBm[512 + 20] = -60f
        panorama.add(SpectrumSweep(27_000_000.0 - 30_000, 58.6, dBm), 27_000_000, -4500..4500)
        assertEquals(27_000_000.0, (panorama.lowHz + panorama.highHz) / 2, 1.0)
        assertTrue(panorama.marginDb!! > 30f)
        assertTrue(panorama.trace.max() > 0.9f && panorama.trace[10] < 0.2f)
        panorama.clear()
        assertNull(panorama.marginDb)
        assertEquals(0, panorama.rows)
    }

    @Test
    fun `sound bands light up where the tone is`() {
        var now = 10.0
        val bands = SoundBands { now }
        val tone = ShortArray(2048) { (kotlin.math.sin(2 * Math.PI * 1000 * it / 12_000) * 30_000).toInt().toShort() }
        bands.ingest(tone, 12_000)
        val heights = FloatArray(SoundBands.COUNT)
        assertTrue(bands.display(heights))
        val loudest = heights.indices.maxBy { heights[it] }
        // 24 bande logaritmiche da 60 a 5700 Hz: 1000 Hz sta nella quindicesima.
        assertEquals(14, loudest)
        assertTrue(heights[loudest] > 0.9f && heights[2] < 0.3f)
        now += 2
        assertFalse(bands.display(heights))
    }
}
