package com.immaginet.talky.radio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SleepTimerTest {
    private var now = 0L
    private val timer = SleepTimer { now }

    @Test
    fun `only Pro can start it`() {
        assertFalse(timer.start(5, isPro = false))
        assertNull(timer.remaining.value)
    }

    @Test
    fun `it fires once at the deadline even if ticks were skipped`() {
        timer.start(5, isPro = true)
        now = 60_000
        assertFalse(timer.tick())
        assertEquals(240_000L, timer.remaining.value)
        now = 900_000
        assertTrue(timer.tick())
        assertNull(timer.remaining.value)
        assertFalse(timer.tick())
    }

    @Test
    fun `a new choice replaces the old one and cancel stops it`() {
        timer.start(60, isPro = true)
        timer.start(10, isPro = true)
        assertEquals(600_000L, timer.remaining.value)
        timer.cancel()
        now = 3_600_000
        assertFalse(timer.tick())
    }

    @Test
    fun `countdown reads minutes and seconds`() {
        assertEquals("60:00", SleepTimer.format(3_600_000))
        assertEquals("00:01", SleepTimer.format(1))
    }
}
