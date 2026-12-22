package com.immaginet.talky.live.rooms

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class TalkyRoomTest {
    /** Vettori calcolati con CryptoKit, la stessa chiamata di TalkyRoom.token su iOS. */
    @Test
    fun tokenMatchesIos() {
        mapOf(
            "K7P2QX9A" to "f881d94f64791140e9d903682c13475a",
            "23456789" to "fda0ecf135cafd36ebd31e8a8ab4e78c",
            "ZZZZZZZZ" to "eb10a54cc12ac089e7463b379400c8c2",
            "ABCDEFGH" to "053a1c0f71c587caf1b95e5856f09322"
        ).forEach { (code, token) -> assertEquals(token, TalkyRoom.of(code)!!.token) }
    }

    @Test
    fun codeIsCleanedLikeIos() {
        assertEquals("K7P2QX9A", TalkyRoom.of(" k7p2-qx9a ")!!.code)
        // 0, 1, I, L e O non sono nell'alfabeto: si scartano.
        assertEquals("K7P2QX9A", TalkyRoom.of("K7P2-0O1IL-QX9A")!!.code)
        assertNull(TalkyRoom.of("K7P2-QX9"))
        assertEquals("K7P2-QX9A", TalkyRoom.of("K7P2QX9A")!!.display)
    }

    @Test
    fun inviteLinkOpensTheSameRoom() {
        val room = TalkyRoom.make()
        assertEquals(room, TalkyRoom.fromLink(room.link))
        assertEquals(room, TalkyRoom.fromLink("TALKY://room/${room.display}"))
        assertNull(TalkyRoom.fromLink("talky://radio/${room.code}"))
        assertNull(TalkyRoom.fromLink("https://example.com/room/${room.code}"))
    }

    @Test
    fun onlyKeeperStyleNamesAreChannels() {
        assertTrue(TalkyRoom.isChannelName("room-0123456789abcdef"))
        assertTrue(!TalkyRoom.isChannelName("room-0123456789ABCDEF"))
        assertTrue(!TalkyRoom.isChannelName("Talky"))
    }

    @Test
    fun namesAreAcceptableToTheServer() {
        assertEquals("Mario_Rossi-2", MumbleManners.clean("Mario_Rossi <-2>"))
        assertEquals("วิชัย", MumbleManners.clean("วิชัย"))
        assertEquals(24, MumbleManners.clean("a".repeat(40)).length)
        assertTrue(MumbleManners.clean("<> ").startsWith("Talky-"))
        assertEquals("Talky-4821", MumbleManners.plainName("วิชัย-4821"))
    }
}
