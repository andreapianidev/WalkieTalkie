package com.immaginet.talky.ui

import android.Manifest
import android.content.pm.PackageManager
import android.os.SystemClock
import android.view.HapticFeedbackConstants
import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.activity.compose.PredictiveBackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.immaginet.talky.AppMode
import com.immaginet.talky.BuildConfig
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdBanner
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.initialAppMode
import com.immaginet.talky.net.TransmissionStartResult
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.radio.RadioManager
import com.immaginet.talky.radio.RadioStation
import com.immaginet.talky.review.ReviewPrompt
import com.immaginet.talky.service.TalkyForegroundService
import com.immaginet.talky.settings.SettingsScreen
import com.immaginet.talky.settings.StartPath
import com.immaginet.talky.settings.TalkySettings
import com.immaginet.talky.settings.WhatsNew
import com.immaginet.talky.ui.theme.LocalPalette
import com.immaginet.talky.ui.theme.ThemeSound
import com.immaginet.talky.ui.theme.ThemeSounds
import kotlinx.coroutines.delay
import java.util.concurrent.CancellationException

private enum class Tab(@param:StringRes val title: Int, @param:DrawableRes val icon: Int) {
    TALK(R.string.ios_talk, R.drawable.ic_ui_talk),
    EXPLORE(R.string.ios_explore, R.drawable.ic_ui_search),
    CONNECTIONS(R.string.ios_connections, R.drawable.ic_ui_antenna),
    SETTINGS(R.string.ios_settings_tab, R.drawable.ic_ui_settings)
}

// Il walkie spento resta spento anche se l'attivita' viene ricreata, finche' vive il processo.
private var walkieSwitchedOff by mutableStateOf(false)

private const val AD_CLOCK_MS = 30_000L

/** La struttura dell'app come su iPhone: quattro sezioni e le schermate che ci si aprono sopra. */
@Composable
fun TalkyHome(service: TalkyForegroundService, settings: TalkySettings) {
    val context = LocalContext.current
    val view = LocalView.current
    val activity = LocalActivity.current
    val ownership by ProStore.ownership.collectAsState()

    val walkie = service.walkieManager
    val radio = service.radioStatus
    val transmitting = service.isTransmitting
    val receiving = walkie.remoteAudioActive
    val peers = walkie.discoveredPeers
    val poweredOn = !walkieSwitchedOff

    val cameAlone = rememberSaveable { settings.startPath == StartPath.SOLO }
    var tab by rememberSaveable { mutableStateOf(Tab.TALK) }
    var screen by rememberSaveable { mutableStateOf<Screen?>(null) }
    var band by rememberSaveable {
        mutableStateOf(if (cameAlone) WalkieBand.CB else WalkieBand.LOCAL)
    }
    var mode by rememberSaveable {
        mutableStateOf(
            initialAppMode(settings.radioMode?.let { if (it) AppMode.RADIO else AppMode.WALKIE }, radio.isPlaying)
        )
    }
    var micBlocked by rememberSaveable { mutableStateOf(false) }

    val playing = RadioManager.stations.firstOrNull { it.name == radio.stationName }
    val station = playing ?: RadioManager.stations.firstOrNull { it.id == settings.lastStationId }

    val permissions = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { results ->
        val microphone = results[Manifest.permission.RECORD_AUDIO]
            ?: context.isGranted(Manifest.permission.RECORD_AUDIO)
        service.configurePermissions(microphone, context.isGranted(Manifest.permission.NEARBY_WIFI_DEVICES))
        // Dopo due rifiuti Android non chiede piu' niente: resta solo la strada delle Impostazioni.
        micBlocked = !microphone && activity != null &&
            !ActivityCompat.shouldShowRequestPermissionRationale(activity, Manifest.permission.RECORD_AUDIO)
    }
    val notifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }

    // Le notifiche si chiedono dopo il primo uso riuscito, quando si capisce a cosa servono.
    fun askNotificationsOnce() {
        if (settings.notificationsAsked || context.isGranted(Manifest.permission.POST_NOTIFICATIONS)) return
        settings.notificationsAsked = true
        notifications.launch(Manifest.permission.POST_NOTIFICATIONS)
    }

    fun switchMode(target: AppMode) {
        if (target == mode) return
        view.haptic(settings.haptics)
        mode = target
        settings.radioMode = target == AppMode.RADIO
        if (target == AppMode.RADIO) {
            service.stopTransmitting()
            RadioManager.stations.firstOrNull { it.id == settings.lastStationId }?.let(service::playStation)
        } else {
            service.stopRadio()
        }
    }

    fun play(chosen: RadioStation) {
        view.haptic(settings.haptics)
        settings.lastStationId = chosen.id
        FirebaseManager.once(context, "first_radio_play", mapOf("country" to chosen.country))
        FirebaseManager.trackEvent("radio_usage", mapOf("station" to chosen.name))
        service.playStation(chosen)
    }

    fun setPower(on: Boolean) {
        walkieSwitchedOff = !on
        if (on) {
            service.restartWalkie()
        } else {
            service.stopRadio()
            walkie.suspendNetwork()
        }
    }

    var pressedAt by remember { mutableLongStateOf(0L) }
    val actions = WalkieActions(
        selectBand = {
            view.haptic(settings.haptics)
            service.stopTransmitting()
            if (it != band) FirebaseManager.trackEvent("frequency_change", mapOf("frequency" to "band_${it.id}"))
            band = it
        },
        stepChannel = { delta ->
            view.haptic(settings.haptics)
            ThemeSounds.play(context, settings.theme, ThemeSound.CHANNEL_CHANGE)
            FirebaseManager.once(
                context, "first_channel_change",
                mapOf("direction" to if (delta > 0) "next" else "prev", "band" to band.id)
            )
            service.setChannel(neighbourChannel(walkie.currentChannel, delta))
        },
        home = {
            view.haptic(settings.haptics)
            service.setChannel(WalkieChannels.first())
        },
        power = {
            view.haptic(settings.haptics)
            setPower(!poweredOn)
        },
        press = press@{
            if (!poweredOn) return@press
            when (service.startTransmitting()) {
                TransmissionStartResult.Started -> {
                    pressedAt = SystemClock.elapsedRealtime()
                    view.haptic(settings.haptics, HapticFeedbackConstants.CONFIRM)
                    ThemeSounds.play(context, settings.theme, ThemeSound.TRANSMIT_START)
                    settings.dismissCoach()
                    FirebaseManager.once(context, "first_ptt_press")
                }
                TransmissionStartResult.PermissionDenied -> permissions.launch(
                    arrayOf(Manifest.permission.RECORD_AUDIO, Manifest.permission.NEARBY_WIFI_DEVICES)
                )
                else -> view.haptic(settings.haptics, HapticFeedbackConstants.REJECT)
            }
        },
        release = release@{
            if (pressedAt == 0L) return@release
            // Conta solo se dall'altra parte c'era qualcuno: premere nel vuoto
            // non dice che Talky funziona.
            val heard = walkie.isConnected
            service.stopTransmitting()
            view.haptic(settings.haptics, HapticFeedbackConstants.GESTURE_END)
            val seconds = ((SystemClock.elapsedRealtime() - pressedAt) / 1000).toInt()
            pressedAt = 0L
            FirebaseManager.trackEvent("walkie_talkie_usage", mapOf("duration_seconds" to seconds))
            if (heard) {
                FirebaseManager.once(context, "first_transmission_success", mapOf("peer_count" to peers.size))
                if (activity != null) ReviewPrompt.recordTransmission(activity)
                askNotificationsOnce()
            }
        },
        privateChannels = { screen = Screen.PrivateChannels }
    )

    // Spento dall'utente: un servizio ripartito da capo non deve riaccendere la rete.
    LaunchedEffect(service) { if (walkieSwitchedOff) walkie.suspendNetwork() }
    LaunchedEffect(Unit) {
        settings.startPath = null
        if (WhatsNew.isPending(BuildConfig.VERSION_NAME, settings.seenNotesVersion)) screen = Screen.WhatsNew
    }
    LaunchedEffect(receiving) {
        if (receiving) {
            view.haptic(settings.haptics)
            ThemeSounds.play(context, settings.theme, ThemeSound.RECEPTION_START)
            FirebaseManager.once(context, "first_reception")
        }
    }
    LaunchedEffect(peers.isNotEmpty()) {
        if (peers.isNotEmpty()) {
            val transport = mapOf("transport" to "talky1")
            FirebaseManager.once(context, "first_peer_found", transport)
            FirebaseManager.once(context, "first_connection_established", transport)
            FirebaseManager.trackEvent("device_connection")
        }
    }
    // Un ascolto conta per la recensione se la stessa stazione suona di fila
    // per ReviewPrompt.RADIO_LISTEN_MS: cambio stazione o stop azzerano.
    LaunchedEffect(radio.isPlaying, radio.stationName) {
        // Anche le stazioni scelte dall'elenco diventano quella che riparte.
        playing?.let { settings.lastStationId = it.id }
        if (radio.isPlaying && activity != null) {
            delay(ReviewPrompt.RADIO_LISTEN_MS)
            ReviewPrompt.recordRadioListen(activity)
            askNotificationsOnce()
        }
    }

    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(settings.adFreeUntil) {
        do {
            now = System.currentTimeMillis()
            delay(AD_CLOCK_MS)
        } while (TalkySettings.adFreeMinutes(settings.adFreeUntil, now) > 0)
    }
    val showAds = !ownership.isPro && TalkySettings.adFreeMinutes(settings.adFreeUntil, now) == 0
    val footer: @Composable () -> Unit = { if (showAds) AdBanner() }

    val host: @Composable (Screen) -> Unit = { target ->
        ScreenHost(
            screen = target,
            settings = settings,
            onClose = {
                if (target == Screen.WhatsNew) settings.seenNotesVersion = WhatsNew.NOTES_VERSION
                screen = null
            },
            onOpen = { screen = it },
            onTryPoc = {
                settings.seenNotesVersion = WhatsNew.NOTES_VERSION
                screen = null
                tab = Tab.TALK
                switchMode(AppMode.WALKIE)
                band = WalkieBand.POC
            }
        )
    }

    var backProgress by remember { mutableFloatStateOf(0f) }
    BackHandler(enabled = tab != Tab.TALK) { tab = Tab.TALK }
    PredictiveBackHandler(enabled = screen != null) { progress ->
        try {
            progress.collect { backProgress = it.progress }
            if (screen == Screen.WhatsNew) settings.seenNotesVersion = WhatsNew.NOTES_VERSION
            screen = null
        } catch (cancelled: CancellationException) {
            throw cancelled
        } finally {
            backProgress = 0f
        }
    }

    val header: @Composable () -> Unit = { ModeHeader(mode, ::switchMode) }

    Box(Modifier.fillMaxSize().safeDrawingPadding()) {
        // Con una schermata aperta sopra, TalkBack non deve leggere quello che sta sotto.
        Column(Modifier.fillMaxSize().then(if (screen != null) Modifier.clearAndSetSemantics {} else Modifier)) {
            Box(Modifier.weight(1f)) {
                when (tab) {
                    Tab.TALK -> if (mode == AppMode.WALKIE) {
                        WalkieScreen(
                            header = header,
                            band = band,
                            state = WalkieState(
                                channel = walkie.currentChannel,
                                connected = poweredOn && walkie.isConnected,
                                transmitting = transmitting,
                                receiving = receiving,
                                poweredOn = poweredOn,
                                status = walkie.status,
                                error = walkie.transmissionError,
                                peers = peers,
                                // MONTARE: nome di chi parla (CrossPlatformWalkieManager.talker)
                                talker = null
                            ),
                            actions = actions,
                            liveBand = {
                                host(if (band == WalkieBand.POC) Screen.Poc else Screen.LiveBand(band.id))
                            },
                            footer = footer
                        )
                    } else {
                        RadioScreen(
                            header = header,
                            station = station,
                            status = radio,
                            onPlay = ::play,
                            onStop = service::stopRadio,
                            onOpen = { screen = it },
                            dial = { host(Screen.RadioDial) },
                            footer = footer
                        )
                    }
                    Tab.EXPLORE -> ExploreScreen(
                        peers = peers,
                        searching = poweredOn && service.permissionPolicy.canReceive,
                        onSearchAgain = { setPower(true) },
                        onInvite = { screen = Screen.Invite("explore") },
                        pairingHelp = { host(Screen.PairingHelp) }
                    )
                    Tab.CONNECTIONS -> ConnectionsScreen(
                        peers = peers,
                        searching = poweredOn && service.permissionPolicy.canReceive,
                        events = walkie.events,
                        onRestart = { setPower(true) }
                    )
                    Tab.SETTINGS -> SettingsScreen(settings, ownership, onOpen = { screen = it })
                }
                val coach = tab == Tab.TALK && mode == AppMode.WALKIE && band == WalkieBand.LOCAL && !settings.seenCoach
                if (coach && poweredOn) {
                    FirstRunCoach(
                        connected = peers.isNotEmpty(),
                        onExplore = { tab = Tab.EXPLORE },
                        onDismiss = {
                            settings.dismissCoach()
                            FirebaseManager.trackEvent("first_run_coach_dismissed")
                        },
                        modifier = Modifier.align(Alignment.TopCenter)
                    )
                }
            }
            TabBar(tab) {
                view.haptic(settings.haptics)
                tab = it
            }
        }

        if (!settings.seenModeHint && !cameAlone && screen == null &&
            tab == Tab.TALK && mode == AppMode.WALKIE
        ) {
            ModeSwitchHint(
                onTryRadio = if (peers.isEmpty()) {
                    {
                        settings.dismissModeHint()
                        switchMode(AppMode.RADIO)
                        if (settings.lastStationId < 0) RadioManager.stations.firstOrNull()?.let(::play)
                    }
                } else {
                    null
                },
                onDismiss = settings::dismissModeHint
            )
        }
    }

    screen?.let { open ->
        Box(
            Modifier
                .fillMaxSize()
                .graphicsLayer {
                    scaleX = 1f - backProgress * 0.08f
                    scaleY = 1f - backProgress * 0.08f
                }
                .background(LocalPalette.current.background)
                // Ferma i tocchi: sotto c'e' il tasto per parlare.
                .pointerInput(Unit) { detectTapGestures { } }
                .safeDrawingPadding()
        ) { host(open) }
    }

    if (micBlocked) {
        AlertDialog(
            onDismissRequest = { micBlocked = false },
            title = { Text(stringResource(R.string.ios_microphone_permission_required)) },
            text = { Text(stringResource(R.string.ios_microphone_permission_message)) },
            confirmButton = {
                TextButton(onClick = {
                    micBlocked = false
                    context.openAppSettings()
                }) { Text(stringResource(R.string.ios_pairing_open_settings)) }
            },
            dismissButton = {
                TextButton(onClick = { micBlocked = false }) { Text(stringResource(R.string.ios_cancel)) }
            }
        )
    }
}

private fun android.content.Context.isGranted(permission: String): Boolean =
    ContextCompat.checkSelfPermission(this, permission) == PackageManager.PERMISSION_GRANTED

/** Walkie o radio del mondo, e la campanella delle notifiche. */
@Composable
private fun ModeHeader(mode: AppMode, onSelect: (AppMode) -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    var notificationsOn by remember { mutableStateOf(true) }
    LifecycleResumeEffect(Unit) {
        notificationsOn = NotificationManagerCompat.from(context).areNotificationsEnabled()
        onPauseOrDispose { }
    }
    Row(
        Modifier.fillMaxWidth().padding(top = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Row(Modifier.weight(1f).clip(RoundedCornerShape(50)).background(palette.instrument).padding(4.dp)) {
            AppMode.entries.forEach { entry ->
                val on = entry == mode
                val content = if (on) palette.instrument else palette.onInstrument
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 40.dp)
                        .clip(RoundedCornerShape(50))
                        .background(if (on) palette.lcd else palette.instrument)
                        .selectable(selected = on, role = Role.Tab) { onSelect(entry) }
                        .padding(horizontal = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.Center
                ) {
                    val icon = if (entry == AppMode.WALKIE) R.drawable.ic_ui_antenna else R.drawable.ic_ui_play
                    Icon(painterResource(icon), null, tint = content, modifier = Modifier.size(18.dp))
                    FitText(
                        stringResource(if (entry == AppMode.WALKIE) R.string.ios_walkie_talkie else R.string.mode_radio),
                        content,
                        modifier = Modifier.padding(start = 6.dp)
                    )
                }
            }
        }
        RoundKey(
            if (notificationsOn) R.drawable.ic_ui_bell else R.drawable.ic_ui_bell_off,
            stringResource(R.string.ios_notifications),
            { context.openNotificationSettings() },
            size = 44.dp
        )
    }
}

@Composable
private fun TabBar(selected: Tab, onSelect: (Tab) -> Unit) {
    val palette = LocalPalette.current
    Box(Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
        Row(
            Modifier
                .widthIn(max = 640.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(25.dp))
                .background(palette.instrument)
                .padding(vertical = 4.dp)
        ) {
            Tab.entries.forEach { tab ->
                val color = if (tab == selected) palette.lcd else palette.onInstrument.copy(alpha = 0.7f)
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .selectable(selected = tab == selected, role = Role.Tab) { onSelect(tab) }
                        .padding(vertical = 8.dp, horizontal = 2.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(painterResource(tab.icon), null, tint = color, modifier = Modifier.size(22.dp))
                    FitText(stringResource(tab.title), color, maxSize = 12)
                }
            }
        }
    }
}
