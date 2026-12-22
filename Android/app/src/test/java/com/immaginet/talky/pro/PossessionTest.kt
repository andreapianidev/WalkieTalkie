package com.immaginet.talky.pro

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PossessionTest {

    private fun paid(offer: Offer) = Receipt(listOf(offer.productId), purchased = true, token = "t")
    private fun waiting(offer: Offer) = Receipt(listOf(offer.productId), purchased = false, token = "t")

    @Test
    fun `lifetime unlocks pro and themes, the themes pack only themes`() {
        val lifetime = Possession().answer(ProductKind.ONE_TIME, listOf(paid(Offer.LIFETIME))).ownership()
        assertTrue(lifetime.isPro && lifetime.hasThemes && lifetime.hasLifetime)

        val pack = Possession().answer(ProductKind.ONE_TIME, listOf(paid(Offer.THEMES))).ownership()
        assertFalse(pack.isPro)
        assertTrue(pack.hasThemes)
    }

    @Test
    fun `an empty answer from Google Play wins over the remembered subscription`() {
        val remembered = Possession(subscriptions = setOf(Offer.YEARLY.productId))
        assertTrue(remembered.ownership().isPro)

        assertFalse(remembered.answer(ProductKind.SUBSCRIPTION, emptyList()).ownership().isPro)
    }

    @Test
    fun `an answer about one time products leaves the remembered subscription alone`() {
        val remembered = Possession(subscriptions = setOf(Offer.WEEKLY.productId))

        val ownership = remembered.answer(ProductKind.ONE_TIME, emptyList()).ownership()

        assertTrue(ownership.isPro)
        assertFalse(ownership.known)
    }

    @Test
    fun `ownership is known once both kinds have answered`() {
        val both = Possession()
            .answer(ProductKind.SUBSCRIPTION, emptyList())
            .answer(ProductKind.ONE_TIME, emptyList())

        assertTrue(both.ownership().known)
    }

    @Test
    fun `a pending payment unlocks nothing until it is paid`() {
        val pending = Possession().add(listOf(waiting(Offer.LIFETIME)))
        assertFalse(pending.ownership().isPro)

        assertTrue(pending.add(listOf(paid(Offer.LIFETIME))).ownership().isPro)
    }

    @Test
    fun `buying the themes pack does not drop an active subscription`() {
        val subscriber = Possession().add(listOf(paid(Offer.YEARLY)))

        val both = subscriber.add(listOf(paid(Offer.THEMES))).answer(ProductKind.ONE_TIME, listOf(paid(Offer.THEMES)))

        assertEquals(setOf(Offer.YEARLY.productId), both.subscriptions)
        assertTrue(both.ownership().isPro)
    }
}
