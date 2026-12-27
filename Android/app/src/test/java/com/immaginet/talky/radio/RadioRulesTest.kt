package com.immaginet.talky.radio

import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private fun station(id: Int, name: String, country: String = "Italia", genre: String = "Pop", pro: Boolean = id > 30) =
    RadioStation(id, name, country, "100.0", "https://example.com/$id.mp3", genre, pro)

class RadioRulesTest {
    private val rtl = station(1, "RTL")
    private val nrj = station(2, "NRJ", "Francia", "Dance")
    private val europe = station(31, "Europe 1", "Francia", "News")
    private val all = listOf(rtl, nrj, europe)

    @Test
    fun `pro station opens with Pro or with a pass still running`() {
        assertTrue(europe.isLocked(isPro = false, passUntil = null, now = 1_000))
        assertFalse(europe.isLocked(isPro = true, passUntil = null, now = 1_000))
        assertFalse(europe.isLocked(isPro = false, passUntil = 2_000, now = 1_000))
        assertTrue(europe.isLocked(isPro = false, passUntil = 1_000, now = 1_000))
        assertFalse(rtl.isLocked(isPro = false, passUntil = null, now = 1_000))
    }

    @Test
    fun `without Pro next and previous never land on a locked station`() {
        val free = all.reachable(isPro = false)
        assertEquals(rtl, free.step(nrj.id, 1))
        assertEquals(nrj, free.step(rtl.id, -1))
        assertEquals(rtl, free.step(rtl.id, 10))
        assertEquals(europe, all.reachable(isPro = true).step(nrj.id, 1))
    }

    @Test
    fun `from a station outside the list a step goes to an end`() {
        val free = all.reachable(isPro = false)
        assertEquals(rtl, free.step(europe.id, 1))
        assertEquals(nrj, free.step(europe.id, -1))
        assertNull(emptyList<RadioStation>().step(1, 1))
    }

    @Test
    fun `search looks at name, localised country and genre`() {
        assertEquals(listOf(nrj, europe), all.search("frankreich", Locale.GERMANY))
        assertEquals(listOf(europe), all.search("  NEWS ", Locale.ITALY))
        assertEquals(listOf(rtl), all.search("rtl", Locale.ITALY))
        assertEquals(all, all.search("", Locale.ITALY))
    }

    @Test
    fun `listener's country comes first, the others alphabetically`() {
        val grouped = (all + station(3, "BBC", "UK")).byCountry("UK", Locale.ITALIAN)
        assertEquals(listOf("UK", "Francia", "Italia"), grouped.map { it.first })
        // Europe 1 e' Pro: viene dopo la gratuita.
        assertEquals(listOf("NRJ", "Europe 1"), grouped[1].second.map { it.name })
    }

    @Test
    fun `countries are sorted by the name people read, free stations first`() {
        val list = listOf(
            RadioStation(1, "NPO", "Olanda", "—", "https://a", "Pop"),
            RadioStation(2, "Zeta", "Messico", "—", "https://b", "Pop"),
            RadioStation(99, "Alfa", "Messico", "—", "https://c", "Pop"),
            RadioStation(3, "Rai", "Italia", "—", "https://d", "Pop")
        ).byCountry("", Locale.ENGLISH)
        assertEquals(listOf("Italia", "Messico", "Olanda"), list.map { it.first })
        assertEquals(listOf("Zeta", "Alfa"), list[1].second.map { it.name })
        val german = listOf("Germania", "Italia", "Austria").mapIndexed { i, c -> RadioStation(i + 1, c, c, "—", "https://x$i", "Pop") }
        assertEquals(listOf("Germania", "Italia", "Austria"), german.byCountry("", Locale.GERMAN).map { it.first })
    }

    @Test
    fun `phone region maps to the catalogue country`() {
        assertEquals("UK", RadioStation.countryOfRegion("GB"))
        assertEquals("Germania", RadioStation.countryOfRegion("DE"))
        assertEquals("", RadioStation.countryOfRegion(""))
    }
}
