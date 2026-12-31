package com.immaginet.talky.net

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.net.NetworkRequest
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import android.net.wifi.WifiManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import androidx.annotation.RequiresApi
import androidx.annotation.StringRes
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.ContextCompat
import com.immaginet.talky.R
import com.immaginet.talky.audio.AudioManager
import com.immaginet.talky.audio.LastVoice
import com.immaginet.talky.audio.RemoteAudioPolicy
import com.immaginet.talky.channels.PrivateChannels
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import com.immaginet.talky.history.TransmissionLog
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.protocol.TalkyProtocol
import com.immaginet.talky.recordings.RecordingShelf
import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.File
import java.net.Inet4Address
import java.net.InetAddress
import java.util.UUID
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

sealed interface TransmissionStartResult {
    data object Started : TransmissionStartResult
    data object NoPeer : TransmissionStartResult
    data object PermissionDenied : TransmissionStartResult
    data object AlreadyTransmitting : TransmissionStartResult
    data object Receiving : TransmissionStartResult
}

/**
 * La parte Android del walkie: NSD, Wi-Fi, microfono e altoparlante attorno a
 * [Talky1Link]. Si usa dal thread principale.
 */
class CrossPlatformWalkieManager(
    context: Context
) : Closeable {
    private val appContext = context.applicationContext
    private val nsdManager = appContext.getSystemService(NsdManager::class.java)
    private val connectivity = appContext.getSystemService(ConnectivityManager::class.java)
    private val multicastLock = appContext.getSystemService(WifiManager::class.java)
        ?.createMulticastLock("talky-mdns")
        ?.apply { setReferenceCounted(false) }
    private val main = Handler(Looper.getMainLooper())
    private val capture = Executors.newSingleThreadExecutor()
    // Sempre lo stesso: con un'identita' nuova a ogni avvio gli altri vedrebbero anche il Talky di prima
    // finche' l'annuncio non scade. Fuori dai backup, o due telefoni avrebbero la stessa.
    private val uid = File(appContext.noBackupFilesDir, "talky-uid").run {
        if (!exists()) writeText(UUID.randomUUID().toString())
        readText()
    }
    private val deviceName = "${Build.MANUFACTURER} ${Build.MODEL}".trim()
    private val serviceName = "Talky Android ${uid.take(4)}"
    private val history = TransmissionLog.of(appContext)
    private val recordings = RecordingShelf.of(appContext)

    var currentChannel by mutableStateOf(PrivateChannels.of(appContext).channelId)
        private set

    /** La risorsa, non il testo: la lingua puo' cambiare con la rete accesa. */
    @get:StringRes
    var status by mutableIntStateOf(R.string.status_stopped)
        private set

    var isConnected by mutableStateOf(false)
        private set

    var remoteAudioActive by mutableStateOf(false)
        private set

    /** Falso senza Wi-Fi o Ethernet: e' la prima causa da dire a chi non trova nessuno. */
    var onLocalNetwork by mutableStateOf(true)
        private set

    /** [SystemClock.elapsedRealtime] dell'inizio della ricerca in corso. */
    var searchStartedAt by mutableLongStateOf(0L)
        private set

    /** Il telefono trovato che non si e' collegato dopo tutti i giri, con il motivo. */
    var failedPeer by mutableStateOf<Pair<CrossPlatformPeer, Motivo>?>(null)
        private set

    var connectedCount by mutableIntStateOf(0)
        private set

    val discoveredPeers = mutableStateListOf<CrossPlatformPeer>()
    val connectedPeers by derivedStateOf { discoveredPeers.filter { it.linked } }
    val events = mutableStateListOf<String>()

    /** Chi si sta sentendo, null quando nessuno parla. */
    var talker by mutableStateOf<String?>(null)
        private set

    val lastVoice = LastVoice(appContext)

    private val audioManager = AudioManager(appContext) { heard ->
        main.post {
            if (heard != null) lastVoice.stop()
            talker = heard
            remoteAudioActive = heard != null
        }
    }
    private var link: Talky1Link? = null
    private var port = 0
    private var onTransmissionStateChanged: ((Boolean) -> Unit)? = null
    private var talkKey: AtomicBoolean? = null

    private var registrationListener: NsdManager.RegistrationListener? = null
    private var discoveryListener: NsdManager.DiscoveryListener? = null
    private val serviceCallbacks = HashMap<String, NsdManager.ServiceInfoCallback>()
    /** Android 13 risolve un servizio per volta: gli altri aspettano qui. */
    private val resolveQueue = ArrayDeque<NsdServiceInfo>()
    private var resolving = false
    /** Una risposta arrivata dopo la scadenza, o dopo una ricerca nuova, non conta piu'. */
    private var resolveRound = 0
    private var restarts = 0
    private var lastRestartAt: Long? = null
    private var networkCallbackRegistered = false
    private val localNetworks = HashSet<Network>()
    /** L'ultima del Wi-Fi, letta anche dai thread che chiamano gli altri telefoni. */
    @Volatile private var wifi: Network? = null

    private val searchWatch = object : Runnable {
        override fun run() {
            val now = SystemClock.elapsedRealtime()
            if (discoveredPeers.isEmpty() &&
                RipartenzaRicerca.tocca(searchStartedAt, lastRestartAt, restarts, now)
            ) {
                restarts++
                lastRestartAt = now
                log("search restart $restarts")
                restartSearch()
            }
            main.postDelayed(this, 1_000)
        }
    }

    private val networkCallback = object : ConnectivityManager.NetworkCallback() {
        override fun onAvailable(network: Network) {
            main.post {
                val changed = localNetworks.add(network)
                wifi = network
                val wasOffline = !onLocalNetwork
                onLocalNetwork = true
                // La prima rete notificata e' quella su cui siamo gia' partiti.
                if (changed && (wasOffline || localNetworks.size > 1)) rejoin()
            }
        }

        override fun onLost(network: Network) {
            main.post {
                localNetworks.remove(network)
                wifi = localNetworks.lastOrNull()
                if (localNetworks.isEmpty()) {
                    onLocalNetwork = false
                    rejoin()
                }
            }
        }
    }

    val isRunning get() = link != null

    /** Partito a meta' non serve a nessuno: si richiude tutto e si racconta. */
    fun start() {
        if (link != null) return
        try {
            open()
        } catch (refused: Exception) {
            log("start failed ${refused.message}")
            Faults.report(Fault.SEARCH_FAILED, "start", refused)
            suspendNetwork()
        }
    }

    private fun open() {
        multicastLock?.acquire()
        val fresh = Talky1Link(uid, deviceName, currentChannel, linkListener(), prepare = { socket ->
            // Con una VPN che lo vieta si prova lo stesso dalla rete predefinita.
            runCatching { wifi?.bindSocket(socket) }
        })
        link = fresh
        port = fresh.start()
        status = R.string.status_advertising
        onLocalNetwork = connectivity.getNetworkCapabilities(connectivity.activeNetwork)?.let {
            it.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                it.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
        } ?: false
        localNetworks.clear()
        wifi = null
        connectivity.registerNetworkCallback(
            NetworkRequest.Builder()
                .addTransportType(NetworkCapabilities.TRANSPORT_WIFI)
                .addTransportType(NetworkCapabilities.TRANSPORT_ETHERNET)
                .build(),
            networkCallback
        )
        networkCallbackRegistered = true
        newSearch()
        register()
        discover()
        main.postDelayed(searchWatch, 1_000)
        log("start on channel $currentChannel")
    }

    fun setChannel(newChannel: String) {
        if (newChannel == currentChannel) return
        stopTransmitting()
        audioManager.hush()
        currentChannel = newChannel
        PrivateChannels.of(appContext).channelId = newChannel
        if (link == null) start() else rejoin()
    }

    /** "Cerca di nuovo": righe ferme pulite e ricerca da capo. */
    fun searchAgain() = rejoinIfIdle()

    fun suspendNetwork() {
        stopTransmitting()
        lastVoice.stop()
        audioManager.hush()
        stopSearch()
        main.removeCallbacks(searchWatch)
        if (networkCallbackRegistered) {
            connectivity.unregisterNetworkCallback(networkCallback)
            networkCallbackRegistered = false
        }
        link?.close()
        link = null
        if (multicastLock?.isHeld == true) multicastLock.release()
        discoveredPeers.clear()
        connectedCount = 0
        isConnected = false
        failedPeer = null
        status = R.string.status_stopped
    }

    fun setTransmissionStateListener(listener: ((Boolean) -> Unit)?) {
        onTransmissionStateChanged = listener
    }

    fun startTransmitting(): TransmissionStartResult {
        if (ContextCompat.checkSelfPermission(appContext, Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return TransmissionStartResult.PermissionDenied
        }
        val link = link
        if (link == null || !isConnected) return TransmissionStartResult.NoPeer
        if (talkKey?.get() == true) return TransmissionStartResult.AlreadyTransmitting
        if (!RemoteAudioPolicy.canStartTransmission(remoteAudioActive)) {
            return TransmissionStartResult.Receiving
        }

        lastVoice.stop()
        val key = AtomicBoolean(true)
        talkKey = key
        onTransmissionStateChanged?.invoke(true)
        capture.execute {
            val talk = link.talk()
            // Il tasto si apre solo con qualcuno collegato: se n'e' andato in quell'istante.
            if (talk == null) Faults.report(Fault.VOICE_NOT_SENT, "nobody left")
            val own = ByteArrayOutputStream().takeIf { ProStore.isPro }
            try {
                if (talk != null) {
                    audioManager.capture(TalkyProtocol.MAX_MESSAGE_BYTES, key::get) { chunk ->
                        talk.frame(chunk)
                        own?.write(chunk)
                    }
                }
            } catch (error: Exception) {
                main.post { log("microphone: ${error.message}") }
                Faults.report(Fault.MIC_FAILED, "walkie", error)
            } finally {
                talk?.end()
                // Limite di durata o microfono perso: il tasto risulta lasciato.
                key.set(false)
                // Se intanto e' partita un'altra trasmissione, lo stato e' suo.
                main.post { if (talkKey === key) onTransmissionStateChanged?.invoke(false) }
                if (own != null && own.size() > 0) recordings.save(own.toByteArray())
            }
        }
        return TransmissionStartResult.Started
    }

    fun stopTransmitting() {
        if (talkKey?.getAndSet(false) == true) onTransmissionStateChanged?.invoke(false)
    }

    override fun close() {
        suspendNetwork()
        audioManager.close()
        capture.shutdown()
    }

    private fun linkListener() = object : Talky1Link.Listener {
        override fun peersChanged(visible: List<CrossPlatformPeer>, connected: Int) {
            main.post {
                if (link == null) return@post
                discoveredPeers.clear()
                discoveredPeers.addAll(visible)
                connectedCount = connected
                isConnected = connected > 0
            }
        }

        override fun voice(pcm: ByteArray, talker: String) {
            audioManager.play(pcm, talker)
        }

        override fun heard(talker: String, pcm: ByteArray) {
            history.add(talker, pcm.size)
            main.post { lastVoice.keep(pcm, talker) }
        }

        override fun voiceLost(reason: String) = Faults.report(Fault.VOICE_NOT_SENT, "talky1 $reason")
        override fun voiceUnconfirmed(reason: String) = Faults.report(Fault.VOICE_UNCONFIRMED, "talky1 $reason")

        override fun failed(peer: CrossPlatformPeer?, motivo: Motivo?) {
            if (motivo != null) Faults.report(Fault.LINK_GAVE_UP, "talky1 ${motivo.name.lowercase()}")
            main.post {
                if (peer != null && motivo != null) {
                    failedPeer = peer to motivo
                } else if (peer == null || failedPeer?.first?.uid == peer.uid) {
                    failedPeer = null
                }
            }
        }

        override fun log(line: String) {
            main.post { this@CrossPlatformWalkieManager.log(line) }
        }
    }

    private fun newSearch() {
        searchStartedAt = SystemClock.elapsedRealtime()
        restarts = 0
        lastRestartAt = null
    }

    /** Rete o canale cambiati: connessioni chiuse, annuncio e ricerca rifatti. */
    private fun rejoin() {
        val link = link ?: return
        stopTransmitting()
        link.reset(currentChannel)
        discoveredPeers.clear()
        connectedCount = 0
        isConnected = false
        newSearch()
        restartSearch()
    }

    private fun rejoinIfIdle() {
        if (!isConnected) return rejoin()
        failedPeer = null
        newSearch()
        restartSearch()
    }

    private fun restartSearch() {
        stopSearch()
        register()
        discover()
    }

    private fun register() {
        val info = NsdServiceInfo().apply {
            serviceName = this@CrossPlatformWalkieManager.serviceName
            serviceType = TalkyProtocol.SERVICE_TYPE
            setPort(this@CrossPlatformWalkieManager.port)
            setAttribute(TalkyProtocol.TXT_PROTOCOL_KEY, TalkyProtocol.TXT_PROTOCOL_VALUE)
            setAttribute(TalkyProtocol.Keys.UID, uid)
            setAttribute(TalkyProtocol.Keys.NAME, deviceName.take(64))
            setAttribute(TalkyProtocol.Keys.CHANNEL, currentChannel)
        }
        val listener = object : NsdManager.RegistrationListener {
            override fun onServiceRegistered(info: NsdServiceInfo) = Unit
            override fun onServiceUnregistered(info: NsdServiceInfo) = Unit
            override fun onUnregistrationFailed(info: NsdServiceInfo, errorCode: Int) = Unit

            override fun onRegistrationFailed(info: NsdServiceInfo, errorCode: Int) {
                main.post {
                    if (registrationListener !== this) return@post
                    log("publish failed $errorCode")
                    Faults.report(Fault.SEARCH_FAILED, "publish $errorCode")
                    registrationListener = null
                    main.postDelayed({
                        if (link != null && registrationListener == null) register()
                    }, NSD_RETRY_MS)
                }
            }
        }
        registrationListener = listener
        runCatching { nsdManager.registerService(info, NsdManager.PROTOCOL_DNS_SD, listener) }
            .onFailure {
                log("publish failed ${it.message}")
                Faults.report(Fault.SEARCH_FAILED, "publish", it)
            }
    }

    private fun discover() {
        val listener = object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(serviceType: String) = Unit
            override fun onDiscoveryStopped(serviceType: String) = Unit
            override fun onStopDiscoveryFailed(serviceType: String, errorCode: Int) = Unit

            override fun onServiceFound(serviceInfo: NsdServiceInfo) {
                main.post {
                    if (discoveryListener === this && !serviceInfo.serviceName.startsWith(serviceName)) {
                        resolve(serviceInfo)
                    }
                }
            }

            override fun onServiceLost(serviceInfo: NsdServiceInfo) {
                main.post { link?.lost(serviceInfo.serviceName) }
            }

            override fun onStartDiscoveryFailed(serviceType: String, errorCode: Int) {
                main.post {
                    if (discoveryListener !== this) return@post
                    log("search failed $errorCode")
                    Faults.report(Fault.SEARCH_FAILED, "search $errorCode")
                    discoveryListener = null
                    main.postDelayed({
                        if (link != null && discoveryListener == null) discover()
                    }, NSD_RETRY_MS)
                }
            }
        }
        discoveryListener = listener
        runCatching {
            nsdManager.discoverServices(TalkyProtocol.SERVICE_TYPE, NsdManager.PROTOCOL_DNS_SD, listener)
        }.onFailure {
            log("search failed ${it.message}")
            Faults.report(Fault.SEARCH_FAILED, "search", it)
        }
    }

    private fun stopSearch() {
        discoveryListener?.let { runCatching { nsdManager.stopServiceDiscovery(it) } }
        discoveryListener = null
        registrationListener?.let { runCatching { nsdManager.unregisterService(it) } }
        registrationListener = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) unwatchServices()
        resolveQueue.clear()
        resolving = false
        resolveRound++
    }

    private fun resolve(info: NsdServiceInfo) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            watchService(info)
        } else {
            resolveQueue.addLast(info)
            resolveNext()
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun watchService(info: NsdServiceInfo) {
        val name = info.serviceName
        if (name in serviceCallbacks) return
        val callback = object : NsdManager.ServiceInfoCallback {
            override fun onServiceInfoCallbackRegistrationFailed(errorCode: Int) {
                serviceCallbacks.remove(name)
                log("resolve failed $name $errorCode")
                Faults.report(Fault.SEARCH_FAILED, "resolve $errorCode")
            }

            override fun onServiceUpdated(info: NsdServiceInfo) {
                resolved(info, info.hostAddresses)
            }

            override fun onServiceLost() {
                link?.lost(name)
            }

            override fun onServiceInfoCallbackUnregistered() = Unit
        }
        serviceCallbacks[name] = callback
        runCatching {
            nsdManager.registerServiceInfoCallback(info, ContextCompat.getMainExecutor(appContext), callback)
        }.onFailure {
            serviceCallbacks.remove(name)
            Faults.report(Fault.SEARCH_FAILED, "resolve", it)
        }
    }

    @RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
    private fun unwatchServices() {
        serviceCallbacks.values.forEach {
            runCatching { nsdManager.unregisterServiceInfoCallback(it) }
        }
        serviceCallbacks.clear()
    }

    @Suppress("DEPRECATION")
    private fun resolveNext(attempt: Int = 1) {
        if (resolving) return
        val info = resolveQueue.removeFirstOrNull() ?: return
        resolving = true
        val mine = ++resolveRound
        // Android a volte non risponde affatto, e gli altri telefoni restavano in fila per sempre.
        main.postDelayed({
            if (resolveRound == mine && resolving) {
                Faults.report(Fault.SEARCH_FAILED, "resolve timeout")
                resolving = false
                resolveNext()
            }
        }, RESOLVE_TIMEOUT_MS)
        nsdManager.resolveService(
            info,
            object : NsdManager.ResolveListener {
                override fun onResolveFailed(info: NsdServiceInfo, errorCode: Int) {
                    main.post {
                        if (resolveRound != mine) return@post
                        resolving = false
                        val again = attempt < Tentativi.MASSIMO
                        if (again) resolveQueue.addFirst(info) else Faults.report(Fault.SEARCH_FAILED, "resolve $errorCode")
                        val next = if (again) attempt + 1 else 1
                        main.postDelayed({ resolveNext(next) }, Tentativi.attesaMillis(attempt + 1))
                    }
                }

                override fun onServiceResolved(info: NsdServiceInfo) {
                    main.post {
                        if (resolveRound != mine) return@post
                        resolving = false
                        resolved(info, listOfNotNull(info.host))
                        resolveNext()
                    }
                }
            }
        )
    }

    private fun resolved(info: NsdServiceInfo, addresses: List<InetAddress>) {
        fun text(key: String) = info.attributes[key]?.toString(Charsets.UTF_8)
        if (text(TalkyProtocol.TXT_PROTOCOL_KEY) != TalkyProtocol.TXT_PROTOCOL_VALUE) return
        // Un IPv6 link-local senza interfaccia non si chiama: prima l'IPv4.
        val host = (addresses.firstOrNull { it is Inet4Address } ?: addresses.firstOrNull())
            ?.hostAddress ?: return
        link?.discovered(
            CrossPlatformPeer(
                uid = text(TalkyProtocol.Keys.UID) ?: info.serviceName,
                name = text(TalkyProtocol.Keys.NAME) ?: info.serviceName,
                host = host,
                port = info.port,
                channel = text(TalkyProtocol.Keys.CHANNEL) ?: TalkyProtocol.DEFAULT_CHANNEL,
                serviceName = info.serviceName
            )
        )
    }

    private fun log(line: String) {
        events.add(line)
        if (events.size > 80) events.removeRange(0, events.size - 80)
    }

    private companion object {
        const val NSD_RETRY_MS = 3_000L
        const val RESOLVE_TIMEOUT_MS = 10_000L
    }
}
