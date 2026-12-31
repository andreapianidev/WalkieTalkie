package com.immaginet.talky.audio

import android.annotation.SuppressLint
import android.content.Context
import android.media.AudioAttributes
import android.media.AudioDeviceInfo
import android.media.AudioFocusRequest
import android.media.AudioFormat
import android.media.AudioManager as SystemAudio
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.os.Build
import android.os.Process
import android.util.Log
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import com.immaginet.talky.protocol.TalkyProtocol
import java.io.Closeable
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicInteger

/**
 * Microfono e altoparlante del walkie, PCM16 mono 48 kHz.
 *
 * La voce in arrivo entra in coda e suona su un thread suo: un messaggio
 * intero di un iPhone e il flusso a pezzi di un Android si accodano allo stesso
 * modo, senza fermare chi legge dalla rete.
 */
class AudioManager(
    context: Context,
    /** Chi si sente adesso, null quando la coda e' finita. */
    private val onHearing: (String?) -> Unit
) : Closeable {
    private val system = context.getSystemService(SystemAudio::class.java)
    private val queue = LinkedBlockingQueue<Voice>()
    private val queuedBytes = AtomicInteger()
    private val speech = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
        .build()

    /** Sale quando si spegne o si cambia canale: le voci di prima non si sentono piu'. */
    private val round = AtomicInteger()

    private val player = Thread(::playQueue, "talky-voice").apply { start() }

    private class Voice(val pcm: ByteArray, val talker: String, val round: Int)

    fun play(pcm: ByteArray, talker: String) {
        // Oltre due messaggi dei piu' lunghi in coda, meglio perderne uno che sentirlo troppo in ritardo.
        if (queuedBytes.get() + pcm.size > MAX_QUEUED_BYTES) {
            Faults.report(Fault.VOICE_NOT_PLAYED, "walkie queue full")
            return
        }
        queuedBytes.addAndGet(pcm.size)
        queue.add(Voice(pcm, talker, round.get()))
    }

    /** Un messaggio dura anche due minuti: spento il walkie o cambiato canale non deve continuare. */
    fun hush() {
        round.incrementAndGet()
        while (true) queuedBytes.addAndGet(-(queue.poll() ?: return).pcm.size)
    }

    /**
     * Registra finche' [keepGoing], al massimo [maxBytes]. Blocca: va chiamato
     * fuori dal thread principale.
     */
    @SuppressLint("MissingPermission") // controllato da chi preme il tasto
    fun capture(maxBytes: Int, keepGoing: () -> Boolean, onChunk: (ByteArray) -> Unit) {
        Process.setThreadPriority(Process.THREAD_PRIORITY_URGENT_AUDIO)
        val focus = focus(SystemAudio.AUDIOFOCUS_GAIN_TRANSIENT_EXCLUSIVE)
        val headset = useBluetoothMicrophone()
        var record: AudioRecord? = null
        try {
            val minimum = AudioRecord.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_IN_MONO, ENCODING)
            val recorder = AudioRecord(
                if (headset) MediaRecorder.AudioSource.VOICE_COMMUNICATION else MediaRecorder.AudioSource.MIC,
                SAMPLE_RATE,
                AudioFormat.CHANNEL_IN_MONO,
                ENCODING,
                maxOf(minimum, CHUNK_BYTES * 2)
            )
            record = recorder
            check(recorder.state == AudioRecord.STATE_INITIALIZED) { "AudioRecord not initialised" }
            recorder.startRecording()
            val buffer = ByteArray(CHUNK_BYTES)
            var sent = 0
            var alive = false
            var taken = false
            while (keepGoing() && sent < maxBytes) {
                val read = recorder.read(buffer, 0, minOf(buffer.size, maxBytes - sent))
                if (read < 0) {
                    Faults.report(Fault.MIC_FAILED, "walkie read $read")
                    break
                }
                if (read > 0) {
                    sent += read
                    alive = alive || (0 until read).any { buffer[it] != 0.toByte() }
                    // Preso da una telefonata o spento dalle impostazioni rapide: Android da' zeri, e Talky non c'entra.
                    if (!alive && !taken) taken = recorder.activeRecordingConfiguration?.isClientSilenced == true
                    onChunk(buffer.copyOf(read))
                }
            }
            if (!alive && !taken && sent > SAMPLE_RATE * 2) Faults.report(Fault.MIC_SILENT, "walkie zeros")
        } finally {
            record?.release()
            if (headset) {
                releaseBluetoothMicrophone()
            }
            focus?.let(system::abandonAudioFocusRequest)
        }
    }

    override fun close() {
        player.interrupt()
        queue.clear()
    }

    /** Con un auricolare Bluetooth si parla nel suo microfono; altrimenti quello del telefono. */
    private fun useBluetoothMicrophone(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return useScoMicrophone()
        val headset = system.availableCommunicationDevices.firstOrNull {
            it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO || it.type == AudioDeviceInfo.TYPE_BLE_HEADSET
        } ?: return false
        system.mode = SystemAudio.MODE_IN_COMMUNICATION
        if (system.setCommunicationDevice(headset)) return true
        system.mode = SystemAudio.MODE_NORMAL
        return false
    }

    /** Prima di Android 12 il microfono dell'auricolare passa solo dal canale delle telefonate. */
    @Suppress("DEPRECATION")
    private fun useScoMicrophone(): Boolean {
        val worn = system.getDevices(SystemAudio.GET_DEVICES_INPUTS).any { it.type == AudioDeviceInfo.TYPE_BLUETOOTH_SCO }
        if (!worn || !system.isBluetoothScoAvailableOffCall) return false
        system.mode = SystemAudio.MODE_IN_COMMUNICATION
        system.startBluetoothSco()
        system.isBluetoothScoOn = true
        return true
    }

    private fun releaseBluetoothMicrophone() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            system.clearCommunicationDevice()
        } else {
            @Suppress("DEPRECATION")
            system.isBluetoothScoOn = false
            @Suppress("DEPRECATION")
            system.stopBluetoothSco()
        }
        system.mode = SystemAudio.MODE_NORMAL
    }

    /** Null se l'audio e' di qualcun altro, di solito una telefonata. */
    private fun focus(gain: Int): AudioFocusRequest? =
        AudioFocusRequest.Builder(gain).setAudioAttributes(speech).build()
            .takeIf { system.requestAudioFocus(it) == SystemAudio.AUDIOFOCUS_REQUEST_GRANTED }

    private fun playQueue() {
        Process.setThreadPriority(Process.THREAD_PRIORITY_AUDIO)
        var track: AudioTrack? = null
        var focus: AudioFocusRequest? = null
        var heard: String? = null
        try {
            while (!Thread.currentThread().isInterrupted) {
                val voice = if (track == null) {
                    queue.take()
                } else {
                    queue.poll(RemoteAudioPolicy.INACTIVITY_TIMEOUT_MS, TimeUnit.MILLISECONDS)
                }
                if (voice == null) {
                    track?.release()
                    track = null
                    focus?.let(system::abandonAudioFocusRequest)
                    heard = null
                    onHearing(null)
                    continue
                }
                val chunk = voice.pcm
                // Il nome segue la voce che suona, non l'ultimo messaggio arrivato in coda.
                if (heard != voice.talker) {
                    heard = voice.talker
                    onHearing(heard)
                }
                if (track == null) {
                    focus = focus(SystemAudio.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                    // Un attimo di scorta: i pezzi piccoli di Android arrivano a scatti.
                    if (chunk.size < PREROLL_BYTES) Thread.sleep(PREROLL_MS)
                    // Dentro una telefonata non si suona: il messaggio resta da riascoltare.
                    track = if (focus == null) null else newTrack()
                }
                if (track == null) {
                    queuedBytes.addAndGet(-chunk.size)
                    focus?.let(system::abandonAudioFocusRequest)
                    heard = null
                    onHearing(null)
                    continue
                }
                val healthy = write(track, voice)
                queuedBytes.addAndGet(-chunk.size)
                if (!healthy) {
                    Faults.report(Fault.VOICE_NOT_PLAYED, "walkie speaker lost")
                    // L'altoparlante e' cambiato sotto (cuffie, servizio audio riavviato): il prossimo pezzo ne apre uno nuovo.
                    track.release()
                    track = null
                    focus?.let(system::abandonAudioFocusRequest)
                    heard = null
                    onHearing(null)
                }
            }
        } catch (_: InterruptedException) {
            // close()
        } finally {
            track?.release()
            focus?.let(system::abandonAudioFocusRequest)
        }
    }

    /** A fettine: in un blocco solo da 11 secondi il muto e lo spegnimento aspetterebbero la fine. Falso se l'altoparlante non risponde. */
    private fun write(track: AudioTrack, voice: Voice): Boolean {
        var at = 0
        while (at < voice.pcm.size && voice.round == round.get()) {
            track.setVolume(Silence.gain())
            val written = track.write(voice.pcm, at, minOf(CHUNK_BYTES, voice.pcm.size - at), AudioTrack.WRITE_BLOCKING)
            if (written <= 0) return false
            at += written
        }
        return true
    }

    /** Null se il telefono non da' un altoparlante: si perde il messaggio, l'app resta aperta. */
    private fun newTrack(): AudioTrack? = try {
        openTrack()
    } catch (refused: RuntimeException) {
        Log.w("Talky", "altoparlante non disponibile", refused)
        Faults.report(Fault.VOICE_NOT_PLAYED, "walkie speaker", refused)
        null
    }

    private fun openTrack(): AudioTrack {
        val minimum = AudioTrack.getMinBufferSize(SAMPLE_RATE, AudioFormat.CHANNEL_OUT_MONO, ENCODING)
        return AudioTrack.Builder()
            .setAudioAttributes(speech)
            .setAudioFormat(
                AudioFormat.Builder()
                    .setEncoding(ENCODING)
                    .setSampleRate(SAMPLE_RATE)
                    .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                    .build()
            )
            .setBufferSizeInBytes(
                // Senza soglia di partenza (prima di Android 12) il buffer resta il piu' corto possibile.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) maxOf(minimum, CHUNK_BYTES * 2) else minimum
            )
            .setTransferMode(AudioTrack.MODE_STREAM)
            .setPerformanceMode(AudioTrack.PERFORMANCE_MODE_LOW_LATENCY)
            .build()
            .apply {
                // Di suo parte a buffer pieno: un messaggio cortissimo resterebbe muto.
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) setStartThresholdInFrames(1)
                play()
            }
    }

    private companion object {
        const val SAMPLE_RATE = 48000
        const val ENCODING = AudioFormat.ENCODING_PCM_16BIT
        const val CHUNK_BYTES = 4096
        const val PREROLL_BYTES = SAMPLE_RATE * 2 * 15 / 100
        const val PREROLL_MS = 120L
        const val MAX_QUEUED_BYTES = TalkyProtocol.MAX_MESSAGE_BYTES * 2
    }
}
