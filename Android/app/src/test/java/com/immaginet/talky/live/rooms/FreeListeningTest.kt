package com.immaginet.talky.live.rooms

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class FreeListeningTest {
    @Test
    fun fiveMinutesADayThenNothingUntilTomorrow() {
        var day = ListeningDay()
        assertEquals(300, day.secondsLeft("2026-12-22"))
        repeat(60) { day = day.spend("2026-12-22", 5) }
        assertEquals(0, day.secondsLeft("2026-12-22"))
        assertEquals(300, day.secondsLeft("2026-12-23"))
        assertEquals(295, day.spend("2026-12-23", 5).secondsLeft("2026-12-23"))
    }

    @Test
    fun reconnectsOnceAndNeverAfterARefusal() {
        fun pause(tries: Int, inRoom: Boolean = true, wasInRoom: Boolean = false, refused: Boolean = false, wasOnline: Boolean = false) =
            Reconnect.pause(tries, inRoom, wasInRoom, refused, wasOnline)
        assertEquals(2, pause(0))
        assertEquals(null, pause(1))
        assertEquals(2, pause(0, inRoom = false, wasOnline = true))
        assertEquals(null, pause(0, inRoom = false))
        assertEquals(null, pause(1, inRoom = false, wasInRoom = true, wasOnline = true))
        assertEquals(null, pause(0, wasInRoom = true, refused = true, wasOnline = true))
        // Chi era nella stanza rientra anche dopo un paio di minuti senza rete.
        val waits = generateSequence(0) { it + 1 }.map { pause(it, wasInRoom = true) }.takeWhile { it != null }.toList()
        assertEquals(110, waits.sumOf { it!! })
    }
}
