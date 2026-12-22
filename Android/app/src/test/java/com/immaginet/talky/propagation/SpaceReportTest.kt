package com.immaginet.talky.propagation

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.assertFalse
import org.junit.Test

class SpaceReportTest {
    private val flux = """[{"flux":128,"time_tag":"2026-12-22T17:00:00"}]"""
    private val kp = """[{"Kp":1.33},{"Kp":2.67}]"""
    private val scales = """{"0":{"R":{"Scale":"2"},"G":{"Scale":"1"}}}"""
    private val forecast = """[{"kp":1.0,"observed":"observed"},{"kp":3.0,"observed":"predicted"}]"""
    private val xrays = """[{"energy":"0.1-0.8nm","flux":2.4e-6},{"energy":"0.05-0.4nm","flux":9e-9}]"""

    @Test
    fun `reads the NOAA products`() {
        val report = SpaceReport.parse(flux, kp, scales, forecast, xrays, now = 1_000)!!

        assertEquals(128, report.solarFlux)
        assertEquals(2.67, report.kp, 0.0)
        assertEquals(listOf(3.0), report.kpNext)
        assertEquals(2, report.blackout)
        assertEquals(1, report.storm)
        assertEquals("C2.4", report.flareClass)
    }

    @Test
    fun `without flux or Kp there is no report, the rest is optional`() {
        assertNull(SpaceReport.parse(null, kp, scales, forecast, xrays, 0))
        assertNull(SpaceReport.parse(flux, "[]", scales, forecast, xrays, 0))
        assertNull(SpaceReport.parse("<html>", kp, null, null, null, 0))

        val bare = SpaceReport.parse(flux, kp, null, null, null, 0)!!
        assertEquals(0, bare.blackout)
        assertNull(bare.flareClass)
    }

    @Test
    fun `a saved report comes back as it was`() {
        val report = SpaceReport.parse(flux, kp, scales, forecast, null, now = 42)!!

        assertEquals(report, SpaceReport.fromJson(report.toJson()))
        assertNull(SpaceReport.fromJson("broken"))
    }

    @Test
    fun `it is downloaded again only after about an hour`() {
        val report = SpaceReport.parse(flux, kp, scales, forecast, xrays, now = 0)!!

        assertFalse(report.isStale(SpaceReport.FRESH_FOR_MS - 1))
        assertTrue(report.isStale(SpaceReport.FRESH_FOR_MS))
    }

    @Test
    fun `storms close bands and the sun decides which one is open`() {
        val quiet = SpaceReport.parse(flux, kp, null, null, null, 0)!!

        assertEquals(BandOutlook.OPEN, ShortwaveBand.M11.outlook(quiet, sunUp = true, month = 1, southern = false))
        assertEquals(BandOutlook.CLOSED, ShortwaveBand.M11.outlook(quiet, sunUp = false, month = 1, southern = false))
        assertEquals(BandOutlook.OPEN, ShortwaveBand.M80.outlook(quiet, sunUp = false, month = 1, southern = false))
        val storm = quiet.copy(kp = 7.0)
        assertEquals(BandOutlook.CLOSED, ShortwaveBand.M80.outlook(storm, sunUp = false, month = 1, southern = false))
    }

    @Test
    fun `the place comes from the time zone, or from the offset when unknown`() {
        val table = sequenceOf("# commento", "Europe/Rome 41.90 12.48")

        assertEquals(Spot(41.90, 12.48), ApproximatePlace.of(table, "Europe/Rome", 3_600_000, "IT"))
        assertEquals(Spot(-30.0, 45.0), ApproximatePlace.of(table, "GMT+03:00", 10_800_000, "BR"))
    }
}
