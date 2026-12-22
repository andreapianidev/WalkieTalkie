package com.immaginet.talky.live

/**
 * Cuscino contro il jitter di rete: si parte con un quarto di secondo in coda, oltre un secondo di
 * ritardo si scarta invece di accumulare, e dopo un buco il cuscino si ricostruisce.
 */
class JitterBuffer {
    private val queue = ArrayDeque<ShortArray>()
    private var queued = 0
    private var rate = 0
    private var primed = false

    /** La frequenza di campionamento di quello che e' in coda. */
    @get:Synchronized
    val sampleRate: Int get() = rate

    @Synchronized
    fun push(samples: ShortArray, sampleRate: Int) {
        if (sampleRate != rate) {
            clear()
            rate = sampleRate
        }
        if (queued > rate) return
        queue.addLast(samples)
        queued += samples.size
    }

    /** Il prossimo blocco da suonare. [drained]: l'altoparlante ha finito quello che aveva. */
    @Synchronized
    fun poll(drained: Boolean): ShortArray? {
        if (queue.isEmpty()) {
            if (drained) primed = false
            return null
        }
        if (!primed) {
            if (queued < rate / 4) return null
            primed = true
        }
        return queue.removeFirst().also { queued -= it.size }
    }

    @Synchronized
    fun clear() {
        queue.clear()
        queued = 0
        primed = false
    }
}
