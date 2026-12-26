package com.immaginet.talky.pro

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PaywallRulesTest {

    private var now = 1_000_000_000_000L
    private val hour = 3_600_000L

    private fun allows(source: String, memory: PaywallMemory, isPro: Boolean = false, talking: Boolean = false) =
        PaywallRules.allows(source, memory, isPro, talking, now)

    @Test
    fun `a milestone paywall is spent only once it has appeared`() {
        var memory = PaywallMemory()
        assertTrue(allows(PaywallRules.SECOND_SESSION, memory))
        assertTrue(allows(PaywallRules.SECOND_SESSION, memory))

        memory = PaywallRules.shown(PaywallRules.SECOND_SESSION, memory, now)
        now += 1_000 * hour

        assertFalse(allows(PaywallRules.SECOND_SESSION, memory))
    }

    @Test
    fun `milestones keep two days apart, a locked feature answers at once`() {
        val memory = PaywallRules.shown("sleep_timer", PaywallMemory(), now)
        now += 47 * hour

        assertFalse(allows(PaywallRules.TWENTIETH_TRANSMISSION, memory))
        assertTrue(allows("sleep_timer", memory))

        now += hour
        assertTrue(allows(PaywallRules.TWENTIETH_TRANSMISSION, memory))
    }

    @Test
    fun `nothing opens while talking or for who has pro`() {
        assertFalse(allows("private_channel_attempt", PaywallMemory(), talking = true))
        assertFalse(allows("private_channel_attempt", PaywallMemory(), isPro = true))
    }

    @Test
    fun `whoever comes in with an invite sees the room, not a milestone`() {
        val memory = PaywallMemory(sessions = 2)
        assertFalse(PaywallRules.allows(PaywallRules.SECOND_SESSION, memory, false, false, now, inRoom = true))
        assertTrue(PaywallRules.allows("sleep_timer", memory, false, false, now, inRoom = true))
        assertTrue(PaywallRules.allows(PaywallRules.SECOND_SESSION, memory, false, false, now))
    }
}
