package com.immaginet.talky.audio

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class LastVoiceTest {
    @Test
    fun `un tocco per sbaglio non prende il posto di un messaggio`() {
        assertFalse(LastVoice.worthKeeping(0))
        assertFalse(LastVoice.worthKeeping(48_000 * 2 / 5))
        assertTrue(LastVoice.worthKeeping(48_000 * 2 * 2 / 5))
    }
}
