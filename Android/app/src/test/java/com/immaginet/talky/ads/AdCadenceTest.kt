package com.immaginet.talky.ads

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AdCadenceTest {

    private var now = 10_000_000L
    private var today = 1L
    private val cadence = AdCadence({ now }, { today })

    @Test
    fun `interstitials keep three minutes apart`() {
        assertTrue(cadence.interstitialDue())
        cadence.interstitialShown()

        now += 179_000
        assertFalse(cadence.interstitialDue())
        now += 1_000
        assertTrue(cadence.interstitialDue())
    }

    @Test
    fun `five interstitials a day, and the next day starts over`() {
        repeat(5) {
            cadence.interstitialShown()
            now += 600_000
        }
        assertFalse(cadence.interstitialDue())
        assertFalse(cadence.interstitialLeftToday())

        today++
        assertTrue(cadence.interstitialDue())
    }

    @Test
    fun `app open ads keep four minutes apart`() {
        cadence.appOpenShown()
        now += 239_000
        assertFalse(cadence.appOpenDue())
        now += 1_000
        assertTrue(cadence.appOpenDue())
    }

    @Test
    fun `the first channel change and the first radio exit show nothing`() {
        assertFalse(cadence.channelChanged())
        assertTrue(cadence.channelChanged())
        assertFalse(cadence.radioLeft())
        assertTrue(cadence.radioLeft())
    }

    @Test
    fun `no full screen ad over audio, a conversation or a paying user`() {
        assertTrue(Moment().allowsInterstitial && Moment().allowsAppOpen)
        listOf(
            Moment(isPro = true),
            Moment(adsRemoved = true),
            Moment(listening = true),
            Moment(talking = true)
        ).forEach { assertFalse(it.allowsInterstitial || it.allowsAppOpen) }
        assertFalse(Moment(paywallVisible = true).allowsAppOpen)
    }

    @Test
    fun `the wait after a no fill doubles up to fifteen minutes`() {
        assertEquals(0L, loadBackoffMs(0))
        assertEquals(60_000L, loadBackoffMs(1))
        assertEquals(240_000L, loadBackoffMs(3))
        assertEquals(900_000L, loadBackoffMs(12))
    }
}
