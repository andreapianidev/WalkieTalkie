package com.immaginet.talky.pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PaywallGateTest {

    /** Le funzioni bloccate aprono la paywall senza passare da `ask`: per due giorni deve contare lo stesso. */
    @Test
    fun `a paywall opened from a locked feature keeps the milestones away`() {
        PaywallGate.shown("sleep_timer")

        val memory = PaywallGate.memory
        assertEquals(1, memory.shown)
        assertFalse(PaywallRules.allows(PaywallRules.SECOND_SESSION, memory, false, false, System.currentTimeMillis()))
    }

    /** Un secondo e mezzo dopo l'avvio Play spesso non ha ancora risposto: si apriva "Can't buy right now". */
    @Test
    fun `milestones interrupt only when there is something to buy`() {
        assertTrue(PaywallRules.canSell(PaywallRules.SECOND_SESSION, ShopStatus.OPEN))
        assertFalse(PaywallRules.canSell(PaywallRules.SECOND_SESSION, ShopStatus.UNAVAILABLE))
        assertFalse(PaywallRules.canSell(PaywallRules.SECOND_SESSION, ShopStatus.CONNECTING))
        assertTrue(PaywallRules.canSell("sleep_timer", ShopStatus.CONNECTING))
    }
}
