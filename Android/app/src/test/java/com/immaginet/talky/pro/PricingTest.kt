package com.immaginet.talky.pro

import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PricingTest {

    private fun phase(micros: Long, period: String, cycles: Int = 1) =
        Phase("$micros", micros, "EUR", period, cycles)

    private val base = PlanOffer("annual", null, "base", listOf(phase(9_990_000, "P1Y")))
    private val trial = PlanOffer("annual", "trial", "free", listOf(phase(0, "P1W"), phase(9_990_000, "P1Y")))

    @Test
    fun `billing periods become days`() {
        assertEquals(3, periodDays("P3D"))
        assertEquals(7, periodDays("P1W"))
        assertEquals(30, periodDays("P1M"))
        assertEquals(365, periodDays("P1Y"))
        assertEquals(10, periodDays("P1W3D"))
        assertEquals(0, periodDays("weekly"))
    }

    @Test
    fun `the free trial is chosen when Google Play offers it, with the renewal price`() {
        val chosen = chooseOffer(listOf(base, trial), "annual")!!

        assertEquals("free", chosen.token)
        assertEquals(Price("9990000", 9_990_000, "EUR", trialDays = 7), chosen.price())
    }

    @Test
    fun `without a trial the base plan is bought and no trial is promised`() {
        val discounted = PlanOffer("annual", "intro", "intro", listOf(phase(4_990_000, "P1Y"), phase(9_990_000, "P1Y")))

        val chosen = chooseOffer(listOf(discounted, base), "annual")!!

        assertEquals("base", chosen.token)
        assertEquals(0, chosen.price()!!.trialDays)
    }

    @Test
    fun `savings compare the year with fifty two weeks and are hidden when there are none`() {
        val weekly = Price("1,99 €", 1_990_000, "EUR")

        assertEquals(90, yearlySavingsPercent(weekly, Price("9,99 €", 9_990_000, "EUR")))
        assertNull(yearlySavingsPercent(weekly, Price("120 €", 120_000_000, "EUR")))
        assertTrue(yearOfWeekly(weekly, Locale.GERMANY).startsWith("103,48"))
    }

    @Test
    fun `the lit plan is one that can be bought`() {
        assertEquals(Offer.WEEKLY, selectedPlan(Offer.YEARLY, setOf(Offer.WEEKLY, Offer.LIFETIME)))
        assertEquals(Offer.LIFETIME, selectedPlan(Offer.LIFETIME, setOf(Offer.YEARLY, Offer.LIFETIME)))
    }

    @Test
    fun `a missing plan is hidden only once the store has answered with others`() {
        assertTrue(showsPlan(Offer.YEARLY, emptySet(), answered = false))
        assertTrue(showsPlan(Offer.YEARLY, emptySet(), answered = true))
        assertTrue(!showsPlan(Offer.YEARLY, setOf(Offer.WEEKLY), answered = true))
    }

    @Test
    fun `legal pages exist in italian and spanish, everyone else reads english`() {
        assertEquals("https://www.andreapiani.com/talky/it/privacy/", legalUrl("privacy", "it"))
        assertEquals("https://www.andreapiani.com/talky/terms/", legalUrl("terms", "de"))
    }
}
