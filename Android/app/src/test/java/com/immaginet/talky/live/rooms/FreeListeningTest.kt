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
        assertTrue(Reconnect.retry(inRoom = true, refused = false, wasOnline = false, retried = false))
        assertTrue(Reconnect.retry(inRoom = false, refused = false, wasOnline = true, retried = false))
        assertFalse(Reconnect.retry(inRoom = false, refused = false, wasOnline = false, retried = false))
        assertFalse(Reconnect.retry(inRoom = true, refused = true, wasOnline = true, retried = false))
        assertFalse(Reconnect.retry(inRoom = true, refused = false, wasOnline = true, retried = true))
    }
}
