package com.immaginet.talky.channels

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class PrivateChannelRulesTest {
    @Test
    fun `free users cannot join a private channel`() {
        assertEquals(JoinError.PRO_REQUIRED, PrivateChannelRules.check(false, "Famiglia", "montagna"))
    }

    @Test
    fun `name and password follow the iOS limits`() {
        assertEquals(JoinError.EMPTY_NAME, PrivateChannelRules.check(true, "   ", "montagna"))
        assertEquals(JoinError.SHORT_PASSWORD, PrivateChannelRules.check(true, "Famiglia", "abc"))
        // La password non si ripulisce dagli spazi: quattro caratteri sono quattro.
        assertNull(PrivateChannelRules.check(true, "Famiglia", " ab "))
    }
}
