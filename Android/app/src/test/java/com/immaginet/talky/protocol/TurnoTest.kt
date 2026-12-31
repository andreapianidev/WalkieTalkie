package com.immaginet.talky.protocol

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TurnoTest {
    private var now = 0L
    private val turno = Turno<String> { now }
    private val anna = Any()
    private val bruno = Any()

    @Test
    fun `the second voice waits for the first to finish`() {
        assertTrue(turno.prende(anna))
        assertFalse(turno.prende(bruno))
        turno.aspetta("bruno")
        assertEquals(emptyList<String>(), turno.pronte())
        turno.lascia(anna)
        assertEquals(listOf("bruno"), turno.pronte())
        assertFalse(turno.aspettaQualcuno)
    }

    @Test
    fun `who vanishes without closing loses the turn`() {
        turno.prende(anna)
        turno.aspetta("bruno")
        now = Turno.PAZIENZA_NANOS - 1
        assertEquals(emptyList<String>(), turno.pronte())
        now = Turno.PAZIENZA_NANOS
        assertEquals(listOf("bruno"), turno.pronte())
    }

    @Test
    fun `who keeps talking keeps the turn`() {
        turno.prende(anna)
        now = 1_500_000_000L
        turno.parla(anna)
        now = 3_000_000_000L
        assertFalse(turno.prende(bruno))
        turno.lascia(bruno)
        assertFalse(turno.prende(bruno))
    }
}
