package com.immaginet.talky.radio

import android.app.PendingIntent
import android.content.Context
import android.media.AudioManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Handler
import android.os.Looper
import androidx.annotation.OptIn
import androidx.annotation.StringRes
import androidx.media3.common.AudioAttributes
import androidx.media3.common.C
import androidx.media3.common.ForwardingSimpleBasePlayer
import androidx.media3.common.MediaItem
import androidx.media3.common.MediaMetadata
import androidx.media3.common.Metadata
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.Player
import androidx.media3.common.audio.AudioProcessor
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.audio.AudioSink
import androidx.media3.exoplayer.audio.DefaultAudioSink
import androidx.media3.exoplayer.audio.TeeAudioProcessor
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.extractor.metadata.icy.IcyHeaders
import androidx.media3.extractor.metadata.icy.IcyInfo
import androidx.media3.extractor.metadata.id3.TextInformationFrame
import androidx.media3.session.MediaSession
import com.google.common.util.concurrent.Futures
import com.google.common.util.concurrent.ListenableFuture
import com.immaginet.talky.R
import com.immaginet.talky.audio.Silence
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import com.immaginet.talky.pro.ProStore
import java.io.Closeable
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.abs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.collectLatest
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.map
import kotlinx.coroutines.launch

/**
 * La radio dal mondo. Vive nel servizio in primo piano e si usa solo dal thread principale.
 */
@OptIn(UnstableApi::class)
class RadioManager(context: Context) : Closeable {

    data class RadioStatus(
        val isPlaying: Boolean,
        val stationName: String,
        val isBuffering: Boolean,
        @param:StringRes val error: Int?,
        val station: RadioStation? = null,
        /** Il brano che lo stream dichiara (ICY o ID3); molte stazioni non lo mandano. */
        val trackTitle: String? = null
    )

    companion object {
        val stations: List<RadioStation> get() = radioCatalog
        private const val FIRST_PATIENCE_MS = 8_000L
    }

    private val appContext = context.applicationContext
    private val handler = Handler(Looper.getMainLooper())
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val connectivity = appContext.getSystemService(ConnectivityManager::class.java)

    val library = RadioLibrary.open(appContext)
    val bands = SoundBands()

    /** Scadenza (epoch ms) del pass guadagnato con un video su una stazione, se c'e'. */
    var passUntil: (Int) -> Long? = { null }

    private val published = MutableStateFlow(RadioStatus(false, "", false, null))
    val status: StateFlow<RadioStatus> = published
    private var listener: ((RadioStatus) -> Unit)? = null

    private val refused = MutableSharedFlow<RadioStation>(extraBufferCapacity = 1)

    /** Stazioni Pro chieste senza averne diritto: chi mostra la radio apre la paywall. */
    val blocked: SharedFlow<RadioStation> = refused

    private var station: RadioStation? = null
    private var trackTitle: String? = null
    private var error: Int? = null
    private val reconnect = Reconnect()
    private var retryPending = false
    private var waitingForNetwork = false
    /** Alcuni indirizzi mentono sul formato: si riprova una volta con l'altro. */
    private var forcedMime: String? = null
    private val retry = Runnable { reload() }
    /** L'ultimo errore del player, per dire perche' la stazione non e' partita. */
    private var lastFailure: PlaybackException? = null
    private val stillSilent = Runnable {
        val station = station
        // Zittita da una telefonata non e' un guasto.
        val silenced = player.playbackSuppressionReason != Player.PLAYBACK_SUPPRESSION_REASON_NONE
        if (station != null && player.playWhenReady && !player.isPlaying && !silenced) Faults.report(Fault.RADIO_SILENT, station.name)
    }
    /** Le radio ancora da provare per il primo ascolto. */
    private var toTry: List<RadioStation> = emptyList()
    private val tooSlow = Runnable {
        if (!player.isPlaying && player.playWhenReady) {
            station?.let { Faults.report(Fault.RADIO_SILENT, "${it.name} first listen") }
            tryNext(toTry)
        }
    }

    private val player: ExoPlayer = ExoPlayer.Builder(appContext, renderers())
        .setMediaSourceFactory(
            DefaultMediaSourceFactory(appContext).setDataSourceFactory(
                DefaultHttpDataSource.Factory()
                    .setUserAgent("Talky")
                    .setAllowCrossProtocolRedirects(true)
                    .setConnectTimeoutMs(15_000)
                    .setReadTimeoutMs(15_000)
            )
        )
        .setAudioAttributes(
            AudioAttributes.Builder().setUsage(C.USAGE_MEDIA).setContentType(C.AUDIO_CONTENT_TYPE_MUSIC).build(),
            /* handleAudioFocus = */ true
        )
        .setHandleAudioBecomingNoisy(true)
        .setWakeMode(C.WAKE_MODE_NETWORK)
        .build()

    private var level = 1f

    /** Comandi da blocco schermo, cuffie e auto: avanti e indietro cambiano stazione. */
    val session: MediaSession

    var volume: Float
        get() = level
        set(value) {
            level = value.coerceIn(0f, 1f)
            player.volume = Silence.gain(level)
        }

    val streamKbps: Int?
        get() {
            val format = player.audioFormat ?: return null
            if (format.bitrate > 0) return format.bitrate / 1000
            val metadata = format.metadata ?: return null
            return (0 until metadata.length()).firstNotNullOfOrNull { metadata.get(it) as? IcyHeaders }
                ?.bitrate?.takeIf { it > 0 }?.div(1000)
        }

    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            handler.post { if (waitingForNetwork) reload() }
        }

        override fun onCapabilitiesChanged(network: Network, capabilities: NetworkCapabilities) {
            if (!capabilities.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)) return
            handler.post { if (waitingForNetwork) reload() }
        }
    }

    init {
        val audioSessionId = appContext.getSystemService(AudioManager::class.java).generateAudioSessionId()
        player.audioSessionId = audioSessionId
        RadioEqualizer.load(appContext)
        RadioEqualizer.attach(audioSessionId)
        player.addListener(PlayerEvents())
        val launch = appContext.packageManager.getLaunchIntentForPackage(appContext.packageName)
        session = MediaSession.Builder(appContext, Remote(player))
            .apply {
                if (launch != null) {
                    setSessionActivity(
                        PendingIntent.getActivity(appContext, 0, launch, PendingIntent.FLAG_IMMUTABLE)
                    )
                }
            }
            .build()
        // Android ne concede un numero limitato: senza, la radio non riparte da sola ma suona.
        runCatching { connectivity.registerDefaultNetworkCallback(networkCallback) }
            .onFailure { Faults.report(Fault.RADIO_STOPPED, "network callback", it) }
        scope.launch { ProStore.ownership.collect { RadioEqualizer.apply() } }
        scope.launch { Silence.on.collect { player.volume = Silence.gain(level) } }
        scope.launch {
            SleepTimer.shared.remaining.map { it != null }.distinctUntilChanged().collectLatest { running ->
                while (running) {
                    delay(1_000)
                    if (SleepTimer.shared.tick()) stop()
                }
            }
        }
    }

    fun setStatusListener(listener: (RadioStatus) -> Unit) {
        this.listener = listener
        listener(published.value)
    }

    fun playStation(station: RadioStation) {
        if (station.isLocked(ProStore.isPro, passUntil(station.id), System.currentTimeMillis())) {
            refused.tryEmit(station)
            return
        }
        if (station.id == this.station?.id && player.isPlaying) return
        stopTrying()
        this.station = station
        forcedMime = null
        reconnect.newStation()
        lastFailure = null
        library.recordPlay(station.id)
        load()
    }

    /**
     * La prima radio di chi non ne ha mai ascoltata una. Se in otto secondi non suona si passa alla
     * successiva: chi apre Talky per provarlo non deve trovare silenzio.
     */
    fun playFirst() = tryNext(library.firstStations())

    private fun tryNext(stations: List<RadioStation>) {
        val station = stations.firstOrNull() ?: return
        playStation(station)
        toTry = stations.drop(1)
        if (toTry.isNotEmpty()) handler.postDelayed(tooSlow, FIRST_PATIENCE_MS)
    }

    private fun stopTrying() {
        toTry = emptyList()
        handler.removeCallbacks(tooSlow)
    }

    /** Ferma lo stream ma tiene la stazione sul quadrante. */
    fun pause() {
        stopTrying()
        forgetRetry()
        player.pause()
        player.stop()
        publish()
    }

    /** Si riparte dal vivo, non da dove ci si era fermati. */
    fun resume() {
        if (station == null) {
            library.resumeStation(ProStore.isPro)?.let(::playStation)
        } else {
            reconnect.newStation()
            load()
        }
    }

    fun stop() {
        stopTrying()
        forgetRetry()
        station = null
        trackTitle = null
        error = null
        player.stop()
        player.clearMediaItems()
        bands.reset()
        publish()
    }

    fun jump(offset: Int) {
        library.stations().reachable(ProStore.isPro).step(station?.id, offset)?.let(::playStation)
    }

    fun isPlaying(): Boolean = published.value.isPlaying

    fun getCurrentStationId(): Int = station?.id ?: -1

    fun getNextStation(): RadioStation? = library.stations().reachable(ProStore.isPro).step(station?.id, 1)

    fun getPreviousStation(): RadioStation? = library.stations().reachable(ProStore.isPro).step(station?.id, -1)

    override fun close() {
        stop()
        SleepTimer.shared.cancel()
        scope.cancel()
        runCatching { connectivity.unregisterNetworkCallback(networkCallback) }
        handler.removeCallbacks(stillSilent)
        session.release()
        player.release()
        RadioEqualizer.release()
    }

    private fun load() {
        forgetRetry()
        val station = station ?: return
        error = null
        trackTitle = null
        bands.reset()
        player.setMediaItem(
            MediaItem.Builder()
                .setMediaId(station.id.toString())
                .setUri(station.streamUrl)
                .setMimeType(forcedMime)
                .setMediaMetadata(
                    // Niente "FM": lo stream arriva da internet, il telefono non riceve nessuna antenna.
                    MediaMetadata.Builder()
                        .setTitle(station.name)
                        .setArtist("${station.countryName()} · ${station.genre}")
                        .setAlbumTitle(appContext.getString(R.string.ios_radio_now_playing_album))
                        .setGenre(station.genre)
                        .build()
                )
                .build()
        )
        player.prepare()
        player.play()
        publish()
    }

    /** Il tentativo dopo una caduta: stesso stream, stessa stazione, contatore intatto. */
    private fun reload() {
        forgetRetry()
        if (station == null) return
        error = null
        // Fermo e di nuovo in punta: dopo una chiusura del server prepare() da solo non rilegge niente.
        player.stop()
        player.seekToDefaultPosition()
        player.prepare()
        player.play()
        publish()
    }

    private fun forgetRetry() {
        handler.removeCallbacks(retry)
        retryPending = false
        waitingForNetwork = false
    }

    private fun streamLost() {
        val station = station ?: return
        handler.removeCallbacks(stillSilent)
        if (toTry.isNotEmpty() && connectivity.activeNetwork != null) {
            Faults.report(Fault.RADIO_FAILED, "${station.name} ${lastFailure?.errorCodeName ?: "ended"}")
            return tryNext(toTry)
        }
        if (connectivity.activeNetwork == null) {
            waitingForNetwork = true
            error = R.string.radio_error_offline
        } else {
            val wait = reconnect.nextDelayMs()
            if (wait != null) {
                retryPending = true
                handler.postDelayed(retry, wait)
            } else if (!reachesInternet()) {
                // Un Wi-Fi che non porta a internet: si riparte quando torna, non si da' la colpa alla stazione.
                waitingForNetwork = true
                error = R.string.radio_error_offline
            } else {
                if (!reconnect.hasPlayed) library.failedToStart(station.id)
                Faults.report(
                    if (reconnect.hasPlayed) Fault.RADIO_STOPPED else Fault.RADIO_FAILED,
                    "${station.name} ${lastFailure?.errorCodeName ?: "ended"}"
                )
                error = R.string.radio_error_stream
            }
        }
        publish()
    }

    private fun reachesInternet() = connectivity.getNetworkCapabilities(connectivity.activeNetwork)
        ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true

    private fun publish() {
        val current = station
        val playing = current != null && player.isPlaying
        val buffering = current != null && !playing && (retryPending || waitingForNetwork ||
            (player.playWhenReady && player.playbackState == Player.STATE_BUFFERING) ||
            // Zittita da una telefonata o da un vocale: riprende da sola, e il servizio non deve chiudersi intanto.
            (player.playWhenReady && player.playbackSuppressionReason != Player.PLAYBACK_SUPPRESSION_REASON_NONE))
        val next = RadioStatus(
            isPlaying = playing,
            stationName = current?.name.orEmpty(),
            isBuffering = buffering,
            error = error,
            station = current,
            trackTitle = trackTitle
        )
        if (next == published.value) return
        published.value = next
        listener?.invoke(next)
    }

    private inner class PlayerEvents : Player.Listener {
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            val station = station
            if (isPlaying && station != null) {
                stopTrying()
                reconnect.playing()
                library.played(station.id)
                error = null
            }
            publish()
        }

        override fun onPlaybackStateChanged(playbackState: Int) {
            // Uno stream puo' restare in attesa per sempre senza dare errore.
            handler.removeCallbacks(stillSilent)
            if (playbackState == Player.STATE_BUFFERING) handler.postDelayed(stillSilent, Faults.PATIENCE_MS)
            // Una diretta non finisce: se il server chiude, e' caduta.
            if (playbackState == Player.STATE_ENDED) streamLost() else publish()
        }

        override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
            // Cuffie staccate o audio preso da un'altra app: niente tentativi alle spalle.
            if (!playWhenReady) forgetRetry()
            publish()
        }

        override fun onPlayerError(error: PlaybackException) {
            lastFailure = error
            when {
                error.errorCode == PlaybackException.ERROR_CODE_BEHIND_LIVE_WINDOW -> {
                    player.seekToDefaultPosition()
                    player.prepare()
                }
                forcedMime == null && error.errorCode == PlaybackException.ERROR_CODE_PARSING_MANIFEST_MALFORMED -> {
                    forcedMime = MimeTypes.AUDIO_MPEG
                    load()
                }
                forcedMime == null && error.errorCode == PlaybackException.ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED -> {
                    forcedMime = MimeTypes.APPLICATION_M3U8
                    load()
                }
                else -> streamLost()
            }
        }

        override fun onMetadata(metadata: Metadata) {
            for (i in 0 until metadata.length()) {
                val raw = when (val entry = metadata.get(i)) {
                    is IcyInfo -> entry.title
                    is TextInformationFrame -> entry.values.firstOrNull().takeIf { entry.id == "TIT2" }
                    else -> continue
                }
                trackTitle = raw?.trim()?.takeIf { it.isNotEmpty() && it != station?.name }
                publish()
            }
        }
    }

    /** Il player come lo vedono i comandi di sistema. */
    private inner class Remote(player: Player) : ForwardingSimpleBasePlayer(player) {
        override fun getState(): State {
            val state = super.getState()
            val commands = state.availableCommands.buildUpon()
                .addAll(
                    Player.COMMAND_SEEK_TO_NEXT,
                    Player.COMMAND_SEEK_TO_PREVIOUS,
                    Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM,
                    Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM
                )
                .build()
            return state.buildUpon().setAvailableCommands(commands).build()
        }

        override fun handleSetPlayWhenReady(playWhenReady: Boolean): ListenableFuture<*> {
            // Il nome semplice qui e' il pause() di Player, che torna in questa funzione all'infinito.
            if (playWhenReady) this@RadioManager.resume() else this@RadioManager.pause()
            return Futures.immediateVoidFuture()
        }

        override fun handleStop(): ListenableFuture<*> {
            this@RadioManager.stop()
            return Futures.immediateVoidFuture()
        }

        override fun handleSeek(mediaItemIndex: Int, positionMs: Long, seekCommand: Int): ListenableFuture<*> {
            when (seekCommand) {
                Player.COMMAND_SEEK_TO_NEXT, Player.COMMAND_SEEK_TO_NEXT_MEDIA_ITEM -> jump(1)
                Player.COMMAND_SEEK_TO_PREVIOUS, Player.COMMAND_SEEK_TO_PREVIOUS_MEDIA_ITEM -> jump(-1)
                // Una diretta non ha posizioni in cui saltare.
                else -> Unit
            }
            return Futures.immediateVoidFuture()
        }
    }

    /** Il player di sempre, con una derivazione sui campioni che vanno all'altoparlante. */
    private fun renderers() = object : DefaultRenderersFactory(appContext) {
        override fun buildAudioSink(
            context: Context,
            enableFloatOutput: Boolean,
            enableAudioOutputPlaybackParams: Boolean
        ): AudioSink = DefaultAudioSink.Builder(context)
            .setAudioProcessors(arrayOf<AudioProcessor>(TeeAudioProcessor(Tap())))
            .build()
    }

    private inner class Tap : TeeAudioProcessor.AudioBufferSink {
        private var rate = 0
        private var channels = 1
        private var encoding = C.ENCODING_INVALID
        private var deadAir = DeadAir()

        override fun flush(sampleRateHz: Int, channelCount: Int, encoding: Int) {
            rate = sampleRateHz
            channels = channelCount
            this.encoding = encoding
            deadAir = DeadAir()
        }

        override fun handleBuffer(buffer: ByteBuffer) {
            if (encoding != C.ENCODING_PCM_16BIT || rate <= 0) return
            val pcm = buffer.order(ByteOrder.nativeOrder()).asShortBuffer()
            val peak = (0 until pcm.remaining()).maxOfOrNull { abs(pcm.get(it).toInt()) } ?: return
            if (deadAir.passes(peak, pcm.remaining().toDouble() / channels / rate)) {
                handler.post { station?.let { Faults.report(Fault.RADIO_SILENT, "${it.name} dead air") } }
            }
            if (!bands.watched) return
            val mono = FloatArray(pcm.remaining() / channels) {
                var sum = 0
                repeat(channels) { sum += pcm.get() }
                sum / (channels * 32768f)
            }
            bands.ingest(mono, rate)
        }
    }
}
