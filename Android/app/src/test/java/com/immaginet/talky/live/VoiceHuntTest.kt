package com.immaginet.talky.live

import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.async
import kotlinx.coroutines.delay
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class VoiceHuntTest {
    /** Sente parlare quando l'audio e' forte: e' cosi' che [FakeKiwi] fa una voce. */
    private val ear = SpeechEar { window -> if (window[100] > 0.1f) 0.9f else 0.01f }
    private val kiwis = ArrayList<FakeKiwi>()
    private val unreachable = CopyOnWriteArrayList<String>()

    private fun kiwi(voice: Tuning?, sendsSpectrum: Boolean = true, isFull: Boolean = false) =
        FakeKiwi(voice, sendsSpectrum, isFull).also(kiwis::add)

    @After
    fun closeAll() = kiwis.forEach { it.close() }

    private fun hunt(
        ground: HuntGround,
        vararg waves: List<KiwiReceiver>,
        skipping: List<Int> = emptyList(),
        view: HuntView = HuntView { _, _, _ -> }
    ): HuntLine? = runBlocking {
        var line: HuntLine? = null
        val found = withTimeout(60_000) {
            VoiceHunt.find(ground, waves.toList(), skipping, ear, listOf(0.0, 0.5, 1.0), view, { unreachable += it.id }) { line = it }
        }
        assertEquals(found, line != null)
        line
    }

    private fun waitFor(what: String, done: () -> Boolean) {
        val end = System.currentTimeMillis() + 5_000
        while (!done()) {
            assertTrue(what, System.currentTimeMillis() < end)
            Thread.sleep(20)
        }
    }

    private fun ham(place: Place = Place(45.0, 9.0)): Tuning = PhoneBand.toTry(place)[0].let { it.tuning(it.range.first + 40_000) }

    @Test
    fun `an amateur is found the losers are let go and the winner plays on without reconnecting`() {
        val talking = kiwi(ham())
        val empty = kiwi(null)
        val line = hunt(HuntGround.AMATEUR, listOf(empty.receiver("empty"), talking.receiver("talking")))!!
        assertEquals("talking", line.receiver.id)
        assertTrue(abs(line.tuning.hz - ham().hz) < 100)
        assertNull(line.squelch)
        waitFor("losers still connected") { empty.openSockets == 0 }

        val heard = AtomicInteger()
        val events = CopyOnWriteArrayList<LiveEvent>()
        val visits = talking.visits
        line.adopt(10, onAudio = { samples, _ -> heard.addAndGet(samples.size) }, onEvent = { events += it })
        assertTrue("the first word is missing", heard.get() >= 12_000)
        waitFor("no audio after") { heard.get() > 60_000 }
        waitFor("no spectrum after") { events.any { it is LiveEvent.Sweep && it.sweep.binHz < 30 } }
        assertEquals(visits, talking.visits)
        line.listener.disconnect()
        waitFor("still connected") { talking.openSockets == 0 }
    }

    @Test
    fun `a CB voice is found in AM and in FM`() {
        for (voice in listOf(CitizensBand.tuning(CitizensBand.channels[18], Emission.AM), CitizensBand.tuning(CitizensBand.channels[4], Emission.FM))) {
            val line = hunt(HuntGround.CITIZENS, listOf(kiwi(voice).receiver("cb")))!!
            assertEquals(voice, line.tuning)
            assertFalse(line.isBlind)
            line.listener.disconnect()
        }
    }

    @Test
    fun `without a waterfall the CB channels are read one by one on the S-meter`() {
        val voice = CitizensBand.tuning(CitizensBand.channels[8], Emission.AM)
        val seen = CopyOnWriteArrayList<Int>()
        val kiwi = FakeKiwi(voice, sendsSpectrum = false, soundAfterMs = 400).also(kiwis::add)
        val line = hunt(HuntGround.CITIZENS, listOf(kiwi.receiver("blind")), view = { _, tuning, _ -> seen += tuning.hz })!!
        assertEquals(voice, line.tuning)
        assertTrue(line.isBlind)
        assertTrue(kiwi.tuned.containsAll(CitizensBand.channels))
        assertTrue(seen.containsAll(CitizensBand.channels))
        line.listener.disconnect()
    }

    @Test
    fun `on the amateur bands a receiver without a waterfall is left alone`() {
        assertNull(hunt(HuntGround.AMATEUR, listOf(kiwi(ham(), sendsSpectrum = false).receiver("blind"))))
    }

    @Test
    fun `a receiver that sends an impossible sample rate is left alone`() {
        for (rate in listOf("0", "NaN", "Infinity", "-12000")) {
            val broken = FakeKiwi(ham(), sampleRate = rate).also(kiwis::add)
            assertNull(rate, hunt(HuntGround.AMATEUR, listOf(broken.receiver("broken"))))
        }
    }

    @Test
    fun `nobody talking gives nothing and leaves no receiver connected`() {
        val empty = kiwi(null)
        val full = kiwi(ham(), isFull = true)
        assertNull(hunt(HuntGround.AMATEUR, listOf(empty.receiver("empty"), full.receiver("full"))))
        assertEquals(listOf("full"), unreachable)
        waitFor("still connected") { empty.openSockets == 0 && full.openSockets == 0 }
    }

    @Test
    fun `a voice already heard is skipped`() {
        assertNull(hunt(HuntGround.AMATEUR, listOf(kiwi(ham()).receiver("again")), skipping = listOf(ham().hz)))
    }

    @Test
    fun `far receivers stay quiet when somebody nearby talks at once`() {
        val far = kiwi(ham())
        val near = kiwi(ham())
        val line = runBlocking {
            var line: HuntLine? = null
            val waves = listOf(listOf(near.receiver("near")), listOf(far.receiver("far")))
            VoiceHunt.find(HuntGround.AMATEUR, waves, emptyList(), ear, listOf(0.0, 30.0), { _, _, _ -> }, {}) { line = it }
            line!!
        }
        assertEquals("near", line.receiver.id)
        assertEquals(0, far.visits)
        line.listener.disconnect()
    }

    @Test
    fun `stopping the search by hand closes every receiver`() = runBlocking {
        val kiwi = kiwi(null)
        val search = async(Dispatchers.Default) {
            VoiceHunt.find(HuntGround.AMATEUR, listOf(listOf(kiwi.receiver("a"), kiwi.receiver("b"))), emptyList(), ear, view = { _, _, _ -> }, unreachable = {}) {
                throw AssertionError("adopted after the stop")
            }
        }
        waitFor("never connected") { kiwi.openSockets >= 2 }
        delay(200)
        search.cancel()
        waitFor("still connected") { kiwi.openSockets == 0 }
    }

    @Test
    fun `silence is thirty seconds without speech and a word starts the count again`() {
        val quiet = ShortArray(12_000)
        val voice = ShortArray(12_000) { 16_000 }
        val watch = SilenceWatch(ear)
        repeat(29) { assertFalse(watch.isOver(quiet, 12_000)) }
        assertTrue(watch.isOver(quiet, 12_000))

        val talking = SilenceWatch(ear)
        repeat(25) { assertFalse(talking.isOver(quiet, 12_000)) }
        repeat(5) { assertFalse(talking.isOver(voice, 12_000)) }
        repeat(29) { assertFalse(talking.isOver(quiet, 12_000)) }
        assertTrue(talking.isOver(quiet, 12_000))
    }

    @Test
    fun `the ear hears 16 kHz whatever the receiver sends`() {
        val tone = ShortArray(24_000) { (20_000 * kotlin.math.sin(2 * Math.PI * 1000 * it / 12_000)).toInt().toShort() }
        val out = SpeechEar.resample(tone, 12_000)
        assertEquals(32_000.0, out.size.toDouble(), 2.0)
        val crossings = (1 until 16_000).count { out[it - 1] < 0 && out[it] >= 0 }
        assertEquals(1000.0, crossings.toDouble(), 2.0)
        assertEquals(0.0, ear.speech(ShortArray(6_000) { 16_000 }, 12_000), 0.0)
    }

    private fun spot(id: String, latitude: Double, longitude: Double) = KiwiReceiver(id, id, id, 8073, latitude, longitude, id, 0, 4)

    @Test
    fun `waves go from the neighbours to where it is day`() {
        val near = (1..10).map { spot("near$it", 45.0, 9.0) }
        val asked = ArrayList<Place>()
        val around = { place: Place ->
            asked += place
            (1..4).map { spot("${place.longitude.toInt()}/$it", place.latitude, place.longitude) }
        }
        val noonInRome = 1_798_369_200_000L // 27 dicembre 2026, 11:00 UTC
        val cb = VoiceHunt.waves(HuntGround.CITIZENS, near, around, noonInRome)
        assertEquals(listOf(5, 5, 6), cb.map { it.size })
        assertTrue(asked.all { it.longitude in -6.0..21.0 })
        val hf = VoiceHunt.waves(HuntGround.AMATEUR, near, around, noonInRome)
        assertEquals(listOf(3, 3, 3), hf.map { it.size })
        // Chi e' gia' fra i vicini non si prova due volte.
        assertEquals(listOf(5, 5), VoiceHunt.waves(HuntGround.CITIZENS, near, { near }, noonInRome).map { it.size })
    }

    @Test
    fun `an adopted squelch starts open and closes when the voice ends`() {
        var now = 0.0
        val squelch = Squelch(false) { now }
        val tuning = CitizensBand.tuning(CitizensBand.channels[18], Emission.AM)
        repeat(20) { now += 0.1; assertTrue(squelch.feed(-70.0, 0.3f).pass) }
        squelch.adopted(tuning, enabled = true)
        now += 0.1
        assertTrue(squelch.feed(-70.0, 0.3f).open)
        repeat(30) { now += 0.1; squelch.feed(-100.0, 0.01f) }
        assertFalse(squelch.isOpen)
    }

    @Test
    fun `a found receiver leads the queue`() {
        val queue = ReceiverQueue(object : SpectrumMemory {
            override fun lacksSpectrum(id: String) = false
            override fun note(id: String, sends: Boolean) = Unit
        })
        queue.rank(listOf(spot("a", 45.0, 9.0), spot("b", 46.0, 9.0)), Place(45.0, 9.0))
        queue.adopt(spot("b", 46.0, 9.0))
        assertEquals(listOf("b", "a"), queue.candidates.map { it.id })
        queue.adopt(spot("far", 0.0, 0.0))
        assertEquals("far", queue.current?.id)
        queue.bench(spot("b", 46.0, 9.0))
        assertEquals(listOf("a"), queue.around(listOf(spot("a", 45.0, 9.0), spot("b", 46.0, 9.0)), Place(45.0, 9.0)).map { it.id })
    }
}
