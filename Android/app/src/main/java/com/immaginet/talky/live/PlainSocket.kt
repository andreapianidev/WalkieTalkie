package com.immaginet.talky.live

import java.io.BufferedInputStream
import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.IOException
import java.io.InputStream
import java.io.OutputStream
import java.net.InetSocketAddress
import java.net.Socket
import java.net.URI
import java.security.SecureRandom
import java.util.Base64

/*
 * I KiwiSDR pubblici hanno solo ws:// su indirizzi qualsiasi, e il loro elenco solo http://.
 * HttpURLConnection e OkHttp li rifiuterebbero (network_security_config) e aprire il traffico in chiaro
 * a tutta l'app per questo sarebbe peggio: come iOS, che usa Network.framework per non passare da ATS,
 * qui si parla su un Socket, usato solo per i ricevitori. Non ci passa niente di personale.
 */

private const val CONNECT_TIMEOUT_MS = 10_000
private const val MAX_REDIRECTS = 3
private const val MAX_MESSAGE = 4 shl 20

private fun connect(host: String, port: Int): Socket = Socket().apply {
    try {
        // Un rimando puo' portare una porta impossibile: InetSocketAddress la rifiuta con un'altra eccezione.
        if (port !in 1..65_535) throw IOException("bad port $port")
        connect(InetSocketAddress(host, port), CONNECT_TIMEOUT_MS)
        soTimeout = 15_000
        tcpNoDelay = true
    } catch (e: IOException) {
        close()
        throw e
    }
}

private class Head(val status: Int, val location: URI?)

private fun InputStream.readHead(): Head {
    val lines = ArrayList<String>()
    val line = StringBuilder()
    var total = 0
    while (true) {
        val c = read()
        if (c < 0 || ++total > 16_384) throw IOException("no HTTP header")
        if (c == '\n'.code) {
            if (line.isEmpty()) break
            lines += line.toString()
            line.clear()
        } else if (c != '\r'.code) {
            line.append(c.toChar())
        }
    }
    val status = lines.firstOrNull()?.split(' ')?.getOrNull(1)?.toIntOrNull() ?: throw IOException("bad status line")
    val location = lines.firstOrNull { it.startsWith("location:", ignoreCase = true) }
        ?.substringAfter(':')?.trim()
    return Head(status, location?.let { runCatching { URI(it) }.getOrNull() })
}

private val REDIRECTS = setOf(301, 302, 307, 308)

/** GET in chiaro, HTTP/1.0 per non avere risposte a pezzi. */
fun plainGet(url: String): String {
    var uri = URI(url)
    repeat(MAX_REDIRECTS + 1) {
        val port = if (uri.port > 0) uri.port else 80
        connect(uri.host, port).use { socket ->
            socket.getOutputStream().write(
                "GET ${uri.rawPath} HTTP/1.0\r\nHost: ${uri.host}\r\nUser-Agent: Talky\r\n\r\n".toByteArray()
            )
            val input = BufferedInputStream(socket.getInputStream())
            val head = input.readHead()
            if (head.status == 200) return String(input.readBytes(), Charsets.UTF_8)
            val next = head.location.takeIf { head.status in REDIRECTS } ?: throw IOException("HTTP ${head.status}")
            uri = uri.resolve(next)
        }
    }
    throw IOException("too many redirects")
}

/** Il minimo di RFC 6455 che serve a un KiwiSDR. [host] e [port] sono quelli che hanno davvero risposto. */
class KiwiSocket private constructor(
    private val socket: Socket,
    private val input: DataInputStream,
    private val output: OutputStream,
    val host: String,
    val port: Int
) {
    private val random = SecureRandom()

    /** Il prossimo messaggio intero, null quando l'altro lato chiude. */
    fun read(): ByteArray? {
        var parts: ByteArrayOutputStream? = null
        while (true) {
            val first = input.read()
            if (first < 0) return null
            val second = input.readUnsignedByte()
            var length = (second and 0x7F).toLong()
            if (length == 126L) length = input.readUnsignedShort().toLong()
            else if (length == 127L) length = input.readLong()
            if (length !in 0..MAX_MESSAGE || length + (parts?.size() ?: 0) > MAX_MESSAGE) throw IOException("frame too large")
            // RFC 6455: i comandi stanno in 125 byte. Rispondere a un ping piu' lungo faceva chiudere Talky.
            if (first and 0x08 != 0 && length > 125) throw IOException("control frame too large")
            val mask = if (second and 0x80 != 0) ByteArray(4).also(input::readFully) else null
            val payload = ByteArray(length.toInt()).also(input::readFully)
            if (mask != null) for (i in payload.indices) payload[i] = (payload[i].toInt() xor mask[i % 4].toInt()).toByte()
            val final = first and 0x80 != 0
            when (first and 0x0F) {
                OPCODE_CLOSE -> return null
                OPCODE_PING -> write(OPCODE_PONG, payload)
                OPCODE_PONG -> Unit
                else -> {
                    if (final && parts == null) return payload
                    val whole = parts ?: ByteArrayOutputStream().also { parts = it }
                    whole.write(payload)
                    if (final) return whole.toByteArray()
                }
            }
        }
    }

    fun send(text: String) = write(OPCODE_TEXT, text.toByteArray(Charsets.UTF_8))

    @Synchronized
    private fun write(opcode: Int, payload: ByteArray) {
        require(payload.size < 65_536)
        val frame = ByteArrayOutputStream(payload.size + 8)
        frame.write(0x80 or opcode)
        if (payload.size < 126) {
            frame.write(0x80 or payload.size)
        } else {
            frame.write(0x80 or 126)
            frame.write(payload.size shr 8)
            frame.write(payload.size and 0xFF)
        }
        val mask = ByteArray(4).also(random::nextBytes)
        frame.write(mask)
        for (i in payload.indices) frame.write(payload[i].toInt() xor mask[i % 4].toInt())
        output.write(frame.toByteArray())
        output.flush()
    }

    fun close() {
        runCatching { write(OPCODE_CLOSE, ByteArray(0)) }
        runCatching { socket.close() }
    }

    companion object {
        private const val OPCODE_TEXT = 0x1
        private const val OPCODE_CLOSE = 0x8
        private const val OPCODE_PING = 0x9
        private const val OPCODE_PONG = 0xA

        /** I ricevitori dietro proxy.kiwisdr.com rispondono 307 verso un altro host: si segue. */
        fun open(host: String, port: Int, path: String): KiwiSocket {
            var atHost = host
            var atPort = port
            repeat(MAX_REDIRECTS + 1) {
                val socket = connect(atHost, atPort)
                var upgraded = false
                try {
                    val key = ByteArray(16).also(SecureRandom()::nextBytes)
                    val output = socket.getOutputStream()
                    output.write(
                        ("GET $path HTTP/1.1\r\nHost: $atHost:$atPort\r\nUser-Agent: Talky\r\n" +
                            "Connection: Upgrade\r\nUpgrade: websocket\r\nSec-WebSocket-Version: 13\r\n" +
                            "Sec-WebSocket-Key: ${Base64.getEncoder().encodeToString(key)}\r\n\r\n").toByteArray()
                    )
                    val input = DataInputStream(BufferedInputStream(socket.getInputStream()))
                    val head = input.readHead()
                    if (head.status == 101) {
                        upgraded = true
                        return KiwiSocket(socket, input, output, atHost, atPort)
                    }
                    val next = head.location.takeIf { head.status in REDIRECTS }
                    if (next?.host == null) throw IOException("HTTP ${head.status}")
                    atHost = next.host
                    atPort = if (next.port > 0) next.port else 80
                } finally {
                    if (!upgraded) socket.close()
                }
            }
            throw IOException("too many redirects")
        }
    }
}
