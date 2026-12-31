package com.immaginet.talky.net

import org.junit.Assert.assertEquals
import org.junit.Test
import java.net.InetAddress
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread

/** Il capo Kotlin vero, in ascolto su localhost, contro `scripts/prova_talky1_jvm.py`. */
class Talky1LinkTest {

    @Test
    fun `TALKY1 conversation with scripted phones`() {
        val voice = mutableListOf<Int>()
        val heard = mutableListOf<Pair<String, Int>>()
        val lost = mutableListOf<String>()
        val listener = object : Talky1Link.Listener {
            override fun peersChanged(visible: List<CrossPlatformPeer>, connected: Int) = Unit
            override fun voice(pcm: ByteArray, talker: String) {
                voice.add(pcm.size)
            }

            override fun heard(talker: String, pcm: ByteArray) {
                heard.add(talker to pcm.size)
            }

            override fun failed(peer: CrossPlatformPeer?, motivo: Motivo?) = Unit
            override fun voiceUnconfirmed(reason: String) {
                lost.add(reason)
            }

            override fun log(line: String) = Unit
        }
        val link = Talky1Link("bbbbbbbb-kotlin", "Telefono Kotlin", "public", listener)
        val port = link.start(InetAddress.getByName("127.0.0.1"))
        val phones = ProcessBuilder("python3", "-I", "../scripts/prova_talky1_jvm.py", port.toString())
            .redirectErrorStream(true)
            .start()
        val watchdog = thread(isDaemon = true) {
            if (!phones.waitFor(120, TimeUnit.SECONDS)) phones.destroyForcibly()
        }

        val report = StringBuilder()
        var talk: Talky1Link.Talk? = null
        try {
            val replies = phones.outputStream.bufferedWriter()
            phones.inputStream.bufferedReader().forEachLine { line ->
                report.appendLine(line)
                if (!line.startsWith("DO ")) return@forEachLine
                val words = line.split(' ')
                when (words[1]) {
                    "DISCOVER" -> link.discovered(
                        CrossPlatformPeer(words[2], "Prova", "127.0.0.1", words[3].toInt(), "public", words[2])
                    )
                    "TALK_BEGIN" -> talk = link.talk()
                    "FRAMES" -> repeat(3) { talk?.frame(ByteArray(4096) { (1 + it % 2).toByte() }) }
                    "TALK_END" -> talk?.end()
                    "CHANNEL" -> link.reset(words[2])
                    "LOST" -> assertEquals(words[2].toInt(), lost.size)
                    "END" -> return@forEachLine
                }
                replies.appendLine("done")
                replies.flush()
            }
        } finally {
            link.close()
            watchdog.join(5_000)
            phones.destroyForcibly()
        }
        println(report)

        assertEquals(report.toString(), 0, phones.waitFor())
        // Ogni messaggio intero una volta sola: senza ponte, il doppione, quattro
        // col ponte, il flusso di tre pezzi, i due minuti, quello durante il nostro, quello intero
        // dopo la copia interrotta, e prima i due delle ricevute e i due detti insieme.
        assertEquals(
            listOf(4096, 4096, 4096, 4096, 4096, 4096, 4096 * 3, 120 * 96_000 / 4096 * 4096, 4096, 4096, 4096, 4096 * 2, 4096, 4096 * 2),
            heard.map { it.second }
        )
        // Il secondo dei due insieme arriva in un pezzo solo, a turno finito.
        assertEquals(false, 2048 in voice)
        // Chi ha parlato e' il nome d'origine, non chi ha fatto da tramite.
        assertEquals("Prova è 📻", heard[0].first)
        assertEquals("Chi parla", heard[1].first)
        // In piu' si e' sentito solo il pezzo della copia interrotta.
        assertEquals(heard.sumOf { it.second } + 4096, voice.sum())
    }
}
