package com.immaginet.talky.service

import android.Manifest
import android.app.ActivityManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.os.Binder
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.snapshots.ObserverHandle
import androidx.compose.runtime.snapshots.Snapshot
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import androidx.core.net.toUri
import androidx.media3.common.util.UnstableApi
import androidx.media3.session.MediaStyleNotificationHelper
import com.google.firebase.FirebaseApp
import com.immaginet.talky.MainActivity
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.ads.Passes
import com.immaginet.talky.audio.Silence
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.holds
import com.immaginet.talky.live.LiveBand
import com.immaginet.talky.live.LiveRadio
import com.immaginet.talky.live.rooms.LinkState
import com.immaginet.talky.live.rooms.Rooms
import com.immaginet.talky.mayFindNearby
import com.immaginet.talky.net.CrossPlatformWalkieManager
import com.immaginet.talky.net.TransmissionStartResult
import com.immaginet.talky.permissions.WalkiePermissionPolicy
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.radio.RadioManager
import com.immaginet.talky.radio.RadioStation
import com.immaginet.talky.widget.PropagationRefresh
import com.immaginet.talky.widget.RadioShelf
import com.immaginet.talky.widget.TalkyWidgets
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.flow.combine
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.drop
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

class TalkyForegroundService : Service() {
    companion object {
        private const val NOTIFICATION_ID = 1001
        private const val ACTION_STOP = "com.immaginet.talky.action.STOP_BACKGROUND"
        private const val ACTION_PLAY = "com.immaginet.talky.action.PLAY_STATION"
        private const val ACTION_STOP_RADIO = "com.immaginet.talky.action.STOP_RADIO"
        private const val ACTION_STOP_PLAYBACK = "com.immaginet.talky.action.STOP_PLAYBACK"
        private const val ACTION_NEXT = "com.immaginet.talky.action.NEXT_STATION"
        private const val ACTION_MUTE = "com.immaginet.talky.action.TOGGLE_MUTE"
        private const val ACTION_WAKE_ROOM = "com.immaginet.talky.action.WAKE_ROOM"
        private const val ROOM_QUIET_MS = 5 * 60 * 1000L
        private const val EXTRA_STATION = "station_id"
        private const val PREFS = "talky_service"
        private const val CHANNEL = "walkie_channel"
        private const val SWITCHED_OFF = "walkie_off"
        private const val WAKE_LOCK_TIMEOUT_MS = 10 * 60 * 1000L
        private const val WAKE_LOCK_REFRESH_MS = 9 * 60 * 1000L

        fun intent(applicationContext: Context): Intent =
            Intent(applicationContext, TalkyForegroundService::class.java)

        /** Android lo nega a un'app che in quell'istante non e' davanti: si riprova quando la schermata torna visibile. */
        fun startIfAllowed(context: Context) {
            try {
                ContextCompat.startForegroundService(context, intent(context.applicationContext))
            } catch (refused: IllegalStateException) {
                Log.w("Talky", "avvio del servizio negato", refused)
            }
        }

        fun playIntent(context: Context, stationId: Int): Intent = intent(context)
            .setAction(ACTION_PLAY)
            // Due PendingIntent con soli extra diversi sarebbero lo stesso.
            .setData("talky://radio/play/$stationId".toUri())
            .putExtra(EXTRA_STATION, stationId)

        fun wakeRoomIntent(context: Context): Intent = intent(context).setAction(ACTION_WAKE_ROOM)

        fun stopRadioIntent(context: Context): Intent = intent(context).setAction(ACTION_STOP_RADIO)
    }

    inner class LocalBinder : Binder() {
        val service: TalkyForegroundService
            get() = this@TalkyForegroundService
    }

    private val binder = LocalBinder()
    private val mainHandler = Handler(Looper.getMainLooper())
    private val wakeLockRefresh = Runnable {
        if (::wakeLock.isInitialized && wakeLock.isHeld) {
            wakeLock.release()
        }
        updateWakeLock()
    }
    private val walkieStarted get() = walkieManager.isRunning
    private var appVisible = false
    private var recordingDeclared = false
    private var audioWasActive = false
    private val works = LinkedHashSet<BackgroundWork>()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private var snapshotWrites: ObserverHandle? = null
    private lateinit var talkerAlerts: TalkerAlerts
    private val stopWhenIdle = Runnable {
        if (!appVisible && !isStopped && !state().keepsAlive) {
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
            stopSelf()
        }
    }
    private var resourcesClosed = false
    private val roomWork = object : BackgroundWork {
        override val title get() = rooms.state.value.run { room?.display ?: channelName.ifEmpty { "POC" } }
        override val detail
            get() = rooms.state.value.run {
                talker?.let { getString(R.string.ios_live_speaking, it) }
                    ?: audience?.let { getString(R.string.ios_live_listeners, it) }.orEmpty()
            }
        override val usesMicrophone get() = rooms.state.value.talking
        override fun stop() {
            rooms.stop()
            release(this)
        }
    }
    private val liveWork = object : BackgroundWork {
        override val title get() = live.state.value.run {
            when {
                band == LiveBand.HF -> hfTitle
                cbChannel != null -> "CB ${getString(R.string.live_ch, cbChannel)}"
                else -> "CB"
            }
        }
        override val detail get() = live.state.value.tuning.run {
            "$megahertzText ${getString(R.string.live_mhz)} ${emission.name}"
        }
        override fun stop() {
            live.stop()
            release(this)
        }
    }
    private val dozeRoom = Runnable { if (!appVisible && rooms.bellHung) rooms.doze() }
    private lateinit var wakeLock: PowerManager.WakeLock

    var isStopped by mutableStateOf(false)
        private set

    var isTransmitting by mutableStateOf(false)
        private set

    lateinit var walkieManager: CrossPlatformWalkieManager
        private set

    lateinit var radioManager: RadioManager
        private set

    lateinit var rooms: Rooms
        private set

    lateinit var live: LiveRadio
        private set

    var permissionPolicy by mutableStateOf(
        WalkiePermissionPolicy(microphoneGranted = false, networkGranted = false)
    )
        private set

    var radioStatus by mutableStateOf(
        RadioManager.RadioStatus(false, "", false, null)
    )
        private set

    override fun onCreate() {
        super.onCreate()
        // Il sistema riavvia il servizio anche senza la schermata: i guasti si devono vedere lo stesso.
        FirebaseManager.init(FirebaseApp.getInstance())
        createNotificationChannels()
        talkerAlerts = TalkerAlerts(this)
        wakeLock = getSystemService(PowerManager::class.java)
            .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "$packageName:talky_background")
            .apply {
                setReferenceCounted(false)
            }
        // Prima si crea tutto, poi si ascolta: ogni osservatore chiama subito, dentro onCreate.
        walkieManager = CrossPlatformWalkieManager(applicationContext)
        radioManager = RadioManager(applicationContext)
        rooms = Rooms(this, onReport = { server, reason ->
            FirebaseManager.trackEvent("mumble_report", mapOf("server" to server, "reason" to reason))
        })
        live = LiveRadio.of(this)
        Passes.load(this)
        radioManager.passUntil = { Passes.stations.value[it] }
        walkieManager.setTransmissionStateListener(::onTransmissionStateChanged)
        radioManager.setStatusListener { status ->
            runOnMainThread {
                if (resourcesClosed || isStopped) return@runOnMainThread
                radioStatus = status
                onRadioChanged()
            }
        }
        observeWalkie()
        observePurchases()
        observeShelf()
        observeRooms()
        observeLive()
        AdManager.isListening = {
            works.isNotEmpty() || isTransmitting || walkieManager.remoteAudioActive
        }
        scope.launch { Silence.on.drop(1).collect { updateForegroundNotification() } }
    }

    override fun onBind(intent: Intent?): IBinder {
        onAppVisible()
        return binder
    }

    override fun onRebind(intent: Intent?) = onAppVisible()

    override fun onUnbind(intent: Intent?): Boolean {
        appVisible = false
        restRoomLater()
        checkIdle()
        return true
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP || isStopped) {
            // startForegroundService esige startForeground anche per chi si ferma subito.
            updateForegroundNotification()
            stopAll()
            // Un comando arrivato a servizio gia' spento non deve lasciarlo in primo piano.
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
            stopSelf()
            return START_NOT_STICKY
        }
        // Intent null: il sistema ha ucciso il processo e riavvia il servizio da solo.
        if (intent == null) resumeWalkie()
        if (intent?.action == ACTION_WAKE_ROOM) {
            // Prima della notifica: il tipo mediaPlayback vuole la stanza gia' agganciata.
            rooms.wake()
            if (rooms.state.value.active) hold(roomWork)
            updateForegroundNotification()
            checkIdle()
            return START_NOT_STICKY
        }
        updateForegroundNotification()
        when (intent?.action) {
            ACTION_PLAY -> playFromShortcut(intent.getIntExtra(EXTRA_STATION, -1))
            ACTION_STOP_RADIO -> stopRadio()
            ACTION_STOP_PLAYBACK -> stopPlaying()
            ACTION_NEXT -> playNext()
            ACTION_MUTE -> Silence.toggle()
        }
        if (intent == null || intent.action != null) checkIdle()
        return START_STICKY
    }

    /** Aggancia o aggiorna un'altra sorgente che deve restare viva in background. */
    fun hold(work: BackgroundWork) {
        if (resourcesClosed || isStopped) return
        works.add(work)
        updateForegroundNotification()
    }

    fun release(work: BackgroundWork) {
        if (resourcesClosed || !works.remove(work)) return
        updateForegroundNotification()
        checkIdle()
    }

    fun configurePermissions(microphoneGranted: Boolean, networkGranted: Boolean) {
        if (resourcesClosed || isStopped) return
        permissionPolicy = WalkiePermissionPolicy(
            microphoneGranted = microphoneGranted,
            networkGranted = networkGranted
        )
        if (permissionPolicy.canReceive && !switchedOff) {
            walkieManager.start()
        } else if (walkieStarted) {
            walkieManager.suspendNetwork()
        }
        updateWakeLock()
        updateForegroundNotification()
    }

    fun setChannel(channel: String) {
        if (resourcesClosed || isStopped || switchedOff || !permissionPolicy.canReceive) return
        walkieManager.setChannel(channel)
        getSharedPreferences(PREFS, MODE_PRIVATE).edit { putString(CHANNEL, channel) }
        updateForegroundNotification()
    }

    /** Spento da chi usa Talky: ne' un permesso ne' un riavvio del sistema lo riaccendono. */
    private var switchedOff: Boolean
        get() = getSharedPreferences(PREFS, MODE_PRIVATE).getBoolean(SWITCHED_OFF, false)
        set(off) = getSharedPreferences(PREFS, MODE_PRIVATE).edit { putBoolean(SWITCHED_OFF, off) }

    /** Il pulsante Riavvia vale anche a walkie acceso: si chiude tutto e si ricomincia a cercare. */
    fun restartWalkie() {
        if (resourcesClosed || isStopped) return
        walkieManager.suspendNetwork()
        setWalkiePower(true)
    }

    fun setWalkiePower(on: Boolean) {
        if (resourcesClosed || isStopped) return
        switchedOff = !on
        configurePermissions(permissionPolicy.microphoneGranted, permissionPolicy.networkGranted)
        checkIdle()
    }

    fun startTransmitting(): TransmissionStartResult {
        if (resourcesClosed || isStopped || !permissionPolicy.canTransmit) {
            return TransmissionStartResult.PermissionDenied
        }
        return walkieManager.startTransmitting()
    }

    fun stopTransmitting() {
        if (resourcesClosed || isStopped) return
        walkieManager.stopTransmitting()
    }

    fun playStation(station: RadioStation) {
        if (resourcesClosed || isStopped) return
        stopTransmitting()
        radioManager.playStation(station)
        updateForegroundNotification()
    }

    fun stopRadio() {
        if (resourcesClosed || isStopped) return
        radioManager.stop()
        updateForegroundNotification()
    }

    fun stopAll() {
        if (isStopped) return
        isStopped = true
        closeResources()
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        closeResources()
        super.onDestroy()
    }

    private fun closeResources() {
        if (resourcesClosed) return
        resourcesClosed = true
        isTransmitting = false
        Silence.lift()
        AdManager.isListening = { false }
        // Chiuso dal sistema, non da chi usa Talky: la stanza resta la sua e il custode puo' chiamare.
        works.toList().filter { it !== roomWork || isStopped }.forEach { it.stop() }
        works.clear()
        mainHandler.removeCallbacks(dozeRoom)
        rooms.close()
        scope.cancel()
        snapshotWrites?.dispose()
        talkerAlerts.clear()
        RadioShelf.saveOnAir(applicationContext, null)
        walkieManager.setTransmissionStateListener(null)
        runCatching { walkieManager.stopTransmitting() }
        runCatching { radioManager.close() }
        runCatching { walkieManager.close() }
        mainHandler.removeCallbacks(wakeLockRefresh)
        mainHandler.removeCallbacks(stopWhenIdle)
        if (::wakeLock.isInitialized && wakeLock.isHeld) {
            runCatching { wakeLock.release() }
        }
    }

    private fun onAppVisible() {
        appVisible = true
        talkerAlerts.clear()
        // Dopo uno stop per inattivita' il solo bind non basta: deve restare avviato.
        if (!isStopped) startIfAllowed(this)
    }

    private fun resumeWalkie() {
        configurePermissions(
            microphoneGranted = holds(Manifest.permission.RECORD_AUDIO),
            networkGranted = mayFindNearby()
        )
        getSharedPreferences(PREFS, MODE_PRIVATE).getString(CHANNEL, null)?.let(::setChannel)
    }

    // Rimandato: cambiando stazione il lettore passa per "fermo" prima di ripartire.
    private fun checkIdle() {
        mainHandler.removeCallbacks(stopWhenIdle)
        mainHandler.post(stopWhenIdle)
    }

    private fun onRadioChanged() {
        val active = radioStatus.isPlaying || radioStatus.isBuffering
        RadioShelf.saveOnAir(applicationContext, radioManager.getCurrentStationId().takeIf { active })
        updateWakeLock()
        // Il primo stato arriva dentro onCreate, prima ancora di startForeground.
        if (active && !audioWasActive) stopLive()
        if (active || audioWasActive) updateForegroundNotification()
        if (!active && audioWasActive) checkIdle()
        audioWasActive = active
    }

    /** Stazione chiesta da widget o tile: quella chiusa non parte, il widget torna col lucchetto. */
    private fun playFromShortcut(stationId: Int) {
        val station = RadioShelf.station(stationId) ?: return
        val shelf = RadioShelf.read(this)
        if (shelf.locked(station, TalkyWidgets.hasPro(this), System.currentTimeMillis())) {
            TalkyWidgets.refresh(this)
            return
        }
        works.toList().forEach { it.stop() }
        playStation(station)
    }

    private fun playNext() {
        val next = RadioShelf.read(this).next(
            radioManager.getCurrentStationId(), TalkyWidgets.hasPro(this), System.currentTimeMillis()
        )
        next?.let(::playStation)
    }

    /** Stop della notifica con la radio o un ascolto in corso: il walkie resta com'era. */
    private fun stopPlaying() {
        works.toList().forEach { it.stop() }
        stopRadio()
    }

    private fun observeWalkie() {
        // Senza un'Activity nessuno notifica le scritture dello stato Compose fatte dalla rete.
        snapshotWrites = Snapshot.registerGlobalWriteObserver {
            mainHandler.post { Snapshot.sendApplyNotifications() }
        }
        scope.launch {
            snapshotFlow { walkieManager.remoteAudioActive }.drop(1).collect { receiving ->
                if (receiving && !appVisible) talkerAlerts.incoming(walkieManager.talker, openAppIntent())
                updateForegroundNotification()
            }
        }
        scope.launch {
            snapshotFlow { walkieManager.connectedPeers.size }.drop(1).collect {
                updateForegroundNotification()
            }
        }
    }

    private fun observeRooms() {
        scope.launch {
            rooms.state.map { state ->
                val open = state.active && !state.suspended && state.link != LinkState.IDLE &&
                    (state.room != null || state.chosen != null)
                listOf(open, state.room, state.channelName, state.talker, state.talking, state.audience)
            }.distinctUntilChanged().drop(1).collect { (open) ->
                if (open == true) hold(roomWork) else release(roomWork)
                updateWakeLock()
                restRoomLater()
            }
        }
    }

    private fun observeLive() {
        scope.launch {
            live.state.map { state ->
                listOf(
                    state.band != null && !state.suspended && !state.outOfFreeTime,
                    state.band, state.tuning, state.hfIndex
                )
            }.distinctUntilChanged().collect { (open) ->
                if (open == true) hold(liveWork) else release(liveWork)
            }
        }
        // Una sorgente per volta: chi comincia spegne le altre, da qualunque comando sia partito.
        scope.launch {
            live.state.map { it.band != null }.distinctUntilChanged().collect { on ->
                if (on) {
                    radioManager.pause()
                    rooms.stop()
                }
            }
        }
        scope.launch {
            rooms.state.map { it.active }.distinctUntilChanged().collect { on ->
                if (on) {
                    radioManager.pause()
                    live.stop()
                }
            }
        }
    }

    /** Spegne bande dal vivo, canali e stanze: si torna al walkie o alla radio. */
    fun stopLive() {
        live.stop()
        rooms.stop()
    }

    private fun observeShelf() {
        scope.launch {
            combine(radioManager.library.shelf, Passes.stations) { _, passes -> passes }.collect { passes ->
                RadioShelf.saveFavorites(
                    applicationContext, radioManager.library.presets().map { it.id }, passes
                )
            }
        }
    }

    /** Dopo un po' di silenzio, a schermo spento, la stanza si lascia: il custode richiama. */
    private fun restRoomLater() {
        mainHandler.removeCallbacks(dozeRoom)
        if (roomWork in works && !appVisible) mainHandler.postDelayed(dozeRoom, ROOM_QUIET_MS)
    }

    private fun observePurchases() {
        ProStore.start(applicationContext)
        scope.launch {
            ProStore.ownership.map { it.isPro }.distinctUntilChanged().drop(1).collect {
                TalkyWidgets.hasPro(applicationContext)
                TalkyWidgets.refresh(applicationContext)
                PropagationRefresh.now(applicationContext)
            }
        }
    }

    private fun state(): ServiceState {
        val listening = walkieStarted && permissionPolicy.canReceive
        val station = if (radioStatus.isPlaying || radioStatus.isBuffering) radioStatus.stationName else null
        val work = works.lastOrNull()
        return ServiceState(
            transmitting = isTransmitting,
            receiving = listening && walkieManager.remoteAudioActive,
            talker = walkieManager.talker,
            channel = if (!listening) null else channelLabel(walkieManager.currentChannel),
            peers = walkieManager.connectedPeers.size,
            station = station,
            dial = station?.let { RadioShelf.station(radioManager.getCurrentStationId())?.displayLabel }.orEmpty(),
            buffering = radioStatus.isBuffering,
            work = work?.let { it.title to it.detail },
            muted = Silence.on.value
        )
    }

    // I canali privati hanno come nome un'impronta della password: si dice solo "Privato".
    private fun channelLabel(channel: String): NoticeText =
        if (channel == "public" || Regex("ch[1-8]").matches(channel)) {
            NoticeText.Plain(channel)
        } else {
            NoticeText.Res(R.string.channel_private)
        }

    private fun updateForegroundNotification() {
        if (resourcesClosed && !isStopped) return
        val state = if (resourcesClosed) ServiceState() else state()
        val recording = TalkyForegroundTypePolicy.mayRecord(
            wanted = state.transmitting || works.any { it.usesMicrophone },
            granted = holds(Manifest.permission.RECORD_AUDIO),
            appVisible = appVisible || isAppOnScreen(),
            alreadyRecording = recordingDeclared
        )
        val notification = buildNotification(
            ServiceNotice.of(state),
            radioOnAir = !resourcesClosed && state.station != null && state.work == null &&
                !state.transmitting && !state.receiving
        )
        val playing = state.station != null || works.isNotEmpty() || state.receiving
        val listening = state.channel != null
        recordingDeclared = startInForeground(
            notification, TalkyForegroundTypePolicy.types(listening, playing, recording)
        ) && recording
        if (!recordingDeclared && recording) {
            startInForeground(notification, TalkyForegroundTypePolicy.types(listening, playing, false))
            Faults.report(Fault.BACKGROUND_REFUSED, "microphone")
        }
    }

    /** Falso se Android nega il tipo o l'avvio dal background: mai un crash. */
    private fun startInForeground(notification: Notification, types: Int): Boolean = try {
        ServiceCompat.startForeground(this, NOTIFICATION_ID, notification, types)
        true
    } catch (refused: SecurityException) {
        Log.w("Talky", "startForeground negato", refused)
        Faults.report(Fault.BACKGROUND_REFUSED, "type $types", refused)
        false
    } catch (refused: IllegalStateException) {
        Log.w("Talky", "startForeground dal background negato", refused)
        Faults.report(Fault.BACKGROUND_REFUSED, "background", refused)
        false
    }

    private fun isAppOnScreen(): Boolean {
        val process = ActivityManager.RunningAppProcessInfo()
        ActivityManager.getMyMemoryState(process)
        return process.importance <= ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND
    }

    private fun openAppIntent(): PendingIntent = PendingIntent.getActivity(
        this,
        0,
        Intent(this, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    private fun commandIntent(action: String): PendingIntent = PendingIntent.getService(
        this,
        1,
        intent(applicationContext).setAction(action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

    @androidx.annotation.OptIn(UnstableApi::class)
    private fun buildNotification(notice: ServiceNotice, radioOnAir: Boolean): Notification {
        val builder = NotificationCompat.Builder(this, notice.channel.id)
            .setSmallIcon(
                if (notice.channel == NoticeChannel.RADIO) R.drawable.ic_shortcut_radio
                else R.drawable.ic_shortcut_walkie
            )
            .setContentTitle(notice.title.read(this))
            .setContentText(notice.text.read(this))
            .setContentIntent(openAppIntent())
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setCategory(NotificationCompat.CATEGORY_SERVICE)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
        notice.actions.forEach { action ->
            val (label, command) = when (action) {
                NoticeAction.STOP -> R.string.notification_stop to ACTION_STOP
                NoticeAction.STOP_PLAYBACK -> R.string.notification_stop to ACTION_STOP_PLAYBACK
                NoticeAction.NEXT -> R.string.notification_next_station to ACTION_NEXT
                NoticeAction.MUTE -> R.string.notification_mute to ACTION_MUTE
                NoticeAction.UNMUTE -> R.string.notification_unmute to ACTION_MUTE
            }
            builder.addAction(0, getString(label), commandIntent(command))
        }
        if (radioOnAir) builder.setStyle(MediaStyleNotificationHelper.MediaStyle(radioManager.session))
        return builder.build()
    }

    private fun createNotificationChannels() {
        val manager = getSystemService(NotificationManager::class.java)
        fun channel(id: String, name: Int, importance: Int) =
            NotificationChannel(id, getString(name), importance).apply { setShowBadge(false) }
        manager.createNotificationChannels(
            listOf(
                channel(NoticeChannel.WALKIE.id, R.string.channel_walkie, NotificationManager.IMPORTANCE_LOW),
                channel(NoticeChannel.RADIO.id, R.string.channel_radio, NotificationManager.IMPORTANCE_LOW),
                channel(TalkerAlerts.CHANNEL_ID, R.string.channel_talker, NotificationManager.IMPORTANCE_DEFAULT)
            )
        )
        // Il canale unico fino alla 1.4.
        manager.deleteNotificationChannel("talky_background")
    }

    private fun onTransmissionStateChanged(active: Boolean) {
        runOnMainThread {
            if (resourcesClosed || isStopped) return@runOnMainThread
            isTransmitting = active
            updateWakeLock()
            updateForegroundNotification()
            if (!active) checkIdle()
        }
    }

    private fun updateWakeLock() {
        if (!::wakeLock.isInitialized) return
        mainHandler.removeCallbacks(wakeLockRefresh)
        val shouldHold = !resourcesClosed &&
            !isStopped &&
            TalkyWakeLockPolicy.shouldHold(isTransmitting, roomOpen = roomWork in works)
        if (shouldHold && !wakeLock.isHeld) {
            wakeLock.acquire(WAKE_LOCK_TIMEOUT_MS)
        } else if (!shouldHold && wakeLock.isHeld) {
            wakeLock.release()
        }
        if (shouldHold) {
            mainHandler.postDelayed(wakeLockRefresh, WAKE_LOCK_REFRESH_MS)
        }
    }

    private inline fun runOnMainThread(crossinline action: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            action()
        } else {
            mainHandler.post { action() }
        }
    }
}
