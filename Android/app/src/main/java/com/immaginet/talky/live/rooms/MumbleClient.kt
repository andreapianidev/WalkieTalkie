package com.immaginet.talky.live.rooms

import java.io.IOException
import java.net.InetSocketAddress
import java.net.Socket
import java.security.MessageDigest
import java.security.SecureRandom
import java.security.cert.CertificateException
import java.security.cert.X509Certificate
import java.util.Base64
import java.util.concurrent.LinkedBlockingQueue
import javax.net.ssl.SSLContext
import javax.net.ssl.SSLSocket
import javax.net.ssl.X509TrustManager
import kotlin.concurrent.thread

/**
 * La stessa politica di iOS (StreamLink in LiveLinks.swift). I server pubblici hanno quasi tutti
 * certificati autofirmati: si accettano come sono, la scelta che il client Mumble propone alla
 * prima connessione. Il server delle stanze invece deve avere una delle sue [keys]: il token di
 * una stanza non va dato a chi si mette in mezzo. Solo per le prese Mumble, mai per HTTPS.
 */
@Suppress("CustomX509TrustManager")
internal class ServerIdentity(private val keys: Set<String>) : X509TrustManager {
    override fun checkClientTrusted(chain: Array<X509Certificate>, authType: String) =
        throw CertificateException("solo client")

    override fun checkServerTrusted(chain: Array<X509Certificate>, authType: String) {
        if (keys.isEmpty()) return
        val key = chain.firstOrNull()?.publicKey?.encoded ?: throw CertificateException("nessun certificato")
        val print = Base64.getEncoder().encodeToString(MessageDigest.getInstance("SHA-256").digest(key))
        if (print !in keys) throw CertificateException("chiave del server sconosciuta")
    }

    override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
}

/** Il flusso TLS verso un server. Lettura e scrittura hanno ciascuna il suo thread. */
private class MumbleLink(
    private val server: MumbleServer,
    private val onOpen: (MumbleLink) -> Unit,
    private val onFrame: (MumbleLink, MumbleFrame) -> Unit,
    private val onEnd: (MumbleLink, opened: Boolean) -> Unit
) {
    private val outbox = LinkedBlockingQueue<ByteArray>()
    private val tcp = Socket()
    @Volatile private var shut = false

    fun open() {
        thread(name = "mumble-read") {
            var opened = false
            try {
                tcp.tcpNoDelay = true
                tcp.connect(InetSocketAddress(server.host, server.port), CONNECT_TIMEOUT)
                val context = SSLContext.getInstance("TLS")
                context.init(null, arrayOf(ServerIdentity(server.keys)), SecureRandom())
                val tls = context.socketFactory.createSocket(tcp, server.host, server.port, true) as SSLSocket
                tls.enabledProtocols = tls.supportedProtocols.filter { it == "TLSv1.2" || it == "TLSv1.3" }.toTypedArray()
                tls.soTimeout = CONNECT_TIMEOUT
                tls.startHandshake()
                tls.soTimeout = 0
                opened = true
                write(tls)
                onOpen(this)
                val framer = MumbleFramer()
                val buffer = ByteArray(65_536)
                while (!shut) {
                    val n = tls.inputStream.read(buffer)
                    if (n < 0) break
                    framer.push(buffer, n).forEach { onFrame(this, it) }
                }
            } catch (_: IOException) {
                // Caduta o rifiutata: lo dice onEnd.
            } finally {
                close()
                onEnd(this, opened)
            }
        }
    }

    private fun write(tls: SSLSocket) {
        thread(name = "mumble-write") {
            try {
                while (true) {
                    val data = outbox.take()
                    if (data.isEmpty()) break
                    tls.outputStream.write(data)
                    tls.outputStream.flush()
                }
            } catch (_: IOException) {
                // Il thread di lettura se ne accorge quando la presa si chiude.
            }
            runCatching { tcp.close() }
        }
    }

    fun send(data: ByteArray) {
        if (!shut && data.isNotEmpty()) outbox.put(data)
    }

    /** Si chiama anche dal thread principale: la presa la chiude il thread di scrittura. */
    fun close() {
        if (shut) return
        shut = true
        outbox.put(ByteArray(0))
        // Se la scrittura e' ferma o non e' mai partita, dopo un attimo si chiude comunque.
        thread(name = "mumble-close") {
            Thread.sleep(CLOSE_GRACE)
            runCatching { tcp.close() }
        }
    }

    private companion object {
        const val CONNECT_TIMEOUT = 10_000
        const val CLOSE_GRACE = 500L
    }
}

/**
 * Un collegamento a un server Mumble: la rete intorno a [MumbleSession]. [onEvent] arriva da un
 * thread di rete, mai dopo [disconnect].
 */
class MumbleClient(
    private val server: MumbleServer,
    wantedChannel: String,
    username: String,
    room: TalkyRoom?,
    osVersion: String,
    isBlocked: (String) -> Boolean,
    onEvent: (MumbleEvent) -> Unit
) {
    private val lock = Any()
    private var link: MumbleLink? = null
    @Volatile private var gone = false

    private val session = MumbleSession(
        server, wantedChannel, username, room, osVersion,
        send = { link?.send(it) },
        emit = { if (!gone) onEvent(it) },
        redial = { dial() },
        close = { drop() },
        isBlocked = isBlocked,
        now = { System.nanoTime() / 1_000_000 }
    )

    fun connect() {
        synchronized(lock) { dial() }
        thread(name = "mumble-tick") {
            while (!gone) {
                Thread.sleep(TICK)
                synchronized(lock) { if (!gone) session.tick() }
            }
        }
    }

    fun disconnect() = synchronized(lock) {
        gone = true
        drop()
    }

    fun beginTalking(): Int? = synchronized(lock) { session.beginTalking() }
    fun sendVoice(opus: ByteArray, over: Int) = synchronized(lock) { session.sendVoice(opus, over) }
    fun endTalking(over: Int) = synchronized(lock) { session.endTalking(over) }
    fun voiceBitRate(): Int = synchronized(lock) { session.voiceBitRate() }
    fun keeperTalk() = synchronized(lock) { session.keeperTalk() }
    fun keeperRing(pushToken: String): Boolean = synchronized(lock) { session.keeperRing(pushToken) }
    fun write(text: String): Boolean = synchronized(lock) { session.write(text) }
    fun cutTalker(): String? = synchronized(lock) { session.cutTalker() }

    private fun drop() {
        link?.close()
        link = null
    }

    private fun dial() {
        drop()
        if (gone) return
        val next = MumbleLink(
            server,
            onOpen = { from -> synchronized(lock) { if (from === link) session.opened() } },
            onFrame = { from, frame -> synchronized(lock) { if (from === link) session.receive(frame) } },
            onEnd = { from, opened ->
                synchronized(lock) {
                    if (from === link) {
                        link = null
                        if (opened) session.closed() else session.failed()
                    }
                }
            }
        )
        link = next
        next.open()
    }

    private companion object {
        const val TICK = 200L
    }
}
