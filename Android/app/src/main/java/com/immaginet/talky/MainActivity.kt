package com.immaginet.talky

import android.Manifest
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.ServiceConnection
import android.content.pm.PackageManager
import android.os.Bundle
import android.os.IBinder
import androidx.activity.ComponentActivity
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.SideEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import com.google.firebase.FirebaseApp
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.ads.Passes
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.live.LiveRadio
import com.immaginet.talky.pro.PaywallGate
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.review.ReviewPrompt
import com.immaginet.talky.service.TalkyForegroundService
import com.immaginet.talky.settings.TalkySettings
import com.immaginet.talky.ui.OnboardingScreen
import com.immaginet.talky.ui.TalkyHome
import com.immaginet.talky.ui.hasSeenOnboarding
import com.immaginet.talky.ui.theme.LocalPalette
import com.immaginet.talky.ui.theme.TalkyTheme
import com.immaginet.talky.ui.theme.ThemeBackground
import com.immaginet.talky.ui.theme.WalkieTalkieAndroidTheme

private const val PENDING_LINK = "pending_link"

class MainActivity : ComponentActivity() {
    private var talkyService by mutableStateOf<TalkyForegroundService?>(null)
    private var bindingActive = false
    /** Collegamento talky:// ancora da aprire: aspetta la fine dell'onboarding e il servizio. */
    private var link by mutableStateOf<String?>(null)

    private val serviceConnection = object : ServiceConnection {
        override fun onServiceConnected(name: ComponentName?, binder: IBinder?) {
            talkyService = (binder as? TalkyForegroundService.LocalBinder)?.service?.also {
                it.rooms.resumeFromBackground()
            }
        }

        override fun onServiceDisconnected(name: ComponentName?) {
            talkyService = null
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Prima del consenso: Google legge la finestra da un altro thread, e se non c'e' ancora la costruisce insieme a noi.
        enableEdgeToEdge()
        FirebaseManager.init(FirebaseApp.getInstance())
        // Prima degli annunci: chi ha gia' Pro non deve vedere il modulo di consenso.
        ProStore.start(applicationContext)
        AdManager.gatherConsentAndInitialize(this)
        Passes.load(applicationContext)
        LiveRadio.hasLivePass = { Passes.isLiveActive }
        LiveRadio.offerPass = { activity, granted -> AdManager.watchForLive(activity, "live", granted) }
        // Riaperta dalle app recenti porta ancora il vecchio invito: non si rientra nella stanza.
        val fromRecents = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        link = if (savedInstanceState != null) savedInstanceState.getString(PENDING_LINK)
        else intent.dataString.takeUnless { fromRecents }
        TalkyForegroundService.startIfAllowed(this)
        val settings = TalkySettings(this)
        setContent { TalkyRoot(talkyService, settings) }
    }

    /** Ricreata prima che il servizio risponda, la schermata perdeva l'invito e la stanza non si apriva. */
    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putString(PENDING_LINK, link)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        intent.dataString?.let { link = it }
    }

    override fun onStart() {
        super.onStart()
        ProStore.refresh()
        AdManager.onForeground(this)
        LiveRadio.onSolidListen = { ReviewPrompt.recordRadioListen(this) }
        if (!bindingActive) {
            bindingActive = bindService(
                TalkyForegroundService.intent(applicationContext),
                serviceConnection,
                Context.BIND_AUTO_CREATE
            )
        }
    }

    override fun onStop() {
        LiveRadio.onSolidListen = {}
        talkyService?.stopTransmitting()
        talkyService?.rooms?.stopTalking()
        if (!isChangingConfigurations) {
            AdManager.onBackground()
            talkyService?.rooms?.suspendForBackground()
        }
        if (bindingActive) {
            unbindService(serviceConnection)
            bindingActive = false
        }
        talkyService = null
        super.onStop()
    }

    @Composable
    private fun TalkyRoot(service: TalkyForegroundService?, settings: TalkySettings) {
        val ownership by ProStore.ownership.collectAsState()
        val theme = TalkyTheme.resolve(settings.theme, ownership)
        LaunchedEffect(theme) { if (theme != settings.theme) settings.chooseTheme(theme) }

        WalkieTalkieAndroidTheme(palette = theme.colors(settings.darkMode), font = theme.font) {
            val light = LocalPalette.current.background.luminance() > 0.3f
            val view = LocalView.current
            SideEffect {
                WindowCompat.getInsetsController(window, view).apply {
                    isAppearanceLightStatusBars = light
                    isAppearanceLightNavigationBars = light
                }
            }
            Box(Modifier.fillMaxSize()) {
                ThemeBackground(theme)
                Content(service, settings)
            }
        }
    }

    @Composable
    private fun Content(service: TalkyForegroundService?, settings: TalkySettings) {
        val context = LocalContext.current
        // L'onboarding precede i prompt di sistema: spiega a cosa serve il
        // microfono prima che Android lo chieda.
        var onboardingDone by rememberSaveable { mutableStateOf(hasSeenOnboarding(context)) }
        if (!onboardingDone) {
            Box(Modifier.safeDrawingPadding()) {
                OnboardingScreen(settings, onFinish = { onboardingDone = true })
            }
            return
        }

        val permissions = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
            service?.configurePermissions(granted(Manifest.permission.RECORD_AUDIO), mayFindNearby())
        }
        var asked by rememberSaveable { mutableStateOf(false) }
        LaunchedEffect(Unit) {
            if (!asked && walkiePermissions.any { !granted(it) }) {
                asked = true
                permissions.launch(walkiePermissions)
            }
        }
        LaunchedEffect(service) {
            service?.configurePermissions(granted(Manifest.permission.RECORD_AUDIO), mayFindNearby())
        }
        LaunchedEffect(service?.isStopped) {
            if (service?.isStopped == true) finish()
        }

        if (service == null || service.isStopped) {
            Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text(stringResource(R.string.app_starting), color = LocalPalette.current.text)
            }
            return
        }
        LaunchedEffect(Unit) { PaywallGate.registerSession() }
        TalkyHome(service, settings, link, onLinkOpened = { link = null })
    }

    private fun granted(permission: String): Boolean =
        ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED
}

internal enum class AppMode { WALKIE, RADIO }

internal fun initialAppMode(savedMode: AppMode?, radioIsPlaying: Boolean): AppMode =
    savedMode ?: if (radioIsPlaying) AppMode.RADIO else AppMode.WALKIE
