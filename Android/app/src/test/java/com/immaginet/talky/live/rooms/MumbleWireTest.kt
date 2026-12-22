package com.immaginet.talky.live.rooms

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private fun bytes(vararg v: Int) = ByteArray(v.size) { v[it].toByte() }

class MumbleWireTest {
    @Test
    fun framerWaitsForWholeMessagesAndSplitsGluedOnes() {
        val framer = MumbleFramer()
        val two = MumbleFramer.frame(3, bytes(1, 2, 3)) + MumbleFramer.frame(9, ByteArray(0))
        assertTrue(framer.push(two.copyOfRange(0, 7)).isEmpty())
        val frames = framer.push(two.copyOfRange(7, two.size))
        assertEquals(listOf(3, 9), frames.map { it.type })
        assertArrayEquals(bytes(1, 2, 3), frames[0].body)
    }

    @Test
    fun absurdLengthDropsTheStream() {
        val framer = MumbleFramer()
        assertTrue(framer.push(bytes(0, 3, 0x7F, 0xFF, 0xFF, 0xFF, 1, 2)).isEmpty())
        assertEquals(1, framer.push(MumbleFramer.frame(3, bytes(1))).size)
    }

    @Test
    fun protobufVarintsMatchTheWireFormat() {
        // 300 sul campo 1: esempio della documentazione di protobuf.
        assertArrayEquals(bytes(0x08, 0xAC, 0x02), ProtoWriter().varint(1, 300).toByteArray())
        val written = ProtoWriter().varint(1, -1).string(3, "à").string(3, "b").bool(5, true).toByteArray()
        val f = ProtoFields.parse(written)!!
        assertEquals(-1L, f.long(1))
        assertEquals(listOf("à", "b"), f.strings(3))
        assertEquals(true, f.bool(5))
    }

    @Test
    fun truncatedMessagesAreRejected() {
        assertNull(ProtoFields.parse(bytes(0x08, 0x80)))
        assertNull(ProtoFields.parse(bytes(0x2A, 0x05, 1)))
    }

    @Test
    fun mumbleVarintUsesItsOwnPrefixes() {
        assertArrayEquals(bytes(0x81, 0x00), MumbleVarint.encode(0x100))
        assertArrayEquals(bytes(0xC0, 0x40, 0x00), MumbleVarint.encode(0x4000))
        for (v in longArrayOf(0, 0x7F, 0x80, 0x3FFF, 0x4000, 0x1F_FFFF, 0x20_0000, 0x1000_0000, 0xFFFF_FFFFL, 1L shl 40)) {
            assertEquals(v, MumbleVarint.Reader(MumbleVarint.encode(v)).varint())
        }
        assertEquals(-2L, MumbleVarint.Reader(bytes(0xFD)).varint())
    }

    @Test
    fun voicePacketsRoundTripInBothFormats() {
        val opus = ByteArray(60) { (it + 1).toByte() }
        val modern = VoicePacket.parse(VoicePacket.outgoing(opus, 42, true, protobuf = true), protobuf = true)!!
        assertArrayEquals(opus, modern.opus)
        assertEquals(42L, modern.sequence)
        assertTrue(modern.last)

        // Dal server il formato vecchio ha in piu' la sessione di chi parla.
        val sent = VoicePacket.outgoing(opus, 7, false, protobuf = false)
        val relayed = byteArrayOf(sent[0]) + MumbleVarint.encode(300) + sent.copyOfRange(1, sent.size)
        val legacy = VoicePacket.parse(relayed, protobuf = false)!!
        assertEquals(300, legacy.session)
        assertArrayEquals(opus, legacy.opus)
        assertEquals(false, legacy.last)
    }

    @Test
    fun opusTocGivesThePacketLength() {
        assertEquals(960, OpusToc.samples(bytes(0x78, 0)))
        assertEquals(2880, OpusToc.samples(bytes(0x18, 0)))
        assertEquals(1920, OpusToc.samples(bytes(0x79, 0)))
        assertEquals(2880, OpusToc.samples(bytes(0x7B, 3)))
        assertNull(OpusToc.samples(ByteArray(0)))
    }

    @Test
    fun serverVersionDecidesTheVoiceFormat() {
        val old = ProtoFields.parse(ProtoWriter().varint(1, (1L shl 16) or (3L shl 8) or 4).toByteArray())!!
        assertTrue(MumbleControl.serverVersion(old) < MumbleControl.PROTOBUF_VOICE)
        val new = ProtoFields.parse(ProtoWriter().varint(5, MumbleControl.versionV2(1, 5, 735)).toByteArray())!!
        assertTrue(MumbleControl.serverVersion(new) >= MumbleControl.PROTOBUF_VOICE)
    }

    @Test
    fun serverListAndPingReply() {
        val xml = """<servers><server name="Radio" ip="a.example" port="1234" country="Italy" country_code="IT"/>
            <server name="Senza indirizzo" ip=""/></servers>""".encodeToByteArray()
        assertEquals(listOf(MumbleServer("Radio", "a.example", 1234, "Italy", "IT")), MumbleDirectory.parse(xml))

        val ident = ByteArray(8) { it.toByte() }
        val reply = bytes(0, 1, 5, 0) + ident + bytes(0, 0, 0, 12) + ByteArray(8)
        assertEquals(12, MumbleDirectory.pingUsers(reply, ident))
        assertNull(MumbleDirectory.pingUsers(reply, ByteArray(8)))
    }
}
