package com.immaginet.talky.radio

import org.junit.Assert.assertEquals
import org.junit.Test

class RadioLibraryTest {
    private val catalog = (1..40).map {
        RadioStation(it, "S%02d".format(it), "Italia", "—", "https://example.com/$it", "Pop")
    }
    private val disk = mutableMapOf<String, String>()
    private var now = 1_000_000L
    private fun open() = RadioLibrary(catalog, disk::get, { key, value -> disk[key] = value }, { now })

    private val day = 24 * 3600_000L

    @Test
    fun `recents keep the last ten, newest first, without doubles`() {
        val library = open()
        (1..12).forEach(library::recordPlay)
        library.recordPlay(5)
        assertEquals(listOf(5, 12, 11, 10, 9, 8, 7, 6, 4, 3), open().recents().map { it.id })
    }

    @Test
    fun `favourites survive a restart and toggle off`() {
        open().apply {
            toggleFavorite(9)
            toggleFavorite(2)
        }
        assertEquals(listOf(2, 9), open().favorites().map { it.id })
        open().toggleFavorite(2)
        assertEquals(listOf(9), open().favorites().map { it.id })
    }

    @Test
    fun `presets put the last heard favourite first`() {
        val library = open()
        listOf(3, 7, 9).forEach(library::toggleFavorite)
        library.recordPlay(9)
        assertEquals(listOf(9, 3, 7), library.presets().map { it.id })
    }

    @Test
    fun `two failed starts hide a station for seven days`() {
        val library = open()
        library.failedToStart(4)
        assertEquals(40, library.stations().size)
        library.failedToStart(4)
        assertEquals(39, open().stations().size)
        now += 7 * day
        assertEquals(40, open().stations().size)
    }

    @Test
    fun `one good play forgets the failures`() {
        val library = open()
        library.failedToStart(4)
        library.played(4)
        library.failedToStart(4)
        assertEquals(40, library.stations().size)
    }

    @Test
    fun `resume takes the last station only if it is still within reach`() {
        val library = open()
        library.recordPlay(35)
        assertEquals(35, library.resumeStation(isPro = true)?.id)
        assertEquals(1, library.resumeStation(isPro = false)?.id)
    }
}
