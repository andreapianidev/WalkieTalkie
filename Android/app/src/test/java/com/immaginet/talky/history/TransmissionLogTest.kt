package com.immaginet.talky.history

import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.io.File

class TransmissionLogTest {
    @get:Rule
    val folder = TemporaryFolder()

    @Test
    fun `newest first, duration from 48 kHz PCM16, survives a restart`() {
        val file = File(folder.root, "history.tsv")
        TransmissionLog(file).apply {
            add("iPhone di Marco", 96_000, now = 1_000)
            add("Pixel\tcon tab", 48_000, now = 2_000)
        }
        assertEquals(
            listOf(
                HeardTransmission("Pixel con tab", 2_000, 0.5),
                HeardTransmission("iPhone di Marco", 1_000, 1.0)
            ),
            TransmissionLog(file).entries.value
        )
    }

    @Test
    fun `only the last 500 are kept and clear empties the file`() {
        val file = File(folder.root, "history.tsv")
        val log = TransmissionLog(file)
        repeat(502) { log.add("A", 96_000, now = it.toLong()) }
        assertEquals(500, TransmissionLog(file).entries.value.size)
        assertEquals(2L, log.entries.value.last().timestamp)
        log.clear()
        assertEquals(0, TransmissionLog(file).entries.value.size)
    }
}
