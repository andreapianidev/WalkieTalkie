package com.immaginet.talky.live.rooms

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Assume.assumeTrue
import org.junit.Test
import java.io.File
import java.util.concurrent.CopyOnWriteArrayList

/**
 * Due telefoni finti nella stessa stanza sul server vero. Saltata di norma:
 * `TALKY_LIVE=1 ./gradlew testDebugUnitTest --tests '*RoomsLiveTest' --rerun`.
 * Con TALKY_LIVE_ROOM=<codice> entra invece in una stanza aperta da altri (per esempio dal codice
 * iOS), aspetta un passaggio e lo rimanda indietro.
 */
class RoomsLiveTest {
    private class Phone(name: String, room: TalkyRoom) {
        val events = CopyOnWriteArrayList<MumbleEvent>()
        val client = MumbleClient(TalkyRoom.SERVER, "", name, room, "test", isBlocked = { false }) { events += it }

        fun voices() = events.filterIsInstance<MumbleEvent.Voice>().map { it.opus }
        fun inRoom() = events.filterIsInstance<MumbleEvent.InRoom>().lastOrNull()?.inside == true
        fun mayTalk() = events.filterIsInstance<MumbleEvent.MayTalk>().lastOrNull()?.allowed == true
        fun talkers() = events.filterIsInstance<MumbleEvent.Talker>().mapNotNull { it.name }

        fun talk(packets: List<ByteArray>) {
            val over = client.beginTalking()!!
            client.keeperTalk()
            for (packet in packets) {
                client.sendVoice(packet, over)
                Thread.sleep(20)
            }
            client.endTalking(over)
        }
    }

    private fun await(what: String, seconds: Int = 20, done: () -> Boolean) {
        val end = System.currentTimeMillis() + seconds * 1000
        while (!done()) {
            check(System.currentTimeMillis() < end) { "attesa scaduta: $what" }
            Thread.sleep(100)
        }
    }

    @Test
    fun twoPhonesHearEachOtherInARoom() {
        assumeTrue(System.getenv("TALKY_LIVE") == "1" && System.getenv("TALKY_LIVE_ROOM") == null)
        val room = TalkyRoom.make()
        val a = Phone("ProvaA-${(100..999).random()}", room)
        val b = Phone("ProvaB-${(100..999).random()}", room)
        try {
            a.client.connect()
            await("A nella stanza") { a.inRoom() && a.mayTalk() }
            b.client.connect()
            await("B nella stanza") { b.inRoom() && b.mayTalk() }

            // TOC 0x78: un frame da 20 ms. Il server inoltra senza decodificare.
            val fromA = List(100) { i -> byteArrayOf(0x78, i.toByte()) + ByteArray(60) { (it * i).toByte() } }
            a.talk(fromA)
            await("voce di A da B", 5) { b.voices().size >= fromA.size }
            Thread.sleep(500)
            val fromB = fromA.asReversed()
            b.talk(fromB)
            await("voce di B da A", 5) { a.voices().size >= fromB.size }

            println("stanza ${room.display}: B ha ricevuto ${b.voices().size}/100, A ${a.voices().size}/100")
            assertEquals(fromA.map { it.toList() }, b.voices().map { it.toList() })
            assertEquals(fromB.map { it.toList() }, a.voices().map { it.toList() })
            assertTrue(a.talkers().any { it.startsWith("ProvaB") })
        } finally {
            a.client.disconnect()
            b.client.disconnect()
            Thread.sleep(1_000)
        }
    }

    /** Solo elenco e ping: in nessun server pubblico si entra. */
    @Test
    fun publicListAndPingAnswer() {
        assumeTrue(System.getenv("TALKY_LIVE") == "1")
        val cache = File.createTempFile("mumble", ".xml")
        try {
            val servers = MumbleDirectory.fetch(cache)
            val asked = MumbleDirectory.order(servers, "IT").take(24)
            val answers = asked.mapNotNull { MumbleDirectory.users(it) }
            println("POC: ${servers.size} server in elenco, ${answers.size}/${asked.size} al ping, ${answers.count { it > 0 }} con persone")
            assertTrue(answers.isNotEmpty())
        } finally {
            cache.delete()
        }
    }

    @Test
    fun joinsARoomOpenedElsewhereAndAnswers() {
        val code = System.getenv("TALKY_LIVE_ROOM")
        assumeTrue(System.getenv("TALKY_LIVE") == "1" && code != null)
        val phone = Phone("ProvaKotlin-${(100..999).random()}", TalkyRoom.of(code!!)!!)
        try {
            phone.client.connect()
            await("nella stanza") { phone.inRoom() && phone.mayTalk() }
            await("un passaggio dall'altro", 90) {
                phone.voices().isNotEmpty() && phone.events.filterIsInstance<MumbleEvent.Talker>().last().name == null
            }
            await("un messaggio scritto dall'altro") { phone.events.any { it is MumbleEvent.Note } }
            phone.events.filterIsInstance<MumbleEvent.Note>().forEach { assertTrue(phone.client.write("letto: ${it.text}")) }
            Thread.sleep(500)
            val heard = phone.voices()
            val lengths = heard.mapNotNull { OpusToc.samples(it) }.toSet()
            println("ricevuti ${heard.size} pacchetti da ${phone.talkers()}, campioni per pacchetto $lengths")
            phone.talk(heard)
            Thread.sleep(2_000)
        } finally {
            phone.client.disconnect()
            Thread.sleep(1_000)
        }
    }
}
