package com.immaginet.talky.audio

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/**
 * "Silenzia" della notifica. Zittisce chi suona dentro Talky (radio, walkie, stanze, ascolto dal
 * vivo): abbassare il volume del telefono toglierebbe la voce anche alle altre app.
 */
object Silence {
    private val muted = MutableStateFlow(false)
    val on: StateFlow<Boolean> = muted

    /** Il volume da dare a un lettore che suonerebbe a [volume]. */
    fun gain(volume: Float = 1f): Float = if (muted.value) 0f else volume

    fun toggle() {
        muted.value = !muted.value
    }

    fun lift() {
        muted.value = false
    }
}
