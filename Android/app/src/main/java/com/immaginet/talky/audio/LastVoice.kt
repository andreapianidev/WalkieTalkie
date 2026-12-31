package com.immaginet.talky.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager as SystemAudio
import android.media.AudioTrack
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import kotlin.concurrent.thread

/**
 * L'ultimo messaggio ricevuto dal walkie, da riascoltare. Sta solo in memoria: la voce degli
 * altri non finisce mai su disco. Si usa dal thread principale.
 */
class LastVoice(context: Context) {
    private val system = context.getSystemService(SystemAudio::class.java)
    private val speech = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()
    private var pcm = ByteArray(0)
    private val main = Handler(Looper.getMainLooper())

    @Volatile
    private var track: AudioTrack? = null
    private var focus: AudioFocusRequest? = null

    var talker by mutableStateOf<String?>(null)
        private set

    var playing by mutableStateOf(false)
        private set

    fun keep(pcm: ByteArray, talker: String) {
        if (!worthKeeping(pcm.size)) return
        stop()
        this.pcm = pcm
        this.talker = talker
    }

    fun toggle() {
        if (playing) return stop()
        val message = pcm
        val frames = message.size / 2
        if (frames == 0) return
        val voice = try {
            newTrack()
        } catch (refused: RuntimeException) {
            Log.w("Talky", "altoparlante non disponibile", refused)
            Faults.report(Fault.VOICE_NOT_PLAYED, "replay", refused)
            return
        }
        val asked = AudioFocusRequest.Builder(SystemAudio.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(speech).build()
        if (system.requestAudioFocus(asked) != SystemAudio.AUDIOFOCUS_REQUEST_GRANTED) return voice.release()
        focus = asked
        track = voice
        playing = true
        thread(name = "talky-hear-again") { play(voice, message, frames) }
    }

    /** A pezzi: due minuti in un blocco solo superano la memoria che Android da' a un suono. */
    private fun play(voice: AudioTrack, message: ByteArray, frames: Int) {
        try {
            voice.play()
            var at = 0
            while (track === voice && at < frames * 2) {
                voice.setVolume(Silence.gain())
                val written = voice.write(message, at, minOf(CHUNK_BYTES, frames * 2 - at))
                if (written <= 0) {
                    if (track === voice) Faults.report(Fault.VOICE_NOT_PLAYED, "replay $written")
                    break
                }
                at += written
            }
            // Quello che resta nel buffer: mezzo secondo al massimo. Prima di `stop`, che riporta la posizione a zero.
            val tail = SystemClock.elapsedRealtime() + 1_000
            while (track === voice && voice.playbackHeadPosition < at / 2 && SystemClock.elapsedRealtime() < tail) {
                Thread.sleep(20)
            }
            if (track === voice) voice.stop()
        } catch (gone: IllegalStateException) {
            Log.w("Talky", "riascolto interrotto", gone)
        } finally {
            voice.release()
            main.post { if (track === voice) stop() }
        }
    }

    private fun newTrack(): AudioTrack {
        val minimum = AudioTrack.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        return AudioTrack.Builder()
            .setAudioAttributes(speech)
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(SAMPLE_RATE)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(maxOf(minimum, CHUNK_BYTES * 2))
            .setTransferMode(AudioTrack.MODE_STREAM)
            .build()
    }

    /** Anche quando arriva una voce dal vivo o si preme per parlare. Il suono lo libera il suo thread. */
    fun stop() {
        val voice = track
        track = null
        runCatching { voice?.pause() }
        focus?.let(system::abandonAudioFocusRequest)
        focus = null
        playing = false
    }

    companion object {
        private const val SAMPLE_RATE = 48_000
        private const val CHUNK_BYTES = 8192

        /** Un tocco per sbaglio sul tasto (meno di 0,4 s) non cancella il messaggio vero di prima. */
        fun worthKeeping(pcmBytes: Int): Boolean = pcmBytes >= SAMPLE_RATE * 2 * 4 / 10
    }
}
