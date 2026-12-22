package com.immaginet.talky.pro

import java.util.Currency
import java.util.Locale
import java.text.NumberFormat
import kotlin.math.roundToInt

/** Il prezzo di un'offerta come lo dice Google Play; [trialDays] e' zero senza prova gratuita. */
data class Price(val formatted: String, val micros: Long, val currency: String, val trialDays: Int = 0)

data class Phase(val formatted: String, val micros: Long, val currency: String, val period: String, val cycles: Int = 1)

data class PlanOffer(val basePlanId: String, val offerId: String?, val token: String, val phases: List<Phase>) {
    /** Il prezzo che si rinnova e' l'ultima fase; la prova e' la fase a zero che la precede. */
    fun price(): Price? {
        val renewal = phases.lastOrNull() ?: return null
        val trial = phases.firstOrNull { it.micros == 0L }
        val trialDays = trial?.let { periodDays(it.period) * it.cycles.coerceAtLeast(1) } ?: 0
        return Price(renewal.formatted, renewal.micros, renewal.currency, trialDays)
    }
}

/**
 * Google Play restituisce il piano base e le offerte a cui chi guarda ha
 * diritto. Se c'e' una prova gratuita si prende quella, altrimenti il piano
 * base: cosi' il prezzo scritto e' quello che viene addebitato.
 */
fun chooseOffer(offers: List<PlanOffer>, basePlanId: String): PlanOffer? {
    val plan = offers.filter { it.basePlanId == basePlanId }.ifEmpty { offers }
    return plan.firstOrNull { offer -> offer.phases.any { it.micros == 0L } }
        ?: plan.firstOrNull { it.offerId == null }
        ?: plan.firstOrNull()
}

private val isoPeriod = Regex("P(?:(\\d+)Y)?(?:(\\d+)M)?(?:(\\d+)W)?(?:(\\d+)D)?")

/** "P3D", "P1W", "P1M", "P1Y" in giorni, con mese da 30 come su iPhone. */
fun periodDays(period: String): Int {
    val match = isoPeriod.matchEntire(period) ?: return 0
    val (years, months, weeks, days) = match.destructured
    fun n(text: String) = text.toIntOrNull() ?: 0
    return n(years) * 365 + n(months) * 30 + n(weeks) * 7 + n(days)
}

/** Quanto si risparmia con l'annuale rispetto a 52 settimane, o null se non si risparmia. */
fun yearlySavingsPercent(weekly: Price, yearly: Price): Int? {
    val year = weekly.micros * 52
    if (year <= 0 || yearly.micros >= year) return null
    return ((year - yearly.micros) * 100.0 / year).roundToInt().takeIf { it > 0 }
}

/** Il settimanale moltiplicato per un anno, nella valuta di Google Play. */
fun yearOfWeekly(weekly: Price, locale: Locale = Locale.getDefault()): String =
    NumberFormat.getCurrencyInstance(locale).run {
        currency = Currency.getInstance(weekly.currency)
        format(weekly.micros * 52 / 1_000_000.0)
    }

private val planOrder = listOf(Offer.YEARLY, Offer.WEEKLY, Offer.LIFETIME)

/** Il piano acceso: il preferito se Google Play l'ha restituito, altrimenti il primo arrivato. */
fun selectedPlan(preferred: Offer, loaded: Set<Offer>): Offer =
    if (preferred in loaded) preferred else planOrder.firstOrNull { it in loaded } ?: preferred

/** Un piano senza prodotto si nasconde, salvo mentre si aspetta o se non e' arrivato niente. */
fun showsPlan(plan: Offer, loaded: Set<Offer>, answered: Boolean): Boolean =
    plan in loaded || !answered || planOrder.none { it in loaded }
