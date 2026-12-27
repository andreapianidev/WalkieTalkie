package com.immaginet.talky.live

import kotlin.math.log10
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Squelch automatico sull'S-meter del ricevitore: impara il rumore di fondo e apre solo quando un
 * segnale gli sta sopra. Lo legge il thread del WebSocket, pacchetto per pacchetto, e la scansione.
 *
 * Tarato il 2/11/2026 su due KiwiSDR veri (iOS): in Dordogna il fondo CB oscillava meno di 1 dB e una
 * stazione sulla 27.555 saliva di 30; a Fuerteventura il fondo cambiava di 15 dB da un canale
 * all'altro e il primo pacchetto portava l'S-meter a zero. Un ricevitore manda 6 pacchetti al secondo,
 * l'altro 50: per questo i tempi sono in secondi. Il fondo si ricorda frequenza per frequenza, cosi'
 * la scansione si ferma su un canale rumoroso solo al primo giro.
 */
class Squelch(
    enabled: Boolean,
    private val clock: () -> Double = { System.nanoTime() / 1e9 }
) {
    data class Gate(val pass: Boolean, val open: Boolean, val changed: Boolean)

    private data class Spot(val hz: Int, val emission: Emission)

    /** Il fondo prima della portante muta e la mediana dell'audio del muto. */
    private data class Muted(val floor: Double, val audioDb: Double)

    private class Packet(val at: Double, val dBm: Double, val audioDb: Double)

    @get:Synchronized @set:Synchronized
    var isEnabled: Boolean = enabled

    /** C'e' un segnale adesso (vale anche a squelch spento, per la scansione). */
    @get:Synchronized
    var isOpen = false
        private set

    /** L'ultima apertura era solo rumore o una portante muta. */
    @get:Synchronized
    var closedOnNoise = false
        private set

    private var spot: Spot? = null
    private var floor: Double? = null
    private val floors = HashMap<Spot, Double>()
    private val modeFloors = HashMap<Emission, Double>()
    private var smoothed: Double? = null
    private var muted: Muted? = null
    private val mutes = HashMap<Spot, Muted>()
    private var lastAbove = -1e9
    private var lastFeed = -1e9
    private var settleUntil = -1e9
    private val recent = ArrayDeque<Packet>()

    /** Frequenza cambiata: il segnale non c'e' piu', il fondo e' quello gia' imparato li'. */
    @Synchronized
    fun retuned(tuning: Tuning) {
        remember()
        val next = Spot(tuning.hz, tuning.emission)
        spot = next
        floor = floors[next] ?: modeFloors[next.emission] ?: floor
        restart()
        muted = mutes[next]
    }

    /**
     * Il ricevitore arriva da una ricerca che qui ha appena sentito parlare: si parte aperti, anche se il
     * fondo imparato saltando fra i canali e' alto.
     */
    @Synchronized
    fun adopted(tuning: Tuning, enabled: Boolean) {
        spot = Spot(tuning.hz, tuning.emission)
        smoothed?.let { floor = min(floor ?: it, it - OPEN_MARGIN) }
        isOpen = true
        closedOnNoise = false
        muted = null
        recent.clear()
        lastAbove = clock()
        isEnabled = enabled
    }

    /** Ricevitore nuovo: anche il rumore di fondo e' da reimparare. */
    @Synchronized
    fun reset(tuning: Tuning) {
        spot = Spot(tuning.hz, tuning.emission)
        floor = null
        floors.clear()
        modeFloors.clear()
        mutes.clear()
        restart()
    }

    /** Un pacchetto con il suo S-meter e il livello RMS (0...1) del suo audio. */
    @Synchronized
    fun feed(dBm: Double, rms: Float): Gate {
        val was = isOpen
        val now = clock()
        // S-meter a zero: il ricevitore non ha ancora misurato niente.
        if (dBm <= -126.5) return Gate(isOpen || !isEnabled, isOpen, false)
        if (now < settleUntil) {
            isOpen = false
            return Gate(!isEnabled, false, was)
        }
        val dt = min(0.5, now - lastFeed)
        lastFeed = now
        val s = smoothed?.let { it + (dBm - it) * min(1.0, dt * 6) } ?: dBm
        smoothed = s
        recent.addLast(Packet(now, dBm, 20 * log10(rms + AUDIO_FLOOR)))
        while (now - recent.first().at > STEADY_WINDOW) recent.removeFirst()

        val f = floor
        if (f == null) {
            floor = s
            return Gate(!isEnabled, false, was)
        }
        if (isOpen) {
            if (s > f + CLOSE_MARGIN) lastAbove = now
            else if (now - lastAbove > HANG) isOpen = false
        } else if (s > f + OPEN_MARGIN) {
            isOpen = true
            closedOnNoise = false
            lastAbove = now
        } else {
            // Giu' in fretta, su piano, un dB al secondo. A squelch aperto il fondo resta fermo.
            floor = if (s < f) f + (s - f) * min(1.0, dt * 4) else f + min(s - f, dt)
        }
        val level = steadyLevel(now)
        val m = muted
        if (level != null && level > (floor ?: level)) {
            val before = floor
            val audio = audioMedian(now - STEADY_WINDOW)
            if (muted == null && before != null && audio != null) muted = Muted(before, audio)
            floor = level
            if (isOpen) closedOnNoise = true
            isOpen = false
        } else if (!isOpen && m != null) {
            if (s < m.floor + OPEN_MARGIN) {
                muted = null
            } else {
                val audio = audioMedian(now - WAKE_WINDOW)
                if (audio != null && audio > m.audioDb + WAKE_RISE) {
                    floor = m.floor
                    muted = null
                    isOpen = true
                    closedOnNoise = false
                    lastAbove = now
                }
            }
        }
        return Gate(isOpen || !isEnabled, isOpen, isOpen != was)
    }

    /** Il livello medio dell'S-meter, se negli ultimi secondi sono rimasti piatti sia lui sia l'audio. */
    private fun steadyLevel(now: Double): Double? {
        val first = recent.firstOrNull() ?: return null
        if (now - first.at <= STEADY_WINDOW - 0.25 || recent.size < 8) return null
        val mean = recent.sumOf { it.dBm } / recent.size
        val spread = sqrt(recent.sumOf { (it.dBm - mean) * (it.dBm - mean) } / recent.size)
        if (spread >= STEADY_SPREAD) return null
        val audio = recent.map { it.audioDb }.sorted()
        val low = audio[((audio.size - 1) * 0.1).toInt()]
        val high = audio[((audio.size - 1) * 0.9).toInt()]
        return if (high - low < STEADY_AUDIO_SPREAD) mean else null
    }

    private fun audioMedian(since: Double): Double? {
        val audio = recent.filter { it.at >= since }.map { it.audioDb }.sorted()
        return if (audio.size >= 4) audio[audio.size / 2] else null
    }

    private fun remember() {
        val spot = spot ?: return
        val floor = floor ?: return
        // Tanti passi di sintonia fine: basta ripartire da capo.
        if (floors.size > 600) {
            floors.clear()
            mutes.clear()
        }
        floors[spot] = floor
        modeFloors[spot.emission] = floor
        muted?.let { mutes[spot] = it } ?: mutes.remove(spot)
    }

    private fun restart() {
        isOpen = false
        closedOnNoise = false
        muted = null
        smoothed = null
        recent.clear()
        settleUntil = clock() + SETTLE
    }

    companion object {
        /** Sopra il rumore di tanto per aprire, di meno per restare aperto (dB). */
        private const val OPEN_MARGIN = 7.0
        private const val CLOSE_MARGIN = 4.0

        /** Coda dopo la fine del segnale, per non tagliare le pause fra le parole. */
        private const val HANG = 0.9

        /** Dopo un cambio di frequenza arrivano ancora pacchetti della vecchia. */
        const val SETTLE = 0.3

        /**
         * Un livello piatto cosi' a lungo e' rumore o una portante muta. Piatto deve esserlo l'S-meter e
         * insieme l'audio: in AM l'S-meter misura la portante, ferma mentre si parla, e in FM l'ampiezza
         * non cambia mai.
         */
        private const val STEADY_WINDOW = 4.0
        private const val STEADY_SPREAD = 1.2

        /** Misurato su 45 minuti di radio: il fruscio resta fra 0,2 e 2 dB, la voce sta sopra i 3. */
        private const val STEADY_AUDIO_SPREAD = 2.5

        /** -60 dBFS sommati prima dei dB: senza, una portante muta ballerebbe e non sembrerebbe piatta. */
        private const val AUDIO_FLOOR = 0.001

        /** Qualcuno parla sopra una portante muta: l'S-meter non si muove, l'audio si'. */
        private const val WAKE_WINDOW = 1.0
        private const val WAKE_RISE = 10.0
    }
}
