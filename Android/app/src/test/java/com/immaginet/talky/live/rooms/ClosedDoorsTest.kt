package com.immaginet.talky.live.rooms

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ClosedDoorsTest {
    @Test
    fun `a server that wants a certificate stays out for thirty days`() {
        val saved = ClosedDoors.adding("voice.example:64738", emptySet(), today = 100)
        assertEquals(setOf("voice.example:64738"), ClosedDoors.closed(saved, today = 100))
        assertEquals(setOf("voice.example:64738"), ClosedDoors.closed(saved, today = 129))
        assertTrue(ClosedDoors.closed(saved, today = 130).isEmpty())
    }

    @Test
    fun `a second refusal starts the count again and old ones are thrown away`() {
        var saved = ClosedDoors.adding("a:1", emptySet(), today = 100)
        saved = ClosedDoors.adding("b:1", saved, today = 120)
        saved = ClosedDoors.adding("b:1", saved, today = 140)
        assertEquals(setOf("b:1|140"), saved)
    }

    @Test
    fun `IPv6 addresses, broken entries and a clock set back`() {
        val saved = ClosedDoors.adding("2001:db8::1:64738", setOf("rotta", "x:1|boh"), today = 100)
        assertEquals(setOf("2001:db8::1:64738"), ClosedDoors.closed(saved, today = 100))
        assertFalse("2001:db8::1:64738" in ClosedDoors.closed(saved, today = 99))
    }
}
