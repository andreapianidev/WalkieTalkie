package com.immaginet.talky.ads

import org.junit.Assert.assertEquals
import org.junit.Test

class PassesTest {

    private val hour = 3_600_000L

    @Test
    fun `a second video restarts the three hours instead of adding them`() {
        val first = grantPass(emptyMap(), 40, nowMs = 0)
        val second = grantPass(first, 40, nowMs = hour)

        assertEquals(4 * hour, second[40])
    }

    @Test
    fun `expired passes are dropped and the others kept`() {
        val passes = mapOf(31 to hour, 32 to 10 * hour)

        val updated = grantPass(passes, 33, nowMs = 2 * hour)

        assertEquals(mapOf(32 to 10 * hour, 33 to 5 * hour), updated)
    }
}
