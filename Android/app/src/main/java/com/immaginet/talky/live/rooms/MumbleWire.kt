package com.immaginet.talky.live.rooms

import java.io.ByteArrayOutputStream

// Canale di controllo Mumble: TLS su TCP, ogni messaggio e' tipo (2 byte) e lunghezza (4 byte),
// big endian, seguiti da un corpo protobuf. La voce viaggia nei messaggi UDPTunnel, il cui corpo
// e' il pacchetto voce UDP cosi' com'e'. Come MumbleWire.swift.

object MumbleType {
    const val VERSION = 0
    const val UDP_TUNNEL = 1
    const val AUTHENTICATE = 2
    const val PING = 3
    const val REJECT = 4
    const val SERVER_SYNC = 5
    const val CHANNEL_REMOVE = 6
    const val CHANNEL_STATE = 7
    const val USER_REMOVE = 8
    const val USER_STATE = 9
    const val TEXT_MESSAGE = 11
    const val PERMISSION_DENIED = 12
    const val PERMISSION_QUERY = 20
}

class MumbleFrame(val type: Int, val body: ByteArray)

/** Spezza il flusso TCP in messaggi interi. */
class MumbleFramer {
    private var buffer = ByteArray(0)

    fun push(data: ByteArray, size: Int = data.size): List<MumbleFrame> {
        buffer += data.copyOf(size)
        val out = mutableListOf<MumbleFrame>()
        var at = 0
        while (buffer.size - at >= 6) {
            val type = byte(at) shl 8 or byte(at + 1)
            val length = byte(at + 2) shl 24 or (byte(at + 3) shl 16) or (byte(at + 4) shl 8) or byte(at + 5)
            // Una lunghezza assurda vuol dire flusso fuori passo: si butta tutto.
            if (length < 0 || length > MAX_BODY) {
                buffer = ByteArray(0)
                return out
            }
            if (buffer.size - at - 6 < length) break
            out += MumbleFrame(type, buffer.copyOfRange(at + 6, at + 6 + length))
            at += 6 + length
        }
        buffer = buffer.copyOfRange(at, buffer.size)
        return out
    }

    private fun byte(at: Int) = buffer[at].toInt() and 0xFF

    companion object {
        const val MAX_BODY = 8 shl 20

        fun frame(type: Int, body: ByteArray): ByteArray {
            val n = body.size
            return byteArrayOf(
                (type shr 8).toByte(), type.toByte(),
                (n ushr 24).toByte(), (n ushr 16).toByte(), (n ushr 8).toByte(), n.toByte()
            ) + body
        }
    }
}

/** Protobuf scritto a mano, solo i tipi che servono al client. */
class ProtoWriter {
    private val out = ByteArrayOutputStream()

    fun varint(field: Int, value: Long): ProtoWriter {
        raw(field.toLong() shl 3)
        raw(value)
        return this
    }

    fun bool(field: Int, value: Boolean) = varint(field, if (value) 1 else 0)

    fun bytes(field: Int, value: ByteArray): ProtoWriter {
        raw(field.toLong() shl 3 or 2)
        raw(value.size.toLong())
        out.write(value)
        return this
    }

    fun string(field: Int, value: String) = bytes(field, value.encodeToByteArray())

    fun toByteArray(): ByteArray = out.toByteArray()

    private fun raw(value: Long) {
        var v = value
        while (v and 0x7F.toLong().inv() != 0L) {
            out.write((v.toInt() and 0x7F) or 0x80)
            v = v ushr 7
        }
        out.write(v.toInt())
    }
}

/** I campi di un messaggio protobuf. Per i campi ripetuti restano tutti i valori. */
class ProtoFields private constructor(private val fields: Map<Int, List<Any>>) {
    fun long(field: Int): Long? = fields[field]?.last() as? Long
    fun int(field: Int): Int? = long(field)?.toInt()
    fun bool(field: Int): Boolean? = long(field)?.let { it != 0L }
    fun bytes(field: Int): ByteArray? = fields[field]?.last() as? ByteArray
    fun string(field: Int): String? = bytes(field)?.decodeToString()
    fun strings(field: Int): List<String> = fields[field].orEmpty().mapNotNull { (it as? ByteArray)?.decodeToString() }
    fun has(field: Int): Boolean = field in fields

    companion object {
        /** null se il messaggio e' troncato o usa un tipo che non esiste. */
        fun parse(data: ByteArray): ProtoFields? {
            val fields = HashMap<Int, MutableList<Any>>()
            var at = 0

            fun varint(): Long? {
                var value = 0L
                var shift = 0
                while (at < data.size && shift < 64) {
                    val b = data[at++].toInt()
                    value = value or ((b and 0x7F).toLong() shl shift)
                    if (b and 0x80 == 0) return value
                    shift += 7
                }
                return null
            }

            while (at < data.size) {
                val key = varint() ?: return null
                val value: Any = when ((key and 7).toInt()) {
                    0 -> varint() ?: return null
                    1, 5 -> {
                        val width = if ((key and 7).toInt() == 1) 8 else 4
                        if (at + width > data.size) return null
                        var v = 0L
                        for (k in 0 until width) v = v or ((data[at + k].toLong() and 0xFF) shl (8 * k))
                        at += width
                        v
                    }
                    2 -> {
                        val n = varint() ?: return null
                        if (n < 0 || n > data.size - at) return null
                        data.copyOfRange(at, at + n.toInt()).also { at += n.toInt() }
                    }
                    else -> return null
                }
                fields.getOrPut((key ushr 3).toInt()) { mutableListOf() }.add(value)
            }
            return ProtoFields(fields)
        }
    }
}

/** I messaggi in uscita e la versione del protocollo (numeri dei campi da src/Mumble.proto). */
object MumbleControl {
    /** ChanACL::Speak in src/ACL.h. */
    const val SPEAK_PERMISSION = 0x8

    /** 1.5.0 e' dove comincia il formato voce protobuf. */
    val PROTOBUF_VOICE: Long = versionV2(1, 5, 0)

    fun versionV2(major: Long, minor: Long, patch: Long): Long =
        major shl 48 or (minor shl 32) or (patch shl 16)

    /** Versione del server dal messaggio Version, nella forma a 64 bit. */
    fun serverVersion(f: ProtoFields): Long {
        val v2 = f.long(5) ?: 0
        if (v2 != 0L) return v2
        val v1 = f.long(1) ?: return 0
        return versionV2((v1 shr 16) and 0xFFFF, (v1 shr 8) and 0xFF, v1 and 0xFF)
    }

    fun version(osVersion: String): ByteArray = frame(
        MumbleType.VERSION,
        ProtoWriter()
            .varint(1, (1L shl 16) or (5L shl 8))
            .string(2, "Talky")
            .string(3, "Android")
            .string(4, osVersion)
            .varint(5, PROTOBUF_VOICE)
    )

    /** I token d'accesso (campo 3, ripetuto) aprono la porta della stanza. */
    fun authenticate(user: String, tokens: List<String> = emptyList()): ByteArray {
        val w = ProtoWriter().string(1, user)
        tokens.forEach { w.string(3, it) }
        return frame(MumbleType.AUTHENTICATE, w.bool(5, true))
    }

    fun ping(timestamp: Long) = frame(MumbleType.PING, ProtoWriter().varint(1, timestamp))

    /** Sposta noi in un altro canale. */
    fun join(session: Int, channel: Int) =
        frame(MumbleType.USER_STATE, ProtoWriter().varint(1, session.toLong()).varint(5, channel.toLong()))

    /** Il server scarta la voce di chi e' in muto: si toglie solo per il tempo del passaggio. */
    fun selfMute(session: Int, on: Boolean) =
        frame(MumbleType.USER_STATE, ProtoWriter().varint(1, session.toLong()).bool(9, on))

    fun permissionQuery(channel: Int) =
        frame(MumbleType.PERMISSION_QUERY, ProtoWriter().varint(1, channel.toLong()))

    /** Messaggio privato a una sessione (TextMessage, campi session 2 e message 5). */
    fun text(session: Int, message: String) =
        frame(MumbleType.TEXT_MESSAGE, ProtoWriter().varint(2, session.toLong()).string(5, message))

    /** Messaggio a tutto un canale (campo channel_id 3). A chi scrive non torna. */
    fun textToChannel(channel: Int, message: String) =
        frame(MumbleType.TEXT_MESSAGE, ProtoWriter().varint(3, channel.toLong()).string(5, message))

    private fun frame(type: Int, body: ProtoWriter) = MumbleFramer.frame(type, body.toByteArray())
}

/**
 * L'intero a lunghezza variabile proprio di Mumble (src/PacketDataStream.h), usato dal formato
 * voce di prima della 1.5. Non e' il varint di protobuf.
 */
object MumbleVarint {
    class Reader(private val data: ByteArray, var at: Int = 0) {
        fun next(): Long? = if (at < data.size) (data[at++].toLong() and 0xFF) else null

        fun take(count: Int): Long? {
            if (at + count > data.size) return null
            var r = 0L
            repeat(count) { r = r shl 8 or next()!! }
            return r
        }

        fun varint(depth: Int = 0): Long? {
            val v = next() ?: return null
            return when {
                v and 0x80 == 0L -> v
                v and 0xC0 == 0x80L -> next()?.let { (v and 0x3F) shl 8 or it }
                v and 0xF0 == 0xF0L -> when ((v and 0xFC).toInt()) {
                    0xF0 -> take(4)
                    0xF4 -> take(8)
                    0xF8 -> if (depth < 8) varint(depth + 1)?.inv() else null
                    0xFC -> (v and 0x03).inv()
                    else -> null
                }
                v and 0xF0 == 0xE0L -> take(3)?.let { (v and 0x0F) shl 24 or it }
                v and 0xE0 == 0xC0L -> take(2)?.let { (v and 0x1F) shl 16 or it }
                else -> null
            }
        }
    }

    fun encode(v: Long): ByteArray = when {
        v in 0 until 0x80 -> byteArrayOf(v.toByte())
        v in 0x80 until 0x4000 -> bytes(0x80L or (v shr 8), v)
        v in 0x4000 until 0x20_0000 -> bytes(0xC0L or (v shr 16), v shr 8, v)
        v in 0x20_0000 until 0x1000_0000 -> bytes(0xE0L or (v shr 24), v shr 16, v shr 8, v)
        v in 0x1000_0000..0xFFFF_FFFFL -> bytes(0xF0, v shr 24, v shr 16, v shr 8, v)
        else -> bytes(0xF4, *LongArray(8) { v ushr (56 - 8 * it) })
    }

    private fun bytes(vararg values: Long) = ByteArray(values.size) { values[it].toByte() }
}

class VoicePacket(val session: Int, val sequence: Long, val opus: ByteArray, val last: Boolean) {
    companion object {
        private const val OPUS_TYPE = 4

        /** Dal server al client. null per i ping e i codec diversi da Opus. */
        fun parse(packet: ByteArray, protobuf: Boolean): VoicePacket? {
            if (packet.size <= 1) return null
            if (protobuf) {
                if (packet[0].toInt() != 0) return null
                val f = ProtoFields.parse(packet.copyOfRange(1, packet.size)) ?: return null
                val opus = f.bytes(5) ?: return null
                return VoicePacket(f.int(3) ?: 0, f.long(4) ?: 0, opus, f.bool(16) ?: false)
            }
            if ((packet[0].toInt() and 0xFF) shr 5 != OPUS_TYPE) return null
            val r = MumbleVarint.Reader(packet, 1)
            val session = r.varint() ?: return null
            val sequence = r.varint() ?: return null
            val header = r.varint() ?: return null
            val size = (header and 0x1FFF).toInt()
            if (r.at + size > packet.size) return null
            return VoicePacket(session.toInt(), sequence, packet.copyOfRange(r.at, r.at + size), header and 0x2000 != 0L)
        }

        /** Dal client al server: il corpo di un UDPTunnel. Protobuf dalla 1.5, prima il formato a byte. */
        fun outgoing(opus: ByteArray, sequence: Long, last: Boolean, protobuf: Boolean): ByteArray {
            if (protobuf) {
                val w = ProtoWriter().varint(1, 0).varint(4, sequence).bytes(5, opus)
                if (last) w.bool(16, true)
                return byteArrayOf(0) + w.toByteArray()
            }
            return byteArrayOf((OPUS_TYPE shl 5).toByte()) + MumbleVarint.encode(sequence) +
                MumbleVarint.encode(opus.size.toLong() or (if (last) 0x2000L else 0L)) + opus
        }
    }
}

/** Il byte TOC di Opus (RFC 6716, 3.1): quanti campioni a 48 kHz tiene un pacchetto. */
object OpusToc {
    fun samples(packet: ByteArray): Int? {
        if (packet.isEmpty()) return null
        val toc = packet[0].toInt() and 0xFF
        val config = toc shr 3
        val perFrame = when (config) {
            in 0..11 -> intArrayOf(480, 960, 1920, 2880)[config % 4]
            in 12..15 -> intArrayOf(480, 960)[config % 2]
            else -> intArrayOf(120, 240, 480, 960)[config % 4]
        }
        val frames = when (toc and 0x03) {
            0 -> 1
            1, 2 -> 2
            else -> if (packet.size > 1) packet[1].toInt() and 0x3F else return null
        }
        return if (frames > 0) perFrame * frames else null
    }
}
