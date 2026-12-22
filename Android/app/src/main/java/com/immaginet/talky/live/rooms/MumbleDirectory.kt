package com.immaginet.talky.live.rooms

import org.xml.sax.Attributes
import org.xml.sax.helpers.DefaultHandler
import java.io.File
import java.io.IOException
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.URL
import java.util.zip.GZIPInputStream
import javax.xml.parsers.SAXParserFactory
import kotlin.random.Random

/** L'elenco pubblico di mumble.info. */
object MumbleDirectory {
    /** Quello che chiede il client 1.5. A chi non accetta gzip risponde 501 a corpo vuoto. */
    private const val SOURCE = "https://publist.mumble.info/v1/list"

    /** Dalla rete, altrimenti l'ultima copia. Blocca: fuori dal thread principale. */
    fun fetch(cache: File): List<MumbleServer> {
        try {
            val connection = URL(SOURCE).openConnection() as HttpURLConnection
            connection.connectTimeout = TIMEOUT
            connection.readTimeout = TIMEOUT
            connection.setRequestProperty("Accept-Encoding", "gzip")
            try {
                if (connection.responseCode == 200) {
                    val body = connection.inputStream
                    val xml = (if (connection.contentEncoding == "gzip") GZIPInputStream(body) else body).use { it.readBytes() }
                    val list = parse(xml)
                    if (list.isNotEmpty()) {
                        runCatching { cache.writeBytes(xml) }
                        return list
                    }
                }
            } finally {
                connection.disconnect()
            }
        } catch (_: IOException) {
            // Senza rete vale l'ultima copia.
        }
        return runCatching { parse(cache.readBytes()) }.getOrDefault(emptyList())
    }

    /** `<server name=".." ip=".." port=".." country=".." country_code=".." />` */
    fun parse(xml: ByteArray): List<MumbleServer> {
        val servers = mutableListOf<MumbleServer>()
        val reader = object : DefaultHandler() {
            override fun startElement(uri: String?, localName: String?, qName: String?, a: Attributes) {
                if (qName != "server") return
                val host = a.getValue("ip")?.takeIf { it.isNotEmpty() } ?: return
                val port = (a.getValue("port") ?: "64738").toIntOrNull()?.takeIf { it in 1..65535 } ?: return
                servers += MumbleServer(
                    a.getValue("name") ?: host, host, port,
                    a.getValue("country").orEmpty(), a.getValue("country_code").orEmpty()
                )
            }
        }
        // Un elenco rotto a meta' tiene i server letti fin li'.
        runCatching { SAXParserFactory.newInstance().newSAXParser().parse(xml.inputStream(), reader) }
        return servers
    }

    /** Prima i server che parlano di radio, poi quelli del paese di chi ascolta, poi in ordine sparso. */
    fun order(servers: List<MumbleServer>, country: String): List<MumbleServer> {
        val radio = Regex("(?i)radio|link|ham|ptt|walkie|qso|repeater|funk|cb|dmr|allstar|echolink")
        return servers.shuffled().sortedByDescending {
            (if (radio.containsMatchIn(it.name)) 2 else 0) + (if (it.countryCode == country) 1 else 0)
        }
    }

    /**
     * Quante persone ha collegate un server, col ping UDP senza connessione: nessun accesso e
     * nessuna sessione (issue #12). Chiede 4 byte a zero e 8 di identificativo; la risposta e'
     * versione (4), identificativo (8), utenti (4), massimo (4), banda (4). Blocca.
     */
    fun users(server: MumbleServer, timeout: Int = 3_000): Int? = try {
        DatagramSocket().use { socket ->
            socket.soTimeout = timeout
            socket.connect(InetSocketAddress(server.host, server.port))
            val ident = Random.nextBytes(8)
            val request = ByteArray(4) + ident
            socket.send(DatagramPacket(request, request.size))
            val reply = DatagramPacket(ByteArray(64), 64)
            socket.receive(reply)
            pingUsers(reply.data.copyOf(reply.length), ident)
        }
    } catch (_: IOException) {
        null
    } catch (_: IllegalArgumentException) {
        // Indirizzo non risolto.
        null
    }

    fun pingUsers(reply: ByteArray, ident: ByteArray): Int? {
        if (reply.size < 24 || !reply.copyOfRange(4, 12).contentEquals(ident)) return null
        var users = 0L
        for (i in 12 until 16) users = users shl 8 or (reply[i].toLong() and 0xFF)
        return if (users <= 100_000) users.toInt() else null
    }

    private const val TIMEOUT = 10_000
}
