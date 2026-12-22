package com.immaginet.talky.pro

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LeavingRulesTest {

    private val day = 24 * 3_600_000L
    private val now = 100 * day
    private val cancelled = ActiveSubscription(Offer.YEARLY, "token", autoRenewing = false)

    private fun asks(
        subscription: ActiveSubscription? = cancelled,
        lifetime: Boolean = false,
        firstSession: Boolean = false,
        busy: Boolean = false,
        memory: LeavingMemory = LeavingMemory()
    ) = LeavingRules.shouldAsk(subscription, lifetime, firstSession, busy, memory, now)

    @Test
    fun `only who switched the renewal off is asked why`() {
        assertTrue(asks())
        assertFalse(asks(subscription = cancelled.copy(autoRenewing = true)))
        assertFalse(asks(subscription = null))
        assertFalse(asks(lifetime = true))
        assertFalse(asks(firstSession = true))
        assertFalse(asks(busy = true))
    }

    @Test
    fun `the same cancellation is asked once and questions keep a week apart`() {
        assertFalse(asks(memory = LeavingMemory(askedToken = "token", askedAtMs = now - 30 * day)))
        assertFalse(asks(memory = LeavingMemory(askedToken = "old", askedAtMs = now - 6 * day)))
        assertTrue(asks(memory = LeavingMemory(askedToken = "old", askedAtMs = now - 7 * day)))
    }

    @Test
    fun `switching the renewal back on makes a later cancellation a new question`() {
        val asked = LeavingMemory(askedToken = "token", askedAtMs = now - 30 * day)

        val memory = LeavingRules.renewed(cancelled.copy(autoRenewing = true), asked)

        assertTrue(asks(memory = memory))
    }
}
