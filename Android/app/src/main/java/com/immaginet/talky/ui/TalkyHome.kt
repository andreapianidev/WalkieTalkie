package com.immaginet.talky.ui

import android.Manifest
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
import androidx.compose.foundation.border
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
import androidx.compose.material3.IconButton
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.immaginet.talky.AppMode
import com.immaginet.talky.BuildConfig
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdBanner
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.ads.RewardPill
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.holds
import com.immaginet.talky.initialAppMode
import com.immaginet.talky.live.HuntGround
import com.immaginet.talky.live.LiveBand
import com.immaginet.talky.live.LiveBandDeck
import com.immaginet.talky.live.LiveBandHead
import com.immaginet.talky.live.LiveBandStatus
import com.immaginet.talky.live.rooms.PocDeck
import com.immaginet.talky.live.rooms.PocHead
import com.immaginet.talky.live.rooms.PocStatus
import com.immaginet.talky.live.rooms.TalkyRoom
import com.immaginet.talky.mayFindNearby
import com.immaginet.talky.mayNotify
import com.immaginet.talky.net.TransmissionStartResult
import com.immaginet.talky.pro.LeavingProPrompt
import com.immaginet.talky.pro.PaywallGate
import com.immaginet.talky.pro.PaywallRules
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.radio.RadioDial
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
import com.immaginet.talky.walkiePermissions
import com.immaginet.talky.widget.TalkyLink
import java.util.concurrent.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.map

private enum class Tab(@param:StringRes val title: Int, @param:DrawableRes val icon: Int) {
    TALK(R.string.ios_talk, R.drawable.ic_ui_grid),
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
    val peers = walkie.connectedPeers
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
        mutableStateOf(if (service.rooms.state.value.active) WalkieBand.POC else WalkieBand.LOCAL)
    }
    var mode by rememberSaveable {
        mutableStateOf(
            if (service.rooms.state.value.active) AppMode.WALKIE
            else initialAppMode(settings.radioMode?.let { if (it) AppMode.RADIO else AppMode.WALKIE }, radio.isPlaying)
        )
    }
    var pocListOpen by rememberSaveable { mutableStateOf(false) }
    var micBlocked by rememberSaveable { mutableStateOf(false) }

    val permissions = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { results ->
        val microphone = results[Manifest.permission.RECORD_AUDIO]
            ?: context.holds(Manifest.permission.RECORD_AUDIO)
        service.configurePermissions(microphone, context.mayFindNearby())
        // Dopo due rifiuti Android non chiede piu' niente: resta solo la strada delle Impostazioni.
        micBlocked = !microphone && activity != null &&
            !ActivityCompat.shouldShowRequestPermissionRationale(activity, Manifest.permission.RECORD_AUDIO)
    }
    val notifications = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { }

    // Le notifiche si chiedono dopo il primo uso riuscito, quando si capisce a cosa servono.
    fun askNotificationsOnce() {
        if (settings.notificationsAsked || context.mayNotify()) return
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
            service.setWalkiePower(false)
        }
    }

    var pressedAt by remember { mutableLongStateOf(0L) }
    val actions = WalkieActions(
        selectBand = {
            view.haptic(settings.haptics)
            selectBand(it)
            if (it != WalkieBand.LOCAL && settings.bandGuideDue(it.id)) show(Screen.BandGuide(it))
        },
        stepChannel = { delta ->
            view.haptic(settings.haptics)
            ThemeSounds.play(context, settings.theme, ThemeSound.CHANNEL_CHANGE)
            FirebaseManager.once(
                context, "first_channel_change",
                mapOf("direction" to if (delta > 0) "next" else "prev", "band" to band.id)
            )
            when (band) {
                WalkieBand.LOCAL -> service.setChannel(neighbourChannel(walkie.currentChannel, delta))
                WalkieBand.POC -> service.rooms.step(delta)
                else -> service.live.step(delta)
            }
            activity?.let(AdManager::onChannelChange)
        },
        home = {
            view.haptic(settings.haptics)
            if (band == WalkieBand.LOCAL) service.setChannel(WalkieChannels.first()) else selectBand(WalkieBand.LOCAL)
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
                TransmissionStartResult.PermissionDenied -> permissions.launch(walkiePermissions)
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
        privateChannels = { show(Screen.PrivateChannels) },
        hearAgain = walkie.lastVoice::toggle
    )

    // Spento dall'utente: un servizio ripartito da capo non deve riaccendere la rete.
    LaunchedEffect(service) { service.setWalkiePower(!walkieSwitchedOff) }
    LaunchedEffect(Unit) {
        // "Sono da solo": una radio del suo Paese. La CB tace finche' nessuno parla.
        if (settings.startPath == StartPath.SOLO) switchMode(AppMode.RADIO)
        settings.startPath = null
        // Chi arriva da un invito vuole la stanza: le novita' al prossimo avvio.
        // L'invito puo' essere gia' stato aperto, se Android ha ricreato la schermata.
        if (link == null && service.rooms.state.value.room == null && WhatsNew.isPending(BuildConfig.VERSION_NAME, settings.seenNotesVersion)) show(Screen.WhatsNew)
        // Una proposta dell'app non copre quello che si sta leggendo: resta per un'altra volta.
        PaywallGate.requests.collect { if (open.isEmpty() || it !in PaywallRules.proactive) show(Screen.Paywall(it)) }
    }
    // La stanza ripartita da sola, perche' qualcuno parlava, si deve vedere riaprendo l'app.
    LaunchedEffect(service) {
        service.rooms.state.map { it.active && it.room != null }.distinctUntilChanged().drop(1)
            .collect { if (it) goTo(WalkieBand.POC) }
    }
    LaunchedEffect(transmitting, receiving) { PaywallGate.talking = transmitting || receiving }
    LaunchedEffect(service) {
        service.rooms.state.map { it.room != null }.distinctUntilChanged().collect { PaywallGate.inRoom = it }
    }
    LaunchedEffect(link) {
        if (link == null) return@LaunchedEffect
        onLinkOpened()
        val room = TalkyRoom.fromLink(link)
        if (room != null) {
            PaywallGate.inRoom = true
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
    var hadPeers by remember { mutableStateOf(false) }
    LaunchedEffect(peers.isNotEmpty()) {
        if (peers.isNotEmpty()) {
            val transport = mapOf("transport" to "talky1")
            FirebaseManager.once(context, "first_peer_found", transport)
            FirebaseManager.once(context, "first_connection_established", transport)
            FirebaseManager.trackEvent("device_connection")
            hadPeers = true
        } else if (hadPeers) {
            FirebaseManager.trackEvent("device_disconnection")
            hadPeers = false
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
        openRooms = {
            goTo(WalkieBand.POC)
            pocListOpen = true
        },
        listenCB = { goTo(WalkieBand.CB) },
        hearVoice = {
            settings.seenNotesVersion = WhatsNew.NOTES_VERSION
            goTo(WalkieBand.HF)
            service.live.findVoice(HuntGround.AMATEUR)
        },
        startBand = {
            closeTop()
            when (it) {
                WalkieBand.HF -> service.live.findVoice(HuntGround.AMATEUR)
                WalkieBand.CB -> service.live.findVoice(HuntGround.CITIZENS)
                WalkieBand.POC -> pocListOpen = true
                WalkieBand.LOCAL -> Unit
            }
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

    val coach = mode == AppMode.WALKIE && band == WalkieBand.LOCAL && poweredOn &&
        settings.seenModeHint && !settings.seenCoach
    val header: @Composable () -> Unit = {
        Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            ModeHeader(mode, radio.station?.name, ::switchMode)
            if (coach) {
                FirstRunCoach(
                    connected = peers.isNotEmpty(),
                    onExplore = { tab = Tab.EXPLORE },
                    onDismiss = {
                        settings.dismissCoach()
                        FirebaseManager.trackEvent("first_run_coach_dismissed")
                    }
                )
            }
        }
    }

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
                                searching = poweredOn && service.permissionPolicy.canReceive,
                                status = if (walkie.connectedCount > 0) {
                                    stringResource(R.string.ios_status_connected_count, walkie.connectedCount)
                                } else {
                                    stringResource(walkie.status)
                                },
                                error = if (walkie.onLocalNetwork) null else stringResource(R.string.walkie_pairing_no_wifi_title),
                                peers = peers,
                                talker = walkie.talker,
                                lastTalker = walkie.lastVoice.talker,
                                replaying = walkie.lastVoice.playing
                            ),
                            actions = actions,
                            crowded = coach,
                            live = liveSlots(
                                band, service, poweredOn, pocListOpen,
                                onPocList = { pocListOpen = it },
                                onNeedPro = { show(Screen.Paywall(it)) },
                                onSearchHF = { selectBand(WalkieBand.HF) },
                                onGuide = { show(Screen.BandGuide(band)) }
                            ),
                            footer = footer
                        )
                    } else {
                        RadioDial(
                            service.radioManager,
                            peers = peers.size,
                            header = header,
                            footer = footer,
                            onBrowse = { show(Screen.StationBrowser) },
                            onSleepTimer = { show(Screen.SleepTimer) },
                            onNeedPro = { show(Screen.Paywall(it)) },
                            onPlay = ::play
                        )
                    }
                    Tab.EXPLORE -> ExploreScreen(
                        peers = walkie.discoveredPeers,
                        searching = poweredOn && service.permissionPolicy.canReceive,
                        onSearchAgain = { setPower(true) },
                        onInvite = { show(Screen.Invite("explore")) },
                        onNeedPro = { show(Screen.Paywall(it)) },
                        pairingHelp = { host(Screen.PairingHelp) }
                    )
                    Tab.CONNECTIONS -> ConnectionsScreen(
                        peers = peers,
                        searching = poweredOn && service.permissionPolicy.canReceive,
                        onRestart = { setPower(true) }
                    )
                    Tab.SETTINGS -> SettingsScreen(settings, ownership, onOpen = ::show)
                }
            }
            TabBar(tab) {
                view.haptic(settings.haptics)
                tab = it
            }
        }

        if (!settings.seenModeHint && !cameAlone && open.isEmpty() &&
            tab == Tab.TALK && mode == AppMode.WALKIE && band == WalkieBand.LOCAL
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
                // La paywall ha uno sfondo suo, che arriva fino ai bordi dello schermo.
                .then(if (full is Screen.Paywall) Modifier else Modifier.safeDrawingPadding()),
            contentAlignment = Alignment.TopCenter
        ) {
            if (full is Screen.Paywall) host(full) else Box(Modifier.widthIn(max = PAGE_WIDTH).fillMaxSize()) { host(full) }
        }
    }
    open.lastOrNull()?.takeIf { it.isSheet }?.let { host(it) }

    Box(Modifier.fillMaxSize().safeDrawingPadding().padding(bottom = 88.dp), contentAlignment = Alignment.BottomCenter) {
        if (open.isEmpty()) RewardPill(Modifier.widthIn(max = PAGE_WIDTH))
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

/** Che cosa mostrano HF, CB e POC nella schermata del walkie. */
private fun liveSlots(
    band: WalkieBand,
    service: TalkyForegroundService,
    poweredOn: Boolean,
    pocListOpen: Boolean,
    onPocList: (Boolean) -> Unit,
    onNeedPro: (String) -> Unit,
    onSearchHF: () -> Unit,
    onGuide: () -> Unit
): LiveSlots {
    if (band == WalkieBand.POC) {
        return LiveSlots(
            status = { PocStatus(service.rooms, onNeedPro) },
            head = { PocHead(service.rooms, it.compact, poweredOn, pocListOpen, onPocList, onNeedPro, onGuide) },
            deck = { PocDeck(service.rooms, it.scope, it.compact) }
        )
    }
    val receiver = if (band == WalkieBand.CB) LiveBand.CB else LiveBand.HF
    return LiveSlots(
        status = { LiveBandStatus(receiver) },
        head = { LiveBandHead(receiver, it.compact, poweredOn, onNeedPro, onSearchHF, onGuide) },
        deck = { LiveBandDeck(receiver, it.liveScope(receiver)) }
    )
}

/** Walkie o radio del mondo, la stazione che suona e la campanella delle notifiche. */
@Composable
private fun ModeHeader(mode: AppMode, station: String?, onSelect: (AppMode) -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    var notificationsOn by remember { mutableStateOf(true) }
    LifecycleResumeEffect(Unit) {
        notificationsOn = NotificationManagerCompat.from(context).areNotificationsEnabled()
        onPauseOrDispose { }
    }
    Row(
        Modifier.fillMaxWidth().padding(top = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        val frame = RoundedCornerShape(10.dp)
        Row(
            Modifier.background(Color.Black.copy(alpha = 0.08f), frame).border(0.5.dp, Color.Black.copy(alpha = 0.12f), frame)
        ) {
            AppMode.entries.forEach { entry ->
                val on = entry == mode
                // Sul segmento chiaro il testo e' scuro anche nei temi scuri.
                val ink = if (on) Color.Black else palette.text.copy(alpha = 0.55f)
                val pill = RoundedCornerShape(8.dp)
                Row(
                    modifier = Modifier
                        .then(if (on) Modifier.background(Color.White.copy(alpha = 0.85f), pill) else Modifier)
                        .clip(pill)
                        .selectable(selected = on, role = Role.Tab) { onSelect(entry) }
                        .heightIn(min = 36.dp)
                        .padding(horizontal = 10.dp, vertical = 7.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    val icon = if (entry == AppMode.WALKIE) R.drawable.ic_ui_antenna else R.drawable.ic_ui_radio
                    Icon(painterResource(icon), null, tint = ink, modifier = Modifier.size(15.dp))
                    Text(
                        stringResource(if (entry == AppMode.WALKIE) R.string.ios_walkie_talkie else R.string.ios_radio_fm),
                        color = ink, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1
                    )
                }
            }
        }
        Box(Modifier.weight(1f), contentAlignment = Alignment.Center) {
            if (mode == AppMode.RADIO && station != null) FitText(station, palette.text, maxSize = 17, weight = FontWeight.Bold)
        }
        IconButton(onClick = { context.openNotificationSettings() }) {
            Icon(
                painterResource(if (notificationsOn) R.drawable.ic_ui_bell else R.drawable.ic_ui_bell_off),
                stringResource(R.string.ios_notifications),
                Modifier.size(24.dp), if (notificationsOn) Lamp.blue else Color.Gray
            )
        }
    }
}

@Composable
private fun TabBar(selected: Tab, onSelect: (Tab) -> Unit) {
    val palette = LocalPalette.current
    Box(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp), contentAlignment = Alignment.Center) {
        Row(
            Modifier
                .widthIn(max = 640.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(25.dp))
                .background(palette.instrument)
                .padding(horizontal = 12.dp, vertical = 7.dp)
        ) {
            Tab.entries.forEach { tab ->
                val color = if (tab == selected) palette.lcd else palette.onInstrument
                Column(
                    modifier = Modifier
                        .weight(1f)
                        .selectable(selected = tab == selected, role = Role.Tab) { onSelect(tab) }
                        .padding(vertical = 8.dp, horizontal = 2.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp)
                ) {
                    Icon(painterResource(tab.icon), null, tint = color, modifier = Modifier.size(24.dp))
                    FitText(stringResource(tab.title), color, maxSize = 12, weight = FontWeight.Normal)
                }
            }
        }
    }
}
