package com.immaginet.talky.history

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import java.io.File

data class HeardTransmission(val talker: String, val timestamp: Long, val seconds: Double)

/**
 * La cronologia delle trasmissioni ricevute: chi, quando, quanto. Mai l'audio
 * degli altri. Una riga per voce, la piu' recente in testa.
 */
class TransmissionLog(private val file: File) {
    private val state = MutableStateFlow(load())
    val entries: StateFlow<List<HeardTransmission>> = state

    @Synchronized
    fun add(talker: String, pcmBytes: Int, now: Long = System.currentTimeMillis()) {
        val name = talker.replace('\t', ' ').replace('\n', ' ')
        val entry = HeardTransmission(name, now, pcmBytes / PCM_BYTES_PER_SECOND)
        save((listOf(entry) + state.value).take(MAX_ENTRIES))
    }

    @Synchronized
    fun clear() = save(emptyList())

    private fun save(entries: List<HeardTransmission>) {
        state.value = entries
        runCatching {
            val draft = File(file.path + ".tmp")
            draft.writeText(entries.joinToString("") { "${it.timestamp}\t${it.seconds}\t${it.talker}\n" })
            draft.renameTo(file)
        }
    }

    private fun load(): List<HeardTransmission> =
        runCatching { file.readLines() }.getOrDefault(emptyList()).mapNotNull { line ->
            val parts = line.split('\t', limit = 3)
            val timestamp = parts.getOrNull(0)?.toLongOrNull()
            val seconds = parts.getOrNull(1)?.toDoubleOrNull()
            if (timestamp == null || seconds == null || parts.size < 3) null
            else HeardTransmission(parts[2], timestamp, seconds)
        }

    companion object {
        const val MAX_ENTRIES = 500
        private const val PCM_BYTES_PER_SECOND = 96_000.0

        @Volatile
        private var shared: TransmissionLog? = null

        fun of(context: Context): TransmissionLog = shared ?: synchronized(this) {
            shared ?: TransmissionLog(File(context.filesDir, "transmission_history.tsv")).also { shared = it }
        }
    }
}
