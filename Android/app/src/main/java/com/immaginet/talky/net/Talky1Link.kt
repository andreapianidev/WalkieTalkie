package com.immaginet.talky.net

import android.os.ParcelFileDescriptor
import android.system.Os
import android.system.OsConstants
import com.immaginet.talky.protocol.MemoriaPonte
import com.immaginet.talky.protocol.PeerChannelPolicy
import com.immaginet.talky.protocol.TalkyFrameWriter
import com.immaginet.talky.protocol.TalkyMessage
import com.immaginet.talky.protocol.TalkyMessageType
import com.immaginet.talky.protocol.TalkyProtocol
import com.immaginet.talky.protocol.Trasmissione
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.Closeable
import java.io.DataInputStream
import java.io.DataOutputStream
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.ServerSocket
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit

data class CrossPlatformPeer(
    val uid: String,
    val name: String,
    val host: String,
    val port: Int,
    val channel: String,
    val serviceName: String? = null,
    /** Falso finche' e' solo visto in rete: a lui la voce non arriva. */
    val linked: Boolean = false
)

/**
 * Il collegamento TALKY1 senza niente di Android: socket, HELLO, frame, ponte,
 * giri di riprova. Lo usa [CrossPlatformWalkieManager] e, sulla JVM, la prova
 * `scripts/prova_talky1_jvm.py`.
 *
 * Lo stato vive tutto sul thread `talky1`, come la coda di rete di iOS: le
 * chiamate pubbliche ci si accodano e le notifiche partono da li'.
 */
class Talky1Link(
    val uid: String,
    private val deviceName: String,
    channel: String,
    private val listener: Listener
) : Closeable {

    interface Listener {
        /** [visible] sono i trovati e i collegati, [connected] quanti hanno fatto HELLO. */
        fun peersChanged(visible: List<CrossPlatformPeer>, connected: Int)
        /** Un pezzo di voce PCM16 da suonare, e chi la manda. */
        fun voice(pcm: ByteArray, talker: String)
        /** Un messaggio e' arrivato per intero. */
        fun heard(talker: String, pcm: ByteArray)
        fun failed(peer: CrossPlatformPeer?, motivo: Motivo?)
        /** Un collegamento e' caduto mentre gli si stava parlando. */
        fun voiceLost(reason: String) = Unit
        fun log(line: String)
    }

    private val net: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor { Thread(it, "talky1") }
    private val io: ExecutorService = Executors.newCachedThreadPool()
    private var server: ServerSocket? = null

    @Volatile
    private var channel = channel
    @Volatile
    private var generation = 0L

    private val links = LinkedHashMap<String, MutableList<Link>>()
    private val discovered = LinkedHashMap<String, CrossPlatformPeer>()
    private val dialing = HashSet<String>()
    private val failures = HashMap<String, Int>()
    private val memoria = MemoriaPonte()
    private var talking: Talk? = null
    private val waitingRelays = ArrayList<Relay>()

    private class InArrivo(
        /** null = versione senza ponte: si suona e basta. */
        val trasmissione: Trasmissione?,
        /** Android manda tanti frame fino ad AUDIO_END, iPhone e Mac uno solo se ci sta. */
        val flusso: Boolean,
        val attesi: Int,
        val doppione: Boolean
    ) {
        val pcm = ByteArrayOutputStream()
    }

    private class Relay(val trasmissione: Trasmissione, val pcm: ByteArray, val from: String, val at: Long)

    /** Una connessione con il suo thread di scrittura: un telefono fermo non blocca gli altri. */
    private inner class Link(
        val peer: CrossPlatformPeer,
        val socket: Socket,
        private val writer: TalkyFrameWriter,
        val generation: Long
    ) {
        var inArrivo: InArrivo? = null
        private val outbox = LinkedBlockingQueue<Array<out ByteArray>>(OUTBOX_LIMIT)
        private val writing = io.submit {
            try {
                while (true) writer.writeAll(*outbox.take())
            } catch (_: InterruptedException) {
                // Chiusura voluta.
            } catch (_: Exception) {
                lostWhileTalking("write")
            }
        }

        private fun lostWhileTalking(reason: String) = onNet {
            if (talking?.reaches(socket) == true) listener.voiceLost(reason)
            drop(this)
        }

        /** I frame di una chiamata escono di seguito: AUDIO_META resta attaccato al suo audio. */
        fun send(vararg frames: ByteArray) {
            if (!outbox.offer(frames)) lostWhileTalking("queue full")
        }

        fun close() {
            writing.cancel(true)
            // Il socket per primo: sblocca chi sta leggendo o scrivendo.
            runCatching { socket.close() }
        }
    }

    /** La nostra trasmissione: stesse connessioni dal META all'AUDIO_END. */
    inner class Talk internal constructor() {
        private var targets: List<Link> = emptyList()

        internal fun reaches(socket: Socket) = targets.any { it.socket === socket }

        internal fun open() {
            targets = links.values.map { it.last() }
            val trasmissione = Trasmissione.nuova(uid, deviceName.take(NAME_LIMIT), links.keys)
            // Se ci torna indietro da un ponte non va suonato a chi l'ha detto.
            memoria.segna(trasmissione.id)
            val meta = encode(
                TalkyMessage.audioMeta(
                    byteCount = CHUNK_BYTES,
                    sampleRate = TalkyProtocol.SAMPLE_RATE,
                    channels = TalkyProtocol.CHANNELS,
                    encoding = TalkyProtocol.PCM_ENCODING,
                    ponte = trasmissione.campi + (TalkyProtocol.Keys.STREAM to "1")
                )
            )
            targets.forEach { it.send(meta) }
        }

        fun frame(pcm: ByteArray) {
            if (pcm.isNotEmpty()) onNet { targets.forEach { it.send(pcm) } }
        }

        fun end() = onNet {
            val end = encode(TalkyMessage.audioEnd())
            targets.forEach { it.send(end) }
            if (talking === this) talking = null
            val cutoff = System.nanoTime() - TimeUnit.SECONDS.toNanos(RELAY_MAX_WAIT_SECONDS)
            waitingRelays.filter { it.at >= cutoff }.forEach(::relay)
            waitingRelays.clear()
        }
    }

    /** Apre la porta di ascolto e la restituisce. [bindTo] serve alle prove su localhost. */
    fun start(bindTo: InetAddress? = null): Int {
        val socket = ServerSocket(0, 16, bindTo)
        server = socket
        io.execute {
            while (!socket.isClosed) {
                val client = runCatching { socket.accept() }.getOrNull() ?: continue
                io.execute { handshake(client, dialed = null) }
            }
        }
        net.scheduleWithFixedDelay({
            val beat = encode(TalkyMessage.heartbeat())
            links.values.flatten().forEach { it.send(beat) }
        }, HEARTBEAT_SECONDS, HEARTBEAT_SECONDS, TimeUnit.SECONDS)
        return socket.localPort
    }

    /** Un servizio TALKY1 risolto: si chiama, se non siamo gia' collegati. */
    fun discovered(peer: CrossPlatformPeer) = onNet {
        if (peer.uid == uid) return@onNet
        if (!PeerChannelPolicy.matches(channel, peer.channel)) {
            if (discovered.remove(peer.uid) != null) publish()
            return@onNet
        }
        val old = discovered.put(peer.uid, peer)
        // Un indirizzo nuovo merita una serie nuova di giri.
        if (old != null && (old.host != peer.host || old.port != peer.port)) failures.remove(peer.uid)
        publish()
        if ((failures[peer.uid] ?: 0) < Tentativi.MASSIMO) dial(peer)
    }

    /** Sparito dalla ricerca: le connessioni vive restano, come su iOS. */
    fun lost(serviceName: String) = onNet {
        val gone = discovered.values.filter { it.serviceName == serviceName }.map { it.uid }
        gone.forEach {
            discovered.remove(it)
            failures.remove(it)
        }
        if (gone.isNotEmpty()) publish()
    }

    /** Cambio di canale o di rete: si chiude tutto, il chiamante rifa' la ricerca. */
    fun reset(newChannel: String = channel) = onNet {
        channel = newChannel
        generation++
        links.values.flatten().forEach {
            abandon(it)
            it.close()
        }
        links.clear()
        discovered.clear()
        dialing.clear()
        failures.clear()
        waitingRelays.clear()
        talking = null
        listener.failed(null, null)
        publish()
    }

    /** null se non c'e' nessuno a cui parlare. */
    fun talk(): Talk? = runCatching {
        net.submit<Talk?> {
            if (links.isEmpty()) null else Talk().also {
                talking = it
                it.open()
            }
        }.get()
    }.getOrNull()

    override fun close() {
        reset()
        onNet {
            runCatching { server?.close() }
            server = null
        }
        net.shutdown()
        net.awaitTermination(1, TimeUnit.SECONDS)
        io.shutdownNow()
    }

    private fun dial(peer: CrossPlatformPeer) {
        if (peer.uid in links || isFull(peer.uid) || !dialing.add(peer.uid)) return
        io.execute {
            val socket = Socket()
            try {
                socket.connect(InetSocketAddress(peer.host, peer.port), HANDSHAKE_TIMEOUT_MS)
                handshake(socket, peer)
            } catch (error: Exception) {
                runCatching { socket.close() }
                onNet { dialFailed(peer, error) }
            }
        }
    }

    /** Vale per chi chiama e per chi risponde: HELLO subito, poi si aspetta il suo. */
    private fun handshake(socket: Socket, dialed: CrossPlatformPeer?) {
        val generationAtStart = generation
        val channelAtStart = channel
        try {
            socket.soTimeout = HANDSHAKE_TIMEOUT_MS
            socket.tcpNoDelay = true
            socket.keepAlive = true
            noticeSilence(socket)
            val writer = TalkyFrameWriter(DataOutputStream(BufferedOutputStream(socket.getOutputStream())))
            val input = DataInputStream(BufferedInputStream(socket.getInputStream()))
            writer.write(encode(TalkyMessage.hello(uid, deviceName.take(NAME_LIMIT), channelAtStart)))

            val hello = TalkyProtocol.decodeLine(readFrame(input).toString(Charsets.UTF_8))
            require(hello?.type == TalkyMessageType.HELLO) { "no HELLO" }
            val host = socket.inetAddress.hostAddress.orEmpty()
            val peer = CrossPlatformPeer(
                uid = hello.fields[TalkyProtocol.Keys.UID] ?: dialed?.uid ?: "$host:${socket.port}",
                name = (hello.fields[TalkyProtocol.Keys.NAME] ?: dialed?.name ?: host).take(NAME_LIMIT),
                host = dialed?.host ?: host,
                port = dialed?.port ?: socket.port,
                channel = hello.fields[TalkyProtocol.Keys.CHANNEL] ?: TalkyProtocol.DEFAULT_CHANNEL,
                serviceName = dialed?.serviceName
            )
            socket.soTimeout = 0
            val link = net.submit<Link?> {
                dialed?.let { dialing.remove(it.uid) }
                install(peer, socket, writer, generationAtStart)
            }.get()
            if (link == null) socket.close() else read(link, input)
        } catch (error: Exception) {
            runCatching { socket.close() }
            if (dialed != null) onNet { dialFailed(dialed, error) }
        }
    }

    /** Di suo il keepalive parte dopo due ore: cosi' chi esce dal Wi-Fi senza salutare cade dopo 90 s di silenzio. */
    private fun noticeSilence(socket: Socket) {
        runCatching {
            ParcelFileDescriptor.fromSocket(socket).use {
                Os.setsockoptInt(it.fileDescriptor, OsConstants.IPPROTO_TCP, TCP_KEEPIDLE, 30)
                Os.setsockoptInt(it.fileDescriptor, OsConstants.IPPROTO_TCP, TCP_KEEPINTVL, 10)
                Os.setsockoptInt(it.fileDescriptor, OsConstants.IPPROTO_TCP, TCP_KEEPCNT, 6)
                // Con un battito o una voce senza risposta Linux non fa partire il keepalive e insiste un quarto d'ora.
                Os.setsockoptInt(it.fileDescriptor, OsConstants.IPPROTO_TCP, TCP_USER_TIMEOUT, 90_000)
            }
        }
    }

    private fun install(peer: CrossPlatformPeer, socket: Socket, writer: TalkyFrameWriter, since: Long): Link? {
        val current = PeerChannelPolicy.matchesSnapshot(channel, generation, peer.channel, since)
        if (!current || peer.uid == uid || isFull(peer.uid)) return null
        val link = Link(peer, socket, writer, since)
        val alive = links.getOrPut(peer.uid) { mutableListOf() }
        // Con iPhone, Mac e Android ci si chiama a vicenda: le connessioni si
        // tengono tutte, perche' l'altro lato puo' chiuderne una qualsiasi. Si
        // scrive sull'ultima, si legge da tutte.
        alive.add(link)
        if (alive.size > LINKS_PER_PEER) alive.removeAt(0).also(::abandon).close()
        failures.remove(peer.uid)
        listener.failed(peer, null)
        listener.log("link up ${peer.name}")
        publish()
        return link
    }

    private fun isFull(peerUid: String) = peerUid !in links && links.size >= MAX_DEVICES - 1

    private fun dialFailed(peer: CrossPlatformPeer, error: Exception) {
        dialing.remove(peer.uid)
        if (peer.uid in links || discovered[peer.uid] != peer) return
        val done = (failures[peer.uid] ?: 0) + 1
        failures[peer.uid] = done
        listener.log("dial failed ${peer.name}: ${error.message}")
        if (done >= Tentativi.MASSIMO) {
            listener.failed(peer, if (error is SocketTimeoutException) Motivo.SCADUTO else Motivo.NEGOZIAZIONE)
        } else {
            retry(peer, done + 1)
        }
    }

    private fun retry(peer: CrossPlatformPeer, attempt: Int) {
        val since = generation
        net.schedule({
            if (since == generation && discovered[peer.uid] == peer) dial(peer)
        }, Tentativi.attesaMillis(attempt), TimeUnit.MILLISECONDS)
    }

    private fun read(link: Link, input: DataInputStream) {
        try {
            while (true) {
                val frame = readFrame(input)
                onNet { handle(link, frame) }
            }
        } catch (_: Exception) {
            onNet { drop(link) }
        }
    }

    private fun readFrame(input: DataInputStream): ByteArray {
        val length = input.readInt()
        require(length in 1..TalkyFrameWriter.MAX_PAYLOAD_BYTES) { "bad frame length $length" }
        return ByteArray(length).also(input::readFully)
    }

    private fun handle(link: Link, frame: ByteArray) {
        if (link.generation != generation || links[link.peer.uid]?.contains(link) != true) return
        if (!TalkyProtocol.isControlFrame(frame)) return audio(link, frame)
        val message = TalkyProtocol.decodeLine(frame.toString(Charsets.UTF_8)) ?: return
        when (message.type) {
            TalkyMessageType.HELLO -> {
                val theirs = message.fields[TalkyProtocol.Keys.CHANNEL]
                if (!PeerChannelPolicy.matches(channel, theirs)) drop(link)
            }
            TalkyMessageType.AUDIO_META -> {
                // Un messaggio rimasto aperto (flusso senza AUDIO_END) si chiude qui.
                conclude(link)
                val trasmissione = Trasmissione.daCampi(message.fields)
                link.inArrivo = InArrivo(
                    trasmissione = trasmissione,
                    flusso = message.fields[TalkyProtocol.Keys.STREAM] == "1",
                    attesi = message.fields[TalkyProtocol.Keys.BYTE_COUNT]?.toIntOrNull() ?: 0,
                    doppione = trasmissione != null && !memoria.inizia(trasmissione.id)
                )
            }
            TalkyMessageType.AUDIO_END -> conclude(link)
            TalkyMessageType.INVITE -> link.send(encode(TalkyMessage(TalkyMessageType.ACCEPT)))
            TalkyMessageType.HEARTBEAT, TalkyMessageType.ACCEPT -> Unit
        }
    }

    private fun audio(link: Link, frame: ByteArray) {
        val current = link.inArrivo
        if (current?.doppione == true) return
        listener.voice(frame, talker(link, current))
        if (current == null) return
        val room = TalkyProtocol.MAX_MESSAGE_BYTES - current.pcm.size()
        if (room > 0) current.pcm.write(frame, 0, minOf(room, frame.size))
        if (!current.flusso && current.pcm.size() >= current.attesi) conclude(link)
    }

    /** Attraverso un ponte parla l'origine, non il telefono collegato. */
    private fun talker(link: Link, message: InArrivo?): String =
        message?.trasmissione?.nomeOrigine?.ifEmpty { null } ?: link.peer.name

    private fun conclude(link: Link) {
        val done = link.inArrivo ?: return
        link.inArrivo = null
        if (done.doppione || done.pcm.size() == 0) {
            if (!done.doppione) done.trasmissione?.let { memoria.abbandona(it.id) }
            return
        }
        val pcm = done.pcm.toByteArray()
        listener.heard(talker(link, done), pcm)
        val trasmissione = done.trasmissione ?: return
        // Da qui le altre copie sono doppioni; prima no, perche' se questa si
        // fosse interrotta una copia intera da un altro ponte doveva passare.
        memoria.completa(trasmissione.id)
        if (trasmissione.ttl <= 1) return
        val relay = Relay(trasmissione, pcm, link.peer.uid, System.nanoTime())
        // Mai dentro il nostro flusso: si aspetta che il tasto venga lasciato.
        if (talking == null) relay(relay) else waitingRelays.add(relay)
    }

    private fun relay(relay: Relay) {
        val targets = links.filterKeys {
            it != relay.from && Trasmissione.idCorto(it) !in relay.trasmissione.raggiunti
        }
        if (targets.isEmpty()) return
        val pieces = (0 until relay.pcm.size step TalkyFrameWriter.MAX_PAYLOAD_BYTES).map {
            relay.pcm.copyOfRange(it, minOf(it + TalkyFrameWriter.MAX_PAYLOAD_BYTES, relay.pcm.size))
        }
        val copy = relay.trasmissione.perIlPonte(uid, relay.from, targets.keys)
        val meta = encode(
            TalkyMessage.audioMeta(
                byteCount = relay.pcm.size,
                sampleRate = TalkyProtocol.SAMPLE_RATE,
                channels = TalkyProtocol.CHANNELS,
                encoding = TalkyProtocol.PCM_ENCODING,
                ponte = if (pieces.size > 1) copy.campi + (TalkyProtocol.Keys.STREAM to "1") else copy.campi
            )
        )
        val end = if (pieces.size > 1) listOf(encode(TalkyMessage.audioEnd())) else emptyList()
        val frames = (listOf(meta) + pieces + end).toTypedArray()
        targets.values.forEach { it.last().send(*frames) }
        listener.log("relayed to ${targets.size}")
    }

    /** La connessione si chiude a meta' messaggio: una copia intera da un altro ponte passera'. */
    private fun abandon(link: Link) {
        val left = link.inArrivo ?: return
        link.inArrivo = null
        if (!left.doppione) left.trasmissione?.let { memoria.abbandona(it.id) }
    }

    private fun drop(link: Link) {
        val alive = links[link.peer.uid] ?: return
        if (!alive.remove(link)) return
        abandon(link)
        link.close()
        if (alive.isNotEmpty()) return
        links.remove(link.peer.uid)
        listener.log("link down ${link.peer.name}")
        publish()
        // Era un collegamento vero: serie nuova.
        failures.remove(link.peer.uid)
        discovered[link.peer.uid]?.let { retry(it, 1) }
    }

    private fun publish() {
        val connected = links.values.map { alive ->
            alive.last().peer.let { it.copy(serviceName = it.serviceName ?: discovered[it.uid]?.serviceName, linked = true) }
        }
        listener.peersChanged(connected + discovered.values.filter { it.uid !in links }, links.size)
    }

    private fun encode(message: TalkyMessage): ByteArray = TalkyProtocol.encodeLine(message).toByteArray()

    private fun onNet(action: () -> Unit) {
        try {
            net.execute(action)
        } catch (_: RejectedExecutionException) {
            // Arrivato dopo close(): non c'e' piu' niente da aggiornare.
        }
    }

    companion object {
        /** Telefoni in conversazione, compreso questo: il massimo di una sessione Multipeer. */
        const val MAX_DEVICES = 8

        /** 2048 campioni, circa 43 ms. */
        const val CHUNK_BYTES = 4096

        const val HANDSHAKE_TIMEOUT_MS = 10_000
        private const val HEARTBEAT_SECONDS = 10L
        // linux/tcp.h, OsConstants non li ha.
        private const val TCP_KEEPIDLE = 4
        private const val TCP_KEEPINTVL = 5
        private const val TCP_KEEPCNT = 6
        private const val TCP_USER_TIMEOUT = 18
        private const val RELAY_MAX_WAIT_SECONDS = 150L
        private const val LINKS_PER_PEER = 4
        private const val OUTBOX_LIMIT = 512
        private const val NAME_LIMIT = 64
    }
}
