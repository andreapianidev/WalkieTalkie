package com.immaginet.talky.recordings

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder

data class Recording(val file: File, val timestamp: Long, val seconds: Double)

/**
 * Le proprie trasmissioni (Pro), come su iOS: quelle degli altri non si
 * salvano mai. WAV, cosi' si ascoltano e si condividono; il nome e' l'ora.
 */
class RecordingShelf(private val folder: File) {
    private val state = MutableStateFlow(scan())
    val recordings: StateFlow<List<Recording>> = state

    @Synchronized
    fun save(pcm: ByteArray, now: Long = System.currentTimeMillis()) {
        if (pcm.isEmpty()) return
        runCatching {
            folder.mkdirs()
            File(folder, "$now.wav").writeBytes(wavHeader(pcm.size) + pcm)
        }.onFailure { Faults.report(Fault.RECORDING_FAILED, "save", it) }
        scan().drop(MAX_RECORDINGS).forEach { it.file.delete() }
        state.value = scan()
    }

    @Synchronized
    fun delete(recording: Recording) {
        recording.file.delete()
        state.value = scan()
    }

    @Synchronized
    fun deleteAll() {
        scan().forEach { it.file.delete() }
        state.value = scan()
    }

    private fun scan(): List<Recording> = folder.listFiles().orEmpty().mapNotNull { file ->
        val timestamp = file.name.removeSuffix(".wav").toLongOrNull() ?: return@mapNotNull null
        Recording(file, timestamp, (file.length() - HEADER_BYTES).coerceAtLeast(0) / PCM_BYTES_PER_SECOND)
    }.sortedByDescending { it.timestamp }

    private fun wavHeader(pcmBytes: Int): ByteArray =
        ByteBuffer.allocate(HEADER_BYTES).order(ByteOrder.LITTLE_ENDIAN)
            .put("RIFF".toByteArray()).putInt(HEADER_BYTES - 8 + pcmBytes).put("WAVE".toByteArray())
            .put("fmt ".toByteArray()).putInt(16)
            .putShort(1).putShort(1) // PCM, mono
            .putInt(SAMPLE_RATE).putInt(SAMPLE_RATE * 2).putShort(2).putShort(16)
            .put("data".toByteArray()).putInt(pcmBytes)
            .array()

    companion object {
        const val MAX_RECORDINGS = 100
        private const val HEADER_BYTES = 44
        private const val SAMPLE_RATE = 48_000
        private const val PCM_BYTES_PER_SECOND = 96_000.0

        @Volatile
        private var shared: RecordingShelf? = null

        fun of(context: Context): RecordingShelf = shared ?: synchronized(this) {
            shared ?: RecordingShelf(File(context.filesDir, "recordings")).also { shared = it }
        }
    }
}
