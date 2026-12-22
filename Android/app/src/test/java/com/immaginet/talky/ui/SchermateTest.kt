package com.immaginet.talky.ui

import com.immaginet.talky.radio.RadioStation
import com.immaginet.talky.settings.TalkySettings
import com.immaginet.talky.settings.WhatsNew
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class SchermateTest {
    @Test
    fun `le novita' escono solo sulla loro versione e una volta`() {
        assertTrue(WhatsNew.isPending("1.5", seen = null))
        assertTrue(WhatsNew.isPending("1.5.2", seen = "1.4"))
        assertFalse(WhatsNew.isPending("1.5", seen = WhatsNew.NOTES_VERSION))
        assertFalse(WhatsNew.isPending("1.4", seen = null))
        assertFalse(WhatsNew.isPending("1.50", seen = null))
    }

    @Test
    fun `un'ora senza pubblicita', contata per minuti interi`() {
        val now = 1_000_000L
        assertEquals(60, TalkySettings.adFreeMinutes(now + TalkySettings.AD_FREE_MS, now))
        assertEquals(1, TalkySettings.adFreeMinutes(now + 1, now))
        assertEquals(0, TalkySettings.adFreeMinutes(now, now))
        // Orologio spostato indietro: niente ore regalate.
        assertEquals(0, TalkySettings.adFreeMinutes(now + 3 * TalkySettings.AD_FREE_MS, now))
    }

    @Test
    fun `i canali girano in tondo e da uno privato si torna ai pubblici`() {
        assertEquals("ch1", neighbourChannel("public", 1))
        assertEquals("ch8", neighbourChannel("public", -1))
        assertEquals("public", neighbourChannel("ch8", 1))
        assertEquals("public", neighbourChannel("p-abcdef", 1))
    }

    @Test
    fun `le stazioni girano in tondo, anche saltandone dieci`() {
        val stations = (1..12).map { RadioStation(it, "S$it", "Italia", "$it", "url", "pop") }
        assertEquals(1, stationAfter(stations, 12, 1)?.id)
        assertEquals(12, stationAfter(stations, 1, -1)?.id)
        assertEquals(7, stationAfter(stations, 5, -10)?.id)
        assertEquals(1, stationAfter(stations, -1, 1)?.id)
        assertNull(stationAfter(emptyList(), 1, 1))
    }
}
