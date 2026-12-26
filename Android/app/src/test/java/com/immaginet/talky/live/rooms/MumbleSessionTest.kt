package com.immaginet.talky.live.rooms

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private const val ME = 5
private const val KEEPER = 1
private const val ALICE = 7
private const val ROOM_NAME = "room-0123456789abcdef"

/** Un server finto davanti a [MumbleSession]: si guarda cosa manda e cosa dice all'interfaccia. */
private class Harness(room: TalkyRoom? = null, username: String = "Talky-1234") {
    var clock = 0L
    val sent = mutableListOf<MumbleFrame>()
    val events = mutableListOf<MumbleEvent>()
    var redials = 0
    var closed = false
    val blocked = mutableSetOf<String>()
    private val framer = MumbleFramer()

    val session = MumbleSession(
        MumbleServer("s", "host", 1), "", username, room, "16",
        send = { sent += framer.push(it) },
        emit = { events += it },
        redial = { redials++ },
        close = { closed = true },
        isBlocked = { it in blocked },
        now = { clock }
    )

    fun server(type: Int, body: ProtoWriter) = session.receive(MumbleFrame(type, body.toByteArray()))

    fun user(id: Int, name: String, channel: Int = 0) = server(
        MumbleType.USER_STATE, ProtoWriter().varint(1, id.toLong()).string(3, name).varint(5, channel.toLong())
    )

    fun channel(id: Int, name: String) =
        server(MumbleType.CHANNEL_STATE, ProtoWriter().varint(1, id.toLong()).varint(2, 0).string(3, name))

    fun moved(id: Int, channel: Int) =
        server(MumbleType.USER_STATE, ProtoWriter().varint(1, id.toLong()).varint(5, channel.toLong()))

    fun allow(channel: Int) = server(
        MumbleType.PERMISSION_QUERY,
        ProtoWriter().varint(1, channel.toLong()).varint(2, MumbleControl.SPEAK_PERMISSION.toLong())
    )

    /** Collegati a un server 1.5, con un altro nel canale radice. */
    fun login() {
        session.opened()
        server(MumbleType.VERSION, ProtoWriter().varint(5, MumbleControl.PROTOBUF_VOICE))
        user(KEEPER, "SuperUser")
        user(ME, "Talky-1234")
        server(MumbleType.SERVER_SYNC, ProtoWriter().varint(1, ME.toLong()).varint(2, 72_000))
    }

    fun voice(from: Int, last: Boolean = false, opus: ByteArray = byteArrayOf(0x78, 1, 2)) {
        val w = ProtoWriter().varint(3, from.toLong()).varint(4, 0).bytes(5, opus)
        if (last) w.bool(16, true)
        session.receive(MumbleFrame(MumbleType.UDP_TUNNEL, byteArrayOf(0) + w.toByteArray()))
    }

    fun texts() = sent.filter { it.type == MumbleType.TEXT_MESSAGE }.map { ProtoFields.parse(it.body)!!.string(5) }
    fun talkers() = events.filterIsInstance<MumbleEvent.Talker>().map { it.name }
    inline fun <reified T : MumbleEvent> last(): T? = events.filterIsInstance<T>().lastOrNull()
    fun heard() = events.count { it is MumbleEvent.Voice }
}

class MumbleSessionTest {
    private val room = TalkyRoom.of("K7P2QX9A")!!

    @Test
    fun entersTheRoomOnlyThroughTheKeeper() {
        val h = Harness(room)
        h.login()
        val auth = ProtoFields.parse(h.sent.first { it.type == MumbleType.AUTHENTICATE }.body)!!
        assertEquals(listOf(room.token), auth.strings(3))
        assertEquals(listOf("room ${room.token}"), h.texts())
        assertNull(h.last<MumbleEvent.InRoom>())

        h.server(MumbleType.TEXT_MESSAGE, ProtoWriter().varint(1, KEEPER.toLong()).string(5, "ok $ROOM_NAME"))
        // Il canale arriva dopo la risposta: si entra appena c'e'.
        h.channel(3, ROOM_NAME)
        h.sent.clear()
        h.channel(3, ROOM_NAME)
        val join = ProtoFields.parse(h.sent.first { it.type == MumbleType.USER_STATE }.body)!!
        assertEquals(3, join.int(5))
        h.moved(ME, 3)
        assertTrue(h.last<MumbleEvent.InRoom>()!!.inside)

        h.clock += 60_000
        h.server(MumbleType.PING, ProtoWriter())
        h.session.tick()
        assertNull(h.last<MumbleEvent.Refused>())
    }

    @Test
    fun aVoiceInTheChannelDoesNotPassForTheKeeper() {
        val h = Harness(room)
        h.login()
        h.user(ALICE, "Alice")
        h.server(MumbleType.TEXT_MESSAGE, ProtoWriter().varint(1, ALICE.toLong()).string(5, "ok $ROOM_NAME"))
        h.channel(3, ROOM_NAME)
        assertTrue(h.sent.none { it.type == MumbleType.USER_STATE && ProtoFields.parse(it.body)!!.has(5) })
    }

    /** Dentro la stanza, con Alice. */
    private fun inside() = Harness(room).also {
        it.login()
        it.server(MumbleType.TEXT_MESSAGE, ProtoWriter().varint(1, KEEPER.toLong()).string(5, "ok $ROOM_NAME"))
        it.channel(3, ROOM_NAME)
        it.moved(ME, 3)
        it.user(ALICE, "Alice", 3)
        it.sent.clear()
    }

    private fun Harness.note(from: Int, text: String, channel: Int = 3) = server(
        MumbleType.TEXT_MESSAGE, ProtoWriter().varint(1, from.toLong()).varint(3, channel.toLong()).string(5, text)
    )

    @Test
    fun writtenNotesGoToTheRoomAndComeBackAsTyped() {
        val h = inside()
        assertTrue(h.session.write("3 < 5 & 7 > 2"))
        val sent = ProtoFields.parse(h.sent.single { it.type == MumbleType.TEXT_MESSAGE }.body)!!
        assertEquals(3, sent.int(3))
        assertNull(sent.int(2))
        assertEquals("3 &lt; 5 &amp; 7 &gt; 2", sent.string(5))
        h.note(ALICE, sent.string(5)!!)
        assertEquals(MumbleEvent.Note("Alice", "3 < 5 & 7 > 2"), h.last<MumbleEvent.Note>())
    }

    @Test
    fun notesFromOutsideBlockedOrPrivateAreNotShown() {
        val h = inside()
        h.user(8, "Bob", 0)
        h.note(8, "da fuori")
        h.note(ALICE, "altro canale", channel = 0)
        h.server(MumbleType.TEXT_MESSAGE, ProtoWriter().varint(1, ALICE.toLong()).varint(2, ME.toLong()).string(5, "privato"))
        h.note(ALICE, "   ")
        h.blocked += "Alice"
        h.note(ALICE, "silenziata")
        assertNull(h.last<MumbleEvent.Note>())
    }

    @Test
    fun nothingIsWrittenToAnEmptyRoom() {
        val h = inside()
        h.server(MumbleType.USER_REMOVE, ProtoWriter().varint(1, ALICE.toLong()))
        assertEquals(false, h.session.write("ciao"))
        assertTrue(h.sent.none { it.type == MumbleType.TEXT_MESSAGE })
    }

    @Test
    fun longNotesAreCutWithoutBreakingAnEmoji() {
        assertEquals("a b", RoomNote.tidy("  a \n b "))
        val cut = RoomNote.tidy("x".repeat(RoomNote.MAX_LENGTH - 1) + "\uD83D\uDE00")
        assertEquals("x".repeat(RoomNote.MAX_LENGTH - 1), cut)
    }

    @Test
    fun givesUpWhenTheRoomNeverOpensOrIsRefused() {
        val silent = Harness(room)
        silent.login()
        silent.clock += MumbleSession.ROOM_PATIENCE + 1
        silent.session.tick()
        assertEquals(LiveProblem.DOWN, silent.last<MumbleEvent.Refused>()!!.problem)
        assertTrue(silent.closed)

        val slow = Harness(room)
        slow.login()
        slow.server(MumbleType.TEXT_MESSAGE, ProtoWriter().varint(1, KEEPER.toLong()).string(5, "slow"))
        assertEquals(LiveProblem.REFUSED, slow.last<MumbleEvent.Refused>()!!.problem)
    }

    @Test
    fun takenOrForeignNamesGetOneMoreTryEach() {
        val h = Harness(username = "วิชัย-4821")
        h.session.opened()
        h.server(MumbleType.REJECT, ProtoWriter().varint(1, 2))
        assertEquals("Talky-4821", h.session.username)
        h.session.opened()
        h.server(MumbleType.REJECT, ProtoWriter().varint(1, 5))
        assertEquals(2, h.redials)
        h.session.opened()
        h.server(MumbleType.REJECT, ProtoWriter().varint(1, 6))
        assertEquals(LiveProblem.FULL, h.last<MumbleEvent.Refused>()!!.problem)
        assertEquals(2, h.redials)
    }

    @Test
    fun oneTalkerAtATimeAndTheFloorFreesItself() {
        val h = Harness()
        h.login()
        h.user(ALICE, "Alice")
        h.user(8, "Bob")
        h.voice(ALICE)
        h.voice(8)
        assertEquals(1, h.heard())
        assertEquals(listOf<String?>("Alice"), h.talkers())
        h.voice(ALICE, last = true)
        h.voice(8)
        assertEquals(listOf("Alice", null, "Bob"), h.talkers())
        h.clock += MumbleSession.OVER_GAP + 1
        h.session.tick()
        assertNull(h.talkers().last())
    }

    @Test
    fun blockedPeopleAndLoneTerminatorsAreSilent() {
        val h = Harness()
        h.login()
        h.user(ALICE, "Alice")
        h.voice(ALICE, last = true, opus = ByteArray(0))
        h.blocked += "Alice"
        h.voice(ALICE)
        assertEquals(0, h.heard())
        assertTrue(h.talkers().isEmpty())
    }

    @Test
    fun talksOnlyWithSpeakPermissionAndMutesAfterwards() {
        val h = Harness()
        h.login()
        assertNull(h.session.beginTalking())
        h.allow(0)
        assertTrue(h.last<MumbleEvent.MayTalk>()!!.allowed)
        h.sent.clear()
        val over = h.session.beginTalking()
        assertNotNull(over)
        h.session.sendVoice(byteArrayOf(0x78, 9), over!!)
        h.session.endTalking(over)
        // Il passaggio chiuso non manda piu' niente.
        h.session.sendVoice(byteArrayOf(0x78, 9), over)

        val packets = h.sent.filter { it.type == MumbleType.UDP_TUNNEL }
            .map { VoicePacket.parse(it.body, protobuf = true)!! }
        assertEquals(listOf(2L, 4L), packets.map { it.sequence })
        assertEquals(listOf(false, true), packets.map { it.last })

        h.sent.clear()
        h.clock += MumbleSession.UNMUTE_HOLD + 1
        h.session.tick()
        val mute = h.sent.first { it.type == MumbleType.USER_STATE }
        assertEquals(true, ProtoFields.parse(mute.body)!!.bool(9))
    }

    @Test
    fun aServerThatMutesUsTakesTheButtonAway() {
        val h = Harness()
        h.login()
        h.allow(0)
        h.server(MumbleType.USER_STATE, ProtoWriter().varint(1, ME.toLong()).bool(6, true))
        assertEquals(false, h.last<MumbleEvent.MayTalk>()!!.allowed)
        assertNull(h.session.beginTalking())
    }

    @Test
    fun bitRateFitsTheServerBandwidth() {
        val h = Harness()
        h.login()
        // 72000 bit/s: 85% meno le intestazioni di 50 pacchetti al secondo.
        assertEquals(32_000, h.session.voiceBitRate())
        h.server(MumbleType.SERVER_SYNC, ProtoWriter().varint(1, ME.toLong()).varint(2, 30_000))
        assertEquals(12_700, h.session.voiceBitRate())
    }

    @Test
    fun aSilentLinkIsDroppedAndPingedMeanwhile() {
        val h = Harness()
        h.login()
        h.clock += MumbleSession.PING_EVERY + 1
        h.session.tick()
        assertEquals(1, h.sent.count { it.type == MumbleType.PING })
        h.clock += MumbleSession.SILENCE_LIMIT
        h.session.tick()
        assertEquals(LiveProblem.TIMEOUT, h.last<MumbleEvent.Dropped>()!!.problem)
    }
}
