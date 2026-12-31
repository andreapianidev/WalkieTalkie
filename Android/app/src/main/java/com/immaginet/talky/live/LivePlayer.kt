package com.immaginet.talky.live

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.os.Build
import android.util.Log
import com.immaginet.talky.audio.Silence
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults

/** L'altoparlante dell'ascolto dal vivo. Tutto quello che si sente arriva dal ricevitore. */
class LivePlayer(context: Context, private val onFocusLost: () -> Unit) {
    private val audio = context.getSystemService(AudioManager::class.java)
    private val attributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
        .setAudioAttributes(attributes)
        .setOnAudioFocusChangeListener { change ->
            when (change) {
                AudioManager.AUDIOFOCUS_LOSS -> onFocusLost()
                AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> volume = 0f
                AudioManager.AUDIOFOCUS_GAIN -> volume = 1f
            }
        }
        .build()

    private val buffer = JitterBuffer()
    @Volatile private var volume = 1f
    @Volatile private var flushing = false
    @Volatile private var worker: Thread? = null

    /** Falso se il telefono non cede l'audio (una chiamata in corso). */
    fun start(): Boolean {
        if (worker != null) return true
        if (audio.requestAudioFocus(focus) != AudioManager.AUDIOFOCUS_REQUEST_GRANTED) return false
        volume = 1f
        buffer.clear()
        // Assegnato prima di partire: il ciclo si ferma appena non e' piu' lui il lavoratore.
        val fresh = Thread(::run, "live player")
        worker = fresh
        fresh.start()
        return true
    }

    fun stop() {
        val running = worker ?: return
        worker = null
        running.interrupt()
        buffer.clear()
        audio.abandonAudioFocusRequest(focus)
    }

    /** Svuota la coda, per un cambio di canale. */
    fun flush() {
        buffer.clear()
        flushing = true
    }

    fun play(samples: ShortArray, rate: Int) {
        if (worker != null) buffer.push(samples, rate)
    }

    private fun run() {
        var track: AudioTrack? = null
        var written = 0
        var applied = -1f
        try {
            while (worker === Thread.currentThread()) {
                val current = track
                if (flushing) {
                    flushing = false
                    current?.run {
                        pause()
                        flush()
                        play()
                    }
                    written = 0
                }
                val drained = current == null || current.playbackHeadPosition >= written
                val chunk = buffer.poll(drained)
                if (chunk == null) {
                    Thread.sleep(20)
                    continue
                }
                val rate = buffer.sampleRate
                val out = if (current?.sampleRate == rate) current else {
                    current?.release()
                    track = null
                    written = 0
                    applied = -1f
                    val fresh = newTrack(rate)
                    if (fresh == null) {
                        buffer.clear()
                        Thread.sleep(500)
                        continue
                    }
                    fresh.also { track = it }
                }
                val wanted = Silence.gain(volume)
                if (applied != wanted) {
                    applied = wanted
                    out.setVolume(applied)
                }
                written += maxOf(0, out.write(chunk, 0, chunk.size))
            }
        } catch (_: InterruptedException) {
        } finally {
            track?.release()
        }
    }

    /** Null se il telefono non da' un altoparlante, per esempio con troppe app che suonano: si riprova, senza chiudersi. */
    private fun newTrack(rate: Int): AudioTrack? = try {
        openTrack(rate)
    } catch (refused: RuntimeException) {
        Log.w("Talky", "altoparlante non disponibile", refused)
        Faults.report(Fault.VOICE_NOT_PLAYED, "live", refused)
        null
    }

    private fun openTrack(rate: Int): AudioTrack {
        val format = AudioFormat.Builder()
            .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
            .setSampleRate(rate)
            .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
            .build()
        val minimum = AudioTrack.getMinBufferSize(rate, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val track = AudioTrack.Builder()
            .setAudioAttributes(attributes)
            .setAudioFormat(format)
            .setBufferSizeInBytes(maxOf(minimum, rate / 5 * 2))
            .build()
        // Di serie parte a buffer pieno: la coda di un passaggio corto resterebbe li'.
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            track.startThresholdInFrames = minOf(track.bufferSizeInFrames, rate / 8)
        }
        track.play()
        return track
    }
}
