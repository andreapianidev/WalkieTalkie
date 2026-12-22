package com.immaginet.talky.radio

import android.os.SystemClock
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * Lo spegnimento a tempo della radio, funzione Pro. Vale per la sessione: non si salva.
 * Si misura sulla scadenza e non contando i secondi, cosi' un tick saltato non allunga l'ascolto.
 */
class SleepTimer(private val clock: () -> Long) {
    private var deadline = 0L
    private val left = MutableStateFlow<Long?>(null)

    /** Millisecondi che restano, null se il timer e' spento. */
    val remaining: StateFlow<Long?> = left

    fun start(minutes: Int, isPro: Boolean): Boolean {
        if (!isPro) return false
        deadline = clock() + minutes * 60_000L
        left.value = minutes * 60_000L
        return true
    }

    fun cancel() {
        left.value = null
    }

    /** Aggiorna il conto; vero una volta sola, quando il tempo e' finito e la radio va fermata. */
    fun tick(): Boolean {
        if (left.value == null) return false
        val rest = deadline - clock()
        left.value = rest.takeIf { it > 0 }
        return rest <= 0
    }

    companion object {
        val MINUTES = listOf(5, 10, 15, 30, 60)
        val shared = SleepTimer(SystemClock::elapsedRealtime)

        fun format(millis: Long): String {
            val seconds = (millis + 999) / 1000
            return "%02d:%02d".format(seconds / 60, seconds % 60)
        }
    }
}
