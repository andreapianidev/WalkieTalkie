package com.immaginet.talky.ads

import com.immaginet.talky.BuildConfig

/**
 * Unita' pubblicitarie dell'app "Talky Android" (`ca-app-pub-1193280742171051~5035101450`, l'App ID e' nel
 * manifest). In debug valgono quelle di prova di Google: un clic nostro su un annuncio vero mette a rischio
 * l'account.
 */
object AdConfig {
    val bannerId = unit(live = "1834223048", test = "6300978111")
    val interstitialId = unit(live = "8480035793", test = "1033173712")
    val rewardedId = unit(live = "4072364419", test = "5224354917")
    val appOpenId = unit(live = "1913104936", test = "9257395921")

    private fun unit(live: String, test: String) =
        if (BuildConfig.DEBUG) "ca-app-pub-3940256099942544/$test" else "ca-app-pub-1193280742171051/$live"

    /** In debug niente annunci e niente modulo di consenso. */
    val isConfigured = !BuildConfig.DEBUG

    /** Gli stessi limiti di `AdConfig.FrequencyCap` su iPhone. */
    object FrequencyCap {
        const val APP_OPEN_MAX_AGE_MS = 4L * 3600 * 1000
        const val APP_OPEN_RESUME_DELAY_MS = 1_200L
        const val APP_OPEN_MIN_INTERVAL_MS = 240_000L

        /** Interstitial e rewarded scadono dopo un'ora: si buttano un po' prima. */
        const val FULL_SCREEN_MAX_AGE_MS = 55L * 60 * 1000
        const val INTERSTITIAL_IDLE_DELAY_MS = 2_500L
        const val INTERSTITIAL_MIN_INTERVAL_MS = 180_000L
        const val INTERSTITIAL_DAILY_MAX = 5
        const val REMOVE_ADS_REWARD_MS = 3_600_000L
        const val REWARD_PILL_MS = 8_000L
    }
}
