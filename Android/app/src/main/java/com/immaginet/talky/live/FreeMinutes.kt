package com.immaginet.talky.live

/** Ascolto dal vivo gratis ogni giorno, lo stesso di iOS. */
class FreeMinutes(private val store: Store, private val today: () -> String) {
    interface Store {
        var day: String
        var usedSeconds: Int
    }

    private val used: Int get() = if (store.day == today()) store.usedSeconds else 0

    val secondsLeft: Int get() = maxOf(0, SECONDS_PER_DAY - used)

    fun spend(seconds: Int) {
        val total = used + seconds
        store.day = today()
        store.usedSeconds = total
    }

    companion object {
        const val SECONDS_PER_DAY = 300
    }
}
