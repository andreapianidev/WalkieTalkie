package com.immaginet.talky.net

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TentativiTest {
    @Test
    fun `search restarts after 15 s, then every 30 s, four times`() {
        assertFalse(RipartenzaRicerca.tocca(inizio = 0, ultima = null, fatte = 0, ora = 14_999))
        assertTrue(RipartenzaRicerca.tocca(inizio = 0, ultima = null, fatte = 0, ora = 15_000))
        assertFalse(RipartenzaRicerca.tocca(inizio = 0, ultima = 15_000, fatte = 1, ora = 44_999))
        assertTrue(RipartenzaRicerca.tocca(inizio = 0, ultima = 15_000, fatte = 1, ora = 45_000))
        assertFalse(RipartenzaRicerca.tocca(inizio = 0, ultima = 15_000, fatte = 4, ora = 900_000))
    }
}
