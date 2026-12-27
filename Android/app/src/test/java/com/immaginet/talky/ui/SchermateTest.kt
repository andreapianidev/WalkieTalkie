package com.immaginet.talky.ui

import com.immaginet.talky.settings.WhatsNew
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class SchermateTest {
    @Test
    fun `le novita' escono solo sulla loro versione e una volta`() {
        assertTrue(WhatsNew.isPending("1.8.1", seen = null))
        assertTrue(WhatsNew.isPending("1.8.1", seen = "1.8"))
        assertFalse(WhatsNew.isPending("1.8.1", seen = WhatsNew.NOTES_VERSION))
        assertFalse(WhatsNew.isPending("1.4", seen = null))
        assertFalse(WhatsNew.isPending("1.8.10", seen = null))
    }

    @Test
    fun `i canali girano in tondo e da uno privato si torna ai pubblici`() {
        assertEquals("ch1", neighbourChannel("public", 1))
        assertEquals("ch8", neighbourChannel("public", -1))
        assertEquals("public", neighbourChannel("ch8", 1))
        assertEquals("public", neighbourChannel("p-abcdef", 1))
    }
}
