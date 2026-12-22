package com.immaginet.talky.ads

import android.util.Log
import com.google.android.gms.ads.LoadAdError

/**
 * Un annuncio a schermo intero tenuto pronto: una richiesta alla volta, scade,
 * e dopo un no-fill si aspetta prima di richiederlo.
 */
internal class FullScreenSlot<T : Any>(
    private val name: String,
    private val maxAgeMs: Long,
    private val request: (onLoaded: (T) -> Unit, onFailed: (LoadAdError) -> Unit) -> Unit
) {
    private var ad: T? = null
    private var loadedAt = 0L
    private var failures = 0
    private var failedAt = 0L
    private var waiting: MutableList<() -> Unit>? = null

    val isLoading: Boolean get() = waiting != null

    /** [onDone] scatta quando la richiesta torna, con o senza annuncio. */
    fun load(force: Boolean = false, onDone: () -> Unit = {}) {
        discardIfExpired()
        if (ad != null) return onDone()
        waiting?.let { it.add(onDone); return }
        if (!force && System.currentTimeMillis() - failedAt < loadBackoffMs(failures)) return onDone()
        waiting = mutableListOf(onDone)
        request(
            { loaded ->
                ad = loaded
                loadedAt = System.currentTimeMillis()
                failures = 0
                finish()
            },
            { error ->
                Log.w("Ads", "$name: ${error.message}")
                failures++
                failedAt = System.currentTimeMillis()
                finish()
            }
        )
    }

    /** L'annuncio pronto, che da qui in poi e' consumato. */
    fun take(): T? {
        discardIfExpired()
        return ad.also { ad = null }
    }

    fun discard() {
        ad = null
    }

    private fun discardIfExpired() {
        if (System.currentTimeMillis() - loadedAt > maxAgeMs) ad = null
    }

    private fun finish() {
        val done = waiting.orEmpty()
        waiting = null
        done.forEach { it() }
    }
}
