package com.immaginet.talky.pairing

import org.junit.Assert.assertEquals
import org.junit.Test

class PairingAdviceTest {
    @Test
    fun `permission first, then network, then the checklist after 20 s`() {
        assertEquals(PairingAdvice.PERMISSION, PairingAdvice.of(false, false, 60_000))
        assertEquals(PairingAdvice.NO_NETWORK, PairingAdvice.of(true, false, 0))
        assertEquals(PairingAdvice.SEARCHING, PairingAdvice.of(true, true, 19_999))
        assertEquals(PairingAdvice.CHECKLIST, PairingAdvice.of(true, true, 20_000))
    }
}
