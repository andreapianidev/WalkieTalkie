package com.immaginet.talky.live

import android.annotation.SuppressLint
import android.app.Activity
import android.app.Application
import android.content.Context
import android.os.Bundle
import android.os.PowerManager
import androidx.core.content.edit
import com.immaginet.talky.live.rooms.ListeningDay
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.radio.SoundBands
import java.io.File
import java.time.LocalDate
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Funzione Pro chiesta da chi non ce l'ha. [source] e' quello che si passa al paywall. */
enum class ProPrompt(val source: String) {
    SCAN("live_scan"),
    BACKGROUND("live_background"),
    FREE_TIME("live_freeTime")
}

data class LiveState(
    val band: LiveBand? = null,
    val hfIndex: Int = 0,
    val tuning: Tuning = HFChannel.ALL[0].tuning,
    val link: LinkState = LinkState.Idle,
    val receiver: KiwiReceiver? = null,
    val distanceKm: Int? = null,
    val candidates: List<KiwiReceiver> = emptyList(),
    val signalDbm: Double? = null,
    val level: Float = 0f,
    val squelchOn: Boolean = true,
    val squelchOpen: Boolean = false,
    val scanning: Boolean = false,
    val scanHolding: Boolean = false,
    val prompt: ProPrompt? = null,
    /** Secondi gratis rimasti oggi, null con Pro o con il pass. */
    val freeSecondsLeft: Int? = null,
    val outOfFreeTime: Boolean = false,
    val spectrumSearching: Boolean = false,
    val spectrumMissing: Boolean = false,
    val hasWaterfall: Boolean = false,
    /** Ascolto fermato perche' l'app e' in secondo piano senza Pro. */
    val suspended: Boolean = false
) {
    val hfChannel: HFChannel get() = HFChannel.ALL[hfIndex]
    val cbChannel: Int? get() = CitizensBand.channelAt(tuning.hz)
}

/**
 * HF e CB dai KiwiSDR pubblici, solo ascolto. Sceglie il ricevitore piu' adatto e passa al successivo
 * se uno e' pieno, tace o cade. I comandi vanno dati dal thread principale.
 */
class LiveRadio private constructor(context: Context) {
    private val app = context.applicationContext
    private val prefs = app.getSharedPreferences("talky_live", Context.MODE_PRIVATE)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    /** Gli stessi cinque minuti al giorno dei canali POC. */
    private val listening = app.getSharedPreferences("talky_rooms", Context.MODE_PRIVATE)
    private val freeMinutes = FreeMinutes(object : FreeMinutes.Store {
        override var day: String
            get() = listening.getString(ListeningDay.DAY_KEY, "").orEmpty()
            set(value) = listening.edit { putString(ListeningDay.DAY_KEY, value) }
        override var usedSeconds: Int
            get() = listening.getInt(ListeningDay.USED_KEY, 0)
            set(value) = listening.edit { putInt(ListeningDay.USED_KEY, value) }
    }) { LocalDate.now().toString() }

    /** Un "non manda lo spettro" vale sei ore: dipende da quanti ascoltano in quel momento. */
    private val queue = ReceiverQueue(object : SpectrumMemory {
        private fun key(id: String) = "no_spectrum_$id"
        override fun lacksSpectrum(id: String) = System.currentTimeMillis() - prefs.getLong(key(id), 0) < 6 * 3_600_000L
        override fun note(id: String, sends: Boolean) {
            prefs.edit {
                if (sends) remove(key(id)) else putLong(key(id), System.currentTimeMillis())
            }
        }
    })

    val panorama = Panorama()
    val soundBands = SoundBands()
    private val player = LivePlayer(app) { scope.launch { stop() } }
    private val squelch = Squelch(prefs.getBoolean("cb_squelch", true))
    private val directory = KiwiDirectory(File(app.cacheDir, "kiwisdr.js"))
    private var receivers: List<KiwiReceiver> = emptyList()
    private var directoryJob: Job? = null
    private var listener: KiwiListener? = null
    private var generation = 0
    private var wasOnline = false
    private var retried = false
    private var clockJob: Job? = null
    private var scanJob: Job? = null
    private var scan = CbScan(now())
    private var signalShown = 0.0
    private var levelShown = 0.0

    /** Ultima sintonia CB, per riaccendere dove si era rimasti. */
    private var cbTuning = savedCbTuning()

    private val wakeLock = app.getSystemService(PowerManager::class.java)
        .newWakeLock(PowerManager.PARTIAL_WAKE_LOCK, "${app.packageName}:live")
        .apply { setReferenceCounted(false) }

    private val mutable = MutableStateFlow(LiveState(squelchOn = squelch.isEnabled))
    val state: StateFlow<LiveState> = mutable
    private val current: LiveState get() = mutable.value

    private val visible = HashSet<Activity>()

    init {
        watchForeground(app as Application)
        scope.launch { ProStore.ownership.collect { entitlementsChanged() } }
    }

    fun start(band: LiveBand) {
        if (current.band == band) return
        stopScan()
        disconnect()
        panorama.clear()
        set { copy(band = band, suspended = false, receiver = null, distanceKm = null) }
        refreshFreeTime()
        if (current.outOfFreeTime) {
            set { copy(link = LinkState.Idle, prompt = ProPrompt.FREE_TIME) }
            return
        }
        set { copy(tuning = if (band == LiveBand.CB) cbTuning else hfChannel.tuning) }
        resume()
    }

    fun stop() {
        stopScan()
        silence()
        panorama.clear()
        set { copy(band = null, link = LinkState.Idle, suspended = false, outOfFreeTime = false, prompt = null) }
    }

    /** Canale successivo (1) o precedente (-1). */
    fun step(delta: Int) {
        when (current.band) {
            LiveBand.HF -> selectHF((current.hfIndex + delta + HFChannel.ALL.size) % HFChannel.ALL.size)
            LiveBand.CB -> retuneCB(CitizensBand.step(current.tuning, delta))
            null -> Unit
        }
    }

    fun selectHF(id: String) = selectHF(HFChannel.ALL.indexOfFirst { it.id == id })

    fun selectHF(index: Int) {
        val channel = HFChannel.ALL.getOrNull(index) ?: return
        val old = current.hfChannel
        set { copy(hfIndex = index) }
        if (current.band != LiveBand.HF) return
        set { copy(tuning = channel.tuning) }
        // Stesso ricevitore se il nuovo canale si ascolta dalla stessa zona.
        val kiwi = listener
        if (old.latitude == channel.latitude && old.longitude == channel.longitude && kiwi != null &&
            current.link == LinkState.Online
        ) {
            player.flush()
            set { copy(signalDbm = null) }
            kiwi.tune(channel.tuning)
        } else {
            connect(fresh = true)
        }
    }

    /** Sintonia fine, a passi di kHz. */
    fun nudge(kHz: Int) {
        val t = current.tuning
        when (current.band) {
            LiveBand.HF -> {
                val tuned = t.copy(hz = (t.hz + kHz * 1000).coerceIn(Tuning.HF_RANGE))
                set { copy(tuning = tuned) }
                listener?.tune(tuned)
            }
            LiveBand.CB -> retuneCB(CitizensBand.tuning((t.hz + kHz * 1000).coerceIn(CitizensBand.dial), t.emission))
            null -> Unit
        }
    }

    /** Canale CB 1...40. */
    fun selectCBChannel(number: Int) {
        val hz = CitizensBand.channels.getOrNull(number - 1) ?: return
        tuneCB(hz)
    }

    /** Frequenza CB in Hz. Falso se e' fuori banda. */
    fun tuneCB(hz: Int): Boolean {
        if (hz !in CitizensBand.dial) return false
        val from = if (current.band == LiveBand.CB) current.tuning else cbTuning
        retuneCB(CitizensBand.retune(from, hz))
        return true
    }

    /** Dai canali alla zona DX e ritorno. */
    fun toggleCBSection() {
        if (CitizensBand.isDx(current.tuning.hz)) selectCBChannel(19)
        else retuneCB(CitizensBand.tuning(CitizensBand.DX_CALL, Emission.USB))
    }

    fun cycleCBMode() {
        if (current.band == LiveBand.CB) retuneCB(CitizensBand.nextMode(current.tuning))
    }

    fun toggleSquelch() {
        val on = !current.squelchOn
        squelch.isEnabled = on
        prefs.edit { putBoolean("cb_squelch", on) }
        set { copy(squelchOn = on) }
    }

    fun chooseReceiver(id: String) {
        if (queue.choose(id)) connect(fresh = false)
    }

    fun toggleScan() {
        if (current.scanning) stopScan() else startScan()
    }

    fun startScan() {
        if (current.band != LiveBand.CB || current.scanning) return
        if (!hasExtras()) {
            set { copy(prompt = ProPrompt.SCAN) }
            return
        }
        set { copy(scanning = true, scanHolding = false) }
        scan = CbScan(now())
        scanJob = scope.launch {
            while (true) {
                delay(100)
                // Il pass puo' scadere a scansione accesa.
                if (!hasExtras()) return@launch stopScan()
                val next = scan.tick(now(), current.link == LinkState.Online, squelch.isOpen, squelch.closedOnNoise)
                if (current.scanHolding != scan.holding) set { copy(scanHolding = scan.holding) }
                if (next) retuneCB(CitizensBand.step(current.tuning, 1))
            }
        }
    }

    /** Di nuovo da capo, quando tutti i ricevitori provati hanno detto di no. */
    fun retry() {
        val band = current.band ?: return
        stop()
        start(band)
    }

    fun stopScan() {
        scanJob?.cancel()
        scanJob = null
        set { copy(scanning = false, scanHolding = false) }
    }

    fun dismissPrompt() = set { copy(prompt = null) }

    fun showFreeTimePrompt() {
        if (current.outOfFreeTime) set { copy(prompt = ProPrompt.FREE_TIME) }
    }

    /** Il video premio per il pass, se l'app lo offre. Poi riprende quello che si era chiesto. */
    fun watchForPass(activity: Activity) {
        val prompt = current.prompt
        dismissPrompt()
        offerPass?.invoke(activity) {
            scope.launch {
                entitlementsChanged()
                if (prompt == ProPrompt.SCAN) startScan()
            }
        }
    }

    /**
     * Arrivati Pro o il pass, o cominciato un giorno nuovo: se l'ascolto era fermo per i minuti finiti,
     * riparte sulla stessa banda.
     */
    fun entitlementsChanged() {
        val wasOut = current.outOfFreeTime
        refreshFreeTime()
        val band = current.band ?: return
        if (!wasOut || current.outOfFreeTime) return
        if (current.prompt == ProPrompt.FREE_TIME) dismissPrompt()
        if (!current.suspended) {
            set { copy(tuning = if (band == LiveBand.CB) cbTuning else hfChannel.tuning) }
            resume()
        }
    }

    private fun hasExtras() = ProStore.isPro || hasLivePass()

    private fun set(change: LiveState.() -> LiveState) = mutable.update(change)

    private fun savedCbTuning(): Tuning {
        val hz = prefs.getInt("cb_hz", 0)
        if (hz !in CitizensBand.dial) return CitizensBand.firstTuning
        val emission = Emission.entries.firstOrNull { it.name == prefs.getString("cb_emission", null) }
        return CitizensBand.tuning(hz, emission ?: CitizensBand.usualEmission(hz))
    }

    private fun retuneCB(t: Tuning) {
        cbTuning = t
        prefs.edit {
            putInt("cb_hz", t.hz)
            putString("cb_emission", t.emission.name)
        }
        if (current.band != LiveBand.CB) return
        set { copy(tuning = t, squelchOpen = false) }
        squelch.retuned(t)
        if (current.scanning) scan.settle(now())
        val kiwi = listener ?: return
        if (!current.scanning) player.flush()
        kiwi.tune(t)
    }

    private fun resume() {
        if (!player.start()) {
            set { copy(link = LinkState.Failed(LiveProblem.CLOSED, refused = false)) }
            return
        }
        loadReceivers()
        connect(fresh = true)
    }

    private fun loadReceivers() {
        if (receivers.isEmpty()) receivers = directory.cached()
        if (directoryJob?.isActive == true) return
        directoryJob = scope.launch {
            val fresh = withContext(Dispatchers.IO) { directory.fetch() }
            val hadNone = receivers.isEmpty()
            if (fresh.isNotEmpty()) receivers = fresh
            if (!hadNone || current.band == null || current.suspended || current.outOfFreeTime) return@launch
            if (fresh.isEmpty()) set { copy(link = LinkState.Failed(LiveProblem.DOWN, refused = true)) }
            else connect(fresh = true)
        }
    }

    private fun connect(fresh: Boolean) {
        disconnect()
        val band = current.band ?: return
        if (current.suspended || current.outOfFreeTime) return
        val here = ApproximatePlace.current()
        if (fresh) {
            // La CB si ascolta vicino a chi usa l'app, come le bande radioamatoriali.
            val channel = current.hfChannel.takeIf { band == LiveBand.HF }
            val latitude = channel?.latitude
            val longitude = channel?.longitude
            queue.rank(receivers, if (latitude != null && longitude != null) Place(latitude, longitude) else here)
            retried = false
            set { copy(spectrumSearching = false) }
        }
        if (receivers.isEmpty()) {
            set { copy(link = LinkState.Connecting) }
            return
        }
        val receiver = queue.current
        if (receiver == null) {
            set { copy(link = LinkState.Failed(LiveProblem.FULL, refused = true)) }
            return
        }
        wasOnline = false
        val tuning = current.tuning
        squelch.reset(tuning)
        panorama.clear()
        set {
            copy(
                receiver = receiver,
                distanceKm = receiver.distanceKm(here),
                candidates = queue.candidates,
                spectrumMissing = false,
                hasWaterfall = false,
                link = LinkState.Connecting
            )
        }
        holdAwake()
        val gen = generation
        soundBands.reset()
        // CB: sei canali in vista (58 kHz); HF: 29 kHz, una manciata di stazioni SSB.
        val kiwi = KiwiListener(
            receiver, tuning,
            squelch = squelch.takeIf { band == LiveBand.CB },
            spectrumZoom = if (band == LiveBand.CB) 9 else 10,
            onAudio = { samples, rate ->
                player.play(samples, rate)
                soundBands.ingest(samples, rate)
            },
            onEvent = { event -> scope.launch { if (generation == gen) handle(event) } }
        )
        listener = kiwi
        kiwi.connect()
    }

    private fun disconnect() {
        clockJob?.cancel()
        clockJob = null
        generation++
        listener?.disconnect()
        listener = null
        player.flush()
        set { copy(signalDbm = null, level = 0f, squelchOpen = false) }
    }

    /** Scollega e lascia andare altoparlante e CPU. */
    private fun silence() {
        disconnect()
        player.stop()
        if (wakeLock.isHeld) wakeLock.release()
    }

    private fun handle(event: LiveEvent) {
        when (event) {
            is LiveEvent.Link -> when (val link = event.state) {
                LinkState.Online -> {
                    wasOnline = true
                    set { copy(link = link) }
                    startClock()
                }
                is LinkState.Failed -> failed(link)
                else -> Unit
            }
            is LiveEvent.Signal -> if (now() - signalShown > 0.25) {
                signalShown = now()
                set { copy(signalDbm = event.dBm) }
            }
            is LiveEvent.Level -> {
                if (event.level > 0.02f) scan.voice(now())
                if (now() - levelShown > 0.1 || event.level == 0f) {
                    levelShown = now()
                    set { copy(level = event.level) }
                }
            }
            is LiveEvent.SquelchChanged -> set { copy(squelchOpen = event.open) }
            is LiveEvent.Sweep ->
                panorama.add(event.sweep, current.tuning.hz, KiwiFrame.passband(current.tuning))
            is LiveEvent.Spectrum -> spectrumArrived(event.available)
        }
    }

    private fun failed(link: LinkState.Failed) {
        // Caduto dopo aver funzionato: un secondo tentativo sullo stesso.
        if (!link.refused && wasOnline && !retried) {
            retried = true
            disconnect()
            set { copy(link = LinkState.Connecting) }
            val gen = generation
            scope.launch {
                delay(2_000)
                if (generation == gen) connect(fresh = false)
            }
            return
        }
        retried = false
        if (queue.fail(link.refused)) {
            connect(fresh = false)
        } else {
            disconnect()
            set { copy(link = link) }
        }
    }

    private fun spectrumArrived(available: Boolean) {
        val moved = queue.spectrum(available)
        set {
            copy(
                hasWaterfall = available,
                spectrumSearching = moved,
                spectrumMissing = !available && !moved
            )
        }
        if (moved) connect(fresh = false)
    }

    /** Conta solo l'ascolto vero, con il ricevitore in linea. */
    private fun startClock() {
        holdAwake()
        if (clockJob != null) return
        clockJob = scope.launch {
            var heard = 0
            while (true) {
                delay(5_000)
                if (current.link != LinkState.Online) {
                    heard = 0
                    continue
                }
                holdAwake()
                spendFreeTime(5)
                heard += 5
                // Chi e' appena stato fermato dai minuti gratis non ha avuto un ascolto riuscito.
                if (heard == SOLID_LISTEN_SECONDS && !current.outOfFreeTime && current.prompt == null) onSolidListen()
            }
        }
    }

    /** A schermo spento senza, la CPU si ferma e l'ascolto Pro si inceppa. */
    private fun holdAwake() = wakeLock.acquire(60_000)

    private fun spendFreeTime(seconds: Int) {
        if (hasExtras()) {
            set { copy(freeSecondsLeft = null) }
            return
        }
        freeMinutes.spend(seconds)
        val left = freeMinutes.secondsLeft
        set { copy(freeSecondsLeft = left) }
        if (left > 0) return
        stopScan()
        silence()
        set { copy(link = LinkState.Idle, outOfFreeTime = true, prompt = ProPrompt.FREE_TIME) }
    }

    private fun refreshFreeTime() {
        val left = if (hasExtras()) null else freeMinutes.secondsLeft
        set { copy(freeSecondsLeft = left, outOfFreeTime = left == 0) }
    }

    /** L'app va in secondo piano senza Pro: l'ascolto si ferma ma la banda resta scelta. */
    private fun suspendForBackground() {
        if (current.band == null || current.suspended || hasExtras()) return
        stopScan()
        silence()
        set { copy(link = LinkState.Idle, suspended = true) }
    }

    private fun resumeFromBackground() {
        entitlementsChanged()
        if (!current.suspended) return
        set { copy(suspended = false) }
        if (current.band == null || current.outOfFreeTime) return
        resume()
        set { copy(prompt = ProPrompt.BACKGROUND) }
    }

    private fun attach(activity: Activity) {
        visible.add(activity)
    }

    private fun watchForeground(application: Application) {
        application.registerActivityLifecycleCallbacks(object : Application.ActivityLifecycleCallbacks {
            override fun onActivityStarted(activity: Activity) {
                val wasAway = visible.isEmpty()
                visible.add(activity)
                if (wasAway) resumeFromBackground()
            }

            override fun onActivityStopped(activity: Activity) {
                visible.remove(activity)
                if (visible.isEmpty() && !activity.isChangingConfigurations) suspendForBackground()
            }

            override fun onActivityCreated(activity: Activity, savedInstanceState: Bundle?) = Unit
            override fun onActivityResumed(activity: Activity) = Unit
            override fun onActivityPaused(activity: Activity) = Unit
            override fun onActivitySaveInstanceState(activity: Activity, outState: Bundle) = Unit
            override fun onActivityDestroyed(activity: Activity) {
                visible.remove(activity)
            }
        })
    }

    private fun now() = System.nanoTime() / 1e9

    companion object {
        const val SOLID_LISTEN_SECONDS = 90

        /** Il pass di 3 ore guadagnato con un video: lo decide chi monta la pubblicita'. */
        var hasLivePass: () -> Boolean = { false }

        /** Mostra il video premio e chiama `onGranted` se il pass e' dato. Null: non si offre. */
        var offerPass: ((activity: Activity, onGranted: () -> Unit) -> Unit)? = null

        /** Un ascolto andato bene, per la richiesta di recensione. */
        var onSolidListen: () -> Unit = {}

        // Tiene il contesto dell'applicazione, che vive quanto il processo.
        @SuppressLint("StaticFieldLeak")
        @Volatile
        private var instance: LiveRadio? = null

        /** [context] e' l'Activity quando lo chiama lo schermo: e' gia' visibile. */
        fun of(context: Context): LiveRadio {
            val radio = instance ?: synchronized(this) { instance ?: LiveRadio(context).also { instance = it } }
            if (context is Activity) radio.attach(context)
            return radio
        }
    }
}
