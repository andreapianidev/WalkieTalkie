package com.immaginet.talky.live

import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test

/**
 * La ricerca vera sull'aria vera, con il modello dell'app (lo esegue scripts/orecchio.py, serve `uv`): dice
 * in quanti secondi arriva la voce e registra dodici secondi di ascolto. Saltata di norma:
 * TALKY_VOICE_HUNT=hf ZONE=italia,brasile USCITA=/tmp/voci ./gradlew testDebugUnitTest --tests '*VoiceHuntLiveTest' --rerun-tasks
 */
class VoiceHuntLiveTest {
    private object NoMemory : SpectrumMemory {
        override fun lacksSpectrum(id: String) = false
        override fun note(id: String, sends: Boolean) = Unit
    }

    private val zones = mapOf(
        "italia" to Place(45.5, 9.2), "canarie" to Place(28.7, -17.9), "londra" to Place(51.5, -0.1),
        "berlino" to Place(52.5, 13.4), "newyork" to Place(40.7, -74.0), "california" to Place(37.4, -122.0),
        "brasile" to Place(-23.5, -46.6), "giappone" to Place(35.7, 139.7), "sydney" to Place(-33.9, 151.2)
    )

    @Test
    fun `somebody is talking right now`() {
        val waveband = System.getenv("TALKY_VOICE_HUNT")
        assumeTrue(waveband != null)
        val ground = if (waveband == "cb") HuntGround.CITIZENS else HuntGround.AMATEUR
        val out = File(System.getenv("USCITA") ?: "build/voci").apply { mkdirs() }
        val script = generateSequence(File("").absoluteFile) { it.parentFile }.map { File(it, "scripts/orecchio.py") }.first { it.exists() }
        val python = ProcessBuilder(
            "uv", "run", "-q", "--python", "3.12", "--with", "ai-edge-litert", "--with", "numpy", script.path
        ).redirectError(ProcessBuilder.Redirect.to(File("/dev/null"))).start()
        val answers = python.inputStream.bufferedReader()
        val ear = SpeechEar { window ->
            val bytes = ByteBuffer.allocate(window.size * 4).order(ByteOrder.LITTLE_ENDIAN)
            window.forEach(bytes::putFloat)
            synchronized(python) {
                python.outputStream.write(bytes.array())
                python.outputStream.flush()
                answers.readLine().toFloat()
            }
        }
        ear.speech(ShortArray(SpeechEar.WINDOW), 12_000)

        val cache = File.createTempFile("kiwi", ".js")
        val all = KiwiDirectory(cache).fetch()
        cache.delete()
        val queue = ReceiverQueue(NoMemory)
        val wanted = System.getenv("ZONE")?.split(',') ?: listOf("italia")
        // Una zona alla volta: i ricevitori sono di volontari e accettano pochi collegamenti dallo stesso indirizzo.
        val found = wanted.count { zone ->
            val here = zones.getValue(zone)
            val waves = VoiceHunt.waves(ground, queue.around(all, here), around = { queue.around(all, it) })
            val seen = ConcurrentHashMap.newKeySet<String>()
            val start = System.nanoTime()
            fun elapsed() = "%.1f s".format((System.nanoTime() - start) / 1e9)
            val tape = ByteArrayOutputStream()
            var rate = 12_000
            val ok = runBlocking {
                VoiceHunt.find(ground, waves, emptyList(), ear, view = { r, _, sweep -> if (sweep != null) seen += r.id }, unreachable = { println("  no answer: ${it.host}") }) { line ->
                    println(
                        "$zone ${elapsed()} ${line.tuning.megahertzText} ${line.tuning.emission} " +
                            "${CitizensBand.channelAt(line.tuning.hz)?.let { "CH $it " }.orEmpty()}" +
                            "${line.receiver.distanceKm(here)} km ${line.receiver.location} spectrum=${!line.isBlind}"
                    )
                    line.adopt(10, onAudio = { samples, r ->
                        rate = r
                        synchronized(tape) { for (s in samples) { tape.write(s.toInt()); tape.write(s.toInt() shr 8) } }
                    }, onEvent = {})
                    Thread.sleep(12_000)
                    line.listener.disconnect()
                }
            }
            println("$zone: receivers ${waves.map { it.size }}, with a waterfall ${seen.size}, " + if (ok) "found" else "nobody after ${elapsed()}")
            if (ok) {
                val pcm = synchronized(tape) { tape.toByteArray() }
                File(out, "$waveband-$zone.wav").writeBytes(wavHead(pcm.size, rate) + pcm)
            }
            ok
        }
        python.destroy()
        println("found $found of ${wanted.size}")
        assertTrue(all.isNotEmpty())
    }

    private fun wavHead(bytes: Int, rate: Int): ByteArray = ByteBuffer.allocate(44).order(ByteOrder.LITTLE_ENDIAN)
        .put("RIFF".toByteArray()).putInt(36 + bytes).put("WAVEfmt ".toByteArray()).putInt(16).putShort(1).putShort(1)
        .putInt(rate).putInt(rate * 2).putShort(2).putShort(16).put("data".toByteArray()).putInt(bytes).array()
}
