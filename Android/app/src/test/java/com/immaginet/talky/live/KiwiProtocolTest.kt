package com.immaginet.talky.live

import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class KiwiProtocolTest {
    private fun bytes(vararg values: Int) = ByteArray(values.size) { values[it].toByte() }

    @Test
    fun `ADPCM decodes low nibble first and keeps its state between packets`() {
        // Valori dell'algoritmo IMA calcolati a mano: passo 7 -> 16 -> 34.
        assertArrayEquals(shortArrayOf(11, 41), ImaAdpcm().decode(bytes(0x77)))
        val split = ImaAdpcm()
        val whole = ImaAdpcm().decode(bytes(0x77, 0x77))
        assertArrayEquals(whole, split.decode(bytes(0x77)) + split.decode(bytes(0x77)))
        split.reset()
        assertArrayEquals(shortArrayOf(-11, -41), split.decode(bytes(0xFF)))
    }

    @Test
    fun `ADPCM skips the header and stays inside 16 bits`() {
        val decoded = ImaAdpcm().decode(bytes(1, 2) + ByteArray(200) { 0x77 }, 2)
        assertEquals(400, decoded.size)
        assertEquals(32767.toShort(), decoded.last())
    }

    @Test
    fun `MSG parameters are percent decoded and keep the plus sign`() {
        val message = KiwiFrame.parse("MSG too_busy=4 sample_rate=12001.135 name=a%20b+c down".toByteArray())
        val params = (message as KiwiFrame.Message).params
        assertEquals("4", params["too_busy"])
        assertEquals("12001.135", params["sample_rate"])
        assertEquals("a b+c", params["name"])
        assertTrue("down" in params)
        assertNull(params["down"])
    }

    @Test
    fun `sound frame carries flags and S-meter`() {
        val frame = KiwiFrame.parse("SND".toByteArray() + bytes(0x10, 1, 0, 0, 0, 0x01, 0xF4, 0x77)) as KiwiFrame.Sound
        assertTrue(frame.compressed)
        assertEquals(-77.0, frame.dBm, 1e-9)
        assertNull(KiwiFrame.parse("SND".toByteArray() + bytes(0, 0)))
    }

    @Test
    fun `waterfall frame reads little endian bin and zoom`() {
        val frame = KiwiFrame.parse(
            "W/F".toByteArray() + bytes(0, 1, 2, 0, 0, 9, 0, 1, 0, 0, 0, 0, 0, 155, 255)
        ) as KiwiFrame.Waterfall
        assertEquals(0x0201L, frame.xBin)
        assertEquals(9, frame.zoom)
        assertEquals(listOf(-100f, 0f), frame.dBm.toList())
    }

    @Test
    fun `numbers that cannot be true are refused`() {
        val sent = KiwiFrame.params("a=NaN b=Infinity c=0 d=-12000 e=1e300 f=12001.135 g")
        for (name in listOf("a", "b", "c", "d", "e", "g", "missing")) {
            assertNull(name, KiwiFrame.number(sent, name, KiwiFrame.RATES))
        }
        assertEquals(12001.135, KiwiFrame.number(sent, "f", KiwiFrame.RATES)!!, 1e-9)
    }

    @Test
    fun `receivers without a real place or port are left out`() {
        fun list(gps: String, url: String) = KiwiDirectory.parse(
            "var x = [{\"offline\":\"no\",\"status\":\"active\",\"url\":\"$url\",\"bands\":\"0-30000000\",\"gps\":\"$gps\"},]"
        )
        assertEquals(1, list("(45.0, 9.0)", "http://kiwi.example:8073").size)
        assertEquals(0, list("(NaN, 9.0)", "http://kiwi.example:8073").size)
        assertEquals(0, list("(45.0, Infinity)", "http://kiwi.example:8073").size)
        assertEquals(0, list("(45.0, 9.0)", "http://kiwi.example:99999").size)
    }

    @Test
    fun `a typed frequency can be anything`() {
        assertEquals(27_555_000, CitizensBand.parseTyped("27,555"))
        for (text in listOf("NaN", "Infinity", "1e300", "9".repeat(40), "-1", "")) assertNull(text, CitizensBand.parseTyped(text))
    }

    @Test
    fun `passband and mode follow the emission`() {
        assertEquals(-3000..-300, KiwiFrame.passband(Tuning(7_000_000, Emission.LSB, 2700)))
        assertEquals(-4500..4500, KiwiFrame.passband(Tuning(7_000_000, Emission.AM, 2250)))
        assertEquals("nbfm", KiwiFrame.modName(Emission.FM))
    }

    @Test
    fun `directory keeps only active HF receivers with a position`() {
        fun row(id: String, extra: String) = """
            { "id":"$id", "status":"active", "offline":"no", "name":"SDR \"one\" ", "bands":"0-30000000",
              "freq_offset":"0.000", "users":"2", "users_max":"8", "gps":"(45.1, 12.5)", "loc":"Udine",
              "url":"http://kiwi.example.org:8074" $extra, },
        """
        val list = KiwiDirectory.parse(
            "// elenco\nvar kiwisdr_com =\n[" + row("good", "") + row("off", ", \"offline\":\"yes\"") +
                row("vhf", ", \"bands\":\"0-2000000\"") + row("converter", ", \"freq_offset\":\"116000\"") +
                row("nowhere", ", \"gps\":\"(0.0, 0.0)\"") + "]\n;"
        )
        assertEquals(listOf("good"), list.map { it.id })
        assertEquals("kiwi.example.org", list[0].host)
        assertEquals(8074, list[0].port)
        assertEquals(6, list[0].freeSlots)
        assertEquals("SDR \"one\"", list[0].name)
    }
}
