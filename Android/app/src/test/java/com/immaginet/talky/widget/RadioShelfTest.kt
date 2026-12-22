package com.immaginet.talky.widget

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RadioShelfTest {
    @Test
    fun `favorites follow what was heard last, recents fill in without favorites`() {
        val shelf = RadioShelf.Snapshot(favorites = listOf(1, 2)).heard(2)

        assertEquals(listOf(2, 1), shelf.presets.map { it.id })
        assertEquals(listOf(2), shelf.copy(favorites = emptyList()).presets.map { it.id })
    }

    @Test
    fun `next walks the favorites and skips locked stations`() {
        val shelf = RadioShelf.Snapshot(favorites = listOf(1, 31, 2))

        assertEquals(2, shelf.next(currentId = 1, hasPro = false, now = 0)?.id)
        assertEquals(31, shelf.next(currentId = 1, hasPro = true, now = 0)?.id)
        assertEquals(1, shelf.next(currentId = 2, hasPro = false, now = 0)?.id)
        assertEquals(31, shelf.copy(passes = mapOf(31 to 100L)).next(1, hasPro = false, now = 99)?.id)
        assertNull(RadioShelf.Snapshot(favorites = listOf(31)).next(31, hasPro = false, now = 0))
    }

    @Test
    fun `widget links say where to go`() {
        assertEquals(TalkyLink.Walkie, TalkyLink.parse(TalkyLink.WALKIE))
        assertEquals(TalkyLink.Paywall, TalkyLink.parse("talky://pro"))
        assertEquals(TalkyLink.Live(true, 27_185_000, null), TalkyLink.parse(DialChannel.CB19.link))
        assertTrue(DialChannel.entries.all { TalkyLink.parse(it.link) is TalkyLink.Live })
        assertNull(TalkyLink.parse("https://example.com"))
    }
}
