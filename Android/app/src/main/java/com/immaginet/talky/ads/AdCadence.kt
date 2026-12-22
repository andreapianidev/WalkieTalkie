package com.immaginet.talky.ads

import com.immaginet.talky.ads.AdConfig.FrequencyCap
import java.time.LocalDate

/** Cosa sta succedendo nel momento in cui un annuncio a schermo intero vorrebbe partire. */
data class Moment(
    val isPro: Boolean = false,
    val adsRemoved: Boolean = false,
    val listening: Boolean = false,
    val talking: Boolean = false,
    val paywallVisible: Boolean = false
) {
    // Mai sopra la radio o una conversazione, mai a chi ha pagato o guardato il video.
    val allowsInterstitial: Boolean get() = !isPro && !adsRemoved && !listening && !talking

    // Un annuncio sopra la paywall copre la schermata che vende il "senza annunci".
    val allowsAppOpen: Boolean get() = allowsInterstitial && !paywallVisible
}

/**
 * I limiti di frequenza, in memoria come su iPhone: intervallo minimo, tetto
 * del giorno, primo cambio canale e prima uscita dalla radio senza annunci.
 */
class AdCadence(
    private val now: () -> Long = System::currentTimeMillis,
    private val today: () -> Long = { LocalDate.now().toEpochDay() }
) {
    private var lastInterstitial: Long? = null
    private var shownToday = 0
    private var day = 0L
    private var lastAppOpen: Long? = null
    private var channelChanges = 0
    private var radioExits = 0

    /** Vale la pena tenerne uno pronto: guarda solo il tetto del giorno. */
    fun interstitialLeftToday(): Boolean =
        today() != day || shownToday < FrequencyCap.INTERSTITIAL_DAILY_MAX

    fun interstitialDue(): Boolean {
        if (!interstitialLeftToday()) return false
        val last = lastInterstitial ?: return true
        return now() - last >= FrequencyCap.INTERSTITIAL_MIN_INTERVAL_MS
    }

    fun interstitialShown() {
        if (today() != day) {
            day = today()
            shownToday = 0
        }
        shownToday++
        lastInterstitial = now()
    }

    fun appOpenDue(): Boolean =
        lastAppOpen?.let { now() - it >= FrequencyCap.APP_OPEN_MIN_INTERVAL_MS } ?: true

    fun appOpenShown() {
        lastAppOpen = now()
    }

    fun channelChanged(): Boolean = ++channelChanges > 1

    fun radioLeft(): Boolean = ++radioExits > 1
}

/** Dopo un no-fill si aspetta: 60 secondi, poi il doppio a ogni volta, fino a 15 minuti. */
fun loadBackoffMs(failures: Int): Long =
    if (failures <= 0) 0 else (60_000L shl (failures - 1).coerceAtMost(4)).coerceAtMost(15 * 60_000L)
