package com.immaginet.talky.radio

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class FirstStationTest {
    private val free = radioCatalog.reachable(isPro = false)
    private fun ids(country: String) = FirstStation.candidates(country, free).map { it.id }

    @Test
    fun `prima le radio di casa, poi quelle buone ovunque`() {
        assertEquals("Italia", radioCatalog.first { it.id == ids("Italia").first() }.country)
        assertEquals(5, ids("Italia").size)
        assertEquals(listOf(332, 330, 213), ids(""))
        assertTrue(ids("Messico").containsAll(listOf(27, 225)))
        assertTrue(226 in ids("Brasile"))
    }

    @Test
    fun `mai una stazione Pro, in nessun Paese`() {
        radioCatalog.map { it.country }.distinct().forEach { country ->
            val picks = FirstStation.candidates(country, free)
            assertTrue(country, picks.size >= 3 && picks.none { it.isPro })
        }
    }

    @Test
    fun `un Paese fuori elenco non diventa Italia`() = assertEquals("", RadioStation.countryOfRegion("AQ"))
}
