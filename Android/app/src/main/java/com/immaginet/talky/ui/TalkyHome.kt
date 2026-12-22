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
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.ads.RewardPill
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.initialAppMode
import com.immaginet.talky.live.LiveBand
import com.immaginet.talky.live.rooms.TalkyRoom
import com.immaginet.talky.net.TransmissionStartResult
import com.immaginet.talky.pro.LeavingProPrompt
import com.immaginet.talky.pro.PaywallGate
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
import com.immaginet.talky.widget.TalkyLink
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

/** La struttura dell'app come su iPhone: quattro sezioni e le schermate che ci si aprono sopra. */
@Composable
fun TalkyHome(
    service: TalkyForegroundService,
    settings: TalkySettings,
    link: String?,
    onLinkOpened: () -> Unit
) {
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
    // Le schermate aperte una sull'altra: chiusa la paywall si torna a quella che l'ha chiesta.
    var open by rememberSaveable { mutableStateOf<List<Screen>>(ArrayList()) }
    fun show(next: Screen) {
        if (open.lastOrNull() != next) open = ArrayList(open + next)
    }
    fun closeTop() {
        if (open.lastOrNull() == Screen.WhatsNew) settings.seenNotesVersion = WhatsNew.NOTES_VERSION
        open = ArrayList(open.dropLast(1))
    }
    var band by rememberSaveable {
        mutableStateOf(WalkieBand.LOCAL)
    }
    var mode by rememberSaveable {
        mutableStateOf(
            initialAppMode(settings.radioMode?.let { if (it) AppMode.RADIO else AppMode.WALKIE }, radio.isPlaying)
        )
    }
    var micBlocked by rememberSaveable { mutableStateOf(false) }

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

    fun play(chosen: RadioStation) {
        view.haptic(settings.haptics)
        FirebaseManager.once(context, "first_radio_play", mapOf("country" to chosen.country))
        FirebaseManager.trackEvent("radio_usage", mapOf("station" to chosen.name))
        service.playStation(chosen)
    }

    fun switchMode(target: AppMode) {
        if (target == mode) return
        view.haptic(settings.haptics)
        mode = target
        settings.radioMode = target == AppMode.RADIO
        if (target == AppMode.RADIO) {
            service.stopTransmitting()
            service.stopLive()
            val library = service.radioManager.library
            if (library.hasListened) library.resumeStation(ProStore.isPro)?.let(::play) else service.radioManager.playFirst()
        } else {
            service.stopRadio()
            activity?.let(AdManager::onRadioExit)
        }
    }

    fun selectBand(target: WalkieBand) {
        service.stopTransmitting()
        if (target != band) FirebaseManager.trackEvent("frequency_change", mapOf("frequency" to "band_${target.id}"))
        band = target
        if (target == WalkieBand.LOCAL) service.stopLive()
    }

    /** Dentro il walkie, sulla banda chiesta, senza niente aperto sopra. */
    fun goTo(target: WalkieBand) {
        open = ArrayList()
        tab = Tab.TALK
        switchMode(AppMode.WALKIE)
        selectBand(target)
    }

    fun setPower(on: Boolean) {
        walkieSwitchedOff = !on
        if (on) {
            service.restartWalkie()
        } else {
            service.stopRadio()
            service.stopLive()
            walkie.suspendNetwork()
        }
    }

    var pressedAt by remember { mutableLongStateOf(0L) }
    val actions = WalkieActions(
        selectBand = {
            view.haptic(settings.haptics)
            selectBand(it)
        },
        stepChannel = { delta ->
            view.haptic(settings.haptics)
            ThemeSounds.play(context, settings.theme, ThemeSound.CHANNEL_CHANGE)
            FirebaseManager.once(
                context, "first_channel_change",
                mapOf("direction" to if (delta > 0) "next" else "prev", "band" to band.id)
            )
            service.setChannel(neighbourChannel(walkie.currentChannel, delta))
            activity?.let(AdManager::onChannelChange)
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
                PaywallGate.registerTransmission(walkie.connectedCount)
            }
        },
        privateChannels = { show(Screen.PrivateChannels) }
    )

    // Spento dall'utente: un servizio ripartito da capo non deve riaccendere la rete.
    LaunchedEffect(service) { if (walkieSwitchedOff) walkie.suspendNetwork() }
    LaunchedEffect(Unit) {
        // "Sono da solo": una radio del suo Paese. La CB tace finche' nessuno parla.
        if (settings.startPath == StartPath.SOLO) switchMode(AppMode.RADIO)
        settings.startPath = null
        if (WhatsNew.isPending(BuildConfig.VERSION_NAME, settings.seenNotesVersion)) show(Screen.WhatsNew)
        PaywallGate.requests.collect { show(Screen.Paywall(it)) }
    }
    LaunchedEffect(transmitting, receiving) { PaywallGate.talking = transmitting || receiving }
    LaunchedEffect(link) {
        if (link == null) return@LaunchedEffect
        onLinkOpened()
        val room = TalkyRoom.fromLink(link)
        if (room != null) {
            goTo(WalkieBand.POC)
            service.rooms.joinRoom(room)
            return@LaunchedEffect
        }
        when (val target = TalkyLink.parse(link)) {
            TalkyLink.Walkie -> goTo(WalkieBand.LOCAL)
            TalkyLink.Radio -> {
                open = ArrayList()
                tab = Tab.TALK
                switchMode(AppMode.RADIO)
            }
            TalkyLink.Paywall -> PaywallGate.ask("widget")
            is TalkyLink.Live -> {
                goTo(if (target.cb) WalkieBand.CB else WalkieBand.HF)
                service.live.start(if (target.cb) LiveBand.CB else LiveBand.HF)
                target.hz?.takeIf { target.cb }?.let(service.live::tuneCB)
                target.channelId?.let(service.live::selectHF)
            }
            null -> Unit
        }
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
        if (radio.isPlaying && activity != null) {
            delay(ReviewPrompt.RADIO_LISTEN_MS)
            ReviewPrompt.recordRadioListen(activity)
            askNotificationsOnce()
        }
    }

    val footer: @Composable () -> Unit = { AdBanner() }

    val home = HomeActions(
        openRooms = { show(Screen.Rooms) },
        listenCB = { goTo(WalkieBand.CB) },
        tryPoc = {
            settings.seenNotesVersion = WhatsNew.NOTES_VERSION
            goTo(WalkieBand.POC)
        },
        play = ::play
    )
    val host: @Composable (Screen) -> Unit = { target ->
        ScreenHost(target, service, settings, home, onClose = ::closeTop, onOpen = ::show)
    }

    var backProgress by remember { mutableFloatStateOf(0f) }
    BackHandler(enabled = tab != Tab.TALK) { tab = Tab.TALK }
    PredictiveBackHandler(enabled = open.isNotEmpty()) { progress ->
        try {
            progress.collect { backProgress = it.progress }
            closeTop()
        } catch (cancelled: CancellationException) {
            throw cancelled
        } finally {
            backProgress = 0f
        }
    }

    val header: @Composable () -> Unit = { ModeHeader(mode, ::switchMode) }

    Box(Modifier.fillMaxSize().safeDrawingPadding()) {
        // Con una schermata aperta sopra, TalkBack non deve leggere quello che sta sotto.
        Column(Modifier.fillMaxSize().then(if (open.isNotEmpty()) Modifier.clearAndSetSemantics {} else Modifier)) {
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
                                error = if (walkie.onLocalNetwork) null else stringResource(R.string.walkie_pairing_no_wifi_title),
                                peers = peers,
                                talker = walkie.talker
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
                            dial = { host(Screen.RadioDial) },
                            footer = footer
                        )
                    }
                    Tab.EXPLORE -> ExploreScreen(
                        peers = peers,
                        searching = poweredOn && service.permissionPolicy.canReceive,
                        onSearchAgain = { setPower(true) },
                        onInvite = { show(Screen.Invite("explore")) },
                        pairingHelp = { host(Screen.PairingHelp) }
                    )
                    Tab.CONNECTIONS -> ConnectionsScreen(
                        peers = peers,
                        searching = poweredOn && service.permissionPolicy.canReceive,
                        onRestart = { setPower(true) }
                    )
                    Tab.SETTINGS -> SettingsScreen(settings, ownership, onOpen = ::show)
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

        if (!settings.seenModeHint && !cameAlone && open.isEmpty() &&
            tab == Tab.TALK && mode == AppMode.WALKIE
        ) {
            ModeSwitchHint(
                onTryRadio = if (peers.isEmpty()) {
                    {
                        settings.dismissModeHint()
                        switchMode(AppMode.RADIO)
                    }
                } else {
                    null
                },
                onDismiss = settings::dismissModeHint
            )
        }
    }

    open.lastOrNull { !it.isSheet }?.let { full ->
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
        ) { host(full) }
    }
    open.lastOrNull()?.takeIf { it.isSheet }?.let { host(it) }

    Box(Modifier.fillMaxSize().safeDrawingPadding().padding(bottom = 88.dp), contentAlignment = Alignment.BottomCenter) {
        if (open.isEmpty()) RewardPill()
    }
    LeavingProPrompt()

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
