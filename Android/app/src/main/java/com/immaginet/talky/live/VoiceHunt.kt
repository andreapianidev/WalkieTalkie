package com.immaginet.talky.live

import java.util.concurrent.ConcurrentLinkedQueue
import kotlin.math.abs
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.joinAll
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** Conta da quanto non si sente parlare, una finestra ogni cinque secondi. */
class SilenceWatch(private val ear: SpeechEar) {
    private val window = Tape()
    private var seconds = 0.0
    private var quiet = 0.0

    fun isOver(samples: ShortArray, rate: Int): Boolean {
        val length = samples.size.toDouble() / rate
        seconds += length
        quiet += length
        if (seconds < 3.3) return false
        window.add(samples)
        if (seconds < 5) return false
        if (ear.speech(window.last(window.size), rate) >= SpeechEar.STILL_SPEAKING) quiet = 0.0
        window.clear()
        seconds = 0.0
        return quiet >= LIMIT
    }

    companion object {
        /** Fra un passaggio e l'altro chi risponde ci mette qualche secondo: sotto questo tempo e' una pausa. */
        const val LIMIT = 30.0
    }
}

/** Audio messo da parte in attesa di giudizio. */
private class Tape {
    private var samples = ShortArray(0)
    var size = 0
        private set

    fun add(more: ShortArray) {
        if (size + more.size > samples.size) samples = samples.copyOf(maxOf(samples.size * 2, size + more.size))
        more.copyInto(samples, size)
        size += more.size
    }

    fun last(count: Int): ShortArray = samples.copyOfRange(maxOf(0, size - count), size)

    fun clear() {
        size = 0
    }
}

/** Che cosa si sta guardando: la sintonia appena provata, o una riga della cascata di quella corrente. */
fun interface HuntView {
    fun show(receiver: KiwiReceiver, tuning: Tuning, sweep: SpectrumSweep?)
}

/** Un ricevitore durante la ricerca. Chi vince viene adottato da [LiveRadio] senza ricollegarsi. */
class HuntLine(
    val receiver: KiwiReceiver,
    ground: HuntGround,
    private val ear: SpeechEar,
    private val view: HuntView
) {
    private val bands = ground.bands(Place(receiver.latitude, receiver.longitude))
    private val hasChannels = bands.any { it.channels.isNotEmpty() }

    /**
     * Solo in CB. Durante la ricerca lascia passare tutto e intanto impara il rumore di fondo: chi adotta il
     * ricevitore lo trova gia' tarato.
     */
    val squelch: Squelch? = if (hasChannels) Squelch(false) else null

    val listener = KiwiListener(receiver, bands[0].middle, squelch, PhoneBand.ZOOM, ::take, ::take)

    /** Dove e' sintonizzato adesso: finita bene la ricerca, la voce trovata. */
    @Volatile var tuning: Tuning = bands[0].middle
        private set

    /** Il ricevitore da' l'audio ma non la cascata: i posti per lo spettro sono meno di quelli per ascoltare. */
    @Volatile var isBlind = false
        private set

    /** Ha accettato il collegamento, almeno per l'audio. */
    @Volatile var online = false
        private set
    @Volatile private var gone = false
    @Volatile private var meter: Double? = null
    @Volatile private var rate = 12_000

    // Li toccano la ricerca e i thread del ricevitore: sempre dentro synchronized(this).
    private var finder: VoiceFinder? = null
    private val heard = Tape()
    private var recording = false
    private var onAudio: ((ShortArray, Int) -> Unit)? = null
    private var onEvent: ((LiveEvent) -> Unit)? = null

    /** Vero se qui c'e' una voce: la sintonia e' [tuning]. */
    suspend fun search(skipping: List<Int>): Boolean {
        listener.connect()
        for (band in bands) {
            synchronized(this) { finder = VoiceFinder(band) }
            tune(band.middle)
            // Il rifiuto della cascata puo' arrivare prima che si apra l'audio: senza audio non si sa ancora niente.
            val seen = wait(7.0) { isBlind && online || synchronized(this) { finder!!.rowCount } >= PhoneBand.ROWS }
            if (hasChannels && online && !gone && (!seen || isBlind)) {
                isBlind = true
                return searchByMeter(skipping)
            }
            if (!seen) return false
            val voices = synchronized(this) { finder!!.voices() }
                .filter { v -> skipping.none { abs(it - v.tuning.hz) < 2000 } }
            for (voice in voices.take(if (band.channels.isEmpty()) 5 else 6)) {
                if (gone) return false
                if (confirm(voice.tuning)) return true
            }
        }
        return false
    }

    /**
     * Senza cascata, come lo SCAN di un baracchino: un attimo su ogni canale CB a leggere l'S-meter, poi si
     * ascoltano i piu' forti. Sulle altre bande i punti da provare sarebbero troppi.
     */
    private suspend fun searchByMeter(skipping: List<Int>): Boolean {
        val levels = ArrayList<Pair<Int, Double>>()
        for (hz in bands.flatMap { it.channels } - skipping.toSet()) {
            if (gone) return false
            tune(CitizensBand.tuning(hz, Emission.AM))
            // La prima lettura dopo il cambio e' ancora del canale di prima.
            delay(320)
            meter = null
            if (!wait(2.0) { meter != null }) return false
            levels += hz to (meter ?: return false)
        }
        if (levels.isEmpty()) return false
        val floor = levels.map { it.second }.sorted()[levels.size / 3]
        for ((hz, _) in levels.filter { it.second > floor + 6 }.sortedByDescending { it.second }.take(4)) {
            val last = if (CitizensBand.usualEmission(hz) == Emission.LSB) Emission.LSB else Emission.FM
            for (mode in listOf(Emission.AM, last)) {
                if (gone) return false
                if (confirm(CitizensBand.tuning(hz, mode))) return true
            }
        }
        return false
    }

    /** Si sintonizza e ascolta. Fra un passaggio e l'altro c'e' silenzio: chi non ha ancora parlato ha un secondo turno. */
    private suspend fun confirm(tuning: Tuning): Boolean {
        synchronized(this) { recording = false }
        tune(tuning)
        // I pacchetti della sintonia di prima sono ancora per strada.
        delay(500)
        synchronized(this) {
            heard.clear()
            recording = true
        }
        for (seconds in listOf(1.7, 3.2)) {
            if (!wait(5.0) { synchronized(this) { heard.size } >= rate * seconds }) return false
            val speech = ear.speech(synchronized(this) { heard.last((rate * 1.7).toInt()) }, rate)
            if (speech >= SpeechEar.SPEAKING) return true
            if (speech < SpeechEar.NOT_SPEAKING) return false
        }
        return false
    }

    private fun tune(to: Tuning) {
        tuning = to
        listener.tune(to)
        view.show(receiver, to, null)
    }

    private suspend fun wait(seconds: Double, done: () -> Boolean): Boolean {
        val end = System.nanoTime() + (seconds * 1e9).toLong()
        while (!done()) {
            if (gone || System.nanoTime() > end) return false
            delay(50)
        }
        return true
    }

    /**
     * Da qui il ricevitore e' di chi ascolta: si riparte da quello che si e' appena sentito, cosi' la prima
     * parola arriva subito.
     */
    fun adopt(zoom: Int, onAudio: (ShortArray, Int) -> Unit, onEvent: (LiveEvent) -> Unit) {
        synchronized(this) {
            onAudio(heard.last((rate * 1.5).toInt()), rate)
            heard.clear()
            this.onAudio = onAudio
            this.onEvent = onEvent
        }
        // Caduto fra la conferma e l'adozione: l'avviso e' gia' passato.
        if (gone) onEvent(LiveEvent.Link(LinkState.Failed(LiveProblem.CLOSED, refused = false)))
        listener.tune(tuning, zoom)
    }

    private fun take(samples: ShortArray, rate: Int) = synchronized(this) {
        this.rate = rate
        val out = onAudio
        if (out != null) out(samples, rate) else if (recording) heard.add(samples)
    }

    private fun take(event: LiveEvent) {
        val out = synchronized(this) { onEvent }
        if (out != null) return out(event)
        when (event) {
            is LiveEvent.Link -> when (event.state) {
                LinkState.Online -> online = true
                is LinkState.Failed -> gone = true
                else -> Unit
            }
            is LiveEvent.Spectrum -> if (!event.available) if (hasChannels) isBlind = true else gone = true
            is LiveEvent.Signal -> meter = maxOf(meter ?: -200.0, event.dBm)
            is LiveEvent.Sweep -> {
                synchronized(this) { finder?.add(event.sweep) }
                view.show(receiver, tuning, event.sweep)
            }
            else -> Unit
        }
    }
}

object VoiceHunt {
    const val TOGETHER = 3

    /** In CB si parla meno e molti ricevitori non rispondono: se ne provano di piu'. */
    const val TOGETHER_CB = 5

    /**
     * Quando parte ogni gruppo di ricevitori, in secondi. Chi apre Talky vuole sentire la gente vicina:
     * lontano si va solo se li' intorno non parla nessuno.
     */
    private val STARTS = listOf(0.0, 5.0, 15.0)

    /** Dove la CB si usa davvero. */
    private val CB_COUNTRIES = listOf(
        Place(51.0, 9.0), Place(52.0, 20.0), Place(38.0, -5.0), Place(36.0, -82.0), Place(34.0, -112.0),
        Place(-23.0, -47.0), Place(-34.0, 151.0), Place(36.0, 139.0), Place(28.0, 77.0)
    )

    /**
     * I gruppi di ricevitori da provare, [near] dal piu' vicino a chi ascolta e [around] gli altri intorno a
     * un posto. In HF tre vicini, altri tre, poi l'Europa e la costa est americana, dove si parla a quasi
     * tutte le ore. In CB cinque e cinque, poi sei nei tre paesi della CB dove il sole e' piu' alto: di notte
     * i 27 MHz si chiudono e restano solo i vicini.
     */
    fun waves(
        ground: HuntGround,
        near: List<KiwiReceiver>,
        around: (Place) -> List<KiwiReceiver>,
        atMillis: Long = System.currentTimeMillis()
    ): List<List<KiwiReceiver>> {
        val size = if (ground == HuntGround.CITIZENS) TOGETHER_CB else TOGETHER
        val far = if (ground == HuntGround.CITIZENS) {
            CB_COUNTRIES.sortedBy { abs(PhoneBand.sunHour(it.longitude, atMillis) - 12.5) }.take(3).flatMap { around(it).take(2) }
        } else {
            around(Place(48.0, 9.0)).take(2) + around(Place(40.0, -76.0)).take(1)
        }
        val known = near.map { it.id }.toSet()
        return listOf(near.take(size), near.drop(size).take(size), far.filter { it.id !in known }.distinctBy { it.id })
            .filter { it.isNotEmpty() }
    }

    /**
     * Un gruppo parte anche se quello prima sta ancora cercando; la prima voce trovata ferma tutti e passa ad
     * [adopt], che da li' ne e' il padrone. Falso se non parla nessuno. Chi non risponde passa a [unreachable].
     */
    suspend fun find(
        ground: HuntGround,
        waves: List<List<KiwiReceiver>>,
        skipping: List<Int>,
        ear: SpeechEar,
        starts: List<Double> = STARTS,
        view: HuntView,
        unreachable: (KiwiReceiver) -> Unit,
        adopt: (HuntLine) -> Unit
    ): Boolean = coroutineScope {
        val lines = ConcurrentLinkedQueue<HuntLine>()
        val results = Channel<HuntLine?>(Channel.UNLIMITED)
        val searches = waves.flatMapIndexed { turn, wave ->
            wave.map { receiver ->
                launch(Dispatchers.Default) {
                    delay((starts[turn] * 1000).toLong())
                    val line = HuntLine(receiver, ground, ear, view).also(lines::add)
                    val found = line.search(skipping)
                    // Il posto di un volontario si libera appena non serve piu'.
                    if (!found) line.listener.disconnect()
                    if (!line.online) unreachable(receiver)
                    results.send(line.takeIf { found })
                }
            }
        }
        var winner: HuntLine? = null
        try {
            for (turn in searches) {
                winner = results.receive()
                if (winner != null) break
            }
        } finally {
            searches.forEach { it.cancel() }
            withContext(NonCancellable) { searches.joinAll() }
            if (!isActive) winner = null
            lines.forEach { if (it !== winner) it.listener.disconnect() }
        }
        // Qui dentro e non come risultato: fra il ritorno e chi aspetta una fermata a mano lo perderebbe acceso.
        winner?.let(adopt) != null
    }
}
