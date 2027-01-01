package com.immaginet.talky.ads

import android.app.Activity
import android.content.Context
import android.util.Log
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.Lifecycle
import com.google.android.gms.ads.AdError
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.FullScreenContentCallback
import com.google.android.gms.ads.LoadAdError
import com.google.android.gms.ads.MobileAds
import com.google.android.gms.ads.appopen.AppOpenAd
import com.google.android.gms.ads.interstitial.InterstitialAd
import com.google.android.gms.ads.interstitial.InterstitialAdLoadCallback
import com.google.android.gms.ads.rewarded.RewardedAd
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.UserMessagingPlatform
import com.immaginet.talky.ads.AdConfig.FrequencyCap
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.pro.PaywallGate
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.hasSeenOnboarding
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.lang.ref.WeakReference

object AdManager {
    private const val TAG = "AdManager"

    private val requestGate = AdsRequestGate()
    private val cadence = AdCadence()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val privacyFlow = CompletableDeferred<Unit>()

    private var appContext: Context? = null
    private var consentInformationRequested = false
    private var consentInFlight = false
    /** La schermata di adesso: ruotando il telefono cambia mentre il modulo si sta ancora caricando. */
    private var screen = WeakReference<Activity>(null)
    /** Quella su cui e' aperto il modulo. */
    private var formScreen: WeakReference<Activity>? = null
    private var mobileAdsInitialized = false
    private var consentInformation: ConsentInformation? = null
    private var pendingInterstitial: Job? = null
    private var pendingAppOpen: Job? = null
    private var pillTimer: Job? = null
    private var showingFullScreen = false
    private var wentToBackground = false

    var canRequestAds by mutableStateOf(false)
        private set

    var privacyOptionsRequired by mutableStateOf(false)
        private set

    /** Vero mentre si carica il video dopo il tocco: i bottoni aspettano. */
    var rewardLoading by mutableStateOf(false)
        private set

    /** Dopo un interstitial si offre per qualche secondo il video che toglie gli annunci. */
    var rewardPillVisible by mutableStateOf(false)
        private set

    /** Vero mentre suona la radio o l'ascolto dal vivo: lo imposta chi li conosce. */
    var isListening: () -> Boolean = { false }

    /** Spento per la sessione in cui deve comparire la paywall e in quella dell'installazione. */
    var appOpenBlocked = false

    var paywallVisible = false

    /** Falso in debug, senza consenso o da Pro: le offerte "guarda un video" non si mostrano. */
    val rewardAvailable: Boolean get() = canRequestAds && !ProStore.isPro

    private val rewarded = FullScreenSlot<RewardedAd>("rewarded", FrequencyCap.FULL_SCREEN_MAX_AGE_MS) { onLoaded, onFailed ->
        val context = appContext ?: return@FullScreenSlot
        RewardedAd.load(context, AdConfig.rewardedId, AdRequest.Builder().build(), object : RewardedAdLoadCallback() {
            override fun onAdLoaded(ad: RewardedAd) = onLoaded(ad)
            override fun onAdFailedToLoad(error: LoadAdError) = onFailed(error)
        })
    }

    private val interstitial = FullScreenSlot<InterstitialAd>("interstitial", FrequencyCap.FULL_SCREEN_MAX_AGE_MS) { onLoaded, onFailed ->
        val context = appContext ?: return@FullScreenSlot
        InterstitialAd.load(context, AdConfig.interstitialId, AdRequest.Builder().build(), object : InterstitialAdLoadCallback() {
            override fun onAdLoaded(ad: InterstitialAd) = onLoaded(ad)
            override fun onAdFailedToLoad(error: LoadAdError) = onFailed(error)
        })
    }

    private val appOpen = FullScreenSlot<AppOpenAd>("app open", FrequencyCap.APP_OPEN_MAX_AGE_MS) { onLoaded, onFailed ->
        val context = appContext ?: return@FullScreenSlot
        AppOpenAd.load(context, AdConfig.appOpenId, AdRequest.Builder().build(), object : AppOpenAd.AppOpenAdLoadCallback() {
            override fun onAdLoaded(ad: AppOpenAd) = onLoaded(ad)
            override fun onAdFailedToLoad(error: LoadAdError) = onFailed(error)
        })
    }

    init {
        // Comprato Pro, gli annunci gia' caricati si buttano subito.
        scope.launch {
            ProStore.ownership.collect { if (it.isPro) dropAds() }
        }
    }

    /** Ritorna quando il consenso e' chiuso, qualunque sia l'esito. */
    suspend fun awaitPrivacyFlow() = privacyFlow.await()

    fun gatherConsentAndInitialize(activity: Activity) {
        Passes.load(activity)
        appContext = activity.applicationContext
        screen = WeakReference(activity)
        if (!hasSeenOnboarding(activity)) appOpenBlocked = true
        // `canRequestAds` resta falso: nessun modulo di consenso e nessun annuncio.
        if (!AdConfig.isConfigured || ProStore.isPro) {
            privacyFlow.complete(Unit)
            return
        }
        // Ruotato con il modulo aperto: il modulo se n'e' andato con la schermata vecchia e non rispondera' piu'.
        if (formScreen != null && !formScreen?.get().isAlive()) {
            formScreen = null
            consentInFlight = false
        }
        if (consentInFlight || mobileAdsInitialized) return
        consentInFlight = true

        val params = ConsentRequestParameters.Builder()
            .setTagForUnderAgeOfConsent(false)
            .build()

        val information = UserMessagingPlatform.getConsentInformation(activity)
        consentInformation = information
        information.requestConsentInfoUpdate(
            activity,
            params,
            {
                consentInformationRequested = true
                askConsent(activity.applicationContext, information)
            },
            { error ->
                consentInformationRequested = true
                Log.e(TAG, "Consent update error: ${error.message}")
                closeConsent(activity)
            }
        )
    }

    /**
     * Si carica e si mostra in due passi: `loadAndShowConsentFormIfRequired` apre il modulo sulla schermata di partenza
     * anche se intanto non c'e' piu', e Android chiude l'app.
     */
    private fun askConsent(context: Context, information: ConsentInformation) {
        if (information.consentStatus != ConsentInformation.ConsentStatus.REQUIRED) return closeConsent(context)
        UserMessagingPlatform.loadConsentForm(context, { form ->
            val here = screen.get()
            if (here == null || !here.isAlive()) {
                // Si riprova da capo quando Talky torna davanti.
                consentInFlight = false
            } else {
                formScreen = WeakReference(here)
                form.show(here) { error ->
                    formScreen = null
                    if (error != null) Log.e(TAG, "Consent form error: ${error.message}")
                    closeConsent(context)
                }
            }
        }, { error ->
            Log.e(TAG, "Consent form error: ${error.message}")
            closeConsent(context)
        })
    }

    fun showPrivacyOptions(activity: Activity) {
        if (!privacyOptionsRequired) return
        UserMessagingPlatform.showPrivacyOptionsForm(activity) { error ->
            if (error != null) Log.e(TAG, "Privacy options error: ${error.message}")
            closeConsent(activity)
        }
    }

    /** Da `onStart`: al rientro puo' partire l'annuncio di apertura. */
    fun onForeground(activity: Activity) {
        // Riprova il consenso se all'avvio la rete mancava.
        if (!mobileAdsInitialized && appContext != null) gatherConsentAndInitialize(activity)
        preload()
        if (wentToBackground) {
            wentToBackground = false
            showAppOpen(activity)
        }
    }

    /** Da `onStop`, non durante una rotazione. */
    fun onBackground() {
        // Anche un annuncio a schermo intero ferma l'Activity: non e' un'uscita.
        if (showingFullScreen) return
        wentToBackground = true
        pendingInterstitial?.cancel()
        pendingAppOpen?.cancel()
    }

    fun onChannelChange(activity: Activity) {
        if (cadence.channelChanged()) scheduleInterstitial(activity)
    }

    fun onRadioExit(activity: Activity) {
        if (cadence.radioLeft()) scheduleInterstitial(activity)
    }

    fun watchForNoAds(activity: Activity, source: String, onUnavailable: () -> Unit = {}) =
        watch(activity, source, "no_ads", onUnavailable) {
            Passes.grantNoAds()
            rewardPillVisible = false
        }

    fun watchForStation(activity: Activity, stationId: Int, onGranted: () -> Unit, onUnavailable: () -> Unit = {}) =
        watch(activity, "station_locked", "station_pass", onUnavailable) {
            Passes.grantStation(stationId)
            onGranted()
        }

    fun watchForLive(activity: Activity, source: String, onGranted: () -> Unit, onUnavailable: () -> Unit = {}) =
        watch(activity, source, "live_pass", onUnavailable) {
            Passes.grantLive()
            onGranted()
        }

    private fun watch(activity: Activity, source: String, reward: String, onUnavailable: () -> Unit, grant: () -> Unit) {
        if (!rewardAvailable) return onUnavailable()
        if (rewardLoading) return
        FirebaseManager.trackEvent("rewarded_cta_tapped", mapOf("source" to source))
        rewardLoading = true
        // Il tocco scavalca l'attesa dopo un no-fill: chi l'ha chiesto aspetta.
        rewarded.load(force = true) {
            rewardLoading = false
            val ad = if (activity.isInFront()) rewarded.take() else null
            if (ad == null) {
                onUnavailable()
                return@load
            }
            ad.fullScreenContentCallback = fullScreenCallback { preload() }
            showingFullScreen = true
            ad.show(activity) {
                FirebaseManager.trackEvent("rewarded_reward_earned", mapOf("source" to source, "reward" to reward))
                grant()
            }
        }
    }

    private fun closeConsent(context: Context) {
        consentInFlight = false
        privacyOptionsRequired = consentInformation?.privacyOptionsRequirementStatus ==
            ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED
        canRequestAds = consentInformation?.canRequestAds() == true
        privacyFlow.complete(Unit)
        if (!canRequestAds) {
            dropAds()
            return
        }
        if (requestGate.tryOpen(consentInformationRequested, canRequestAds)) {
            // Aspetta Google Play Services: sul filo principale, con Play Services lento, Android chiude Talky.
            scope.launch(Dispatchers.IO) {
                MobileAds.initialize(context.applicationContext) { adsReady() }
            }
        } else {
            preload()
        }
    }

    private fun adsReady() = scope.launch {
        mobileAdsInitialized = true
        preload()
        // Avvio a freddo: l'annuncio di apertura, se arriva e il momento lo permette.
        if (!appOpenBlocked && !ProStore.isPro && !Passes.adsRemoved) {
            appOpen.load { screen.get()?.let(::showAppOpen) }
        }
    }

    private fun moment() = Moment(
        isPro = ProStore.isPro,
        adsRemoved = Passes.adsRemoved,
        listening = isListening(),
        talking = PaywallGate.talking,
        paywallVisible = paywallVisible
    )

    private fun preload() {
        if (!mobileAdsInitialized || !rewardAvailable) return
        rewarded.load()
        if (!Passes.adsRemoved && cadence.interstitialLeftToday()) interstitial.load()
    }

    private fun scheduleInterstitial(activity: Activity) {
        if (!mobileAdsInitialized) return
        preload()
        pendingInterstitial?.cancel()
        pendingInterstitial = scope.launch {
            delay(FrequencyCap.INTERSTITIAL_IDLE_DELAY_MS)
            if (!canRequestAds || !moment().allowsInterstitial || !cadence.interstitialDue() || !activity.isInFront()) {
                return@launch
            }
            val ad = interstitial.take() ?: return@launch
            ad.fullScreenContentCallback = fullScreenCallback {
                offerRewardPill()
                preload()
            }
            cadence.interstitialShown()
            showingFullScreen = true
            ad.show(activity)
        }
    }

    private fun showAppOpen(activity: Activity) {
        if (!mobileAdsInitialized || !canRequestAds || appOpenBlocked || showingFullScreen) return
        if (!moment().allowsAppOpen || !cadence.appOpenDue() || pendingAppOpen?.isActive == true) return
        pendingAppOpen = scope.launch {
            delay(FrequencyCap.APP_OPEN_RESUME_DELAY_MS)
            // Nel frattempo la paywall puo' essersi aperta.
            if (!moment().allowsAppOpen || showingFullScreen || !activity.isInFront()) return@launch
            val ad = appOpen.take()
            if (ad == null) {
                appOpen.load()
                return@launch
            }
            ad.fullScreenContentCallback = fullScreenCallback { appOpen.load() }
            cadence.appOpenShown()
            showingFullScreen = true
            ad.show(activity)
        }
    }

    private fun fullScreenCallback(onClosed: () -> Unit) = object : FullScreenContentCallback() {
        override fun onAdDismissedFullScreenContent() {
            showingFullScreen = false
            onClosed()
        }

        override fun onAdFailedToShowFullScreenContent(error: AdError) {
            Log.w(TAG, "Show failed: ${error.message}")
            showingFullScreen = false
        }
    }

    private fun offerRewardPill() {
        if (!rewardAvailable || Passes.adsRemoved) return
        rewardPillVisible = true
        pillTimer?.cancel()
        pillTimer = scope.launch {
            delay(FrequencyCap.REWARD_PILL_MS)
            while (rewardLoading) delay(500)
            rewardPillVisible = false
        }
    }

    private fun dropAds() {
        pendingInterstitial?.cancel()
        pendingAppOpen?.cancel()
        interstitial.discard()
        appOpen.discard()
        rewarded.discard()
        rewardPillVisible = false
    }

    private fun Activity?.isAlive(): Boolean = this != null && !isFinishing && !isDestroyed

    private fun Activity.isInFront(): Boolean =
        isAlive() &&
            (this as? ComponentActivity)?.lifecycle?.currentState?.isAtLeast(Lifecycle.State.RESUMED) != false
}
