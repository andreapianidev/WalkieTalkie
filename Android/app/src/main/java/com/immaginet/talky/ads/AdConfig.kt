package com.immaginet.talky.ads

import com.immaginet.talky.BuildConfig

/**
 * Configurazione AdMob.
 *
 * Strategia (allineata alla controparte iOS):
 *  - Build DEBUG  → sempre ID di test ufficiali Google (nessun rischio di strike policy).
 *  - Build RELEASE → ID LIVE, MA solo se sono stati inseriti ID reali. Finché i `LIVE_*`
 *    restano placeholder (`0000…`) si continua a usare gli ID di test: in questo modo
 *    l'APK pubblicato come release sorgente/sideload su GitHub è conforme alle policy
 *    AdMob (gli annunci live vanno richiesti solo dall'app pubblicata sullo store).
 *
 * Per andare in produzione su Play Store: sostituire i valori `LIVE_*` con gli ID reali
 * dell'account AdMob e l'App ID di test nel manifest con quello reale.
 */
object AdConfig {
    const val TEST_APP_ID = "ca-app-pub-3940256099942544~3347511713"
    const val LIVE_APP_ID = "ca-app-pub-0000000000000000~0000000000"

    const val TEST_BANNER = "ca-app-pub-3940256099942544/6300978111"
    const val LIVE_BANNER = "ca-app-pub-0000000000000000/0000000001"

    const val TEST_INTERSTITIAL = "ca-app-pub-3940256099942544/1033173712"
    const val LIVE_INTERSTITIAL = "ca-app-pub-0000000000000000/0000000002"

    const val TEST_REWARDED = "ca-app-pub-3940256099942544/5224354917"
    const val LIVE_REWARDED = "ca-app-pub-0000000000000000/0000000003"

    const val TEST_APP_OPEN = "ca-app-pub-3940256099942544/9257395921"
    const val LIVE_APP_OPEN = "ca-app-pub-0000000000000000/0000000004"

    /** `true` se l'ID live è ancora un placeholder non configurato. */
    private fun isPlaceholder(id: String) = id.contains("0000000000000000")

    /** Sceglie l'ID live solo in release e solo se realmente configurato, altrimenti test. */
    private fun resolve(live: String, test: String): String =
        if (!BuildConfig.DEBUG && !isPlaceholder(live)) live else test

    val bannerId: String get() = resolve(LIVE_BANNER, TEST_BANNER)
    val interstitialId: String get() = resolve(LIVE_INTERSTITIAL, TEST_INTERSTITIAL)
    val rewardedId: String get() = resolve(LIVE_REWARDED, TEST_REWARDED)
    val appOpenId: String get() = resolve(LIVE_APP_OPEN, TEST_APP_OPEN)

    /**
     * `true` solo quando esistono ID AdMob veri, cioè quando l'app può davvero
     * guadagnare qualcosa mostrando un annuncio.
     *
     * Finché è `false` l'app non mostra pubblicità e non inizializza nemmeno
     * l'SDK. Non è una questione di ricavi mancati — con i soli ID di test non
     * ce n'erano — ma di cosa vedeva l'utente: un banner Google con scritto
     * "Test Ad" fisso in fondo alla schermata principale, e prima ancora un
     * modulo di consenso GDPR che chiedeva il permesso di profilarlo per
     * annunci che non esistono. Chi scarica l'APK da GitHub adesso non vede
     * né l'uno né l'altro.
     *
     * Per riaccendere tutto: sostituire i `LIVE_*` con gli ID reali e l'App ID
     * di test nel manifest con quello vero. Non serve toccare altro.
     */
    val isConfigured: Boolean
        get() = !BuildConfig.DEBUG &&
            listOf(LIVE_APP_ID, LIVE_BANNER, LIVE_INTERSTITIAL, LIVE_REWARDED, LIVE_APP_OPEN).none(::isPlaceholder)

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
