package com.immaginet.talky.radio

import org.junit.Assert.assertEquals
import org.junit.Test

class DeadAirTest {
    @Test
    fun `half a minute of nothing is told once, a pause between songs never`() {
        val air = DeadAir()
        assertEquals(0, (1..29).count { air.passes(peak = 3, seconds = 1.0) })
        assertEquals(false, air.passes(peak = 900, seconds = 1.0))
        assertEquals(1, (1..90).count { air.passes(peak = 3, seconds = 1.0) })
    }
}
