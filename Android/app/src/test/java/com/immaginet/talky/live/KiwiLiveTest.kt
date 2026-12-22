package com.immaginet.talky.live

import java.io.File
import java.util.concurrent.atomic.AtomicInteger
import java.util.concurrent.atomic.AtomicReference
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * Si collega a un ricevitore pubblico vero. Saltata di norma:
 * TALKY_KIWI_LIVE=1 ./gradlew testDebugUnitTest --tests '*KiwiLiveTest' --rerun-tasks
 */
class KiwiLiveTest {
    private object NoMemory : SpectrumMemory {
        override fun lacksSpectrum(id: String) = false
        override fun note(id: String, sends: Boolean) = Unit
    }

    private val enabled = System.getProperty("talky.kiwiLive") != null || System.getenv("TALKY_KIWI_LIVE") != null

    @Test
    fun `a receiver behind the kiwisdr proxy is reached through its redirect`() {
        assumeTrue(enabled)
        val cache = File.createTempFile("kiwi", ".js")
        val proxied = KiwiDirectory(cache).fetch().filter { it.host.endsWith(".proxy.kiwisdr.com") && it.freeSlots > 0 }
        cache.delete()
        println("proxied receivers: ${proxied.size}")
        val reached = proxied.take(5).any { receiver ->
            runCatching {
                val socket = KiwiSocket.open(receiver.host, receiver.port, "/${System.currentTimeMillis() / 1000}/SND")
                println("${receiver.host}:${receiver.port} answered from ${socket.host}:${socket.port}")
                socket.close()
            }.onFailure { println("${receiver.host}: $it") }.isSuccess
        }
        assertTrue(reached)
    }

    @Test
    fun `ten seconds of audio from a public receiver`() {
        assumeTrue(enabled)
        val cache = File.createTempFile("kiwi", ".js")
        val all = KiwiDirectory(cache).fetch()
        cache.delete()
        val queue = ReceiverQueue(NoMemory)
        queue.rank(all, ApproximatePlace.current())
        println("receivers in list: ${all.size}, candidates: ${queue.candidates.size}")
        assertTrue("empty directory", queue.candidates.isNotEmpty())

        do {
            val receiver = queue.current!!
            val samples = AtomicInteger()
            val packets = AtomicInteger()
            val rows = AtomicInteger()
            val rate = AtomicInteger()
            val failure = AtomicReference<LinkState.Failed?>()
            var peak = 0f
            var lastDbm = 0.0
            val listener = KiwiListener(
                receiver, CitizensBand.tuning(10_000_000, Emission.AM).copy(bandwidth = 4000), null, 10,
                onAudio = { pcm, r ->
                    samples.addAndGet(pcm.size)
                    packets.incrementAndGet()
                    rate.set(r)
                    peak = maxOf(peak, rms(pcm))
                },
                onEvent = { event ->
                    when (event) {
                        is LiveEvent.Sweep -> rows.incrementAndGet()
                        is LiveEvent.Signal -> lastDbm = event.dBm
                        is LiveEvent.Link -> (event.state as? LinkState.Failed)?.let(failure::set)
                        else -> Unit
                    }
                }
            )
            val start = System.currentTimeMillis()
            listener.connect()
            while (System.currentTimeMillis() - start < 10_000 && failure.get() == null) Thread.sleep(100)
            listener.disconnect()
            println(
                "${receiver.host}:${receiver.port} (${receiver.location}): failure=${failure.get()} packets=$packets " +
                    "samples=$samples rate=$rate seconds=${samples.get().toDouble() / maxOf(1, rate.get())} " +
                    "peakRms=$peak dBm=$lastDbm spectrumRows=$rows"
            )
            if (failure.get() == null) {
                assertTrue("less than 5 s of audio", samples.get() > 5 * rate.get())
                return
            }
        } while (queue.fail(refused = true))
        throw AssertionError("no receiver accepted")
    }
}
