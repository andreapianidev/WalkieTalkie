package com.immaginet.talky.recordings

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Rule
import org.junit.Test
import org.junit.rules.TemporaryFolder
import java.nio.ByteBuffer
import java.nio.ByteOrder
import javax.sound.sampled.AudioSystem

class RecordingShelfTest {
    @get:Rule
    val folder = TemporaryFolder()

    @Test
    fun `saved transmission is a WAV another player can open`() {
        val shelf = RecordingShelf(folder.root)
        val pcm = ByteArray(96_000) { it.toByte() }
        shelf.save(pcm, now = 5_000)

        val recording = shelf.recordings.value.single()
        assertEquals(1.0, recording.seconds, 0.001)
        AudioSystem.getAudioInputStream(recording.file).use { wav ->
            assertEquals(48_000f, wav.format.sampleRate)
            assertEquals(1, wav.format.channels)
            assertEquals(16, wav.format.sampleSizeInBits)
            assertArrayEquals(pcm, wav.readBytes())
        }
        val header = ByteBuffer.wrap(recording.file.readBytes()).order(ByteOrder.LITTLE_ENDIAN)
        assertEquals(pcm.size + 36, header.getInt(4))
    }

    @Test
    fun `the oldest go beyond 100, delete and delete all remove files`() {
        val shelf = RecordingShelf(folder.root)
        repeat(102) { shelf.save(ByteArray(2), now = 1_000L + it) }
        assertEquals(100, shelf.recordings.value.size)
        assertEquals(1_002L, shelf.recordings.value.last().timestamp)

        shelf.delete(shelf.recordings.value.first())
        assertEquals(99, folder.root.listFiles()!!.size)
        shelf.deleteAll()
        assertEquals(0, folder.root.listFiles()!!.size)
    }
}
