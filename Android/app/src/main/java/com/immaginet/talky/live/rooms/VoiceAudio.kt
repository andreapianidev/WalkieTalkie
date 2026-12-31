package com.immaginet.talky.live.rooms

import android.annotation.SuppressLint
import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaCodec
import android.media.MediaFormat
import android.media.MediaRecorder
import android.os.Process
import android.util.Log
import com.immaginet.talky.audio.Silence
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import com.immaginet.talky.radio.SoundBands
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.math.abs

private const val RATE = 48_000
/** 20 ms mono a 16 bit, come i pacchetti di iOS. */
private const val FRAME_BYTES = 960 * 2
private const val TAG = "TalkyVoice"

/**
 * La voce degli altri: Opus decodificato da MediaCodec e suonato. Un decoder solo per tutte le
 * durate di pacchetto (da 10 a 60 ms), che Opus legge da se'. [onLevel] va da 0 a 1.
 */
class VoicePlayer(private val bands: SoundBands, private val onLevel: (Float) -> Unit) {
    private val inbox = LinkedBlockingQueue<ByteArray>(QUEUE)
    @Volatile private var running = true
    @Volatile var muted = false

    private val worker = thread(name = "mumble-play") {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        var codec: MediaCodec? = null
        var track: AudioTrack? = null
        try {
            codec = decoder()
            track = track()
            play(codec, track)
        } catch (e: Exception) {
            // MediaCodec e AudioTrack falliscono con eccezioni diverse a seconda del telefono.
            Log.e(TAG, "ascolto non disponibile", e)
            Faults.report(Fault.VOICE_NOT_PLAYED, "room", e)
        } finally {
            codec?.release()
            track?.release()
        }
    }

    /** Se la coda e' piena si perde il piu' vecchio: la voce in ritardo non serve. */
    fun feed(opus: ByteArray) {
        // Nessun pacchetto Opus vero e' cosi' grande, e non starebbe nel buffer del decoder.
        if (opus.size > MAX_PACKET) return
        while (!inbox.offer(opus)) inbox.poll()
    }

    fun release() {
        running = false
        worker.interrupt()
    }

    private fun decoder(): MediaCodec {
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_OPUS, RATE, 1)
        // MediaCodec vuole tre blocchi: intestazione OpusHead, pre-skip e pre-roll in nanosecondi.
        // Pre-skip a zero: ogni passaggio e' un pezzo di flusso gia' avviato.
        val head = ByteBuffer.allocate(19).order(ByteOrder.LITTLE_ENDIAN)
            .put("OpusHead".encodeToByteArray()).put(1).put(1).putShort(0).putInt(RATE).putShort(0).put(0)
        head.flip()
        format.setByteBuffer("csd-0", head)
        format.setByteBuffer("csd-1", nanos(0))
        format.setByteBuffer("csd-2", nanos(80_000_000))
        return MediaCodec.createDecoderByType(MediaFormat.MIMETYPE_AUDIO_OPUS).apply {
            configure(format, null, null, 0)
            start()
        }
    }

    private fun nanos(value: Long): ByteBuffer =
        ByteBuffer.allocate(8).order(ByteOrder.nativeOrder()).putLong(value).apply { flip() }

    private fun track(): AudioTrack {
        val min = AudioTrack.getMinBufferSize(RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        return AudioTrack.Builder()
            .setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                    .build()
            )
            .setAudioFormat(
                AudioFormat.Builder()
                    .setSampleRate(RATE)
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            // Sei pacchetti di margine contro i ritardi del TCP.
            .setBufferSizeInBytes(maxOf(min, FRAME_BYTES * 6))
            .build()
            .apply { play() }
    }

    private fun play(codec: MediaCodec, track: AudioTrack) {
        val info = MediaCodec.BufferInfo()
        var timeUs = 0L
        var loud = false
        while (running) {
            val packet = try {
                inbox.poll(10, TimeUnit.MILLISECONDS)
            } catch (_: InterruptedException) {
                break
            }
            if (packet != null) {
                val index = codec.dequeueInputBuffer(10_000)
                if (index >= 0) {
                    codec.getInputBuffer(index)!!.apply { clear() }.put(packet)
                    codec.queueInputBuffer(index, 0, packet.size, timeUs, 0)
                    timeUs += (OpusToc.samples(packet) ?: 960) * 1_000_000L / RATE
                }
            }
            var out = codec.dequeueOutputBuffer(info, 0)
            while (out >= 0 || out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                if (out >= 0) {
                    val pcm = ByteArray(info.size)
                    codec.getOutputBuffer(out)!!.apply { position(info.offset) }.get(pcm)
                    codec.releaseOutputBuffer(out, false)
                    if (!muted && pcm.size > 1) {
                        val samples = ShortArray(pcm.size / 2)
                        ByteBuffer.wrap(pcm).order(ByteOrder.nativeOrder()).asShortBuffer().get(samples)
                        bands.ingest(samples, RATE)
                        onLevel(samples.maxOf { abs(it.toInt()) } / 32768f)
                        loud = true
                        track.setVolume(Silence.gain())
                        track.write(pcm, 0, pcm.size)
                    }
                }
                out = codec.dequeueOutputBuffer(info, 0)
            }
            if (loud && packet == null && inbox.isEmpty()) {
                loud = false
                onLevel(0f)
            }
        }
    }

    private companion object {
        const val QUEUE = 64
        const val MAX_PACKET = 4_000
    }
}

/**
 * Il microfono di un passaggio: blocchi da 20 ms a 48 kHz mono, codificati in Opus da MediaCodec.
 * [onPacket] riceve un pacchetto alla volta, [onEnd] arriva dopo l'ultimo, sempre sullo stesso
 * thread; [failed] dice se il microfono o il codificatore non sono partiti.
 */
class MumbleMic(
    private val bitRate: Int,
    private val onPacket: (ByteArray) -> Unit,
    private val onEnd: (failed: Boolean) -> Unit
) {
    @Volatile private var open = true

    // Il permesso lo controlla Rooms.startTalking prima di creare il microfono.
    @SuppressLint("MissingPermission")
    private val worker = thread(name = "mumble-mic") {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        var record: AudioRecord? = null
        var codec: MediaCodec? = null
        var failed = false
        try {
            val min = AudioRecord.getMinBufferSize(RATE, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            record = AudioRecord(
                MediaRecorder.AudioSource.MIC, RATE, AudioFormat.CHANNEL_IN_MONO,
                AudioFormat.ENCODING_PCM_16BIT, maxOf(min, FRAME_BYTES * 4)
            )
            codec = encoder()
            record.startRecording()
            check(record.recordingState == AudioRecord.RECORDSTATE_RECORDING) { "microfono occupato" }
            capture(record, codec)
        } catch (e: Exception) {
            Log.e(TAG, "microfono non disponibile", e)
            Faults.report(Fault.MIC_FAILED, "room", e)
            failed = true
        } finally {
            record?.release()
            codec?.release()
            onEnd(failed)
        }
    }

    fun stop() {
        open = false
    }

    private fun encoder(): MediaCodec {
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_OPUS, RATE, 1)
        format.setInteger(MediaFormat.KEY_BIT_RATE, bitRate)
        format.setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, FRAME_BYTES)
        return MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_OPUS).apply {
            configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            start()
        }
    }

    private fun capture(record: AudioRecord, codec: MediaCodec) {
        val frame = ByteArray(FRAME_BYTES)
        val info = MediaCodec.BufferInfo()
        var timeUs = 0L
        while (open) {
            var filled = 0
            while (filled < frame.size && open) {
                val n = record.read(frame, filled, frame.size - filled)
                check(n >= 0) { "lettura del microfono: $n" }
                filled += n
            }
            if (filled < frame.size) break
            val index = codec.dequeueInputBuffer(10_000)
            if (index >= 0) {
                codec.getInputBuffer(index)!!.apply { clear() }.put(frame)
                codec.queueInputBuffer(index, 0, frame.size, timeUs, 0)
                timeUs += 20_000
            }
            drain(codec, info, 0)
        }
        // Gli ultimi campioni sono ancora dentro il codificatore.
        val index = codec.dequeueInputBuffer(10_000)
        if (index >= 0) {
            codec.queueInputBuffer(index, 0, 0, timeUs, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            drain(codec, info, 20_000)
        }
    }

    private fun drain(codec: MediaCodec, info: MediaCodec.BufferInfo, waitUs: Long) {
        while (true) {
            val out = codec.dequeueOutputBuffer(info, waitUs)
            if (out == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) continue
            if (out < 0) return
            // Il primo blocco e' l'intestazione del flusso (CSD), non voce: Mumble non la vuole.
            val audio = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 && info.size > 0
            if (audio) {
                val packet = ByteArray(info.size)
                codec.getOutputBuffer(out)!!.apply { position(info.offset) }.get(packet)
                onPacket(packet)
            }
            codec.releaseOutputBuffer(out, false)
            if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
        }
    }
}
