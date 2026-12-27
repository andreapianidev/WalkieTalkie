package com.immaginet.talky.audio

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager as SystemAudio
import android.media.AudioTrack
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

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
        val frames = pcm.size / 2
        if (frames == 0) return
        val voice = AudioTrack.Builder()
            .setAudioAttributes(speech)
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                    .setSampleRate(SAMPLE_RATE)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(frames * 2)
            .setTransferMode(AudioTrack.MODE_STATIC)
            .build()
        if (voice.write(pcm, 0, frames * 2) != frames * 2) return voice.release()
        voice.setVolume(Silence.gain())
        voice.notificationMarkerPosition = frames
        voice.setPlaybackPositionUpdateListener(object : AudioTrack.OnPlaybackPositionUpdateListener {
            override fun onMarkerReached(done: AudioTrack) {
                if (track === done) stop()
            }

            override fun onPeriodicNotification(track: AudioTrack) = Unit
        })
        track = voice
        focus = AudioFocusRequest.Builder(SystemAudio.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
            .setAudioAttributes(speech).build().also { system.requestAudioFocus(it) }
        voice.play()
        playing = true
    }

    /** Anche quando arriva una voce dal vivo o si preme per parlare. */
    fun stop() {
        track?.release()
        track = null
        focus?.let(system::abandonAudioFocusRequest)
        focus = null
        playing = false
    }

    companion object {
        private const val SAMPLE_RATE = 48_000

        /** Un tocco per sbaglio sul tasto (meno di 0,4 s) non cancella il messaggio vero di prima. */
        fun worthKeeping(pcmBytes: Int): Boolean = pcmBytes >= SAMPLE_RATE * 2 * 4 / 10
    }
}
