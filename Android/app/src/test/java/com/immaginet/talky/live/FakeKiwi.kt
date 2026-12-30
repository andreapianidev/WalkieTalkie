package com.immaginet.talky.live

import java.io.ByteArrayOutputStream
import java.io.DataInputStream
import java.io.IOException
import java.io.OutputStream
import java.net.InetAddress
import java.net.ServerSocket
import java.net.Socket
import java.util.concurrent.CopyOnWriteArrayList
import kotlin.concurrent.thread
import kotlin.math.abs
import kotlin.math.pow

/**
 * Un KiwiSDR finto su questo computer: capisce sintonia e zoom e manda S-meter, audio e cascata. Dove c'e'
 * una voce l'audio e' forte, altrove quasi muto. L'audio esce cinque volte piu' veloce del vero.
 */
internal class FakeKiwi(
    /** Chi parla, con frequenza e modo; null se la banda e' vuota. */
    @Volatile var voice: Tuning?,
    private val sendsSpectrum: Boolean = true,
    private val isFull: Boolean = false,
    /** Un ricevitore vero apre l'audio e la cascata quando gli pare, non insieme. */
    private val soundAfterMs: Long = 0,
    private val sampleRate: String = "12000"
) {
    private val server = ServerSocket(0, 10, InetAddress.getLoopbackAddress())
    private val sockets = CopyOnWriteArrayList<Socket>()

    /** Le frequenze sintonizzate, in ordine. */
    val tuned = CopyOnWriteArrayList<Int>()
    val openSockets: Int get() = sockets.count { !it.isClosed }
    val visits: Int get() = sockets.size

    @Volatile private var hz = 0
    @Volatile private var mode = ""
    @Volatile private var centreKHz = 15_000.0
    @Volatile private var zoom = 0

    fun receiver(name: String, latitude: Double = 45.0, longitude: Double = 9.0) =
        KiwiReceiver(name, name, "127.0.0.1", server.localPort, latitude, longitude, name, 0, 4)

    init {
        thread(isDaemon = true) {
            while (true) {
                val socket = try { server.accept() } catch (_: IOException) { break }
                sockets += socket
                thread(isDaemon = true) {
                    try { socket.use(::serve) } catch (_: IOException) { }
                }
            }
        }
    }

    fun close() {
        server.close()
        sockets.forEach { it.close() }
    }

    private fun serve(socket: Socket) {
        val input = DataInputStream(socket.getInputStream())
        val output = socket.getOutputStream()
        val head = StringBuilder()
        while (!head.endsWith("\r\n\r\n")) head.append(input.readUnsignedByte().toChar())
        output.write("HTTP/1.1 101 Switching Protocols\r\n\r\n".toByteArray())
        val sound = "/SND" in head
        thread(isDaemon = true) {
            // Chi si scollega chiude il socket: anche chi manda lo vede.
            try { while (true) command(readText(input)) } catch (_: IOException) { socket.close() }
        }
        if (sound) sendSound(output) else sendWaterfall(output)
    }

    private fun sendSound(output: OutputStream) {
        Thread.sleep(soundAfterMs)
        if (isFull) return output.frame("MSG too_busy=4".toByteArray())
        output.frame("MSG audio_rate=$sampleRate sample_rate=$sampleRate".toByteArray())
        while (true) {
            Thread.sleep(20)
            val here = voice?.let { abs(it.hz - hz) < 100 } == true
            val clear = here && voice!!.emission.name.lowercase() == mode.removePrefix("nb")
            val meter = ((if (here) -60 else -110) + 127) * 10
            val packet = ByteArrayOutputStream()
            packet.write(byteArrayOf('S'.code.toByte(), 'N'.code.toByte(), 'D'.code.toByte(), 0, 0, 0, 0, 0, (meter shr 8).toByte(), meter.toByte()))
            repeat(1200) { packet.write(if (clear) 0x40 else 0); packet.write(10) }
            output.frame(packet.toByteArray())
        }
    }

    private fun sendWaterfall(output: OutputStream) {
        if (!sendsSpectrum) return output.frame("MSG too_busy=4".toByteArray())
        output.frame("MSG bandwidth=30000000 wf_fft_size=1024 zoom_max=14 wf_setup".toByteArray())
        var row = 0
        while (true) {
            Thread.sleep(30)
            row++
            val binHz = 30_000_000 / 2.0.pow(zoom) / 1024
            val xBin = ((centreKHz * 1000 - 512 * binHz) / (30_000_000 / 2.0.pow(14) / 1024)).toInt()
            val start = xBin * (30_000_000 / 2.0.pow(14) / 1024)
            val packet = ByteArray(16 + 1024)
            "W/F".toByteArray().copyInto(packet)
            repeat(4) { packet[4 + it] = (xBin shr 8 * it).toByte() }
            packet[8] = zoom.toByte()
            for (i in 0 until 1024) {
                val dBm = -110 + (i * 7 + row) % 3 + voice.signal(start + i * binHz, row)
                packet[16 + i] = (dBm + 255).toByte()
            }
            output.frame(packet)
        }
    }

    private fun Tuning?.signal(at: Double, row: Int): Int {
        this ?: return 0
        val off = at - hz
        return when (emission) {
            Emission.AM -> if (abs(off) < 200) 40 else 0
            Emission.FM -> if (abs(off) < 4000) 30 else 0
            Emission.LSB -> if (off in -2700.0..-200.0 && row % 4 != 3) (if (off > -1100) 28 else 18) else 0
            else -> if (off in 200.0..2700.0 && row % 4 != 3) (if (off < 1100) 28 else 18) else 0
        }
    }

    private fun command(text: String) {
        val p = KiwiFrame.params(text.removePrefix("SET "))
        p["freq"]?.let {
            hz = Math.round(it.toDouble() * 1000).toInt()
            mode = p["mod"].orEmpty()
            tuned += hz
        }
        p["cf"]?.let {
            centreKHz = it.toDouble()
            zoom = p["zoom"]!!.toInt()
        }
    }

    private fun readText(input: DataInputStream): String {
        input.readUnsignedByte()
        var length = input.readUnsignedByte() and 0x7F
        if (length == 126) length = input.readUnsignedShort()
        val mask = ByteArray(4).also(input::readFully)
        val body = ByteArray(length).also(input::readFully)
        for (i in body.indices) body[i] = (body[i].toInt() xor mask[i % 4].toInt()).toByte()
        return String(body)
    }

    private fun OutputStream.frame(body: ByteArray) {
        val head = if (body.size < 126) byteArrayOf(0x82.toByte(), body.size.toByte())
        else byteArrayOf(0x82.toByte(), 126, (body.size shr 8).toByte(), body.size.toByte())
        write(head + body)
        flush()
    }
}
